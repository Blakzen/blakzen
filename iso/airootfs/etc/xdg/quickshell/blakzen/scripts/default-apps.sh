#!/bin/sh
# Apps por defecto. Para cada argumento «clave=tipo1,tipo2,…» escribe una línea
#   clave|app.desktop elegida|app1.desktop app2.desktop …
# con las apps instaladas (y visibles) que abren alguno de esos tipos de archivo.
dirs="/usr/share/applications /usr/local/share/applications ${XDG_DATA_HOME:-$HOME/.local/share}/applications"
for arg in "$@"; do
    key=${arg%%=*}; mimes=${arg#*=}
    first=${mimes%%,*}
    current=$(xdg-mime query default "$first" 2>/dev/null)
    pattern=$(echo "$mimes" | sed 's/,/|/g; s/\./\\./g; s/+/\\+/g')
    apps=$(for d in $dirs; do ls "$d"/*.desktop 2>/dev/null; done |
        xargs -r grep -lE "^MimeType=(.*;)?($pattern);" 2>/dev/null |
        xargs -r grep -L '^NoDisplay=true' 2>/dev/null |
        xargs -rn1 basename | sort -u | tr '\n' ' ')
    echo "$key|$current|$apps"
done
