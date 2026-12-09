#!/usr/bin/env bash
# Recompila quickshell contra el Qt actual de Arch y lo deja en repo/ (repositorio «orbe» de la ISO).
# Hace falta cuando Arch actualiza Qt y aún no ha recompilado quickshell: este usa API privada de Qt
# y avisa de que puede fallar. Usa el PKGBUILD oficial con pkgrel «.1», así que la primera
# versión que publique Arch después lo sustituye sola al actualizar.
# Código: etiqueta v<pkgver> de la réplica oficial en GitHub (quickshell-mirror/quickshell).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/repo" "$root/.cache/pacman"

docker run --rm \
  -v "$root/repo:/repo" \
  -v "$root/.cache/pacman:/var/cache/pacman/pkg" \
  archlinux:latest bash -c '
    set -e
    pacman -Syu --noconfirm --needed base-devel git >/dev/null
    useradd -m b && echo "b ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/b
    su b -c "
      set -e
      cd ~ && git clone -q https://gitlab.archlinux.org/archlinux/packaging/packages/quickshell.git
      cd quickshell
      sed -i \"s/^pkgrel=\\([0-9]*\\)$/pkgrel=\\1.1/\" PKGBUILD
      # el servidor original (git.outfoxxed.me) falla a veces: se usa la réplica oficial de GitHub, por etiqueta
      sed -i \"s|^source=.*|source=(\\\"quickshell::git+https://github.com/quickshell-mirror/quickshell.git#tag=v\\\$pkgver\\\")|; s|^sha256sums=.*|sha256sums=(SKIP)|\" PKGBUILD
      grep -E \"^(source|sha256sums)=\" PKGBUILD
      grep -E \"^(pkgver|pkgrel)=\" PKGBUILD
      makepkg -s --noconfirm --skippgpcheck PKGDEST=/tmp/out >/dev/null
    "
    rm -f /repo/quickshell-*.pkg.tar.zst /tmp/out/quickshell-debug-*
    cp /tmp/out/quickshell-*.pkg.tar.zst /repo/
    cd /repo && rm -f orbe.db* orbe.files* && repo-add -q orbe.db.tar.gz quickshell-*.pkg.tar.zst
    chown -R '"$(id -u):$(id -g)"' /repo
    ls -l /repo
  '
