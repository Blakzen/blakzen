#!/usr/bin/env bash
# Construye la ISO de Orbe OS en out/. Requiere Docker.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"

# repositorio propio (packages/): se construye si falta; orbe-desktop (el escritorio) siempre,
# porque sale del árbol del proyecto
if [[ -f "$root/repo/orbe.db.tar.gz" ]]; then "$root/tools/build-repo.sh" orbe-desktop
else "$root/tools/build-repo.sh"; fi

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
    # el perfil se copia sin lo que ya trae orbe-desktop (pacman no instala encima de archivos que existen)
    cp -a /orbe/iso /tmp/perfil
    cd /tmp/perfil/airootfs
    shopt -s nullglob
    grep -v '^#' /orbe/packages/orbe-desktop/rutas | while read -r pat; do [ -n \"\$pat\" ] && for f in \$pat; do rm -rf \"\$f\"; done; done
    cd /
    mkarchiso -v -w /tmp/work -o /orbe/out /tmp/perfil
    chown -R $(id -u):$(id -g) /orbe/out /orbe/.cache
  "
ls -lh "$root"/out/*.iso
