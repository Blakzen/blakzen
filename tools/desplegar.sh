#!/usr/bin/env bash
# Publica lo que hay en repo/ para que los equipos instalados lo reciban por Ajustes → Actualizaciones:
# firma (tools/publicar.sh, pide la frase de paso de la clave de Blakzen), lo copia a la copia local de
# Blakzen/repo (lo que sirve dl.blakzen.com), hace commit y lo sube.
#   tools/desplegar.sh "qué trae esta versión"
#   BLAKZEN_REPO_DIR=/otra/ruta tools/desplegar.sh "…"     (por defecto, ../repo o ../62_Repo)
# Antes: tools/build-repo.sh blakzen-desktop (o ./build.sh) para dejar el paquete nuevo en repo/.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
msg="${1:?Di en una frase qué trae esta versión}"
# publicar el escritorio no actualiza Arch (Firefox, kernel, systemd…): avisa si la fecha está vieja,
# sin bloquear
"$root/tools/revisar-arch.sh" || true
echo
dest="${BLAKZEN_REPO_DIR:-$root/../repo}"
[ -n "${BLAKZEN_REPO_DIR:-}" ] || [ -d "$dest/.git" ] || dest="$root/../62_Repo"
[[ -d "$dest/.git" && -d "$dest/repo/x86_64" ]] || { echo "No encuentro la copia de Blakzen/repo en $dest" >&2; exit 1; }
[[ -z "$(git -C "$dest" status --porcelain)" ]] || { echo "$dest tiene cambios sin guardar: revísalo antes" >&2; exit 1; }
pkg=$(ls "$root"/repo/blakzen-desktop-[0-9]*.pkg.tar.zst 2>/dev/null | head -1)
[[ -n "$pkg" ]] || { echo "No hay blakzen-desktop en repo/ (tools/build-repo.sh blakzen-desktop)" >&2; exit 1; }
ver=$(basename "$pkg" | sed -E 's/^blakzen-desktop-(.*)-[0-9]+-any\.pkg\.tar\.zst$/\1/')

git -C "$dest" pull --ff-only
"$root/tools/publicar.sh"

# todo firmado o nada: una base sin firma dejaría a los equipos sin poder actualizar
for f in "$root"/publicar/repo/x86_64/*.pkg.tar.zst "$root"/publicar/repo/x86_64/blakzen.db.tar.gz "$root"/publicar/repo/x86_64/blakzen.files.tar.gz; do
    gpg --verify "$f.sig" "$f" >/dev/null 2>&1 || { echo "Firma no válida: $f" >&2; exit 1; }
done

# sin enlaces (cp -L): el servidor publica los archivos tal cual
rm -f "$dest"/repo/x86_64/*
cp -L "$root"/publicar/repo/x86_64/* "$dest/repo/x86_64/"
cp "$root/publicar/blakzen.asc" "$dest/blakzen.asc"
git -C "$dest" add -A repo blakzen.asc
git -C "$dest" commit -q -m "blakzen-desktop $ver: $msg"
git -C "$dest" push
echo "Subido blakzen-desktop $ver. En un par de minutos: Ajustes → Actualizaciones → Buscar."
echo "Comprobar: curl -sI $(. "$root/tools/distribucion.sh"; echo "$BLAKZEN_SERVIDOR")/repo/x86_64/$(basename "$pkg") | head -1"
