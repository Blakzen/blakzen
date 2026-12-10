#!/usr/bin/env bash
# Construye la ISO de Orbe OS en out/. Requiere Docker.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"

# repositorio propio (packages/): se construye si falta; orbe-desktop (el escritorio) siempre,
# porque sale del árbol del proyecto, y orbe-keyring también (es pequeño y así recoge el servidor
# de distribucion.conf), si hay clave de firma
siempre=(orbe-desktop)
[[ -f "$root/packages/orbe-keyring/orbe.asc" ]] && siempre+=(orbe-keyring)
if [[ -f "$root/repo/orbe.db.tar.gz" ]]; then "$root/tools/build-repo.sh" "${siempre[@]}"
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
    # con clave de firma, la ISO lleva orbe-keyring: el sistema instalado confía en [orbe] y sabe
    # de dónde descargarlo
    ls /orbe/repo/orbe-keyring-[0-9]*.pkg.tar.zst >/dev/null 2>&1 && echo orbe-keyring >> /tmp/perfil/packages.x86_64
    cd /tmp/perfil/airootfs
    shopt -s nullglob
    grep -v '^#' /orbe/packages/orbe-desktop/rutas | while read -r pat; do [ -n \"\$pat\" ] && for f in \$pat; do rm -rf \"\$f\"; done; done
    cd /
    mkarchiso -v -w /tmp/work -o /orbe/out /tmp/perfil
    chown -R $(id -u):$(id -g) /orbe/out /orbe/.cache
  "
ls -lh "$root"/out/*.iso
