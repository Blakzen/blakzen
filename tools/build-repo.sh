#!/usr/bin/env bash
# Construye los paquetes propios de Blakzen (packages/<nombre>/PKGBUILD) en un contenedor de Arch y
# los deja en repo/, el repositorio «blakzen» que usa la ISO.
#   tools/build-repo.sh              todos
#   tools/build-repo.sh quickshell   solo los indicados
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
mkdir -p "$root/repo" "$root/.cache/pacman"
if (( $# )); then pkgs=("$@"); else pkgs=($(ls "$root/packages")); fi
# blakzen-keyring solo existe cuando hay clave de firma (tools/crear-clave.sh)
if [[ ! -f "$root/packages/blakzen-keyring/blakzen.asc" ]]; then
    for i in "${!pkgs[@]}"; do [[ ${pkgs[i]} == blakzen-keyring ]] && unset 'pkgs[i]'; done
    pkgs=("${pkgs[@]}")
fi
(( ${#pkgs[@]} )) || { echo "Nada que construir" >&2; exit 0; }

# blakzen-desktop lleva la fecha y hora como versión: cada construcción es una actualización
ver=$(date +%Y.%m.%d.%H%M)

# contenedor con Arch de la fecha aprobada: -Syuu deja la imagen exactamente en esa fecha, así lo
# compilado (blakzen-hyprbars contra Hyprland, quickshell contra Qt) casa con lo que tendrán los usuarios
mirrors=$(arch_mirrorlist)
echo "Arch del $BLAKZEN_ARCH_FECHA"
docker run --rm \
  -v "$mirrors:/etc/pacman.d/mirrorlist:ro" \
  -e BLAKZEN_VER="$ver" -e BLAKZEN_SERVIDOR="$BLAKZEN_SERVIDOR" -e BLAKZEN_ENCUESTA="$BLAKZEN_ENCUESTA" -e BLAKZEN_INFORMES="$BLAKZEN_INFORMES" \
  -v "$root/packages:/packages:ro" \
  -v "$root/iso/airootfs:/airootfs:ro" \
  -v "$root/repo:/repo" \
  -v "$root/.cache/pacman:/var/cache/pacman/pkg" \
  archlinux:latest bash -c '
    set -e
    pacman -Syuu --noconfirm --needed base-devel git >/dev/null
    useradd -m b && echo "b ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/b
    for p in '"${pkgs[*]}"'; do
        echo "==> $p"
        cp -r /packages/$p /home/b/$p && chown -R b /home/b/$p
        # blakzen-desktop y blakzen-keyring no compilan nada; las dependencias del escritorio
        # (quickshell…) salen de este mismo repo: -d
        flags=-s; case $p in blakzen-desktop|blakzen-keyring) flags=-d ;; esac
        su b -c "cd ~/$p && BLAKZEN_VER=$BLAKZEN_VER BLAKZEN_SERVIDOR=$BLAKZEN_SERVIDOR BLAKZEN_ENCUESTA=$BLAKZEN_ENCUESTA BLAKZEN_INFORMES=$BLAKZEN_INFORMES makepkg $flags --noconfirm --skippgpcheck PKGDEST=/tmp/out" >/tmp/$p.log 2>&1 \
            || { tail -30 /tmp/$p.log; exit 1; }
        # quita las versiones anteriores de ese paquete
        for old in /repo/$p-[0-9]*.pkg.tar.zst; do [ -e "$old" ] && rm -f "$old"; done
        cp /tmp/out/$p-[0-9]*.pkg.tar.zst /repo/
    done
    cd /repo && rm -f blakzen.db* blakzen.files* && repo-add -q blakzen.db.tar.gz *.pkg.tar.zst
    chown -R '"$(id -u):$(id -g)"' /repo
    ls -l /repo/*.pkg.tar.zst
  '
