#!/usr/bin/env python3
"""Descarga las fotos de naturaleza de los fondos de Blakzen desde Wikimedia Commons, las recorta a
16:10 (3840×2400), hace sus miniaturas y escribe los créditos:

    iso/airootfs/usr/share/backgrounds/blakzen/naturaleza/<clave>.jpg  y  <clave>.thumb.jpg
    iso/airootfs/usr/share/backgrounds/blakzen/naturaleza/CREDITOS.txt

Solo fotos con licencia que permite redistribuirlas (dominio público, CC0, CC BY, CC BY-SA); el
script comprueba la licencia en Commons antes de bajarlas. Al añadir o quitar fotos aquí hay que
tocar también la lista «nature» de etc/xdg/quickshell/blakzen/Fondos.qml (el script la imprime).

Necesita pillow; sin él en el sistema:  tools/gen_wallpapers.sh --naturaleza
"""
import io
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from PIL import Image, ImageOps

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "iso/airootfs/usr/share/backgrounds/blakzen/naturaleza")
W, H = 3840, 2400
UA = {"User-Agent": "BlakzenWallpapers/1.0 (fondos de un sistema libre)"}
# autores cuyo campo en Commons no es solo un nombre (avisos, correos…): se cita el nombre
AUTORES = {"montes-5": "Timothy A. Gonsalves"}
LICENSES = re.compile(r"^(CC0|Public domain|PD\b|CC BY(-SA)? (2\.0|2\.5|3\.0|4\.0))", re.I)

# sección → [(clave, nombre, archivo en Commons, encuadre vertical 0 arriba … 1 abajo)]
FOTOS = [
    ("Montañas", [
        ("montes-1", "Lago Louise", "File:1 lake louise pano 2019.jpg", 0.5),
        ("montes-2", "Lago Mystery", "File:Lake Mystery, Canterbury, New Zealand 05.jpg", 0.5),
        ("montes-3", "Watzmann", "File:Watzmann mit Schönfeldspitze.jpg", 0.5),
        ("montes-4", "Flatirons", "File:Flatirons Sunrise.jpg", 0.5),
        ("montes-5", "Rainier", "File:Rainier Aerial West Close Washington Mar23 R16 07149.jpg", 0.45),
    ]),
    ("Mar y costa", [
        ("mar-1", "Atardecer", "File:Sunset on the Aresquiers beach.jpg", 0.5),
        ("mar-2", "Cayo Coco", "File:Cuba - Cayo Coco.jpg", 0.5),
        ("mar-3", "Báltico", "File:Plaza Pustkowo 1.jpg", 0.5),
        ("mar-4", "Doce Apóstoles", "File:Princetown (AU), Port Campbell National Park, Twelve Apostles -- 2019 -- 0930.jpg", 0.5),
        ("mar-5", "Second Beach", "File:Second Beach Olympic June 2018 008.jpg", 0.5),
    ]),
    ("Bosques y lagos", [
        ("bosque-1", "Hallasan", "File:Wooden staircase steps in the forest of Hallasan Park Eorimok Trail at dusk on Jeju Island in South Korea.jpg", 0.5),
        ("bosque-2", "Montriond", "File:Lac de Montriond 06.jpg", 0.5),
        ("bosque-3", "Tahoe", "File:Lake Tahoe at morning - 7-2023.jpg", 0.5),
        ("bosque-4", "Niebla", "File:Hommikune udu Kakerdaja rabas.jpg", 0.5),
        ("bosque-5", "Almsee", "File:Almsee Nordbucht-4224.jpg", 0.5),
    ]),
    ("Cielos", [
        ("cielo-1", "Lofoten", "File:Lofoten, Norway (Unsplash).jpg", 0.4),
        ("cielo-2", "Mývatn", "File:039 Northern lights over Mývatn (Iceland) Photo by Giles Laurent.jpg", 0.5),
        ("cielo-3", "Øksfjorden", "File:Low sunlight at Øksfjorden in Loppa, Troms og Finnmark, Norway, 2022 August.jpg", 0.5),
        ("cielo-4", "Sobre las nubes", "File:Guía de Isora (Tenerife, Spain), Mirador de Chio -- 2026 -- 5466.jpg", 0.5),
        ("cielo-5", "Cirros", "File:Cirrus front over Austnesfjorden, Austvågøya, Lofoten, Norway, 2015 April.jpg", 0.5),
    ]),
]


def get(url):
    for k in range(8):
        try:
            time.sleep(1.0)
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as f:
                return f.read()
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            time.sleep(10 * (k + 1))
    raise SystemExit("Commons no responde (429)")


def info(title):
    q = urllib.parse.urlencode(dict(action="query", titles=title, prop="imageinfo", iiprop="url|size|extmetadata",
                                    iiurlwidth=W, format="json", formatversion="2"))
    p = json.loads(get("https://commons.wikimedia.org/w/api.php?" + q))["query"]["pages"][0]
    ii = p["imageinfo"][0]
    m = ii["extmetadata"]
    clean = lambda v: re.sub(r"\s+", " ", re.sub("<[^>]+>", "", v)).strip()  # noqa: E731
    return dict(url=ii.get("thumburl") or ii["url"], page=ii["descriptionurl"],
                license=m.get("LicenseShortName", {}).get("value", ""),
                artist=clean(m.get("Artist", {}).get("value", "desconocido")),
                credit=clean(m.get("Credit", {}).get("value", "")))


def fit(im, focus):
    """Recorta a 16:10 manteniendo el centro horizontal y el encuadre vertical pedido."""
    im = ImageOps.exif_transpose(im).convert("RGB")
    w, h = im.size
    if w / h > W / H:
        nw = int(h * W / H)
        im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    else:
        nh = int(w * H / W)
        top = int((h - nh) * focus)
        im = im.crop((0, top, w, top + nh))
    return im.resize((W, H), Image.LANCZOS) if im.size[0] > W else im


def main():
    os.makedirs(OUT, exist_ok=True)
    credits = ["Fotos de naturaleza de los fondos de Blakzen, de Wikimedia Commons.",
               "Recortadas a 16:10; por lo demás, sin cambios. Cada una conserva su licencia.", ""]
    qml, js = [], {}
    for section, items in FOTOS:
        qml.append('        ["%s", [%s]],' % (section, ", ".join('["%s", "%s"]' % (k, n) for k, n, _t, _f in items)))
        credits.append("── " + section)
        for key, name, title, focus in items:
            i = info(title)
            if not LICENSES.match(i["license"]):
                raise SystemExit("%s: licencia «%s» no permitida" % (title, i["license"]))
            path = os.path.join(OUT, key + ".jpg")
            if not os.path.exists(path):
                im = fit(Image.open(io.BytesIO(get(i["url"]))), focus)
                im.save(path, quality=86, optimize=True, progressive=True)
                im.resize((480, 300), Image.LANCZOS).save(os.path.join(OUT, key + ".thumb.jpg"), quality=86)
                print(path, os.path.getsize(path) // 1024, "KB")
            autor = AUTORES.get(key, i["artist"])
            credits += ["%s (%s.jpg)" % (name, key), "  Autor: " + autor, "  Licencia: " + i["license"],
                        "  Original: " + i["page"], ""]
            js[key] = dict(nombre=name, autor=autor, licencia=i["license"], original=i["page"])
    with open(os.path.join(OUT, "CREDITOS.txt"), "w") as f:
        f.write("\n".join(credits))
    # lo mismo para Ajustes → Apariencia, que enseña el crédito de la foto elegida
    with open(os.path.join(OUT, "creditos.json"), "w") as f:
        json.dump(js, f, ensure_ascii=False, indent=1)
    print("\nPara Fondos.qml:\n" + "\n".join(qml))


if __name__ == "__main__":
    sys.exit(main())
