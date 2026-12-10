#!/usr/bin/env python3
"""Arranca la última ISO en QEMU sin ventana y mide memoria y tiempo de arranque.

Uso: tools/medir.py [--uefi]
"""
import glob, os, re, subprocess, sys, time

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
isos = sorted(glob.glob(os.path.join(root, "out", "*.iso")), key=os.path.getmtime)
if not isos:
    sys.exit("No hay ISO en out/. Ejecuta ./build.sh primero.")
iso = isos[-1]

cmd = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "2", "-m", "2G",
       "-cdrom", iso, "-boot", "d", "-display", "none", "-monitor", "none", "-serial", "stdio"]
if "--uefi" in sys.argv:
    # el firmware UEFI necesita su almacén de variables: una copia desechable por ejecución
    import shutil, tempfile
    nvram = os.path.join(tempfile.mkdtemp(prefix="blakzen-"), "vars.fd")
    shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", nvram)
    cmd += ["-machine", "q35",
            "-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd",
            "-drive", f"if=pflash,format=raw,file={nvram}"]

q = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
os.set_blocking(q.stdout.fileno(), False)
buf = ""

def wait_for(text, timeout):
    global buf
    end = time.time() + timeout
    while time.time() < end:
        chunk = q.stdout.read()
        if chunk:
            buf += chunk.decode(errors="replace")
        if text in buf:
            return True
        if q.poll() is not None:
            break
        time.sleep(0.1)
    return False

def run(command, timeout=60):
    global buf
    buf = ""
    q.stdin.write(f"{command}; echo __FIN__$?\n".encode()); q.stdin.flush()
    if not wait_for("__FIN__0", timeout) and "__FIN__" not in buf:
        raise SystemExit(f"Sin respuesta a: {command}\n{buf[-2000:]}")
    out = buf.split("\n", 1)[1] if "\n" in buf else buf
    out = re.sub(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", "", out.split("__FIN__")[0])  # secuencias OSC del shell
    out = re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]", "", out).replace("\r", "")  # la consola serie envía \r\n
    return out.strip("\n").rstrip()

t0 = time.time()
try:
    if not wait_for("root@blakzen", 180):
        raise SystemExit("La ISO no llegó a la consola en 180 s.\n" + buf[-3000:])
    reloj = time.time() - t0
    run("stty -echo cols 200; export SYSTEMD_COLORS=0 SYSTEMD_PAGER=cat")
    # esperar a que systemd dé el arranque por terminado
    run("systemctl is-system-running --wait >/dev/null 2>&1; true", 120)
    print("ISO:        ", os.path.basename(iso), f"({os.path.getsize(iso) / 2**20:.0f} MiB)")
    print("Sistema:    ", run("grep -h PRETTY_NAME /etc/os-release | cut -d= -f2 | tr -d '\\042'; uname -r").replace("\n", " · "))
    print("Paquetes:   ", run("pacman -Qq 2>/dev/null | wc -l"))
    print("Hasta la consola (reloj real, con menú de arranque):", f"{reloj:.1f} s")
    print("Arranque:   ", run("systemd-analyze | head -1"))
    print("Estado:     ", run("systemctl is-system-running; systemctl --failed --no-legend | head -5").replace("\n", " · "))
    print("Memoria (MiB):")
    print(run("free -m"))
    print("Desglose:   ", run("grep -E '^(AnonPages|Shmem|Slab|SUnreclaim|KernelStack|PageTables|Percpu):' /proc/meminfo | tr -s ' ' | tr '\\n' ' '"))
    print("Procesos con más memoria (MiB):")
    print(run("ps -eo rss,comm --sort=-rss --no-headers | head -6 | awk '{printf \"  %5.1f  %s\\n\", $1/1024, $2}'"))
finally:
    try:
        q.stdin.write(b"poweroff\n"); q.stdin.flush()
        q.wait(timeout=30)
    except Exception:
        q.kill()
