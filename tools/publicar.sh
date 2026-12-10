#!/usr/bin/env bash
# Prepara en publicar/ lo que se sube al servidor de Blakzen, firmado con la clave de Blakzen:
#   publicar/repo/x86_64/   paquetes .pkg.tar.zst + .sig y la base blakzen.db firmada
#   publicar/iso/           la ISO, su .sig y SHA256SUMS (también firmado)
#   publicar/blakzen.asc       la clave pública (va en la web y en blakzen-keyring)
# No sube nada: eso se hace a mano (rsync/scp) cuando esté decidido el alojamiento.
#   tools/publicar.sh        (clave y servidor de distribucion.conf; la clave, con tools/crear-clave.sh)
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/tools/distribucion.sh"
key="${BLAKZEN_CLAVE:?Falta BLAKZEN_CLAVE en distribucion.conf (créala con tools/crear-clave.sh)}"
gpg --list-secret-keys "$key" >/dev/null 2>&1 || { echo "No encuentro la clave secreta «$key» en gpg" >&2; exit 1; }
# blakzen-keyring tiene que llevar esta misma clave: si no, los sistemas instalados rechazarían todo
fpr=$(gpg --with-colons --fingerprint "$key" | awk -F: '/^fpr/ {print $10; exit}')
asc="$root/packages/blakzen-keyring/blakzen.asc"
[[ -f "$asc" ]] && gpg --with-colons --import-options show-only --import "$asc" 2>/dev/null |
    awk -F: -v f="$fpr" '$1 == "fpr" && $10 == f {ok = 1} END {exit !ok}' ||
    { echo "packages/blakzen-keyring/blakzen.asc no es la clave $fpr: no publico" >&2; exit 1; }
ls "$root"/repo/blakzen-keyring-[0-9]*.pkg.tar.zst >/dev/null 2>&1 ||
    { echo "Falta blakzen-keyring en repo/ (tools/build-repo.sh blakzen-keyring)" >&2; exit 1; }
[[ -n "$BLAKZEN_SERVIDOR" ]] || echo "aviso: BLAKZEN_SERVIDOR vacío en distribucion.conf: el blakzen-keyring de repo/ no lleva servidor" >&2
out="$root/publicar"
rm -rf "$out"; mkdir -p "$out/repo/x86_64" "$out/iso"

# paquetes y base del repositorio
cp "$root"/repo/*.pkg.tar.zst "$out/repo/x86_64/"
for p in "$out"/repo/x86_64/*.pkg.tar.zst; do
    gpg --batch --yes -u "$key" --detach-sign --no-armor "$p"
done
# repo-add no está en todas partes: se usa el contenedor de Arch, pero sin la clave. La base se firma
# aquí, como los paquetes, para que la parte secreta no salga del llavero y gpg pueda pedir la frase de paso
docker run --rm -v "$out:/out" archlinux:latest bash -c '
    set -e
    cd /out/repo/x86_64
    repo-add -q blakzen.db.tar.gz *.pkg.tar.zst
    chown -R '"$(id -u):$(id -g)"' /out/repo'
rm -f "$out"/repo/x86_64/*.old*
for db in blakzen.db blakzen.files; do
    gpg --batch --yes -u "$key" --detach-sign --no-armor "$out/repo/x86_64/$db.tar.gz"
    ln -sf "$db.tar.gz.sig" "$out/repo/x86_64/$db.sig"
done

# ISO
iso=$(ls -t "$root"/out/*.iso 2>/dev/null | head -1 || true)
if [[ -n "$iso" ]]; then
    cp "$iso" "$out/iso/"
    ( cd "$out/iso" && sha256sum *.iso > SHA256SUMS )
    for f in "$out"/iso/*.iso "$out/iso/SHA256SUMS"; do gpg --batch --yes -u "$key" --detach-sign "$f"; done
else
    echo "aviso: no hay ISO en out/ (./build.sh): solo se prepara el repositorio" >&2
fi

gpg --armor --export "$key" > "$out/blakzen.asc"
gpg --with-colons --fingerprint "$key" | awk -F: '/^fpr/ {print $10; exit}' > "$out/huella.txt"
echo "Listo en $out (huella $(cat "$out/huella.txt"))"
ls -lhR "$out" | grep -v '^total'
