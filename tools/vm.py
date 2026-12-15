#!/usr/bin/env python3
"""Máquina virtual de desarrollo: arranca la ISO con gráficos acelerados y sin ventana,
y permite ejecutar órdenes dentro y sacar capturas de pantalla.

  tools/vm.py start [--uefi]     arranca y espera a la consola
       [--disk]                  añade un disco virtual de 24 GB (.cache/vm/disk.qcow2) para el instalador
       [--new-disk]              lo mismo, pero vacío (borra el anterior)
       [--dual]                  dos salidas de vídeo (para probar con dos pantallas)
       [--usb]                   la ISO como memoria USB escribible (copia en .cache/vm), no como CD
       [--hdd]                   arranca el sistema instalado en ese disco, sin la ISO (no espera a la
                                 consola: comprobar con `dump`)
  tools/vm.py sh '<orden>'       ejecuta una orden como root dentro de la VM
  tools/vm.py user '<orden>'     la ejecuta como el usuario del escritorio, dentro de su sesión
  tools/vm.py shot <archivo.png> captura la pantalla del escritorio
  tools/vm.py dump <archivo.png> captura lo que haya en pantalla, también durante el arranque
  (start --2d arranca sin aceleración gráfica)
  tools/vm.py key <teclas>       pulsa teclas (formato de QEMU: meta_l-spc, ret, a ...)
  tools/vm.py type '<texto>'     escribe texto sencillo (letras, números y espacios)
  tools/vm.py mouse <x> <y>      lleva el cursor a esa posición (no puede hacer clic)
  tools/vm.py reload             vuelve a cargar el shell desde la carpeta del proyecto
  tools/vm.py stop               apaga la VM

La carpeta shell/ del proyecto se comparte con la VM, así que `reload` prueba los
cambios del shell sin reconstruir la ISO.
"""
import glob, os, re, shlex, shutil, socket, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RUN = os.path.join(ROOT, ".cache", "vm")
SERIAL, MONITOR, PID, VNC = (os.path.join(RUN, n) for n in ("serial.sock", "monitor.sock", "pid", "vnc.sock"))
SHOTS = os.path.join(RUN, "shots")
SHELL_DIR = os.path.realpath(os.path.join(ROOT, "shell"))
SESSION = ("export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1; "
           "export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t $XDG_RUNTIME_DIR/hypr | head -1); ")


def connect(path):
    s = socket.socket(socket.AF_UNIX)
    s.connect(path)
    return s


def read_until(s, text, timeout):
    buf, end = "", time.time() + timeout
    s.settimeout(0.2)
    while time.time() < end and text not in buf:
        try:
            chunk = s.recv(65536)
            if not chunk:
                break
            buf += chunk.decode(errors="replace")
        except socket.timeout:
            pass
    return buf


def clean(out):
    out = re.sub(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", "", out)
    return re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]", "", out).replace("\r", "")


def sh(command, timeout=60):
    s = connect(SERIAL)
    # el marcador va partido en la orden (__FIN""__) para que su eco no cuente como el final
    s.sendall(f'{command}; echo __FIN""__$?\n'.encode())
    buf = clean(read_until(s, "__FIN__", timeout))
    s.close()
    # descartar el eco de la orden y el marcador
    body = buf.split("__FIN__")[0]
    return body.split("\n", 1)[1].strip("\n") if "\n" in body else body


def monitor(command):
    s = connect(MONITOR)
    read_until(s, "(qemu)", 3)
    s.sendall((command + "\n").encode())
    out = read_until(s, "(qemu)", 10)
    s.close()
    return out


def vnc_dump(path):
    """Captura la pantalla por VNC (cliente RFB mínimo): sirve en cualquier momento del arranque."""
    import struct
    from PIL import Image
    s = connect(VNC)
    s.settimeout(5)

    def read(n):
        buf = b""
        while len(buf) < n:
            chunk = s.recv(n - len(buf))
            if not chunk:
                raise SystemExit("VNC: conexión cerrada")
            buf += chunk
        return buf

    read(12); s.sendall(b"RFB 003.008\n")
    read(read(1)[0]); s.sendall(b"\x01")          # sin autenticación
    read(4); s.sendall(b"\x01")                   # resultado; sesión compartida
    w, h = struct.unpack(">HH", read(4)); read(16); read(struct.unpack(">I", read(4))[0])
    # 32 bits, little-endian, color real, R en el byte 2 -> BGRX
    s.sendall(struct.pack(">BxxxBBBBHHHBBBxxx", 0, 32, 24, 0, 1, 255, 255, 255, 16, 8, 0))
    s.sendall(struct.pack(">BxHi", 2, 1, 0))      # solo codificación raw
    s.sendall(struct.pack(">BBHHHH", 3, 0, 0, 0, w, h))
    frame = Image.new("RGB", (w, h))
    got = 0
    while got < w * h:
        kind = read(1)[0]
        if kind != 0:
            raise SystemExit(f"VNC: mensaje inesperado {kind}")
        read(1)
        for _ in range(struct.unpack(">H", read(2))[0]):
            x, y, rw, rh, enc = struct.unpack(">HHHHi", read(12))
            if enc != 0:
                raise SystemExit(f"VNC: codificación inesperada {enc}")
            frame.paste(Image.frombytes("RGB", (rw, rh), read(rw * rh * 4), "raw", "BGRX"), (x, y))
            got += rw * rh
    s.close()
    frame.save(path)


DISK = os.path.join(RUN, "disk.qcow2")


def start(uefi, flat=False, disk=False, new_disk=False, hdd=False, dual=False, usb=False):
    isos = sorted(glob.glob(os.path.join(ROOT, "out", "*.iso")), key=os.path.getmtime)
    if not isos:
        sys.exit("No hay ISO en out/. Ejecuta ./build.sh primero.")
    stop(quiet=True)
    os.makedirs(SHOTS, exist_ok=True)
    os.chmod(SHOTS, 0o777)
    if new_disk and os.path.exists(DISK):
        os.remove(DISK)
    if (disk or new_disk or hdd) and not os.path.exists(DISK):
        subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", DISK, "64G"], check=True)
    media = (["-drive", f"file={DISK},if=virtio,format=qcow2"] if (disk or new_disk or hdd) else [])
    # --usb: la ISO como memoria USB en la que se puede escribir (una copia), como en un equipo real
    usbmedia = []
    if usb:
        img = os.path.join(RUN, "usb.img")
        shutil.copy(isos[-1], img)
        usbmedia = ["-drive", f"if=none,id=usbd,file={img},format=raw", "-device", "usb-storage,bus=xhci.0,drive=usbd,bootindex=0"]
    elif not hdd:
        media += ["-cdrom", isos[-1], "-boot", "d"]
    cmd = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", "4G",
           *media,
           *(["-device", "virtio-vga,xres=1600,yres=1000"] if flat else
             ["-device", "virtio-vga-gl,xres=1600,yres=1000" + (",max_outputs=2" if dual else ""), "-display", "egl-headless"]),
           "-vga", "none",
           "-serial", f"unix:{SERIAL},server,nowait", "-monitor", f"unix:{MONITOR},server,nowait",
           "-virtfs", f"local,path={SHELL_DIR},mount_tag=shell,security_model=none,readonly=on",
           "-virtfs", f"local,path={SHOTS},mount_tag=shots,security_model=none",
           "-audiodev", "none,id=snd", "-device", "intel-hda", "-device", "hda-duplex,audiodev=snd",
           # controlador USB: deja conectar memorias en caliente (vm.py usb IMAGEN)
           "-device", "qemu-xhci,id=xhci", *usbmedia,
           "-vnc", f"unix:{VNC}", "-daemonize", "-pidfile", PID]
    if uefi:
        nvram = os.path.join(RUN, "vars.fd")
        # el firmware UEFI: la ruta de Arch (edk2-ovmf) o la de Debian/Ubuntu (ovmf)
        code, vars_ = next(((c, v) for c, v in (("/usr/share/edk2/x64/OVMF_CODE.4m.fd", "/usr/share/edk2/x64/OVMF_VARS.4m.fd"),
                                                 ("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"))
                            if os.path.exists(c)), (None, None))
        if not code:
            sys.exit("Falta el firmware UEFI de QEMU: instala edk2-ovmf")
        shutil.copy(vars_, nvram)
        cmd += ["-machine", "q35",
                "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
                "-drive", f"if=pflash,format=raw,file={nvram}"]
    subprocess.run(cmd, check=True)
    if hdd:
        print("VM arrancada desde el disco")
        return
    s = connect(SERIAL)
    buf = read_until(s, "root@blakzen", 180)
    s.close()
    if "root@blakzen" not in buf:
        sys.exit("La ISO no llegó a la consola en 180 s.\n" + clean(buf)[-2000:])
    sh("stty -echo cols 200; export SYSTEMD_COLORS=0 SYSTEMD_PAGER=cat")
    sh("modprobe 9pnet_virtio; mkdir -p /mnt/shots; mount -t 9p -o trans=virtio,access=any shots /mnt/shots")
    print("VM arrancada:", os.path.basename(isos[-1]))


def stop(quiet=False):
    try:
        pid = int(open(PID).read())
        os.kill(pid, 15)
        for _ in range(50):
            os.kill(pid, 0)
            time.sleep(0.1)
    except (FileNotFoundError, ProcessLookupError, ValueError):
        pass
    if not quiet:
        print("VM parada")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    op, args = sys.argv[1], sys.argv[2:]
    if op == "start":
        start("--uefi" in args, "--2d" in args, "--disk" in args, "--new-disk" in args, "--hdd" in args, "--dual" in args, "--usb" in args)
    elif op == "stop":
        stop()
    elif op == "sh":
        print(sh(args[0]))
    elif op == "user":
        print(sh(f"sudo -u '#1000' bash -c {shlex.quote(SESSION + args[0])}"))
    elif op == "shot":
        path = os.path.abspath(args[0])
        # QEMU no puede volcar la pantalla con gráficos acelerados: se captura desde dentro con grim
        err = sh("sudo -u '#1000' bash -c " + shlex.quote(SESSION + "grim /tmp/shot.png") + " && cp /tmp/shot.png /mnt/shots/shot.png")
        if err.strip():
            sys.exit(err)
        shutil.copy(os.path.join(SHOTS, "shot.png"), path)
        print(path)
    elif op == "dump":
        vnc_dump(os.path.abspath(args[0]))
    elif op == "usb":
        # conecta una imagen de disco como memoria USB (y «usb quitar» la desconecta)
        if args and args[0] == "quitar":
            print(monitor("device_del usbstick"))
        else:
            print(monitor(f"drive_add 0 if=none,id=usbdrive,format=raw,file={os.path.abspath(args[0])}"))
            print(monitor("device_add usb-storage,bus=xhci.0,drive=usbdrive,id=usbstick"))
    elif op == "key":
        for k in args:
            monitor(f"sendkey {k}")
            time.sleep(0.15)
    elif op == "mouse":
        # QEMU no entrega el ratón simulado a la VM: el cursor se mueve desde el propio compositor
        print(sh("sudo -u '#1000' bash -c " + shlex.quote(
            SESSION + f"hyprctl dispatch 'hl.dsp.cursor.move({{ x = {int(args[0])}, y = {int(args[1])} }})'")))
    elif op == "type":
        for ch in args[0]:
            monitor("sendkey " + ("spc" if ch == " " else ch))
            time.sleep(0.05)
    elif op == "reload":
        sh("mountpoint -q /etc/xdg/quickshell/blakzen || { modprobe 9pnet_virtio; "
           "mount -t 9p -o trans=virtio,ro shell /etc/xdg/quickshell/blakzen; }")
        print(sh("sudo -u '#1000' bash -c " + shlex.quote(
            # lo lanza Hyprland: así queda en la sesión gráfica (polkit, logind) y no en la de la consola
            # con bzn-escritorio (ISO del 14 dic 2026 en adelante) se le pide a él, que lo vigila; sin él,
            # a mano. Los avisos salen del registro del propio shell
            SESSION + "if command -v bzn-escritorio >/dev/null; then bzn-escritorio reiniciar; else "
            "pkill -x qs; pkill -x quickshell; sleep 0.5; "
            "hyprctl eval 'hl.exec_cmd(\"qs -c blakzen\")' >/dev/null; fi; "
            "sleep 3; qs -c blakzen log --no-color 2>/dev/null | grep -E 'WARN|ERROR|rror' | grep -v 'built against' | head -20")))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
