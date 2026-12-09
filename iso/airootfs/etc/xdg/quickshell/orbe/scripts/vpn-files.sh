#!/bin/sh
# vpn-files.sh — archivos de VPN que se pueden importar: WireGuard (.conf con [Interface]) y OpenVPN (.ovpn).
# Busca en Descargas, Documentos, el escritorio y la carpeta personal. Una línea por archivo: tipo<TAB>ruta
for d in "$(xdg-user-dir DOWNLOAD 2>/dev/null)" "$HOME/Descargas" "$HOME/Downloads" \
         "$(xdg-user-dir DOCUMENTS 2>/dev/null)" "$HOME/Documentos" "$(xdg-user-dir DESKTOP 2>/dev/null)" "$HOME"; do
    [ -d "$d" ] && printf '%s\n' "$d"
done | awk '!seen[$0]++' | while IFS= read -r d; do
    find "$d" -maxdepth 1 -type f \( -iname '*.conf' -o -iname '*.ovpn' \) -size -64k 2>/dev/null
done | awk '!seen[$0]++' | while IFS= read -r f; do
    case "$f" in
        *.ovpn|*.OVPN) printf 'openvpn\t%s\n' "$f" ;;
        *) grep -q '^\[Interface\]' "$f" 2>/dev/null && grep -q '^\[Peer\]' "$f" && printf 'wireguard\t%s\n' "$f" ;;
    esac
done
