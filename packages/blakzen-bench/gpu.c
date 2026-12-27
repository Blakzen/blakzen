// blakzen-bench-gpu: la parte de la gráfica de la prueba de rendimiento de Blakzen («Blakzen Bench 2»).
//
// Vulkan 1.0 sin ventana: dibuja en una imagen de 2560 × 1440 que nadie ve. Cuatro cargas fijas:
//   escena     1.600 toros (15 millones de vértices) con 16 luces: geometría, relleno y sombreado
//   rayos      marcha de rayos con sombras en cada píxel: potencia de sombreado
//   calculo    atracción entre 16.384 cuerpos: cálculo general
//   memoria    leer y escribir 128 MiB: ancho de banda de la memoria de vídeo
// Cada una se repite hasta tener tres tandas de TANDA segundos; cuenta la del medio, en pasadas por segundo
// (memoria, en GB/s). Los shaders van ya compilados en shaders.h y, con los tamaños de aquí, son parte de la
// versión 2: si cambia algo, es otra versión.
//
//   blakzen-bench-gpu --lista          las gráficas que hay, en JSON
//   blakzen-bench-gpu [--gpu N]        mide una (sin N, la más capaz)
//
// Escribe el avance en líneas JSON ({"fase":"grafica",…}) y al final {"grafica":…}.
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <vulkan/vulkan.h>
#include "shaders.h"

#define VERSION 2
#define ANCHO 2560
#define ALTO 1440
#define TOROS 1600
#define RAYOS_REP 3
#define CUERPOS_REP 3
#define TORO_VERT (64 * 24 * 6)
#define CUERPOS 16384
#define MOVER_BYTES (128ull << 20)
#define TANDA 0.8
#define TANDAS 3
#define CALENTAR 0.7
#define EN_VUELO 2
#define BRILLO_ESCENA 39.14            // brillo medio de cada imagen (0-255), con un 3 % de margen
#define BRILLO_RAYOS 92.43

#define VK(x) do { VkResult r_ = (x); if (r_ != VK_SUCCESS) fail(#x, r_); } while (0)
static void fail(const char *que, int r) {
    char q[80]; snprintf(q, sizeof q, "%s", que);
    for (char *c = q; *c; c++) if (*c == '"' || *c == '\\') *c = ' ';
    printf("{\"grafica\":{\"omitido\":\"%s\",\"detalle\":\"%s (%d)\"}}\n",
           r == VK_ERROR_DEVICE_LOST ? "la gráfica dejó de responder" : r == VK_ERROR_OUT_OF_DEVICE_MEMORY ? "sin memoria de vídeo" : "error de Vulkan", q, r);
    fflush(stdout);
    _exit(3);
}
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static void progress(const char *p, double v) { printf("{\"fase\":\"grafica\",\"prueba\":\"%s\",\"progreso\":%.3f}\n", p, v); fflush(stdout); }

static VkPhysicalDevice pd; static VkDevice dev; static VkQueue queue; static VkCommandPool pool;
static VkPhysicalDeviceMemoryProperties mp;

static uint32_t mem_type(uint32_t bits, VkMemoryPropertyFlags want) {
    for (uint32_t i = 0; i < mp.memoryTypeCount; i++)
        if ((bits >> i & 1) && (mp.memoryTypes[i].propertyFlags & want) == want) return i;
    return UINT32_MAX;
}
static VkDeviceMemory alloc(VkMemoryRequirements r, VkMemoryPropertyFlags want) {
    uint32_t t = mem_type(r.memoryTypeBits, want);
    if (t == UINT32_MAX) t = mem_type(r.memoryTypeBits, 0);
    VkMemoryAllocateInfo ai = {VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, NULL, r.size, t};
    VkDeviceMemory m; VK(vkAllocateMemory(dev, &ai, NULL, &m)); return m;
}
typedef struct { VkBuffer b; VkDeviceMemory m; } buf;
static buf buffer(VkDeviceSize n, VkBufferUsageFlags u, VkMemoryPropertyFlags want) {
    buf b; VkMemoryRequirements r;
    VkBufferCreateInfo ci = {.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = n, .usage = u};
    VK(vkCreateBuffer(dev, &ci, NULL, &b.b)); vkGetBufferMemoryRequirements(dev, b.b, &r);
    b.m = alloc(r, want); VK(vkBindBufferMemory(dev, b.b, b.m, 0)); return b;
}
typedef struct { VkImage i; VkDeviceMemory m; VkImageView v; } img;
static img image(VkFormat f, VkImageUsageFlags u, VkImageAspectFlags a) {
    img g; VkMemoryRequirements r;
    VkImageCreateInfo ci = {.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = VK_IMAGE_TYPE_2D, .format = f, .extent = {ANCHO, ALTO, 1},
        .mipLevels = 1, .arrayLayers = 1, .samples = VK_SAMPLE_COUNT_1_BIT, .tiling = VK_IMAGE_TILING_OPTIMAL, .usage = u};
    VK(vkCreateImage(dev, &ci, NULL, &g.i)); vkGetImageMemoryRequirements(dev, g.i, &r);
    g.m = alloc(r, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT); VK(vkBindImageMemory(dev, g.i, g.m, 0));
    VkImageViewCreateInfo vi = {.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = g.i, .viewType = VK_IMAGE_VIEW_TYPE_2D, .format = f, .subresourceRange = {a, 0, 1, 0, 1}};
    VK(vkCreateImageView(dev, &vi, NULL, &g.v)); return g;
}
static VkShaderModule shader(const uint32_t *c, size_t n) {
    VkShaderModuleCreateInfo ci = {.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = n, .pCode = c};
    VkShaderModule m; VK(vkCreateShaderModule(dev, &ci, NULL, &m)); return m;
}
#define SH(x) shader(x, sizeof x)
static VkCommandBuffer cmd(void) {
    VkCommandBufferAllocateInfo ai = {VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, NULL, pool, VK_COMMAND_BUFFER_LEVEL_PRIMARY, 1};
    VkCommandBuffer c; VK(vkAllocateCommandBuffers(dev, &ai, &c));
    VkCommandBufferBeginInfo bi = {.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = VK_COMMAND_BUFFER_USAGE_SIMULTANEOUS_USE_BIT};
    VK(vkBeginCommandBuffer(c, &bi)); return c;
}
static void run_once(VkCommandBuffer c) {
    VK(vkEndCommandBuffer(c));
    VkSubmitInfo si = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &c};
    VK(vkQueueSubmit(queue, 1, &si, VK_NULL_HANDLE)); VK(vkQueueWaitIdle(queue));
}
static void barrier(VkCommandBuffer c) {      // todo lo anterior acaba antes de lo siguiente
    VkMemoryBarrier b = {VK_STRUCTURE_TYPE_MEMORY_BARRIER, NULL, VK_ACCESS_MEMORY_WRITE_BIT, VK_ACCESS_MEMORY_READ_BIT | VK_ACCESS_MEMORY_WRITE_BIT};
    vkCmdPipelineBarrier(c, VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, 0, 1, &b, 0, NULL, 0, NULL);
}

static int cmp_d(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }
static double spread_max = 0;
// repite una pasada (con dos en marcha, para que la gráfica no espere) y da las pasadas por segundo
static double measure(VkCommandBuffer c, const char *name, double base) {
    VK(vkEndCommandBuffer(c));
    VkFence f[EN_VUELO]; VkFenceCreateInfo fi = {.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO};
    VkSubmitInfo si = {.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &c};
    for (int i = 0; i < EN_VUELO; i++) { VK(vkCreateFence(dev, &fi, NULL, &f[i])); VK(vkQueueSubmit(queue, 1, &si, f[i])); }
    double t0 = now(), v[TANDAS]; int k = 0, n = 0, warm = 1;
    for (int i = 0; k < TANDAS; i = (i + 1) % EN_VUELO) {
        VK(vkWaitForFences(dev, 1, &f[i], VK_TRUE, 30000000000ull));
        double t = now(); n++;
        if (warm) { if (t - t0 >= CALENTAR) { warm = 0; t0 = t; n = 0; } }
        else if (t - t0 >= TANDA && n >= 2) { v[k++] = n / (t - t0); t0 = t; n = 0; progress(name, base + 0.25 * k / TANDAS); }
        VK(vkResetFences(dev, 1, &f[i])); VK(vkQueueSubmit(queue, 1, &si, f[i]));
    }
    VK(vkQueueWaitIdle(queue));
    for (int i = 0; i < EN_VUELO; i++) vkDestroyFence(dev, f[i], NULL);
    qsort(v, TANDAS, sizeof *v, cmp_d);
    double s = 100 * (v[TANDAS - 1] - v[0]) / v[TANDAS / 2];
    if (s > spread_max) spread_max = s;
    return v[TANDAS / 2];
}

static const char *kind(VkPhysicalDeviceType t) {
    return t == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU ? "dedicada" : t == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU ? "integrada"
         : t == VK_PHYSICAL_DEVICE_TYPE_CPU ? "software" : "virtual";
}
static uint64_t vram(VkPhysicalDevice d) {
    VkPhysicalDeviceMemoryProperties m; vkGetPhysicalDeviceMemoryProperties(d, &m); uint64_t b = 0;
    for (uint32_t i = 0; i < m.memoryHeapCount; i++) if ((m.memoryHeaps[i].flags & VK_MEMORY_HEAP_DEVICE_LOCAL_BIT) && m.memoryHeaps[i].size > b) b = m.memoryHeaps[i].size;
    return b;
}
static void print_dev(int i, VkPhysicalDevice d) {
    VkPhysicalDeviceProperties p; vkGetPhysicalDeviceProperties(d, &p);
    for (char *c = p.deviceName; *c; c++) if (*c == '"' || *c == '\\') *c = ' ';
    printf("{\"n\":%d,\"nombre\":\"%s\",\"tipo\":\"%s\",\"id\":\"%04x:%04x\",\"vram_mb\":%llu}", i, p.deviceName, kind(p.deviceType), p.vendorID, p.deviceID,
           (unsigned long long)(vram(d) >> 20));
}

int main(int argc, char **argv) {
    int want = -1, list = 0; const char *ppm = NULL;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--lista")) list = 1;
        else if (!strcmp(argv[i], "--gpu") && i + 1 < argc) want = atoi(argv[++i]);
        else if (!strcmp(argv[i], "--imagen") && i + 1 < argc) ppm = argv[++i];      // guarda lo dibujado, para revisarlo
        else if (!strcmp(argv[i], "--version")) { printf("%d\n", VERSION); return 0; }
        else { fprintf(stderr, "uso: blakzen-bench-gpu [--lista] [--gpu N] [--imagen ARCHIVO.ppm]\n"); return 1; }
    }
    VkApplicationInfo app = {.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "blakzen-bench", .apiVersion = VK_API_VERSION_1_0};
    VkInstanceCreateInfo ic = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app};
    VkInstance inst; VkPhysicalDevice d[16]; uint32_t nd = 16;
    if (vkCreateInstance(&ic, NULL, &inst) != VK_SUCCESS) nd = 0;
    else if (vkEnumeratePhysicalDevices(inst, &nd, d) < 0) nd = 0;
    if (list) {
        printf("{\"graficas\":["); for (uint32_t i = 0; i < nd; i++) { if (i) printf(","); print_dev(i, d[i]); } printf("]}\n"); return 0;
    }
    int pick = want, best = -1;
    for (uint32_t i = 0; want < 0 && i < nd; i++) {
        VkPhysicalDeviceProperties p; vkGetPhysicalDeviceProperties(d[i], &p);
        int r = p.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU ? 3 : p.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU ? 2 : p.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU ? 0 : 1;
        if (r > best) { best = r; pick = i; }
    }
    if (pick < 0 || pick >= (int)nd) { printf("{\"grafica\":{\"omitido\":\"sin Vulkan\"}}\n"); return 0; }
    pd = d[pick];
    VkPhysicalDeviceProperties pp; vkGetPhysicalDeviceProperties(pd, &pp); vkGetPhysicalDeviceMemoryProperties(pd, &mp);
    if (pp.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU) { printf("{\"grafica\":{\"omitido\":\"sin aceleración\"}}\n"); return 0; }

    VkQueueFamilyProperties qf[32]; uint32_t nq = 32, fam = UINT32_MAX;
    vkGetPhysicalDeviceQueueFamilyProperties(pd, &nq, qf);
    for (uint32_t i = 0; i < nq && fam == UINT32_MAX; i++)
        if ((qf[i].queueFlags & (VK_QUEUE_GRAPHICS_BIT | VK_QUEUE_COMPUTE_BIT)) == (VK_QUEUE_GRAPHICS_BIT | VK_QUEUE_COMPUTE_BIT)) fam = i;
    if (fam == UINT32_MAX) { printf("{\"grafica\":{\"omitido\":\"sin Vulkan\"}}\n"); return 0; }
    float prio = 0.5f;
    VkDeviceQueueCreateInfo qc = {.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = fam, .queueCount = 1, .pQueuePriorities = &prio};
    VkDeviceCreateInfo dc = {.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .queueCreateInfoCount = 1, .pQueueCreateInfos = &qc};
    VK(vkCreateDevice(pd, &dc, NULL, &dev)); vkGetDeviceQueue(dev, fam, 0, &queue);
    VkCommandPoolCreateInfo pc = {.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = fam}; VK(vkCreateCommandPool(dev, &pc, NULL, &pool));
    progress("preparar", 0);

    // ── imágenes y pase de dibujo ──
    VkFormat df = VK_FORMAT_D32_SFLOAT; VkFormatProperties fp; vkGetPhysicalDeviceFormatProperties(pd, df, &fp);
    if (!(fp.optimalTilingFeatures & VK_FORMAT_FEATURE_DEPTH_STENCIL_ATTACHMENT_BIT)) df = VK_FORMAT_D16_UNORM;
    img col = image(VK_FORMAT_R8G8B8A8_UNORM, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT, VK_IMAGE_ASPECT_COLOR_BIT);
    img dep = image(df, VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, VK_IMAGE_ASPECT_DEPTH_BIT);
    VkAttachmentDescription at[2] = {
        {0, VK_FORMAT_R8G8B8A8_UNORM, 1, VK_ATTACHMENT_LOAD_OP_CLEAR, VK_ATTACHMENT_STORE_OP_STORE, VK_ATTACHMENT_LOAD_OP_DONT_CARE, VK_ATTACHMENT_STORE_OP_DONT_CARE, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL},
        {0, df, 1, VK_ATTACHMENT_LOAD_OP_CLEAR, VK_ATTACHMENT_STORE_OP_DONT_CARE, VK_ATTACHMENT_LOAD_OP_DONT_CARE, VK_ATTACHMENT_STORE_OP_DONT_CARE, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL}};
    VkAttachmentReference cr = {0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL}, dr = {1, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL};
    VkSubpassDescription sp = {.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS, .colorAttachmentCount = 1, .pColorAttachments = &cr, .pDepthStencilAttachment = &dr};
    VkRenderPassCreateInfo rc = {.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO, .attachmentCount = 2, .pAttachments = at, .subpassCount = 1, .pSubpasses = &sp};
    VkRenderPass rp; VK(vkCreateRenderPass(dev, &rc, NULL, &rp));
    VkImageView av[2] = {col.v, dep.v};
    VkFramebufferCreateInfo fc = {.sType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO, .renderPass = rp, .attachmentCount = 2, .pAttachments = av, .width = ANCHO, .height = ALTO, .layers = 1};
    VkFramebuffer fb; VK(vkCreateFramebuffer(dev, &fc, NULL, &fb));

    // ── búferes y descriptores ──
    VkBufferUsageFlags su = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT;
    if (pp.limits.maxStorageBufferRange < MOVER_BYTES) fail("maxStorageBufferRange", 0);
    buf a = buffer(MOVER_BYTES, su, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT), b = buffer(MOVER_BYTES, su, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    VkDeviceSize stn = ANCHO * ALTO * 4;
    buf st = buffer(stn, VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
    void *map; VK(vkMapMemory(dev, st.m, 0, VK_WHOLE_SIZE, 0, &map));
    VkDescriptorSetLayoutBinding lb[2] = {{0, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1, VK_SHADER_STAGE_COMPUTE_BIT, NULL}, {1, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1, VK_SHADER_STAGE_COMPUTE_BIT, NULL}};
    VkDescriptorSetLayoutCreateInfo lc = {.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = 2, .pBindings = lb};
    VkDescriptorSetLayout sl; VK(vkCreateDescriptorSetLayout(dev, &lc, NULL, &sl));
    VkPipelineLayoutCreateInfo plc = {.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &sl};
    VkPipelineLayout pl; VK(vkCreatePipelineLayout(dev, &plc, NULL, &pl));
    VkDescriptorPoolSize ps = {VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 2};
    VkDescriptorPoolCreateInfo dpc = {.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1, .poolSizeCount = 1, .pPoolSizes = &ps};
    VkDescriptorPool dp; VK(vkCreateDescriptorPool(dev, &dpc, NULL, &dp));
    VkDescriptorSetAllocateInfo dsa = {VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, NULL, dp, 1, &sl};
    VkDescriptorSet ds; VK(vkAllocateDescriptorSets(dev, &dsa, &ds));
    VkDescriptorBufferInfo bi[2] = {{a.b, 0, MOVER_BYTES}, {b.b, 0, MOVER_BYTES}};
    VkWriteDescriptorSet wd = {.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = ds, .descriptorCount = 2, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .pBufferInfo = bi};
    vkUpdateDescriptorSets(dev, 1, &wd, 0, NULL);

    // ── programas ──
    VkViewport vp = {0, 0, ANCHO, ALTO, 0, 1}; VkRect2D sc = {{0, 0}, {ANCHO, ALTO}};
    VkPipelineViewportStateCreateInfo vs = {.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, .viewportCount = 1, .pViewports = &vp, .scissorCount = 1, .pScissors = &sc};
    VkPipelineVertexInputStateCreateInfo vi = {.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO};
    VkPipelineInputAssemblyStateCreateInfo ia = {.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO, .topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST};
    VkPipelineRasterizationStateCreateInfo rs = {.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO, .polygonMode = VK_POLYGON_MODE_FILL, .cullMode = VK_CULL_MODE_NONE, .lineWidth = 1};
    VkPipelineMultisampleStateCreateInfo ms = {.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, .rasterizationSamples = 1};
    VkPipelineColorBlendAttachmentState ba = {.colorWriteMask = 15};
    VkPipelineColorBlendStateCreateInfo cb = {.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, .attachmentCount = 1, .pAttachments = &ba};
    VkPipeline gp[2], cp[2];
    for (int i = 0; i < 2; i++) {
        VkPipelineShaderStageCreateInfo ss[2] = {
            {.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_VERTEX_BIT, .module = i ? SH(spv_lleno_vert) : SH(spv_escena_vert), .pName = "main"},
            {.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_FRAGMENT_BIT, .module = i ? SH(spv_rayos_frag) : SH(spv_escena_frag), .pName = "main"}};
        VkPipelineDepthStencilStateCreateInfo dss = {.sType = VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO, .depthTestEnable = !i, .depthWriteEnable = !i, .depthCompareOp = VK_COMPARE_OP_LESS};
        VkGraphicsPipelineCreateInfo gc = {.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO, .stageCount = 2, .pStages = ss, .pVertexInputState = &vi, .pInputAssemblyState = &ia,
            .pViewportState = &vs, .pRasterizationState = &rs, .pMultisampleState = &ms, .pDepthStencilState = &dss, .pColorBlendState = &cb, .layout = pl, .renderPass = rp};
        VK(vkCreateGraphicsPipelines(dev, VK_NULL_HANDLE, 1, &gc, NULL, &gp[i]));
        VkComputePipelineCreateInfo cc = {.sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, .layout = pl,
            .stage = {.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_COMPUTE_BIT, .module = i ? SH(spv_mover_comp) : SH(spv_cuerpos_comp), .pName = "main"}};
        VK(vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cc, NULL, &cp[i]));
    }

    // cuerpos y datos de partida, con la misma semilla en todos los equipos
    float *body = map; uint64_t s = 0x9E3779B97F4A7C15ull;
    for (int i = 0; i < CUERPOS * 4; i++) { s ^= s >> 12; s ^= s << 25; s ^= s >> 27; body[i] = (float)((s * 0x2545F4914F6CDD1Dull) >> 40) / 16777216.0f; }
    VkCommandBuffer c = cmd();
    vkCmdFillBuffer(c, a.b, 0, VK_WHOLE_SIZE, 0x3F000001u); barrier(c);
    VkBufferCopy bc = {0, 0, CUERPOS * 16}; vkCmdCopyBuffer(c, st.b, a.b, 1, &bc);
    run_once(c);

    // ── medir ──
    double r[4]; int valid = 1; double mean[2];
    for (int i = 0; i < 2; i++) {
        c = cmd();
        VkClearValue cv[2] = {{.color = {{0.03f, 0.03f, 0.05f, 1}}}, {.depthStencil = {1, 0}}};
        VkRenderPassBeginInfo ri = {.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO, .renderPass = rp, .framebuffer = fb, .renderArea = sc, .clearValueCount = 2, .pClearValues = cv};
        barrier(c);
        vkCmdBeginRenderPass(c, &ri, VK_SUBPASS_CONTENTS_INLINE);
        vkCmdBindPipeline(c, VK_PIPELINE_BIND_POINT_GRAPHICS, gp[i]);
        if (i) for (int k = 0; k < RAYOS_REP; k++) vkCmdDraw(c, 3, 1, 0, 0); else vkCmdDraw(c, TORO_VERT, TOROS, 0, 0);
        vkCmdEndRenderPass(c);
        barrier(c);
        r[i] = measure(c, i ? "rayos" : "escena", 0.25 * i);
        c = cmd(); barrier(c);
        VkBufferImageCopy ic2 = {.imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1}, .imageExtent = {ANCHO, ALTO, 1}};
        vkCmdCopyImageToBuffer(c, col.i, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, st.b, 1, &ic2); run_once(c);
        // el brillo medio de lo dibujado: cambia algo entre gráficas por el redondeo, pero no si falta la escena
        uint64_t sum = 0; const uint8_t *px = map; for (size_t k = 0; k < stn; k += 4) sum += px[k] + px[k + 1] + px[k + 2];
        mean[i] = (double)sum / (ANCHO * ALTO * 3);
        if (ppm) {
            char fn[4096]; snprintf(fn, sizeof fn, "%s%s", ppm, i ? ".rayos.ppm" : ".escena.ppm"); FILE *o = fopen(fn, "wb");
            if (o) { fprintf(o, "P6 %d %d 255\n", ANCHO, ALTO); for (size_t k = 0; k < stn; k += 4) fwrite(px + k, 1, 3, o); fclose(o); }
        }
    }
    for (int i = 0; i < 2; i++) {
        c = cmd(); barrier(c);
        vkCmdBindPipeline(c, VK_PIPELINE_BIND_POINT_COMPUTE, cp[i]);
        vkCmdBindDescriptorSets(c, VK_PIPELINE_BIND_POINT_COMPUTE, pl, 0, 1, &ds, 0, NULL);
        if (i) for (int k = 0; k < 4; k++) { vkCmdDispatch(c, 1024, 32, 1); barrier(c); }
        else for (int k = 0; k < CUERPOS_REP; k++) { vkCmdDispatch(c, CUERPOS / 128, 1, 1); barrier(c); }
        barrier(c);
        r[2 + i] = measure(c, i ? "memoria" : "calculo", 0.5 + 0.25 * i);
    }
    r[3] = r[3] * 4 * 2 * MOVER_BYTES / 1e9;           // GB/s: cada pasada lee y escribe el búfer cuatro veces
    // comprobar el final de lo escrito: con enteros tiene que salir exacto
    c = cmd(); bc = (VkBufferCopy){MOVER_BYTES - 65536, 0, 65536}; vkCmdCopyBuffer(c, b.b, st.b, 1, &bc); run_once(c);
    for (uint32_t k = 0; k < 16384; k++) {
        uint32_t i = (uint32_t)((MOVER_BYTES - 65536) / 16) + k / 4;
        if (((uint32_t *)map)[k] != 0x3F000001u * 2654435761u + i + k % 4) valid = 0;
    }
    if (mean[0] < BRILLO_ESCENA * 0.97 || mean[0] > BRILLO_ESCENA * 1.03 || mean[1] < BRILLO_RAYOS * 0.97 || mean[1] > BRILLO_RAYOS * 1.03) valid = 0;
    printf("{\"grafica\":{\"version\":%d,\"valido\":%s,\"dispositivo\":", VERSION, valid ? "true" : "false"); print_dev(pick, pd);
    printf(",\"escena\":%.3f,\"rayos\":%.3f,\"calculo\":%.3f,\"memoria\":%.2f,\"brillo\":[%.2f,%.2f],\"variacion\":%.1f}}\n", r[0], r[1], r[2], r[3], mean[0], mean[1], spread_max);
    fflush(stdout);
    _exit(0);      // sin deshacer nada: el sistema lo recoge al salir
}
