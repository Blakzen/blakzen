# Lee distribucion.conf. Lo que ya venga en el entorno manda (útil para probar con otra clave
# o servidor sin tocar el archivo):  BLAKZEN_SERVIDOR=http://… tools/build-repo.sh
# (también BLAKZEN_ARCH_FECHA=2026/12/17 ./build.sh, para probar una fecha antes de aprobarla)
# Uso: root=<raíz del proyecto>; . "$root/tools/distribucion.sh"
_blakzen_s=${BLAKZEN_SERVIDOR-} _blakzen_k=${BLAKZEN_CLAVE-} _blakzen_f=${BLAKZEN_ARCH_FECHA-} _blakzen_e=${BLAKZEN_ENCUESTA-}
_blakzen_i=${BLAKZEN_INFORMES-}
# shellcheck source=../distribucion.conf
. "$root/distribucion.conf"
BLAKZEN_SERVIDOR=${_blakzen_s:-$BLAKZEN_SERVIDOR}; BLAKZEN_SERVIDOR=${BLAKZEN_SERVIDOR%/}
BLAKZEN_CLAVE=${_blakzen_k:-$BLAKZEN_CLAVE}
BLAKZEN_ARCH_FECHA=${_blakzen_f:-$BLAKZEN_ARCH_FECHA}
BLAKZEN_ENCUESTA=${_blakzen_e:-${BLAKZEN_ENCUESTA-}}
BLAKZEN_INFORMES=${_blakzen_i:-${BLAKZEN_INFORMES-}}
unset _blakzen_s _blakzen_k _blakzen_f _blakzen_e _blakzen_i

# Lista de servidores de Arch en esa fecha, para los contenedores de construcción (se monta como
# /etc/pacman.d/mirrorlist): los paquetes, primero del espejo normal; el índice y lo que falte, de la
# copia fechada. Escribe .cache/arch-mirrorlist y dice su ruta.
arch_mirrorlist() {
    local f="$root/.cache/arch-mirrorlist"
    mkdir -p "$root/.cache"
    printf '%s\n' "# Arch Linux del $BLAKZEN_ARCH_FECHA (generado por tools/distribucion.sh)" \
        'CacheServer = https://geo.mirror.pkgbuild.com/$repo/os/$arch' \
        "Server = https://archive.archlinux.org/repos/$BLAKZEN_ARCH_FECHA/\$repo/os/\$arch" > "$f"
    echo "$f"
}
