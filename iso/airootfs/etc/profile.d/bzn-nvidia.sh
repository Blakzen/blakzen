# Blakzen · con el controlador de NVIDIA manejando la pantalla, Hyprland y las apps tienen que usarlo
# para vídeo (VA-API) y OpenGL (GLX). En portátiles con dos gráficas (la pantalla en Intel/AMD) no se
# toca nada: forzar NVIDIA ahí gasta batería o falla.
_bzn_nvidia_pantalla() {
    local card c
    [ -d /sys/module/nvidia_drm ] || return 1
    for card in /sys/class/drm/card[0-9] /sys/class/drm/card[0-9][0-9]; do
        [ -e "$card/device/driver" ] || continue
        case "$(readlink "$card/device/driver")" in */nvidia) ;; *) continue ;; esac
        for c in "$card"-*; do
            [ "$(cat "$c/status" 2>/dev/null)" = connected ] && return 0
        done
    done
    return 1
}
if _bzn_nvidia_pantalla; then
    export LIBVA_DRIVER_NAME=nvidia
    export __GLX_VENDOR_LIBRARY_NAME=nvidia
    export NVD_BACKEND=direct
fi
unset -f _bzn_nvidia_pantalla
