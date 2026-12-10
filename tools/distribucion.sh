# Lee distribucion.conf. Lo que ya venga en el entorno manda (útil para probar con otra clave
# o servidor sin tocar el archivo):  BLAKZEN_SERVIDOR=http://… tools/build-repo.sh
# Uso: root=<raíz del proyecto>; . "$root/tools/distribucion.sh"
_blakzen_s=${BLAKZEN_SERVIDOR-} _blakzen_k=${BLAKZEN_CLAVE-}
# shellcheck source=../distribucion.conf
. "$root/distribucion.conf"
BLAKZEN_SERVIDOR=${_blakzen_s:-$BLAKZEN_SERVIDOR}; BLAKZEN_SERVIDOR=${BLAKZEN_SERVIDOR%/}
BLAKZEN_CLAVE=${_blakzen_k:-$BLAKZEN_CLAVE}
unset _blakzen_s _blakzen_k
