#!/usr/bin/env bash
# Pasa Blakzen a una fecha nueva de Arch Linux (una copia diaria de archive.archlinux.org).
#   tools/aprobar-arch.sh 2026/12/17
#
# 1. Comprueba que la copia existe y es posterior a la aprobada.
# 2. Prueba los paquetes propios (repo/) sobre esa fecha, en un contenedor: que se instalan, que no les
#    falta ninguna biblioteca (quickshell contra Qt, blakzen-hyprbars contra Hyprland) y que
#    blakzen-hyprbars y blakzen-hyprglass están compilados para la Hyprland de esa fecha. Si algo falla, no aprueba.
# 3. Si le dices que sí: escribe la fecha en distribucion.conf y en el Caddyfile de Blakzen/repo, y
#    hace los dos commits. Si publicar/repo trae paquetes nuevos (p. ej. blakzen-hyprbars recompilado
#    para una Hyprland nueva), van en el mismo commit que la fecha, para que lleguen a la vez.
#    El push de Blakzen/repo (lo que reciben los usuarios) lo pregunta aparte.
#
# Para una prueba completa antes de aprobar: BLAKZEN_ARCH_FECHA=2026/12/17 ./build.sh y la VM
# (tools/vm.py). Si cambia Hyprland: sube _hyprland y _commit en packages/blakzen-hyprbars/PKGBUILD,
# BLAKZEN_ARCH_FECHA=… tools/build-repo.sh blakzen-hyprbars, tools/publicar.sh y vuelve aquí.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
repo_web=${BLAKZEN_REPO_PAQUETES:-$(cd "$root/.." && pwd)/repo}
[ -n "${BLAKZEN_REPO_PAQUETES:-}" ] || [ -d "$repo_web/.git" ] || repo_web=$(cd "$root/.." && pwd)/62_Repo
actual=$BLAKZEN_ARCH_FECHA
nueva=${1:-}
die() { echo "$*" >&2; exit 1; }

[[ $nueva =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]] || die "Uso: tools/aprobar-arch.sh AAAA/MM/DD   (aprobada ahora: $actual)"
[[ ${nueva//\//} > ${actual//\//} ]] || die "$nueva no es posterior a la fecha aprobada ($actual)"
url="https://archive.archlinux.org/repos/$nueva"
[[ $(curl -s -o /dev/null -w '%{http_code}' "$url/core/os/x86_64/core.db") == 200 ]] ||
    die "No existe la copia de Arch del $nueva ($url)"
[[ -f "$repo_web/Caddyfile" ]] || die "No encuentro el Caddyfile de Blakzen/repo en $repo_web (BLAKZEN_REPO_PAQUETES=…)"
hypr_pin=$(sed -n 's/^_hyprland=//p' "$root/packages/blakzen-hyprbars/PKGBUILD")
# si publicar/ trae un blakzen-hyprbars más nuevo, ese es el que llegará con la fecha
paquetes="$root/repo"
[[ -d "$root/publicar/repo/x86_64" ]] && paquetes="$root/publicar/repo/x86_64"

echo "Arch del $actual → $nueva"
echo "Probando los paquetes de Blakzen ($paquetes) sobre esa fecha…"
mirrors=$(BLAKZEN_ARCH_FECHA=$nueva arch_mirrorlist)
informe=$(docker run --rm -v "$mirrors:/etc/pacman.d/mirrorlist:ro" -v "$paquetes:/paquetes:ro" \
    -v "$root/packages/blakzen-keyring/blakzen.asc:/blakzen.asc:ro" \
    archlinux:latest bash -c '
    set -e
    pacman -Syuu --noconfirm >/dev/null 2>&1
    pacman-key --init >/dev/null 2>&1; pacman-key --populate archlinux >/dev/null 2>&1
    pacman-key --add /blakzen.asc >/dev/null 2>&1
    pacman-key --lsign-key "$(gpg --with-colons --import-options show-only --import /blakzen.asc 2>/dev/null | awk -F: "/^fpr/ {print \$10; exit}")" >/dev/null 2>&1
    echo "HYPRLAND $(pacman -Si hyprland | awk "/^Version/ {sub(/-[^-]*$/, \"\", \$3); print \$3; exit}")"
    pkgs=$(ls /paquetes/*.pkg.tar.zst | grep -v -e blakzen-keyring -e blakzen-desktop || true)
    # blakzen-desktop arrastra todo el escritorio: se instalan sus dependencias para ver que existen
    pacman -U --noconfirm $pkgs /paquetes/blakzen-desktop-*.pkg.tar.zst >/tmp/u 2>&1 ||
        { echo "FALLO no se pueden instalar sobre esta fecha:"; tail -5 /tmp/u; exit 0; }
    faltan=$( { ldd /usr/bin/quickshell; for so in /usr/lib/hyprland-plugins/*.so /usr/lib/blakzen/*.so; do
        [ -e "$so" ] && ldd "$so"; done; } 2>&1 | grep "not found" | sort -u || true)
    [ -n "$faltan" ] && { echo "FALLO bibliotecas que faltan:"; echo "$faltan"; exit 0; }
    quickshell --version >/dev/null 2>&1 || { echo "FALLO quickshell no arranca: $(quickshell --version 2>&1 | head -2)"; exit 0; }
    echo "OK"
' 2>&1) || die "El contenedor de prueba falló: $informe"
echo "$informe" | sed 's/^/  /'
grep -q '^OK' <<<"$informe" || die "No se aprueba el $nueva."
hypr=$(sed -n 's/^HYPRLAND //p' <<<"$informe")
hypr_bars=$(ls "$paquetes"/blakzen-hyprbars-[0-9]*.pkg.tar.zst 2>/dev/null | sed -E 's/.*blakzen-hyprbars-([^-]+)-.*/\1/' | head -1)
if [[ $hypr != "$hypr_bars" ]]; then
    die "La fecha trae Hyprland $hypr y blakzen-hyprbars es para ${hypr_bars:-?} (PKGBUILD: $hypr_pin): las barras de
título no cargarían. Recompílalo para $hypr (cabecera de este script) y vuelve a probar."
fi
echo "Hyprland $hypr: blakzen-hyprbars casa."
# el cristal «Líquido»: con otra versión no carga y queda el esmerilado, pero blakzen-desktop lo trae
hypr_glass=$(ls "$paquetes"/blakzen-hyprglass-[0-9]*.pkg.tar.zst 2>/dev/null | sed -E 's/.*blakzen-hyprglass-([^-]+)-.*/\1/' | head -1)
if [[ $hypr != "$hypr_glass" ]]; then
    die "La fecha trae Hyprland $hypr y blakzen-hyprglass es para ${hypr_glass:-?}: el cristal «Líquido» no
funcionaría. Recompílalo para $hypr (packages/blakzen-hyprglass/PKGBUILD) y vuelve a probar."
fi
echo "Hyprland $hypr: blakzen-hyprglass casa."

read -rp "¿Aprobar el $nueva? Cambia distribucion.conf y el Caddyfile de Blakzen/repo [s/N] " r
[[ $r == [sS] ]] || { echo "No se ha cambiado nada."; exit 0; }

sed -i "s|^BLAKZEN_ARCH_FECHA=.*|BLAKZEN_ARCH_FECHA=\"$nueva\"|" "$root/distribucion.conf"
sed -i -e "s|respond \"[0-9]\{4\}/[0-9]\{2\}/[0-9]\{2\}|respond \"$nueva|" \
       -e "s|archive.archlinux.org/repos/[0-9]\{4\}/[0-9]\{2\}/[0-9]\{2\}{uri}|archive.archlinux.org/repos/$nueva{uri}|" \
       "$repo_web/Caddyfile"
grep -q "repos/$nueva{uri}" "$repo_web/Caddyfile" || die "No he podido cambiar la fecha en $repo_web/Caddyfile"

extra=""
if [[ $paquetes == "$root/publicar/repo/x86_64" ]] && ! diff -rq "$paquetes" "$repo_web/repo/x86_64" >/dev/null 2>&1; then
    read -rp "publicar/repo trae paquetes distintos de los publicados. ¿Van con la fecha? [S/n] " r
    if [[ $r != [nN] ]]; then
        rm -rf "$repo_web/repo/x86_64" && mkdir -p "$repo_web/repo" && cp -rL "$paquetes" "$repo_web/repo/x86_64"
        extra=" y paquetes de Blakzen"
    fi
fi

git -C "$root" commit -q -m "Arch del $nueva" -- distribucion.conf
git -C "$repo_web" add -A Caddyfile repo
git -C "$repo_web" commit -q -m "Arch del $nueva$extra"
echo "Commits hechos. Al subir Blakzen/repo, dl.blakzen.com/arch pasa al $nueva para todos."
read -rp "¿Subo Blakzen/repo ahora? [s/N] " r
if [[ $r == [sS] ]]; then
    git -C "$repo_web" push -q
    echo "Subido. Comprueba en un par de minutos: curl https://dl.blakzen.com/arch/fecha"
else
    echo "Pendiente: git -C $repo_web push"
fi
