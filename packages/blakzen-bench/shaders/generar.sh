#!/bin/sh
# Compila los shaders a shaders.h. El resultado se guarda en git: es parte de la definición de la prueba
# (otra versión del compilador daría otro código). Solo se vuelve a pasar si se cambia de versión de la prueba.
cd "$(dirname "$0")" || exit 1
echo "// generado por shaders/generar.sh: no tocar" > ../shaders.h
for f in escena.vert escena.frag lleno.vert rayos.frag cuerpos.comp mover.comp; do
    n=$(echo "$f" | tr . _)
    glslangValidator -V --target-env vulkan1.0 --vn "spv_$n" -o "/tmp/$n.h" "$f" >/dev/null || { glslangValidator -V "$f"; exit 1; }
    grep -v '^[[:space:]]*//\|#pragma' "/tmp/$n.h" >> ../shaders.h; rm -f "/tmp/$n.h"
done
