#!/usr/bin/env bash
# Construye la ISO de Blakzen OS en out/. Requiere Docker.
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"

# repositorio propio (packages/): se construye si falta; blakzen-desktop (el escritorio) siempre,
# porque sale del árbol del proyecto, y blakzen-keyring también (es pequeño y así recoge el servidor
# de distribucion.conf), si hay clave de firma
siempre=(blakzen-desktop)
[[ -f "$root/packages/blakzen-keyring/blakzen.asc" ]] && siempre+=(blakzen-keyring)
if [[ -f "$root/repo/blakzen.db.tar.gz" ]]; then "$root/tools/build-repo.sh" "${siempre[@]}"
else "$root/tools/build-repo.sh"; fi

docker build -q -t blakzen-builder "$root/build" >/dev/null
# la ISO, con Arch de la fecha aprobada (distribucion.conf), la misma que verán los sistemas instalados
. "$root/tools/distribucion.sh"
mirrors=$(arch_mirrorlist)
echo "Arch del $BLAKZEN_ARCH_FECHA"
mkdir -p "$root/out" "$root/.cache/pacman"

# --privileged: mkarchiso monta /proc, /sys y /dev dentro del sistema que construye.
docker run --rm --privileged \
  -v "$root:/blakzen" \
  -v "$mirrors:/etc/pacman.d/mirrorlist:ro" \
  -v "$root/.cache/pacman:/var/cache/pacman/pkg" \
  blakzen-builder bash -c "
    set -e
    pacman -Syuu --noconfirm >/dev/null
    rm -f /blakzen/out/*.iso
    # el perfil se copia sin lo que ya trae blakzen-desktop (pacman no instala encima de archivos que existen)
    cp -a /blakzen/iso /tmp/perfil
    # con clave de firma, la ISO lleva blakzen-keyring: el sistema instalado confía en [blakzen] y sabe
    # de dónde descargarlo
    ls /blakzen/repo/blakzen-keyring-[0-9]*.pkg.tar.zst >/dev/null 2>&1 && echo blakzen-keyring >> /tmp/perfil/packages.x86_64
    cd /tmp/perfil/airootfs
    shopt -s nullglob
    grep -v '^#' /blakzen/packages/blakzen-desktop/rutas | while read -r pat; do [ -n \"\$pat\" ] && for f in \$pat; do rm -rf \"\$f\"; done; done
    cd /
    mkarchiso -v -w /tmp/work -o /blakzen/out /tmp/perfil
    chown -R $(id -u):$(id -g) /blakzen/out /blakzen/.cache
  "
ls -lh "$root"/out/*.iso
