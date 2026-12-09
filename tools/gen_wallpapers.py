#!/usr/bin/env python3
"""Genera los fondos de Orbe (variante oscura y clara de cada uno) en
iso/airootfs/usr/share/backgrounds/orbe/<nombre>-<dark|light>.jpg y su miniatura .thumb.jpg.

Necesita numpy y pillow; sin ellos en el sistema:  tools/gen_wallpapers.sh
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "iso/airootfs/usr/share/backgrounds/orbe")
W, H = 2880, 1800
rng = np.random.default_rng(7)


# ── utilidades ────────────────────────────────────────────
def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


Y, X = np.mgrid[0:H, 0:W].astype(np.float32)
U, V = X / W, Y / H                      # 0…1
A = W / H


def vgrad(top, bottom, curve=1.0):
    t = (V ** curve)[..., None]
    return hexc(top) * (1 - t) + hexc(bottom) * t


def glow(img, cx, cy, rx, ry, color, a, power=2.0):
    d = ((U - cx) / rx) ** 2 + ((V - cy) / ry) ** 2
    k = (np.clip(1 - d, 0, 1) ** power * a)[..., None]
    return img * (1 - k) + hexc(color) * k


def add(img, color, k):
    return img + hexc(color) * k[..., None]


def blend(img, color, k):
    k = np.clip(k, 0, 1)[..., None]
    return img * (1 - k) + hexc(color) * k


def noise(scale, seed, octaves=5, persistence=0.5):
    """Ruido fractal suave (suma de rejillas aleatorias ampliadas con bicúbica)."""
    r = np.random.default_rng(seed)
    total = np.zeros((H, W), np.float32)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        gw = max(2, int(scale * A * 2 ** o)) + 3
        gh = max(2, int(scale * 2 ** o)) + 3
        g = r.random((gh, gw)).astype(np.float32)
        im = Image.fromarray(g, mode="F").resize((W + W // (gw - 3), H + H // (gh - 3)), Image.BICUBIC)
        total += np.clip(np.asarray(im)[:H, :W], 0, 1) * amp
        norm += amp
        amp *= persistence
    return total / norm


def stars(img, n, color, maxa, seed):
    r = np.random.default_rng(seed)
    xs = r.integers(0, W, n)
    ys = r.integers(0, int(H * 0.8), n)
    a = r.random(n) ** 3 * maxa
    big = r.random(n) > 0.93
    c = hexc(color)
    for x, y, al, b in zip(xs, ys, a, big):
        rad = 2 if b else 1
        y0, y1, x0, x1 = max(0, y - rad), min(H, y + rad + 1), max(0, x - rad), min(W, x + rad + 1)
        yy, xx = np.mgrid[y0:y1, x0:x1]
        k = np.clip(1 - np.hypot(yy - y, xx - x) / (rad + 0.6), 0, 1) * (al * (1.6 if b else 1))
        img[y0:y1, x0:x1] = img[y0:y1, x0:x1] * (1 - k[..., None]) + c * k[..., None]
    return img


def save(img, name, mode):
    img = np.clip(img + (rng.random(img.shape, dtype=np.float32) - 0.5) / 255 * 1.5, 0, 1)  # sin bandas
    im = Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGB")
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, f"{name}-{mode}.jpg")
    im.save(path, quality=90, optimize=True, progressive=True)
    im.resize((384, 240), Image.LANCZOS).save(os.path.join(OUT, f"{name}-{mode}.thumb.jpg"), quality=88)
    print(path, os.path.getsize(path) // 1024, "KB")


# ── fondos ────────────────────────────────────────────────
def orbita(mode):
    """Un planeta enorme al fondo, con la atmósfera encendida en el borde."""
    dark = mode == "dark"
    img = vgrad("#05060a", "#0a0f16") if dark else vgrad("#dfe6f0", "#f4f1ec")
    img = glow(img, 0.15, 0.05, 0.6, 0.55, "#3b4cc0" if dark else "#a9b8ff", 0.35 if dark else 0.35)
    img = glow(img, 0.85, 0.25, 0.5, 0.45, "#5b2a86" if dark else "#f2c6de", 0.22 if dark else 0.3)
    if dark:
        img = stars(img, 900, "#dfe8ff", 0.9, 3)
    cx, cy, R = 0.5 * A, 2.25, 1.62               # en unidades de altura
    px, py = U * A, V
    d = np.hypot(px - cx, py - cy) - R             # <0 dentro del planeta
    rim = np.exp(-np.abs(d) / 0.012)
    halo = np.exp(-np.maximum(d, 0) / 0.09) * (d > 0)
    halo2 = np.exp(-np.maximum(d, 0) / 0.35) * (d > 0)
    img = add(img, "#2fe0b0", halo2 * 0.10) if dark else blend(img, "#c9efe3", halo2 * 0.5)
    img = add(img, "#7cf5c8", halo * 0.30) if dark else blend(img, "#7fd8bd", halo * 0.45)
    inside = (d < 0).astype(np.float32)
    shade = np.clip(-d / 0.5, 0, 1)
    body = vgrad("#0b1a1c", "#05080b") if dark else vgrad("#9fbdb8", "#d5e0e2")
    body = glow(body, 0.5, 0.62, 0.55, 0.25, "#1d4b48" if dark else "#9fd6c6", 0.5)
    img = img * (1 - inside[..., None]) + body * inside[..., None]
    surf = noise(3, 11, 4)
    img = add(img, "#7cf5c8" if dark else "#2c8f74", inside * (surf - 0.5) * 0.05 * (1 - shade))
    img = add(img, "#c8fff0", rim * 0.85) if dark else blend(img, "#1f9a76", rim * 0.8)
    return img


def aurora(mode):
    """Cortinas de luz que caen sobre un cielo de noche (o de amanecer, en claro)."""
    dark = mode == "dark"
    img = vgrad("#04060c", "#0b0d18", 1.2) if dark else vgrad("#eef1f8", "#e2e8f3")
    if dark:
        img = stars(img, 700, "#e6ecff", 0.7, 5)
    n = noise(1.4, 21, 3)
    for i, (col, off, amp, wid, a) in enumerate([
        ("#3df5b8" if dark else "#3cc9a0", 0.34, 0.10, 0.10, 0.85),
        ("#5a7cff" if dark else "#8da2ff", 0.46, 0.08, 0.13, 0.6),
        ("#b057ff" if dark else "#e39adf", 0.27, 0.07, 0.07, 0.45),
    ]):
        wave = off + amp * np.sin(U * 6.0 + i * 1.7 + n * 2.6) + 0.05 * np.sin(U * 17 + i)
        dy = V - wave
        # cortina: borde inferior nítido, se desvanece hacia arriba
        curtain = np.where(dy < 0, np.exp(dy / wid), np.exp(-dy / 0.012))
        rays = 0.7 + 0.3 * np.clip(noise(9, 60 + i, 2), 0, 1) ** 0.5 * (0.6 + 0.4 * np.sin(U * 70 + n * 25 + i * 3))
        k = curtain * rays * a * (0.35 + 0.65 * n)
        img = add(img, col, k * (0.55 if dark else 0.0)) if dark else blend(img, col, k * 0.5)
    hz = np.exp(-(1 - V) / 0.18)
    img = add(img, "#103a44", hz * 0.5) if dark else blend(img, "#ffffff", hz * 0.6)
    return img


def dunas(mode):
    """Capas de dunas suaves, como un paisaje al atardecer (o al mediodía)."""
    dark = mode == "dark"
    img = vgrad("#0a0b14", "#2a1730", 1.3) if dark else vgrad("#f6efe6", "#f3d9c9")
    img = glow(img, 0.7, 0.42, 0.35, 0.3, "#ff8a5c" if dark else "#ffd6a0", 0.38 if dark else 0.55)
    layers = 6
    for i in range(layers):
        t = i / (layers - 1)
        base = 0.48 + t * 0.42
        n = noise(0.9 + t, 31 + i, 3)
        ridge = base + 0.07 * np.sin(U * (3 + i) * np.pi + i * 1.3) * (1 - t * 0.4) + (n - 0.5) * 0.08
        inside = V > ridge
        if dark:
            top, bot = hexc("#3a2140") * (1 - t) + hexc("#0d0b16") * t, hexc("#1b1226") * (1 - t) + hexc("#07070c") * t
        else:
            top, bot = hexc("#f0c7b4") * (1 - t) + hexc("#c9a7b8") * t, hexc("#e9b9a9") * (1 - t) + hexc("#9a8296") * t
        k = np.clip((V - ridge) / 0.25, 0, 1)[..., None]
        col = top * (1 - k) + bot * k
        edge = np.exp(-np.abs(V - ridge) / 0.004) * 0.25
        img = np.where(inside[..., None], col, img)
        img = add(img, "#ffb48a" if dark else "#ffffff", edge * (1 - t) * inside)
    return img


def nebulosa(mode):
    """Nubes de gas de color, muy suaves."""
    dark = mode == "dark"
    img = vgrad("#05050a", "#080a12") if dark else vgrad("#f4f5f9", "#eceff6")
    n1 = noise(2.2, 41, 6, 0.55)
    n2 = noise(1.6, 42, 6, 0.55)
    mask = np.clip((n1 - 0.42) * 3.2, 0, 1) ** 1.6
    mask2 = np.clip((n2 - 0.45) * 3.0, 0, 1) ** 1.8
    fall = np.exp(-(((U - 0.55) / 0.55) ** 2 + ((V - 0.45) / 0.6) ** 2))
    if dark:
        img = add(img, "#7a3cff", mask * fall * 0.55)
        img = add(img, "#1fd0c0", mask2 * fall * 0.45)
        img = add(img, "#ff6aa8", mask * mask2 * fall * 0.6)
        img = stars(img, 1100, "#ffffff", 0.85, 9)
    else:
        img = blend(img, "#c8b6ff", mask * fall * 0.7)
        img = blend(img, "#a6ece2", mask2 * fall * 0.65)
        img = blend(img, "#ffc4dc", mask * mask2 * fall * 0.8)
    return img


def ondas(mode):
    """Cintas de cristal que fluyen de lado a lado."""
    dark = mode == "dark"
    img = vgrad("#06070c", "#0c0e16") if dark else vgrad("#f3f4f8", "#e8ebf2")
    img = glow(img, 0.2, 0.9, 0.7, 0.6, "#123f3a" if dark else "#cfeee4", 0.8)
    cols = ["#7cf5c8", "#6f8cff", "#b98cff", "#4fd1e8", "#7cf5c8"] if dark else \
           ["#2fb08a", "#5b74e6", "#9d6ee6", "#2aa6c4", "#2fb08a"]
    for i, col in enumerate(cols):
        ph = i * 0.9
        center = 0.30 + i * 0.11 + 0.10 * np.sin(U * 2.4 * np.pi + ph) + 0.04 * np.sin(U * 5.1 * np.pi + ph * 2)
        width = 0.035 + 0.025 * (0.5 + 0.5 * np.sin(U * 3.0 * np.pi + ph))
        dy = (V - center) / width
        body = np.exp(-dy ** 2)
        edge = np.exp(-((np.abs(dy) - 1.0) / 0.10) ** 2) * 0.6
        shine = np.clip(0.5 + 0.5 * np.sin(U * 4 * np.pi + ph * 3), 0, 1)
        a = (0.18 if dark else 0.22) * body + (0.35 if dark else 0.30) * edge * shine
        img = add(img, col, a) if dark else blend(img, col, a * 1.4)
    return img


def anillos(mode):
    """Órbitas finas y unas pocas lunas: el logotipo de Orbe hecho paisaje."""
    dark = mode == "dark"
    img = vgrad("#05070b", "#090c12") if dark else vgrad("#f5f6f9", "#eceef3")
    cx, cy = 0.72 * A, 0.62
    px, py = U * A, V
    r = np.hypot((px - cx), (py - cy) * 1.0)
    img = glow(img, 0.72, 0.62, 0.35, 0.5, "#1c5d52" if dark else "#bfe9dc", 0.7)
    acc = "#7cf5c8" if dark else "#1f9a76"
    for i, R in enumerate([0.12, 0.2, 0.31, 0.45, 0.62, 0.84, 1.1]):
        k = np.exp(-((r - R) / 0.0018) ** 2) * (0.55 - i * 0.05)
        img = add(img, acc, k) if dark else blend(img, acc, k)
        ang = 1.1 + i * 2.1
        mx, my = cx + R * np.cos(ang), cy + R * np.sin(ang)
        mr = 0.008 + 0.004 * (i % 3)
        dm = np.hypot(px - mx, py - my)
        img = blend(img, "#e9fff6" if dark else "#163a32", np.clip((mr - dm) / 0.0015, 0, 1))
        img = add(img, acc, np.exp(-np.maximum(dm - mr, 0) / 0.02) * 0.15) if dark else img
    core = np.clip((0.05 - r) / 0.002, 0, 1)
    img = blend(img, acc, core)
    img = add(img, acc, np.exp(-np.maximum(r - 0.05, 0) / 0.05) * 0.3) if dark else \
        blend(img, acc, np.exp(-np.maximum(r - 0.05, 0) / 0.05) * 0.2)
    if dark:
        img = stars(img, 500, "#dfe8ff", 0.6, 13)
    return img


ALL = {"orbita": orbita, "aurora": aurora, "dunas": dunas, "nebulosa": nebulosa, "ondas": ondas, "anillos": anillos}

if __name__ == "__main__":
    names = sys.argv[1:] or list(ALL)
    for name in names:
        for mode in ("dark", "light"):
            save(ALL[name](mode), name, mode)
