#!/usr/bin/env bash
# Construye los paquetes propios de Orbe (packages/<nombre>/PKGBUILD) en un contenedor de Arch y
# los deja en repo/, el repositorio «orbe» que usa la ISO.
#   tools/build-repo.sh              todos
#   tools/build-repo.sh quickshell   solo los indicados
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
mkdir -p "$root/repo" "$root/.cache/pacman"
if (( $# )); then pkgs=("$@"); else pkgs=($(ls "$root/packages")); fi
# orbe-keyring solo existe cuando hay clave de firma (tools/crear-clave.sh)
if [[ ! -f "$root/packages/orbe-keyring/orbe.asc" ]]; then
    for i in "${!pkgs[@]}"; do [[ ${pkgs[i]} == orbe-keyring ]] && unset 'pkgs[i]'; done
    pkgs=("${pkgs[@]}")
fi
(( ${#pkgs[@]} )) || { echo "Nada que construir" >&2; exit 0; }

# orbe-desktop lleva la fecha y hora como versión: cada construcción es una actualización
ver=$(date +%Y.%m.%d.%H%M)

docker run --rm \
  -e ORBE_VER="$ver" -e ORBE_SERVIDOR="$ORBE_SERVIDOR" \
  -v "$root/packages:/packages:ro" \
  -v "$root/iso/airootfs:/airootfs:ro" \
  -v "$root/repo:/repo" \
  -v "$root/.cache/pacman:/var/cache/pacman/pkg" \
  archlinux:latest bash -c '
    set -e
    pacman -Syu --noconfirm --needed base-devel git >/dev/null
    useradd -m b && echo "b ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/b
    for p in '"${pkgs[*]}"'; do
        echo "==> $p"
        cp -r /packages/$p /home/b/$p && chown -R b /home/b/$p
        # orbe-desktop y orbe-keyring no compilan nada; las dependencias del escritorio
        # (quickshell…) salen de este mismo repo: -d
        flags=-s; case $p in orbe-desktop|orbe-keyring) flags=-d ;; esac
        su b -c "cd ~/$p && ORBE_VER=$ORBE_VER ORBE_SERVIDOR=$ORBE_SERVIDOR makepkg $flags --noconfirm --skippgpcheck PKGDEST=/tmp/out" >/tmp/$p.log 2>&1 \
            || { tail -30 /tmp/$p.log; exit 1; }
        # quita las versiones anteriores de ese paquete
        for old in /repo/$p-[0-9]*.pkg.tar.zst; do [ -e "$old" ] && rm -f "$old"; done
        cp /tmp/out/$p-[0-9]*.pkg.tar.zst /repo/
    done
    cd /repo && rm -f orbe.db* orbe.files* && repo-add -q orbe.db.tar.gz *.pkg.tar.zst
    chown -R '"$(id -u):$(id -g)"' /repo
    ls -l /repo/*.pkg.tar.zst
  '
