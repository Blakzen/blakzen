# Lee distribucion.conf. Lo que ya venga en el entorno manda (útil para probar con otra clave
# o servidor sin tocar el archivo):  ORBE_SERVIDOR=http://… tools/build-repo.sh
# Uso: root=<raíz del proyecto>; . "$root/tools/distribucion.sh"
_orbe_s=${ORBE_SERVIDOR-} _orbe_k=${ORBE_CLAVE-}
# shellcheck source=../distribucion.conf
. "$root/distribucion.conf"
ORBE_SERVIDOR=${_orbe_s:-$ORBE_SERVIDOR}; ORBE_SERVIDOR=${ORBE_SERVIDOR%/}
ORBE_CLAVE=${_orbe_k:-$ORBE_CLAVE}
unset _orbe_s _orbe_k
