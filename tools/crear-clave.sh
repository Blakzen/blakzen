#!/usr/bin/env bash
# Crea la clave GPG con la que se firma Blakzen (paquetes, base del repositorio e ISOs), una sola vez.
#   tools/crear-clave.sh "Blakzen OS <signing@blakzen.com>"
# Deja la parte pública en packages/blakzen-keyring/blakzen.asc (va en el paquete blakzen-keyring, que es
# lo que hace que pacman confíe en el repositorio) y su huella en distribucion.conf (BLAKZEN_CLAVE).
# La parte secreta se queda en tu llavero de gpg: haz una copia fuera del equipo (ver al final).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
uid="${1:?Uso: tools/crear-clave.sh \"Blakzen OS <signing@blakzen.com>\"}"
[[ -z "$BLAKZEN_CLAVE" ]] || { echo "Ya hay una clave en distribucion.conf ($BLAKZEN_CLAVE). Cambiarla deja sin actualizaciones a los sistemas instalados hasta que reciban un blakzen-keyring nuevo firmado con la anterior." >&2; exit 1; }

# ed25519, solo para firmar y sin caducidad; gpg pide una frase de paso (pinentry)
gpg --quick-gen-key "$uid" ed25519 sign never
fpr=$(gpg --with-colons --list-secret-keys "$uid" | awk -F: '/^sec/ {s=1} /^fpr/ && s {print $10; exit}')
[[ -n "$fpr" ]] || { echo "No encuentro la clave recién creada" >&2; exit 1; }

gpg --armor --export "$fpr" > "$root/packages/blakzen-keyring/blakzen.asc"
sed -i "s/^BLAKZEN_CLAVE=.*/BLAKZEN_CLAVE=\"$fpr\"/" "$root/distribucion.conf"
cat <<FIN

Clave creada: $fpr
  · pública  → packages/blakzen-keyring/blakzen.asc (súbela al repositorio git)
  · huella   → distribucion.conf
Copia de la parte secreta, fuera de este equipo (USB cifrado, gestor de contraseñas…):
  gpg --armor --export-secret-keys $fpr > blakzen-secreta.asc
Y un certificado de revocación por si se pierde o se filtra:
  gpg --gen-revoke $fpr > blakzen-revocacion.asc
FIN
