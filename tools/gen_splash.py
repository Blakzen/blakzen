#!/usr/bin/env python3
"""Genera las imágenes de la pantalla de arranque (logo y barra) a partir del diseño."""
import os
from PIL import Image, ImageDraw

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "iso/airootfs/usr/share/plymouth/themes/blakzen")
INK = (233, 235, 241)
S = 8  # supermuestreo para bordes suaves


def logo(size=112):
    n = size * S
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    m, w = n * 0.08, n * 0.075
    d.ellipse((m, m, n - m, n - m), outline=INK + (255,), width=round(w))
    d.pieslice((m, m, n - m, n - m), -90, 90, fill=INK + (255,))
    return im.resize((size, size), Image.LANCZOS)


def pill(width, height, alpha):
    im = Image.new("RGBA", (width * S, height * S), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((0, 0, width * S - 1, height * S - 1),
                                         radius=height * S // 2, fill=INK + (alpha,))
    return im.resize((width, height), Image.LANCZOS)


logo().save(os.path.join(out, "logo.png"))
pill(220, 5, 46).save(os.path.join(out, "track.png"))
pill(220, 5, 255).save(os.path.join(out, "fill.png"))
