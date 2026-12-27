#!/usr/bin/env bash
# Dice si toca aprobar una fecha nueva de Arch Linux. Solo lee: no aprueba, firma ni sube nada.
#   tools/revisar-arch.sh                la fecha aprobada contra la última copia que exista
#   tools/revisar-arch.sh 2026/12/27     contra la copia de ese día
#
# Enseña la fecha aprobada, los días que lleva, la última copia de archive.archlinux.org y qué cambia
# en los paquetes que se vigilan, comparando core.db, extra.db y multilib.db de las dos fechas.
# La regla (ACTUALIZAR.md): se mira cada semana y nunca pasan más de 14 días sin aprobar una fecha.
# Lo lanza también tools/desplegar.sh al empezar.
#
# Sale con 0 si está dentro del plazo, 3 si lo ha pasado y 1 si no ha podido comparar.
set -euo pipefail
export LC_ALL=C   # mismo orden en sort y join
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
MAX_DIAS=14
ARCHIVO=https://archive.archlinux.org/repos
# un fallo grave en alguno de estos se aprueba en el momento, sin esperar a la semana
SEGURIDAD="firefox linux systemd openssl openssh sudo polkit"
OTROS="mesa"
# los paquetes propios se compilan contra estos: hyprbars e hyprglass, y quickshell
COMPILAR="hyprland qt6-base qt6-declarative qt6-wayland qt6-svg"

aprobada=$BLAKZEN_ARCH_FECHA
dias=$(( ($(date -d "$(date +%F)" +%s) - $(date -d "$aprobada" +%s) + 43200) / 86400 ))

fin() {   # el aviso va al final, que es lo que se queda a la vista, y sale también si falla la red
    if (( dias > MAX_DIAS )); then
        local n=$'\e[0m' r=$'\e[1;97;41m'
        [ -t 1 ] || n="" r=""
        printf '%s\n' "" "$r  ATENCIÓN: Arch lleva $dias días parado en el $aprobada (el máximo son $MAX_DIAS).  $n" \
            "$r  Los equipos instalados no reciben Firefox, el kernel ni systemd nuevos.  $n" \
            "$r  Qué hacer: ACTUALIZAR.md  $n"
        [ "${1:-0}" = 0 ] && exit 3
    fi
    exit "${1:-0}"
}

existe() { [[ $(curl -s -m 20 -o /dev/null -w '%{http_code}' "$ARCHIVO/$1/extra/os/x86_64/extra.db") == 200 ]]; }

echo "Fecha aprobada: $aprobada (hace $dias días)"
servida=$(curl -sf -m 20 "$BLAKZEN_SERVIDOR/arch/fecha" 2>/dev/null | tr -d '[:space:]' || true)
if [[ -z $servida ]]; then echo "Fecha servida:  no se ha podido leer $BLAKZEN_SERVIDOR/arch/fecha"
elif [[ $servida != "$aprobada" ]]; then echo "OJO: $BLAKZEN_SERVIDOR sirve el $servida, no la aprobada (¿falta subir Blakzen/repo?)"; fi

ultima=${1:-}
if [[ -n $ultima ]]; then
    [[ $ultima =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]] || { echo "Uso: tools/revisar-arch.sh [AAAA/MM/DD]" >&2; exit 1; }
    existe "$ultima" || { echo "No se puede leer la copia del $ultima en $ARCHIVO" >&2; fin 1; }
    echo "Se compara con: $ultima"
else
    # la copia del día sale hacia el mediodía: antes, la última es la de ayer
    for n in 0 1 2 3 4 5 6 7; do
        f=$(date -u -d "-$n day" +%Y/%m/%d)
        if existe "$f"; then ultima=$f; break; fi
    done
    [[ -n $ultima ]] || { echo "No se encuentra ninguna copia de los últimos 7 días en $ARCHIVO (¿hay conexión?)" >&2; fin 1; }
    echo "Última copia:   $ultima"
fi
if [[ ${ultima//\//} < ${aprobada//\//} || $ultima == "$aprobada" ]]; then
    echo "No hay ninguna copia posterior a la aprobada."
    fin 0
fi

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pids=()
for f in "$aprobada" "$ultima"; do
    for r in core extra multilib; do
        curl -sfL -m 180 --retry 2 -o "$tmp/${f//\//-}-$r.db" "$ARCHIVO/$f/$r/os/x86_64/$r.db" & pids+=($!)
    done
done
for p in "${pids[@]}"; do wait "$p" || { echo "No se han podido bajar los índices de $ARCHIVO" >&2; fin 1; }; done

versiones() {   # «paquete versión» de los tres índices de una fecha
    local r
    for r in core extra multilib; do
        tar -xOf "$tmp/${1//\//-}-$r.db" --wildcards '*/desc' |
            awk '/^%NAME%$/ { getline n } /^%VERSION%$/ { getline v; print n, v }'
    done | sort -u
}
versiones "$aprobada" > "$tmp/antes" && versiones "$ultima" > "$tmp/ahora" && [[ -s $tmp/antes && -s $tmp/ahora ]] ||
    { echo "No se han podido leer los índices de Arch" >&2; fin 1; }

version() { awk -v p="$2" '$1 == p { print $2; exit }' "$tmp/$1"; }
sin_rel() { echo "${1%-*}"; }
cambios=0 recompilar="" rehechos=""
grupo() {
    local titulo=$1 p a b linea; shift
    echo; echo "$titulo"
    for p in "$@"; do
        a=$(version antes "$p"); b=$(version ahora "$p")
        if [[ $a == "$b" ]]; then linea="${a:-no está}  (igual)"
        else linea="${a:-no estaba} → ${b:-YA NO ESTÁ}"; cambios=$((cambios + 1)); fi
        printf '  %-18s %s\n' "$p" "$linea"
        if [[ " $COMPILAR " == *" $p "* && $a != "$b" ]]; then
            if [[ $(sin_rel "$a") != $(sin_rel "$b") ]]; then recompilar+=" $p"; else rehechos+=" $p"; fi
        fi
    done
}
# shellcheck disable=SC2086
{
    grupo "Seguridad (con un fallo grave, se aprueba en el momento):" $SEGURIDAD
    grupo "Gráficos:" $OTROS
    grupo "Contra lo que se compilan los paquetes de Blakzen:" $COMPILAR
}
echo
echo "En total cambian $(join "$tmp/antes" "$tmp/ahora" | awk '$2 != $3' | wc -l) paquetes de Arch; $cambios de los que se vigilan."
[[ -z $recompilar ]] || echo "HAY QUE RECOMPILAR antes de aprobar: versión nueva de$recompilar (ACTUALIZAR.md)."
[[ -z $rehechos ]] || echo "Misma versión, vuelta a empaquetar por Arch:$rehechos. No debería hacer falta recompilar; lo dice la comprobación."
echo "Comprobar sin aprobar: echo n | tools/aprobar-arch.sh $ultima"
fin 0
