#!/usr/bin/env bash
# Arranca la última ISO en una ventana de QEMU.  Uso: ./run.sh [--uefi]
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
iso="$(ls -t "$root"/out/*.iso | head -1)"
# virtio-vga-gl + gl=on: aceleración gráfica, necesaria para el escritorio
args=(-enable-kvm -cpu host -smp 4 -m 4G -cdrom "$iso" -boot d
      -device virtio-vga-gl -display gtk,gl=on -serial null
      -audiodev pipewire,id=snd -device intel-hda -device hda-duplex,audiodev=snd)
if [[ "${1:-}" == "--uefi" ]]; then
  # el firmware UEFI necesita su almacén de variables: una copia desechable por ejecución
  nvram="$(mktemp -d)/vars.fd"; cp /usr/share/OVMF/OVMF_VARS_4M.fd "$nvram"
  args+=(-machine q35
         -drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd"
         -drive "if=pflash,format=raw,file=$nvram")
fi
exec qemu-system-x86_64 "${args[@]}"
