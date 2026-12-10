#!/usr/bin/env bash
# Crea la clave GPG con la que se firma Orbe (paquetes, base del repositorio e ISOs), una sola vez.
#   tools/crear-clave.sh "Orbe OS <firma@DOMINIO>"
# Deja la parte pública en packages/orbe-keyring/orbe.asc (va en el paquete orbe-keyring, que es
# lo que hace que pacman confíe en el repositorio) y su huella en distribucion.conf (ORBE_CLAVE).
# La parte secreta se queda en tu llavero de gpg: haz una copia fuera del equipo (ver al final).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
uid="${1:?Uso: tools/crear-clave.sh \"Orbe OS <firma@DOMINIO>\"}"
[[ -z "$ORBE_CLAVE" ]] || { echo "Ya hay una clave en distribucion.conf ($ORBE_CLAVE). Cambiarla deja sin actualizaciones a los sistemas instalados hasta que reciban un orbe-keyring nuevo firmado con la anterior." >&2; exit 1; }

# ed25519, solo para firmar y sin caducidad; gpg pide una frase de paso (pinentry)
gpg --quick-gen-key "$uid" ed25519 sign never
fpr=$(gpg --with-colons --list-secret-keys "$uid" | awk -F: '/^sec/ {s=1} /^fpr/ && s {print $10; exit}')
[[ -n "$fpr" ]] || { echo "No encuentro la clave recién creada" >&2; exit 1; }

gpg --armor --export "$fpr" > "$root/packages/orbe-keyring/orbe.asc"
sed -i "s/^ORBE_CLAVE=.*/ORBE_CLAVE=\"$fpr\"/" "$root/distribucion.conf"
cat <<FIN

Clave creada: $fpr
  · pública  → packages/orbe-keyring/orbe.asc (súbela al repositorio git)
  · huella   → distribucion.conf
Copia de la parte secreta, fuera de este equipo (USB cifrado, gestor de contraseñas…):
  gpg --armor --export-secret-keys $fpr > orbe-secreta.asc
Y un certificado de revocación por si se pierde o se filtra:
  gpg --gen-revoke $fpr > orbe-revocacion.asc
FIN
