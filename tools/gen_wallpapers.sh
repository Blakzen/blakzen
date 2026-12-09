#!/usr/bin/env bash
# Ejecuta gen_wallpapers.py en un contenedor de Arch (numpy y pillow sin tocar el sistema).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/.cache/pacman"
docker run --rm -v "$root:/w" -v "$root/.cache/pacman:/var/cache/pacman/pkg" archlinux:latest bash -c "
  pacman -Sy --noconfirm --needed python-numpy python-pillow >/dev/null &&
  python /w/tools/gen_wallpapers.py $* && chown -R $(id -u):$(id -g) /w/iso/airootfs/usr/share/backgrounds"
