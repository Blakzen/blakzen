#!/usr/bin/env python3
"""Genera las imágenes de la pantalla de arranque: el anillo del logo llenándose, fotograma a fotograma.

Geometría del logo «Órbita» (tools/gen_logo.py), en una caja de 100 unidades: anillo de radio 33 a 50,
con un mordisco de radio 17.5 a -38° (sentido horario desde las 3) y el punto de radio 11 en su centro.
La carga crece en sentido horario desde el hueco; el último fotograma es el logo sin el punto, que va
en su propia imagen (orbit.png) para que la pantalla de carga lo haga latir.

El greeter (greeter.qml) repite esta geometría para continuar la animación donde la deja Plymouth.
"""
import math, os
from PIL import Image, ImageChops, ImageDraw

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "iso/airootfs/usr/share/plymouth/themes/blakzen")
INK = (233, 235, 241)
SIZE = 120          # como logo.png
FRAMES = 100        # ring-0.png … ring-100.png
TRACK_ALPHA = 30    # anillo apagado, ~12 %
SS = 8              # supermuestreo para bordes suaves

GAP = -38           # ángulo del hueco y del punto
MID, HALF = 41.5, 8.5   # radio medio y medio grosor del anillo


def circle(n, cx, cy, r):
    m = Image.new("L", (n, n), 0)
    k = n / 100
    ImageDraw.Draw(m).ellipse(((cx - r) * k, (cy - r) * k, (cx + r) * k, (cy + r) * k), fill=255)
    return m


def at(a, r=MID):
    a = math.radians(a)
    return 50 + r * math.cos(a), 50 + r * math.sin(a)


def bite(n):
    return circle(n, *at(GAP), 17.5)


def ring(n):
    return ImageChops.subtract(ImageChops.subtract(circle(n, 50, 50, 50), circle(n, 50, 50, 33)), bite(n))


def progress(n, p):
    """El anillo hasta la fracción p, desde el hueco y en sentido horario, con la punta redondeada."""
    if p <= 0:
        return Image.new("L", (n, n), 0)
    if p >= 1:
        return ring(n)
    wedge = Image.new("L", (n, n), 0)
    ImageDraw.Draw(wedge).pieslice((0, 0, n - 1, n - 1), GAP, GAP + 360 * p, fill=255)
    m = ImageChops.multiply(ring(n), wedge)
    m = ImageChops.add(m, circle(n, *at(GAP + 360 * p), HALF))
    return ImageChops.subtract(m, bite(n))


def save(mask, name, alpha=255):
    mask = mask.resize((SIZE, SIZE), Image.LANCZOS)
    if alpha != 255:
        mask = mask.point(lambda v: v * alpha // 255)
    im = Image.new("RGBA", (SIZE, SIZE), INK + (0,))
    im.putalpha(mask)
    im.save(os.path.join(out, name), optimize=True)


n = SIZE * SS
save(ring(n), "track.png", TRACK_ALPHA)
save(circle(n, *at(GAP), 11), "orbit.png")
for i in range(FRAMES + 1):
    save(progress(n, i / FRAMES), f"ring-{i}.png")
