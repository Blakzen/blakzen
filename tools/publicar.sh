#!/usr/bin/env bash
# Prepara en publicar/ lo que se sube al servidor de Orbe, firmado con la clave de Orbe:
#   publicar/repo/x86_64/   paquetes .pkg.tar.zst + .sig y la base orbe.db firmada
#   publicar/iso/           la ISO, su .sig y SHA256SUMS (también firmado)
#   publicar/orbe.asc       la clave pública (va en la web y en orbe-keyring)
# No sube nada: eso se hace a mano (rsync/scp) cuando esté decidido el alojamiento.
#   ORBE_CLAVE=<id o correo de la clave GPG> tools/publicar.sh
# Una clave nueva, si aún no existe (sin caducidad, solo para firmar):
#   gpg --quick-gen-key "Orbe OS <firma@DOMINIO>" ed25519 sign never
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
key="${ORBE_CLAVE:?Falta ORBE_CLAVE (id o correo de la clave GPG de firma)}"
gpg --list-secret-keys "$key" >/dev/null 2>&1 || { echo "No encuentro la clave secreta «$key» en gpg" >&2; exit 1; }
out="$root/publicar"
rm -rf "$out"; mkdir -p "$out/repo/x86_64" "$out/iso"

# paquetes y base del repositorio
cp "$root"/repo/*.pkg.tar.zst "$out/repo/x86_64/"
for p in "$out"/repo/x86_64/*.pkg.tar.zst; do
    gpg --batch --yes -u "$key" --detach-sign --no-armor "$p"
done
# repo-add no está en todas partes: se usa el contenedor de Arch, con la clave importada solo ahí
gpg --batch --export-secret-keys "$key" > "$out/.k" && chmod 600 "$out/.k"
trap 'shred -u "$out/.k" 2>/dev/null || rm -f "$out/.k"' EXIT
docker run --rm -v "$out:/out" archlinux:latest bash -c '
    set -e
    gpg --batch --import /out/.k 2>/dev/null
    cd /out/repo/x86_64
    repo-add -q -s -k "'"$key"'" orbe.db.tar.gz *.pkg.tar.zst
    chown -R '"$(id -u):$(id -g)"' /out/repo'
rm -f "$out"/repo/x86_64/*.old*

# ISO
iso=$(ls -t "$root"/out/*.iso 2>/dev/null | head -1 || true)
if [[ -n "$iso" ]]; then
    cp "$iso" "$out/iso/"
    ( cd "$out/iso" && sha256sum *.iso > SHA256SUMS )
    for f in "$out"/iso/*.iso "$out/iso/SHA256SUMS"; do gpg --batch --yes -u "$key" --detach-sign "$f"; done
else
    echo "aviso: no hay ISO en out/ (./build.sh): solo se prepara el repositorio" >&2
fi

gpg --armor --export "$key" > "$out/orbe.asc"
gpg --with-colons --fingerprint "$key" | awk -F: '/^fpr/ {print $10; exit}' > "$out/huella.txt"
echo "Listo en $out (huella $(cat "$out/huella.txt"))"
ls -lhR "$out" | grep -v '^total'
