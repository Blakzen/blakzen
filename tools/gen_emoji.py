#!/usr/bin/env python3
"""Genera shell/emoji.json para el selector de emojis del lanzador (Super + .).

Datos de Unicode (licencia Unicode-3.0): la lista y el orden salen de emoji-test.txt y los nombres y
palabras clave en español, de las anotaciones de CLDR. Sin variantes de tono de piel.

    tools/gen_emoji.py emoji-test.txt es.xml es-derived.xml
"""
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "iso/airootfs/etc/xdg/quickshell/blakzen/emoji.json")

# grupos de emoji-test.txt → nombre en español
GROUPS = {
    "Smileys & Emotion": "Caras", "People & Body": "Personas", "Animals & Nature": "Naturaleza",
    "Food & Drink": "Comida", "Travel & Places": "Viajes", "Activities": "Actividades",
    "Objects": "Objetos", "Symbols": "Símbolos", "Flags": "Banderas",
}
SKIN = re.compile("[\U0001F3FB-\U0001F3FF]")


def annotations(paths):
    names, words = {}, {}
    for p in paths:
        for a in ET.parse(p).getroot().iter("annotation"):
            cp, text = a.get("cp"), (a.text or "").strip()
            if not cp or not text:
                continue
            if a.get("type") == "tts":
                names.setdefault(cp, text)
            else:
                words.setdefault(cp, text.replace(" | ", " "))
    return names, words


def main(test, *xmls):
    names, words = annotations(xmls)
    out, group = [], None
    for line in open(test, encoding="utf-8"):
        if line.startswith("# group:"):
            group = GROUPS.get(line.split(":", 1)[1].strip())
            continue
        if "; fully-qualified" not in line or group is None:
            continue
        e = line.split("#", 1)[1].split()[0]
        if SKIN.search(e):
            continue
        key = e.replace("️", "")
        name = names.get(e) or names.get(key)
        if not name:
            continue
        out.append([e, name, words.get(e) or words.get(key) or "", group])
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print(OUT, len(out), "emojis", os.path.getsize(OUT) // 1024, "KB")


if __name__ == "__main__":
    main(*sys.argv[1:])
