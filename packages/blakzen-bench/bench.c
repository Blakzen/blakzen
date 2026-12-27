// blakzen-bench: la prueba de rendimiento de Blakzen («Blakzen Bench 2»).
//
// Mide el procesador (un núcleo y todos), la memoria y el disco con cargas fijas: siempre el mismo
// trabajo, los mismos datos (generados con una semilla fija) y el mismo código, sin depender de
// bibliotecas que puedan cambiar (ni qsort ni memcpy de libc en lo que se mide). Así las cifras de
// la versión 2 se pueden comparar para siempre. Si cambia cualquier carga o su tamaño, es otra versión.
//
// Escribe en la salida una línea JSON por paso ({"fase":…,"progreso":…}) y al final una con
// {"medidas":…}: cifras en bruto (MB/s, ns…). La puntuación la calcula bzn-bench.
//
//   blakzen-bench [--dir CARPETA] [--solo cpu|memoria|disco]
//
// La carpeta es donde se escribe el archivo temporal del disco (1 GiB, se borra al acabar).
// La gráfica la mide otro programa (gpu.c), para que un fallo del controlador no tire esta prueba.
//
// Qué cambia respecto a la versión 1 (las cargas del procesador son las mismas): cada cosa se mide varias
// veces y se dice cuánto varía; con todos los núcleos cuenta lo que hace cada uno (antes mandaba el más
// lento, injusto con núcleos de dos tipos); la memoria se reparte en trozos; y el disco se lee y escribe
// con cuatro peticiones a la vez y se mide también la lectura pequeña de una en una.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/fs.h>
#include <linux/magic.h>
#include <pthread.h>
#include <sched.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdatomic.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/statvfs.h>
#include <dirent.h>
#include <time.h>
#include <unistd.h>

#define VERSION 2

// ── tamaños de las cargas: son parte de la definición de la versión 2, no se tocan ──
#define HASH_BYTES   (8u << 20)      // 8 MiB, 16 vueltas
#define HASH_REPS    16
#define SORT_N       (4u << 20)      // 4 Mi enteros de 32 bits
#define MAT_N        384             // matrices de 384 × 384 (double), 16 productos
#define MAT_REPS     16
#define LZ_BYTES     (16u << 20)     // 16 MiB de texto, 8 vueltas
#define LZ_REPS      8
#define CPU1_REPS    5               // un núcleo: la mejor de cinco vueltas
#define CPUN_SECS    3.0             // todos los núcleos: tres segundos por carga
#define MEM_MAX      (1ull << 30)    // memoria: hasta 1 GiB, en trozos de 4 MiB que se reparten los hilos
#define MEM_CHUNK    (4ull << 20)
#define MEM_REPS     8
#define LAT_BYTES    (128ull << 20)  // latencia: recorrido aleatorio por 128 MiB
#define LAT_STEPS    (8u << 20)
#define LAT_REPS     3
#define DISK_BYTES   (1ull << 30)    // disco: 1 GiB
#define DISK_BLOCK   (4u << 20)
#define DISK_QD      4               // peticiones a la vez en la lectura y la escritura seguidas
#define DISK_REPS    3               // pasadas; en un disco lento, las que quepan en DISK_SECS
#define DISK_SECS    12.0
#define RAND_SECS    2.0
#define RAND_THREADS 16

static volatile sig_atomic_t stop_flag = 0;
static double read_num(const char *path);
static char disk_path[4096] = "";

static double now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec + t.tv_nsec / 1e9;
}

static void on_signal(int s) {
    (void)s;
    stop_flag = 1;
    if (disk_path[0]) unlink(disk_path);
    _exit(130);
}

static void progress(const char *fase, const char *prueba, double p) {
    printf("{\"fase\":\"%s\",\"prueba\":\"%s\",\"progreso\":%.3f}\n", fase, prueba, p);
    fflush(stdout);
}

// generador pseudoaleatorio fijo (xorshift64*): los mismos datos en todos los equipos
static inline uint64_t rnd(uint64_t *s) {
    uint64_t x = *s;
    x ^= x >> 12; x ^= x << 25; x ^= x >> 27;
    *s = x;
    return x * 0x2545F4914F6CDD1Dull;
}

static void *xalloc(size_t n) {
    void *p = NULL;
    if (posix_memalign(&p, 4096, n ? n : 1)) { fprintf(stderr, "sin memoria (%zu)\n", n); exit(2); }
    return p;
}

// cuánto se apartan las vueltas de la mejor, en % (la mediana): con otras apps trabajando sube mucho
static int cmp_d(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }
static double median(double *v, int n) { qsort(v, n, sizeof *v, cmp_d); return n % 2 ? v[n / 2] : (v[n / 2 - 1] + v[n / 2]) / 2; }

// % del procesador que ya estaba ocupado antes de empezar
static double cpu_busy(void) {
    double b[2], t[2];
    for (int k = 0; k < 2; k++) {
        unsigned long long v[8] = {0};
        FILE *f = fopen("/proc/stat", "r");
        if (!f) return -1;
        int n = fscanf(f, "cpu %llu %llu %llu %llu %llu %llu %llu %llu", v, v+1, v+2, v+3, v+4, v+5, v+6, v+7);
        fclose(f);
        if (n < 5) return -1;
        t[k] = 0; for (int i = 0; i < 8; i++) t[k] += v[i];
        b[k] = t[k] - v[3] - v[4];
        if (!k) usleep(1000000);
    }
    return t[1] > t[0] ? 100 * (b[1] - b[0]) / (t[1] - t[0]) : -1;
}

// ═══ cargas del procesador ═══════════════════════════════════════════════════════════════
// Cada una tiene preparar (no se mide) y correr (se mide; devuelve una suma de control fija).

// ── SHA-256 ──
static const uint32_t K256[64] = {
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2};
#define ROR(x, n) (((x) >> (n)) | ((x) << (32 - (n))))

static void sha256_block(uint32_t h[8], const uint8_t *p) {
    uint32_t w[64], a, b, c, d, e, f, g, hh;
    for (int i = 0; i < 16; i++) w[i] = (uint32_t)p[4*i] << 24 | (uint32_t)p[4*i+1] << 16 | (uint32_t)p[4*i+2] << 8 | p[4*i+3];
    for (int i = 16; i < 64; i++) {
        uint32_t s0 = ROR(w[i-15], 7) ^ ROR(w[i-15], 18) ^ (w[i-15] >> 3);
        uint32_t s1 = ROR(w[i-2], 17) ^ ROR(w[i-2], 19) ^ (w[i-2] >> 10);
        w[i] = w[i-16] + s0 + w[i-7] + s1;
    }
    a = h[0]; b = h[1]; c = h[2]; d = h[3]; e = h[4]; f = h[5]; g = h[6]; hh = h[7];
    for (int i = 0; i < 64; i++) {
        uint32_t t1 = hh + (ROR(e, 6) ^ ROR(e, 11) ^ ROR(e, 25)) + ((e & f) ^ (~e & g)) + K256[i] + w[i];
        uint32_t t2 = (ROR(a, 2) ^ ROR(a, 13) ^ ROR(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
        hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
}

typedef struct { uint8_t *buf; } hash_ctx;
static void hash_prep(void *c) {
    hash_ctx *x = c; uint64_t s = 0x9E3779B97F4A7C15ull;
    x->buf = xalloc(HASH_BYTES);
    for (size_t i = 0; i < HASH_BYTES / 8; i++) ((uint64_t *)x->buf)[i] = rnd(&s);
}
static uint64_t hash_run(void *c) {
    hash_ctx *x = c;
    uint32_t h[8] = {0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19};
    for (int r = 0; r < HASH_REPS; r++)
        for (size_t i = 0; i < HASH_BYTES; i += 64) sha256_block(h, x->buf + i);
    return (uint64_t)h[0] << 32 | h[7];
}
static void hash_free(void *c) { free(((hash_ctx *)c)->buf); }

// ── ordenar: quicksort propio (mediana de tres + inserción en los trozos pequeños) ──
typedef struct { uint32_t *src, *a; } sort_ctx;
static void isort(uint32_t *a, long n) {
    for (long i = 1; i < n; i++) { uint32_t v = a[i]; long j = i - 1; while (j >= 0 && a[j] > v) { a[j+1] = a[j]; j--; } a[j+1] = v; }
}
static void qsort_u32(uint32_t *a, long n) {
    while (n > 24) {
        uint32_t x = a[0], y = a[n/2], z = a[n-1];
        uint32_t p = x < y ? (y < z ? y : (x < z ? z : x)) : (x < z ? x : (y < z ? z : y));
        long i = 0, j = n - 1;
        while (i <= j) {
            while (a[i] < p) i++;
            while (a[j] > p) j--;
            if (i <= j) { uint32_t t = a[i]; a[i] = a[j]; a[j] = t; i++; j--; }
        }
        // [0, j] ≤ p ≤ [i, n): la parte pequeña por recursión, la grande en el bucle
        if (j + 1 < n - i) { qsort_u32(a, j + 1); a += i; n -= i; }
        else { qsort_u32(a + i, n - i); n = j + 1; }
    }
    isort(a, n);
}
static void sort_prep(void *c) {
    sort_ctx *x = c; uint64_t s = 0xD1B54A32D192ED03ull;
    x->src = xalloc(SORT_N * 4); x->a = xalloc(SORT_N * 4);
    for (size_t i = 0; i < SORT_N; i++) x->src[i] = (uint32_t)rnd(&s);
}
static uint64_t sort_run(void *c) {
    sort_ctx *x = c;
    for (size_t i = 0; i < SORT_N; i++) x->a[i] = x->src[i];
    qsort_u32(x->a, SORT_N);
    uint64_t sum = 0;
    for (size_t i = 0; i < SORT_N; i += 4096) sum = sum * 31 + x->a[i];
    return sum;
}
static void sort_free(void *c) { sort_ctx *x = c; free(x->src); free(x->a); }

// ── matrices: producto de doubles (orden i-k-j, el que mejor aprovecha la caché) ──
typedef struct { double *a, *b, *r; } mat_ctx;
static void mat_prep(void *c) {
    mat_ctx *x = c; uint64_t s = 0x8CB92BA72F3D8DD7ull;
    x->a = xalloc(sizeof(double) * MAT_N * MAT_N); x->b = xalloc(sizeof(double) * MAT_N * MAT_N);
    x->r = xalloc(sizeof(double) * MAT_N * MAT_N);
    for (int i = 0; i < MAT_N * MAT_N; i++) { x->a[i] = (double)(rnd(&s) % 2001) / 1000.0 - 1.0; x->b[i] = (double)(rnd(&s) % 2001) / 1000.0 - 1.0; }
}
static uint64_t mat_run(void *c) {
    mat_ctx *x = c; double acc = 0;
    for (int r = 0; r < MAT_REPS; r++) {
        for (int i = 0; i < MAT_N * MAT_N; i++) x->r[i] = 0;
        for (int i = 0; i < MAT_N; i++)
            for (int k = 0; k < MAT_N; k++) {
                double v = x->a[i * MAT_N + k] + r * 1e-3;
                const double *bk = x->b + k * MAT_N; double *ri = x->r + i * MAT_N;
                for (int j = 0; j < MAT_N; j++) ri[j] += v * bk[j];
            }
        acc += x->r[(r * 7919) % (MAT_N * MAT_N)];
    }
    // redondeado: la suma de control no depende del último bit
    return (uint64_t)(int64_t)(acc * 1000.0);
}
static void mat_free(void *c) { mat_ctx *x = c; free(x->a); free(x->b); free(x->r); }

// ── comprimir: LZ77 voraz con tabla hash (como LZ4), sobre texto generado ──
typedef struct { uint8_t *in, *out; int32_t *tab; } lz_ctx;
static void lz_prep(void *c) {
    lz_ctx *x = c; uint64_t s = 0xA0761D6478BD642Full;
    static const char *words[] = {"el ","la ","de ","que ","sistema ","escritorio ","blakzen ","archivo ","red ","ventana ",
        "memoria ","disco ","prueba ","rendimiento ","equipo ","se ","en ","un ","una ","con ","para ","por ","\n","los ",
        "procesador ","gráfica ","panel ","ajustes ","sonido ","pantalla ","teclado ","ratón "};
    x->in = xalloc(LZ_BYTES); x->out = xalloc(LZ_BYTES + LZ_BYTES / 2); x->tab = xalloc(sizeof(int32_t) << 16);
    size_t p = 0;
    while (p < LZ_BYTES) {
        uint64_t r = rnd(&s);
        const char *w = (r & 7) == 0 ? NULL : words[(r >> 8) % 32];
        if (!w) { x->in[p++] = (uint8_t)('a' + (r >> 16) % 26); continue; }
        for (const char *q = w; *q && p < LZ_BYTES; q++) x->in[p++] = (uint8_t)*q;
    }
}
static uint64_t lz_run(void *c) {
    lz_ctx *x = c; uint64_t total = 0;
    for (int r = 0; r < LZ_REPS; r++) {
        for (int i = 0; i < 1 << 16; i++) x->tab[i] = -1;
        const uint8_t *in = x->in; uint8_t *o = x->out; size_t i = 0, lit = 0;
        while (i + 8 < LZ_BYTES) {
            uint32_t v; memcpy(&v, in + i, 4);
            uint32_t hsh = (v * 2654435761u) >> 16;
            int32_t cand = x->tab[hsh]; x->tab[hsh] = (int32_t)i;
            uint32_t cv; if (cand >= 0) memcpy(&cv, in + cand, 4);
            if (cand >= 0 && i - (size_t)cand < 65535 && cv == v) {
                size_t len = 4;
                while (i + len < LZ_BYTES && len < 255 + 4 && in[cand + len] == in[i + len]) len++;
                // literal pendiente + coincidencia: [nlit][literales][distancia 2][largo 1]
                *o++ = (uint8_t)(lit > 255 ? 255 : lit);
                for (size_t k = i - lit; k < i; k++) *o++ = in[k];
                uint16_t d = (uint16_t)(i - cand); *o++ = (uint8_t)d; *o++ = (uint8_t)(d >> 8); *o++ = (uint8_t)(len - 4);
                i += len; lit = 0;
            } else {
                i++; lit++;
                if (lit == 255) { *o++ = 255; for (size_t k = i - lit; k < i; k++) *o++ = in[k]; *o++ = 0; *o++ = 0; *o++ = 0; lit = 0; }
            }
        }
        total += (size_t)(o - x->out);
    }
    return total;
}
static void lz_free(void *c) { lz_ctx *x = c; free(x->in); free(x->out); free(x->tab); }

typedef struct {
    const char *name;
    size_t ctx_size;
    void (*prep)(void *);
    uint64_t (*run)(void *);
    void (*free)(void *);
    double work;              // trabajo de una vuelta, en la unidad de la medida
    uint64_t expected;        // suma de control correcta: otra cifra = el código o el compilador no hacen lo mismo
} kernel;

static kernel kernels[] = {
    {"hash",      sizeof(hash_ctx), hash_prep, hash_run, hash_free, (double)HASH_BYTES * HASH_REPS / 1e6, 0xc5bb0520a2a9c92eull},              // MB/s
    {"ordenar",   sizeof(sort_ctx), sort_prep, sort_run, sort_free, (double)SORT_N / 1e6, 0xe3a24aa930a21d5eull},                              // M elementos/s
    {"matrices",  sizeof(mat_ctx),  mat_prep,  mat_run,  mat_free,  2.0 * MAT_N * MAT_N * MAT_N * MAT_REPS / 1e9, 0xffffffffffff68bbull},     // GFLOPS
    {"comprimir", sizeof(lz_ctx),   lz_prep,   lz_run,   lz_free,   (double)LZ_BYTES * LZ_REPS / 1e6, 0x00000000048b32b0ull},                  // MB/s
};
#define NK ((int)(sizeof kernels / sizeof kernels[0]))
static int valid = 1;
static uint64_t sums[NK];

static void check(int k, uint64_t got) {
    if (!sums[k]) sums[k] = got;
    if (got != sums[k] || (kernels[k].expected && got != kernels[k].expected)) valid = 0;
}

// En procesadores con núcleos de dos tipos (Intel 12.ª gen. en adelante, algunos ARM) la prueba de un
// núcleo va en el más rápido: el de mayor frecuencia máxima. Si no se sabe, donde caiga.
static int fastest_cpu(void) {
    char p[128]; double best = -1; int cpu = -1;
    for (int i = 0; i < 1024; i++) {
        snprintf(p, sizeof p, "/sys/devices/system/cpu/cpu%d/cpufreq/cpuinfo_max_freq", i);
        if (access(p, F_OK)) { if (i > 0) break; continue; }
        double v = read_num(p);
        if (v > best) { best = v; cpu = i; }
    }
    return cpu;
}

// ── un núcleo: la mejor de las vueltas ──
static double cpu_single(int k, double base, double span, double *spread) {
    kernel *K = &kernels[k];
    double best = 1e30, all[CPU1_REPS];
    for (int r = 0; r < CPU1_REPS; r++) {
        // memoria nueva en cada vuelta: según qué páginas toquen, la caché rinde hasta un 15 % menos
        void *ctx = calloc(1, K->ctx_size);
        K->prep(ctx);
        double t = now(); uint64_t s = K->run(ctx); t = now() - t;
        check(k, s);
        all[r] = t;
        if (t < best) best = t;
        K->free(ctx); free(ctx);
        progress("cpu1", K->name, base + span * (r + 1) / CPU1_REPS);
    }
    *spread = 100 * (median(all, CPU1_REPS) / best - 1);
    return K->work / best;
}

// ── todos los núcleos: cada hilo repite la carga y cuenta las vueltas que acaba; se suma el ritmo de todos.
// Nadie para hasta que todos tienen dos vueltas y han pasado CPUN_SECS: así el equipo está siempre lleno ──
typedef struct { int k; pthread_barrier_t *go; atomic_int *stop, *left; double t0, last; int runs; int bad; } worker;
static void *cpu_worker(void *p) {
    worker *w = p; kernel *K = &kernels[w->k];
    void *ctx = calloc(1, K->ctx_size);
    K->prep(ctx);
    pthread_barrier_wait(w->go);
    w->t0 = now();
    while (!atomic_load(w->stop)) {
        uint64_t s = K->run(ctx);
        double t = now();
        if (s != K->expected) w->bad = 1;
        // la vuelta que acaba después de la señal se hizo con el equipo ya medio parado: no cuenta
        if (atomic_load(w->stop)) break;
        w->last = t;
        if (++w->runs == 2) atomic_fetch_sub(w->left, 1);
    }
    K->free(ctx); free(ctx);
    return NULL;
}

// temperatura y frecuencia mientras trabajan todos los núcleos (para ver si el equipo se frena)
typedef struct { volatile int on; double f[4096]; double t_max; int n; } thermal;
static thermal th;
static double read_num(const char *path) {
    FILE *f = fopen(path, "r"); double v = -1;
    if (f) { if (fscanf(f, "%lf", &v) != 1) v = -1; fclose(f); }
    return v;
}
static double cpu_freq_mhz(void) {
    double sum = 0; int n = 0; char p[128];
    for (int i = 0; i < 1024; i++) {
        snprintf(p, sizeof p, "/sys/devices/system/cpu/cpu%d/cpufreq/scaling_cur_freq", i);
        double v = read_num(p);
        if (v < 0) { if (i > 0 && access(p, F_OK)) break; continue; }
        sum += v; n++;
    }
    return n ? sum / n / 1000.0 : -1;
}
static double cpu_temp_c(void) {
    DIR *d = opendir("/sys/class/hwmon"); struct dirent *e; double best = -1; char p[512], name[64];
    if (!d) return -1;
    while ((e = readdir(d))) {
        if (e->d_name[0] == '.') continue;
        snprintf(p, sizeof p, "/sys/class/hwmon/%s/name", e->d_name);
        FILE *f = fopen(p, "r"); if (!f) continue;
        if (!fgets(name, sizeof name, f)) name[0] = 0;
        fclose(f);
        if (strncmp(name, "coretemp", 8) && strncmp(name, "k10temp", 7) && strncmp(name, "zenpower", 8) && strncmp(name, "cpu_thermal", 11)) continue;
        for (int i = 1; i < 64; i++) {
            snprintf(p, sizeof p, "/sys/class/hwmon/%s/temp%d_input", e->d_name, i);
            double v = read_num(p);
            if (v > best) best = v;
        }
    }
    closedir(d);
    return best < 0 ? -1 : best / 1000.0;
}
// frecuencia de un núcleo mientras hace la prueba de un núcleo (¿llega a su turbo?)
typedef struct { volatile int on; int cpu; double sum; int n; } onefreq;
static onefreq of;
static void *onefreq_watch(void *p) {
    (void)p; char path[128];
    snprintf(path, sizeof path, "/sys/devices/system/cpu/cpu%d/cpufreq/scaling_cur_freq", of.cpu);
    while (of.on) {
        double v = read_num(path);
        if (v > 0) { of.sum += v / 1000.0; of.n++; }
        usleep(100000);
    }
    return NULL;
}

static void *thermal_watch(void *p) {
    (void)p;
    while (th.on) {
        double f = cpu_freq_mhz(), t = cpu_temp_c();
        if (f > 0 && th.n < 4096) th.f[th.n++] = f;
        if (t > th.t_max) th.t_max = t;
        usleep(200000);
    }
    return NULL;
}

static double cpu_multi(int k, int threads, double base, double span) {
    pthread_barrier_t go;
    pthread_barrier_init(&go, NULL, threads + 1);
    atomic_int stop = 0, left = threads;
    worker *w = calloc(threads, sizeof *w);
    pthread_t *tid = calloc(threads, sizeof *tid);
    for (int i = 0; i < threads; i++) {
        w[i] = (worker){.k = k, .go = &go, .stop = &stop, .left = &left};
        pthread_create(&tid[i], NULL, cpu_worker, &w[i]);
    }
    pthread_barrier_wait(&go);
    double t0 = now();
    while (now() - t0 < CPUN_SECS || atomic_load(&left) > 0) {
        usleep(100000);
        double p = (now() - t0) / CPUN_SECS;
        progress("cpun", kernels[k].name, base + span * (p > 1 ? 1 : p));
    }
    atomic_store(&stop, 1);
    double rate = 0;
    for (int i = 0; i < threads; i++) {
        pthread_join(tid[i], NULL);
        if (w[i].bad) valid = 0;
        rate += kernels[k].work * w[i].runs / (w[i].last - w[i].t0);
    }
    pthread_barrier_destroy(&go);
    free(w); free(tid);
    return rate;
}

// ═══ memoria ═══════════════════════════════════════════════════════════════════════════════
typedef struct { uint64_t *a; size_t chunks; atomic_size_t *next; int *op; uint64_t out; pthread_barrier_t *go, *done; } memw;
static void *mem_worker(void *p) {
    memw *w = p; const size_t n = MEM_CHUNK / 8;
    for (;;) {
        pthread_barrier_wait(w->go);
        int op = *w->op;
        if (op < 0) return NULL;
        uint64_t s = 0; size_t c;
        while ((c = atomic_fetch_add(w->next, 1)) < w->chunks) {
            uint64_t *a = w->a + c * n;
            if (op == 0) { for (size_t i = 0; i < n; i++) s += a[i]; }
            else if (op == 1) { for (size_t i = 0; i < n; i++) a[i] = i + c; }
            else { size_t h = n / 2; for (size_t i = 0; i < h; i++) a[h + i] = a[i]; }
        }
        w->out += s;
        pthread_barrier_wait(w->done);
    }
}

static size_t mem_available(void) {
    FILE *f = fopen("/proc/meminfo", "r"); char line[256]; size_t kb = 0;
    if (!f) return 0;
    while (fgets(line, sizeof line, f)) if (sscanf(line, "MemAvailable: %zu kB", &kb) == 1) break;
    fclose(f);
    return kb * 1024;
}

static void memory(int threads, int fast, double *rd, double *wr, double *cp, double *lat_ns, double *spread) {
    size_t bytes = MEM_MAX, avail = mem_available();
    if (avail && bytes > avail / 4) bytes = avail / 4;
    size_t chunks = bytes / MEM_CHUNK;
    if (!chunks) chunks = 1;
    uint64_t *a = xalloc(chunks * MEM_CHUNK);
    // páginas normales siempre: que el núcleo dé o no páginas grandes depende de lo llena que esté la memoria
    madvise(a, chunks * MEM_CHUNK, MADV_NOHUGEPAGE);
    pthread_barrier_t go, done;
    pthread_barrier_init(&go, NULL, threads + 1);
    pthread_barrier_init(&done, NULL, threads + 1);
    atomic_size_t next = 0; int op = 1;
    memw *w = calloc(threads, sizeof *w);
    pthread_t *tid = calloc(threads, sizeof *tid);
    for (int i = 0; i < threads; i++) {
        w[i] = (memw){.a = a, .chunks = chunks, .next = &next, .op = &op, .go = &go, .done = &done};
        pthread_create(&tid[i], NULL, mem_worker, &w[i]);
    }
    double res[3][MEM_REPS], best[3] = {0};
    // la primera escritura (r = -1) solo toca las páginas; después, las tres operaciones por turnos
    for (int r = -1; r < MEM_REPS; r++)
        for (int o = 0; o < 3; o++) {
            if (r < 0 && o != 1) continue;
            op = o; atomic_store(&next, 0);
            double t = now();
            pthread_barrier_wait(&go);
            pthread_barrier_wait(&done);
            t = now() - t;
            if (r < 0) continue;
            res[o][r] = (double)chunks * MEM_CHUNK / t / 1e9;      // lo que se mueve: leer, escribir, o media y media
            if (res[o][r] > best[o]) best[o] = res[o][r];
            progress("memoria", o == 0 ? "lectura" : o == 1 ? "escritura" : "copia", 0.6 * (r * 3 + o + 1) / (MEM_REPS * 3));
        }
    op = -1; pthread_barrier_wait(&go);
    for (int i = 0; i < threads; i++) pthread_join(tid[i], NULL);
    pthread_barrier_destroy(&go); pthread_barrier_destroy(&done);
    free(w); free(tid); free(a);
    *rd = best[0]; *wr = best[1]; *cp = best[2];
    *spread = 0;
    for (int o = 0; o < 3; o++) { double v = 100 * (1 - median(res[o], MEM_REPS) / best[o]); if (v > *spread) *spread = v; }

    // latencia: un único recorrido por una cadena aleatoria (Sattolo: un solo ciclo con todo), en el núcleo rápido
    cpu_set_t all, one;
    sched_getaffinity(0, sizeof all, &all);
    if (fast >= 0 && CPU_ISSET(fast, &all)) { CPU_ZERO(&one); CPU_SET(fast, &one); sched_setaffinity(0, sizeof one, &one); }
    size_t n = LAT_BYTES / 8;
    if (avail && LAT_BYTES > avail / 4) n = avail / 4 / 8;
    uint64_t *nx = xalloc(n * 8), s = 0x5851F42D4C957F2Dull;
    madvise(nx, n * 8, MADV_NOHUGEPAGE);
    for (size_t i = 0; i < n; i++) nx[i] = i;
    for (size_t i = n - 1; i > 0; i--) { size_t j = rnd(&s) % i; uint64_t t = nx[i]; nx[i] = nx[j]; nx[j] = t; }
    uint64_t p = 0; double lat = 1e30;
    for (unsigned i = 0; i < LAT_STEPS / 8; i++) p = nx[p];    // calentar
    for (int r = 0; r < LAT_REPS; r++) {
        double t = now();
        for (unsigned i = 0; i < LAT_STEPS; i++) p = nx[p];
        t = now() - t;
        if (t < lat) lat = t;
        progress("memoria", "latencia", 0.7 + 0.3 * (r + 1) / LAT_REPS);
    }
    if (p == (uint64_t)-1) printf("#\n");                     // que no se lo salte el compilador
    free(nx);
    sched_setaffinity(0, sizeof all, &all);
    *lat_ns = lat / LAT_STEPS * 1e9;
}

// ═══ disco ═════════════════════════════════════════════════════════════════════════════════
typedef struct { int fd; uint64_t seed; long ops; double until; } randw;
static void *rand_worker(void *p) {
    randw *w = p; uint8_t *buf = xalloc(4096);
    size_t blocks = DISK_BYTES / 4096;
    while (now() < w->until && !stop_flag) {
        for (int i = 0; i < 8; i++) {
            off_t off = (off_t)(rnd(&w->seed) % blocks) * 4096;
            if (pread(w->fd, buf, 4096, off) != 4096) { free(buf); return NULL; }
            w->ops++;
        }
    }
    free(buf);
    return NULL;
}

// lectura o escritura seguida de todo el archivo, con DISK_QD bloques en marcha a la vez
typedef struct { int fd, write; atomic_size_t *next; atomic_int *err; } seqw;
static void *seq_worker(void *p) {
    seqw *w = p; uint8_t *buf = xalloc(DISK_BLOCK); uint64_t s = 0x2545F4914F6CDD1Dull; size_t b;
    for (size_t i = 0; i < DISK_BLOCK / 8; i++) ((uint64_t *)buf)[i] = rnd(&s);   // datos que no se comprimen
    while ((b = atomic_fetch_add(w->next, 1)) < DISK_BYTES / DISK_BLOCK && !atomic_load(w->err)) {
        ((uint64_t *)buf)[0] = b;
        off_t off = (off_t)b * DISK_BLOCK;
        ssize_t n = w->write ? pwrite(w->fd, buf, DISK_BLOCK, off) : pread(w->fd, buf, DISK_BLOCK, off);
        if (n != (ssize_t)DISK_BLOCK) atomic_store(w->err, 1);
    }
    free(buf);
    return NULL;
}
static double seq_pass(int fd, int write) {
    atomic_size_t next = 0; atomic_int err = 0;
    seqw w = {fd, write, &next, &err}; pthread_t tid[DISK_QD];
    double t = now();
    for (int i = 0; i < DISK_QD; i++) pthread_create(&tid[i], NULL, seq_worker, &w);
    for (int i = 0; i < DISK_QD; i++) pthread_join(tid[i], NULL);
    if (write && fsync(fd)) return -1;
    return err ? -1 : DISK_BYTES / (now() - t) / 1e6;
}
static double rand_pass(int fd, int threads) {
    randw w[RAND_THREADS]; pthread_t tid[RAND_THREADS];
    double t = now(), until = t + RAND_SECS;
    for (int i = 0; i < threads; i++) { w[i] = (randw){fd, 0x9E3779B97F4A7C15ull + i, 0, until}; pthread_create(&tid[i], NULL, rand_worker, &w[i]); }
    long ops = 0;
    for (int i = 0; i < threads; i++) { pthread_join(tid[i], NULL); ops += w[i].ops; }
    return ops / (now() - t);
}

// devuelve 0 si se ha medido; si no, deja el motivo en why
static int disk(const char *dir, double *rd, double *wr, double *iops, double *iops1, double *spread, int *direct, char *why, size_t whylen) {
    struct statfs sf;
    if (statfs(dir, &sf) == 0 && (sf.f_type == TMPFS_MAGIC || sf.f_type == OVERLAYFS_SUPER_MAGIC || sf.f_type == RAMFS_MAGIC)) {
        snprintf(why, whylen, "en vivo"); return -1;
    }
    struct statvfs sv;
    if (statvfs(dir, &sv) == 0 && (double)sv.f_bavail * sv.f_frsize < 3.0 * DISK_BYTES) {
        snprintf(why, whylen, "sin espacio"); return -1;
    }
    snprintf(disk_path, sizeof disk_path, "%s/blakzen-bench.tmp", dir);
    unlink(disk_path);
    int fd = open(disk_path, O_CREAT | O_RDWR | O_TRUNC, 0600);
    if (fd < 0) { snprintf(why, whylen, "no se puede escribir"); disk_path[0] = 0; return -1; }
    // Btrfs: sin copia al escribir ni compresión, para medir el disco y no el sistema de archivos
    int fl = 0;
    if (ioctl(fd, FS_IOC_GETFLAGS, &fl) == 0) { fl |= FS_NOCOW_FL; ioctl(fd, FS_IOC_SETFLAGS, &fl); }
    close(fd);
    *direct = 1;
    fd = open(disk_path, O_RDWR | O_DIRECT);
    if (fd < 0) { *direct = 0; fd = open(disk_path, O_RDWR); }
    if (fd < 0) { snprintf(why, whylen, "no se puede abrir"); unlink(disk_path); disk_path[0] = 0; return -1; }

    if (seq_pass(fd, 1) < 0) { snprintf(why, whylen, "error al escribir"); goto fail; }   // crea el archivo: no cuenta
    *spread = 0;
    for (int wrt = 1; wrt >= 0; wrt--) {
        double v[DISK_REPS], t0 = now(); int n = 0;
        while (n < DISK_REPS && (n == 0 || now() - t0 < DISK_SECS)) {
            if (!*direct) posix_fadvise(fd, 0, 0, POSIX_FADV_DONTNEED);
            v[n] = seq_pass(fd, wrt);
            if (v[n] < 0) { snprintf(why, whylen, wrt ? "error al escribir" : "error al leer"); goto fail; }
            n++;
            progress("disco", wrt ? "escritura" : "lectura", (wrt ? 0.05 : 0.40) + 0.35 * n / DISK_REPS);
        }
        double m = median(v, n), d = n > 1 ? 100 * (v[n - 1] - v[0]) / m : 0;
        if (d > *spread) *spread = d;
        *(wrt ? wr : rd) = m;
    }
    // lecturas pequeñas (4 KiB) en sitios al azar: 16 a la vez, y de una en una (lo que más se nota al abrir apps)
    progress("disco", "aleatoria", 0.78);
    *iops = rand_pass(fd, RAND_THREADS);
    progress("disco", "aleatoria", 0.9);
    *iops1 = rand_pass(fd, 1);
    progress("disco", "aleatoria", 1.0);

    close(fd); unlink(disk_path); disk_path[0] = 0;
    return 0;
fail:
    close(fd); unlink(disk_path); disk_path[0] = 0;
    return -1;
}

int main(int argc, char **argv) {
    const char *dir = NULL, *only = NULL;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--dir") && i + 1 < argc) dir = argv[++i];
        else if (!strcmp(argv[i], "--solo") && i + 1 < argc) only = argv[++i];
        else if (!strcmp(argv[i], "--version")) { printf("%d\n", VERSION); return 0; }
        else { fprintf(stderr, "uso: blakzen-bench [--dir CARPETA] [--solo cpu|memoria|disco]\n"); return 1; }
    }
    if (!dir) dir = getenv("HOME") ? getenv("HOME") : "/tmp";
    signal(SIGINT, on_signal); signal(SIGTERM, on_signal); signal(SIGHUP, on_signal);
    int threads = (int)sysconf(_SC_NPROCESSORS_ONLN);
    if (threads < 1) threads = 1;

    double busy = cpu_busy();
    int fast = fastest_cpu();

    int do_cpu = !only || !strcmp(only, "cpu"), do_mem = !only || !strcmp(only, "memoria"), do_disk = !only || !strcmp(only, "disco");
    double single[NK] = {0}, multi[NK] = {0};
    double v1[NK] = {0}, vmem = 0, vdisk = 0;
    if (do_cpu) {
        cpu_set_t all, one;
        sched_getaffinity(0, sizeof all, &all);
        pthread_t tf = 0;
        if (fast >= 0) { of.cpu = fast; of.on = 1; pthread_create(&tf, NULL, onefreq_watch, NULL); }
        if (fast >= 0 && CPU_ISSET(fast, &all)) { CPU_ZERO(&one); CPU_SET(fast, &one); sched_setaffinity(0, sizeof one, &one); }
        for (int k = 0; k < NK; k++) single[k] = cpu_single(k, (double)k / NK, 1.0 / NK, &v1[k]);
        sched_setaffinity(0, sizeof all, &all);      // los hilos de después heredan la de todos
        if (tf) { of.on = 0; pthread_join(tf, NULL); }
        th.on = 1; th.t_max = -1;
        pthread_t tw; pthread_create(&tw, NULL, thermal_watch, NULL);
        for (int k = 0; k < NK; k++) multi[k] = cpu_multi(k, threads, (double)k / NK, 1.0 / NK);
        th.on = 0; pthread_join(tw, NULL);
    }
    double rd = 0, wr = 0, cp = 0, lat = 0;
    if (do_mem) memory(threads, fast, &rd, &wr, &cp, &lat, &vmem);
    double drd = 0, dwr = 0, diops = 0, diops1 = 0; int direct = 0; char why[64] = "";
    int disk_ok = do_disk ? disk(dir, &drd, &dwr, &diops, &diops1, &vdisk, &direct, why, sizeof why) : -1;

    printf("{\"medidas\":{\"version\":%d,\"valido\":%s,\"hilos\":%d", VERSION, valid ? "true" : "false", threads);
    if (do_cpu) {
        printf(",\"cpu1\":{"); for (int k = 0; k < NK; k++) printf("%s\"%s\":%.4f", k ? "," : "", kernels[k].name, single[k]); printf("}");
        printf(",\"cpun\":{"); for (int k = 0; k < NK; k++) printf("%s\"%s\":%.4f", k ? "," : "", kernels[k].name, multi[k]); printf("}");
        printf(",\"sumas\":{"); for (int k = 0; k < NK; k++) printf("%s\"%s\":\"%016llx\"", k ? "," : "", kernels[k].name, (unsigned long long)sums[k]); printf("}");
        // frecuencia al principio y al final del trabajo con todos los núcleos (2 s de cada lado)
        int m = th.n < 10 ? th.n : 10; double f0 = 0, f1 = 0;
        for (int i = 0; i < m; i++) { f0 += th.f[i]; f1 += th.f[th.n - 1 - i]; }
        double fall = 0; for (int i = 0; i < th.n; i++) fall += th.f[i];
        char mx[128]; snprintf(mx, sizeof mx, "/sys/devices/system/cpu/cpu%d/cpufreq/cpuinfo_max_freq", fast >= 0 ? fast : 0);
        double fmax = read_num(mx);
        // las frecuencias no cambian la puntuación: sirven para ver si el procesador llega a lo que puede
        printf(",\"termica\":{\"freq_inicio\":%.0f,\"freq_fin\":%.0f,\"freq_todos\":%.0f,\"temp_max\":%.0f,"
               "\"freq_1nucleo\":%.0f,\"freq_max\":%.0f}",
               m ? f0 / m : -1, m ? f1 / m : -1, th.n ? fall / th.n : -1, th.t_max,
               of.n ? of.sum / of.n : -1, fmax > 0 ? fmax / 1000.0 : -1);
    }
    if (do_mem) printf(",\"memoria\":{\"lectura\":%.3f,\"escritura\":%.3f,\"copia\":%.3f,\"latencia\":%.2f}", rd, wr, cp, lat);
    if (do_disk) {
        if (disk_ok == 0) printf(",\"disco\":{\"lectura\":%.1f,\"escritura\":%.1f,\"iops\":%.0f,\"iops1\":%.0f,\"directo\":%s}", drd, dwr, diops, diops1, direct ? "true" : "false");
        else printf(",\"disco\":{\"omitido\":\"%s\"}", why);
    }
    double vcpu = 0; for (int k = 0; k < NK; k++) if (v1[k] > vcpu) vcpu = v1[k];
    printf(",\"ocupado\":%.0f,\"variacion\":{\"procesador\":%.1f,\"memoria\":%.1f,\"disco\":%.1f}", busy, vcpu, vmem, vdisk);
    printf("}}\n");
    return 0;
}
