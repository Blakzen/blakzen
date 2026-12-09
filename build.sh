#!/usr/bin/env bash
# Construye la ISO de Orbe OS en out/. Requiere Docker.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"

# repositorio propio (packages/): se construye si falta
[[ -f "$root/repo/orbe.db.tar.gz" ]] || "$root/tools/build-repo.sh"

docker build -q -t orbe-builder "$root/build" >/dev/null
mkdir -p "$root/out" "$root/.cache/pacman"

# --privileged: mkarchiso monta /proc, /sys y /dev dentro del sistema que construye.
docker run --rm --privileged \
  -v "$root:/orbe" \
  -v "$root/.cache/pacman:/var/cache/pacman/pkg" \
  orbe-builder bash -c "
    set -e
    pacman -Sy --noconfirm >/dev/null
    rm -f /orbe/out/*.iso
    mkarchiso -v -w /tmp/work -o /orbe/out /orbe/iso
    chown -R $(id -u):$(id -g) /orbe/out /orbe/.cache
  "
ls -lh "$root"/out/*.iso
