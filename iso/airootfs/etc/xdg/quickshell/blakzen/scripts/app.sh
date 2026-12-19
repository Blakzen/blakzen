#!/bin/bash
# Las piezas de Blakzen que van en su propio proceso de Quickshell (Proc.qml): cada app (Ajustes, Tienda,
# Monitor…), el menú de inicio y la pantalla de bloqueo. Si una falla, se cierra sola sin llevarse la barra.
#
#   app.sh open NOMBRE [ARG]    la abre (o la trae delante si ya está abierta). ARG: la sección de
#                               Ajustes, la pestaña del Monitor («procs/mem»), el archivo que descomprimir…
#   app.sh start NOMBRE         la arranca sin enseñarla (el menú y el bloqueo, que esperan a que se les llame)
#   app.sh close NOMBRE         la cierra
#   app.sh toggle NOMBRE [ARG]  la cierra si está abierta; si no, la abre
#   app.sh running NOMBRE       sale con 0 si está abierta
#
# NOMBRE es el archivo NOMBRE.qml de esta carpeta: tienda, ajustes, monitor, calculadora, instalador,
# bienvenida, extraer, menu, bloqueo.
dir=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
op=${1:-} name=${2:-} arg=${3:-}
qml="$dir/$name.qml"
case "$name" in ""|*/*|shell|greeter) echo "uso: app.sh open|start|close|toggle|running NOMBRE [ARG]" >&2; exit 2 ;; esac
[ -f "$qml" ] || { echo "no existe: $qml" >&2; exit 2; }

ipc() { timeout 3 qs -p "$qml" ipc call "$@" >/dev/null 2>&1; }

lanzar() {
    # uno cada vez (doble clic): el segundo espera al primero y luego lo encuentra abierto
    exec 9>"${XDG_RUNTIME_DIR:-/tmp}/blakzen-app-$name.lock"
    flock -w 5 9 || exit 1
    ipc app "$@" && exit 0
    # sin el aviso de fallos de Quickshell (en inglés y con su web): el volcado lo recoge systemd-coredump
    BLAKZEN_PROC="$name" BLAKZEN_ARG="$arg" BLAKZEN_START="$op" QS_DISABLE_CRASH_HANDLER=1 \
        setsid -f qs -p "$qml" -n </dev/null >/dev/null 2>&1 9>&-
    # se espera a que conteste, así quien lo abre sabe que ya está (y el candado evita otro a la vez)
    for _ in $(seq 40); do qs -p "$qml" ipc show >/dev/null 2>&1 && exit 0; sleep 0.1; done
}

case "$op" in
    open) ipc app open "$arg" || lanzar open "$arg" ;;
    start) ipc app ping || lanzar ping ;;
    close) ipc app close ;;
    toggle) if [ "$(timeout 3 qs -p "$qml" ipc call app shown 2>/dev/null)" = true ]; then ipc app close
            else ipc app open "$arg" || lanzar open "$arg"; fi ;;
    running) ipc app ping ;;
    *) echo "uso: app.sh open|start|close|toggle|running NOMBRE [ARG]" >&2; exit 2 ;;
esac
