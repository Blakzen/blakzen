#!/usr/bin/env bash
# Captura el arranque fotograma a fotograma y monta una hoja de contactos.
# Uso: tools/arranque.sh <nombre> [opciones de vm.py start, p. ej. --uefi --2d]
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"; name="$1"; shift
dir="$root/.cache/vm/boot-$name"; rm -rf "$dir"; mkdir -p "$dir"
("$root/tools/vm.py" start "$@" > "$dir/start.log" 2>&1 &)
sleep 1
for i in $(seq -w 1 42); do "$root/tools/vm.py" dump "$dir/f$i.png" >/dev/null 2>&1; sleep 0.25; done
sleep 2; cat "$dir/start.log"
python3 - "$dir" <<'PY'
import glob, sys
from PIL import Image
d = sys.argv[1]; fs = sorted(glob.glob(d + "/f*.png"))
sheet = Image.new("RGB", (320 * 7, 200 * 6), (70, 0, 0))
for i, f in enumerate(fs[:42]):
    try: sheet.paste(Image.open(f).convert("RGB").resize((320, 200)), ((i % 7) * 320, (i // 7) * 200))
    except Exception as e: print(f, e)
sheet.save(d + "/sheet.png"); print(len(fs), "fotogramas ->", d + "/sheet.png")
PY
