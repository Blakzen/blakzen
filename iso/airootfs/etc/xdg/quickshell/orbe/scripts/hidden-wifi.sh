#!/bin/sh
# hidden-wifi.sh — conecta a una red wifi oculta. Lee de stdin el nombre y la contraseña (vacía si es abierta),
# para que la contraseña no aparezca en la lista de procesos.
IFS= read -r ssid || exit 2
IFS= read -r pass || pass=""
[ -n "$ssid" ] || exit 2
nmcli connection delete id "$ssid" >/dev/null 2>&1
if [ -n "$pass" ]; then
    nmcli connection add type wifi con-name "$ssid" ssid "$ssid" wifi.hidden yes \
        connection.permissions "user:$USER" wifi-sec.key-mgmt wpa-psk >/dev/null || exit 1
    printf '802-11-wireless-security.psk:%s\n' "$pass" | nmcli connection up id "$ssid" passwd-file /dev/stdin >/dev/null 2>&1
else
    nmcli connection add type wifi con-name "$ssid" ssid "$ssid" wifi.hidden yes \
        connection.permissions "user:$USER" >/dev/null || exit 1
    nmcli connection up id "$ssid" >/dev/null 2>&1
fi
r=$?
# si no conecta, no se queda guardada a medias
[ $r -eq 0 ] || nmcli connection delete id "$ssid" >/dev/null 2>&1
exit $r
