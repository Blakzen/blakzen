#!/usr/bin/env python3
"""Logo de Blakzen: genera la hoja de conceptos y los archivos finales (PNG de arranque y SVG del shell).

  tools/gen_logo.py conceptos   -> capturas/logo-conceptos.png
  tools/gen_logo.py aplicar C   -> escribe el concepto elegido en el tema de arranque, el shell y el
                                   icono del sistema (blakzen-logo en hicolor). El elegido es C, Órbita.
"""
import math, os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INK, BG = (233, 235, 241), (7, 8, 11)
TILT = math.radians(23.4)  # inclinación del eje terrestre
SS = 8


def circle(n, cx, cy, r):
    m = Image.new("L", (n, n), 0)
    k = n / 100
    ImageDraw.Draw(m).ellipse(((cx - r) * k, (cy - r) * k, (cx + r) * k, (cy + r) * k), fill=255)
    return m


def horizonte(n):
    """Un globo que asoma tras un horizonte curvo: el mundo sobre los hombros de Atlas."""
    disc = circle(n, 50, 50, 50)
    d, r, gap = 96, 80, 7.5
    cx, cy = 50 + d * math.sin(TILT), 50 + d * math.cos(TILT)
    upper = ImageChops.subtract(disc, circle(n, cx, cy, r + gap))
    lower = ImageChops.multiply(disc, circle(n, cx, cy, r))
    return ImageChops.add(upper, lower)


def eclipse(n):
    """La O de Blakzen como un anillo excéntrico: una esfera iluminada de lado, o un eclipse."""
    off = 11
    hole = circle(n, 50 + off * math.cos(TILT), 50 - off * math.sin(TILT) * 2.2, 30)
    return ImageChops.subtract(circle(n, 50, 50, 50), hole)


def orbita(n):
    """Un anillo abierto con un cuerpo en órbita: la O y, a la vez, un sistema."""
    ring = ImageChops.subtract(circle(n, 50, 50, 50), circle(n, 50, 50, 33))
    a = math.radians(-38)
    px, py = 50 + 41.5 * math.cos(a), 50 + 41.5 * math.sin(a)
    ring = ImageChops.subtract(ring, circle(n, px, py, 17.5))   # hueco en el anillo
    return ImageChops.add(ring, circle(n, px, py, 11))           # el cuerpo que orbita


def amanecer(n):
    """La O como anillo, con una esfera que asoma tras un horizonte inclinado en su interior."""
    ring = ImageChops.subtract(circle(n, 50, 50, 50), circle(n, 50, 50, 37))
    inner = circle(n, 50, 50, 29.5)
    d, r = 78, 70
    cx, cy = 50 + d * math.sin(TILT), 50 + d * math.cos(TILT)
    return ImageChops.add(ring, ImageChops.subtract(inner, circle(n, cx, cy, r)))


CONCEPTS = {"A": ("Horizonte", horizonte), "B": ("Eclipse", eclipse),
            "C": ("Órbita", orbita), "D": ("Amanecer", amanecer)}


def render(fn, size, ink=INK):
    mask = fn(size * SS).resize((size, size), Image.LANCZOS)
    im = Image.new("RGBA", (size, size), ink + (0,))
    im.putalpha(mask)
    return im


def font(size, bold=False):
    for name in ("Inter-SemiBold.ttf" if bold else "Inter-Regular.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def conceptos():
    W, H = 1840, 620
    sheet = Image.new("RGB", (W, H), BG)
    dr = ImageDraw.Draw(sheet)
    for i, (key, (name, fn)) in enumerate(CONCEPTS.items()):
        x = 230 + i * 460
        big = render(fn, 240)
        sheet.paste(big, (x - 120, 90), big)
        dr.text((x, 380), f"{key} · {name}", fill=INK, font=font(26, True), anchor="mm")
        # tamaños reales: barra (20 px), icono de app sobre claro y con el acento
        small = render(fn, 20)
        sheet.paste(small, (x - 150, 450), small)
        dr.text((x - 120, 460), "blakzen", fill=INK, font=font(17, True), anchor="lm")
        dr.rounded_rectangle((x - 30, 430, x + 30, 490), 14, fill=(240, 241, 245))
        dark = render(fn, 40, BG)
        sheet.paste(dark, (x - 20, 440), dark)
        mint = render(fn, 56, (124, 245, 200))
        sheet.paste(mint, (x + 80, 432), mint)
    out = os.path.join(ROOT, "capturas", "logo-conceptos.png")
    sheet.save(out)
    print(out)


def svg_path(fn, n=1024):
    """Traza el contorno de la máscara como polígonos SVG (suficiente para iconos de hasta ~200 px)."""
    import numpy as np
    raise SystemExit("svg: usar aplicar()")


def aplicar(key):
    name, fn = CONCEPTS[key]
    theme = os.path.join(ROOT, "iso/airootfs/usr/share/plymouth/themes/blakzen")
    render(fn, 120).save(os.path.join(theme, "logo.png"))
    icons = os.path.join(ROOT, "shell/icons")
    render(fn, 96).save(os.path.join(icons, "logo.png"))  # blanco: el shell lo tiñe con el acento
    render(fn, 512).save(os.path.join(ROOT, "capturas", "logo.png"))
    # logo del sistema (LOGO=blakzen-logo en os-release): menta, visible sobre claro y oscuro
    for size in (16, 24, 32, 48, 64, 128, 256):
        d = os.path.join(ROOT, f"iso/airootfs/usr/share/icons/hicolor/{size}x{size}/apps")
        os.makedirs(d, exist_ok=True)
        render(fn, size, (124, 245, 200)).save(os.path.join(d, "blakzen-logo.png"))
    print("aplicado:", key, name)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "aplicar":
        aplicar(sys.argv[2])
    else:
        conceptos()
