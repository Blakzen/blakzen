#!/usr/bin/env python3
"""Genera los fondos de Blakzen (variante oscura y clara de cada uno) en
iso/airootfs/usr/share/backgrounds/blakzen/<nombre>-<dark|light>.jpg y su miniatura .thumb.jpg.

Fondos abstractos de capas suaves, seda y luz, sin bordes duros ni ruido a la vista.

Necesita numpy y pillow; sin ellos en el sistema:  tools/gen_wallpapers.sh
Con BLAKZEN_PREVIEW=1 los hace pequeños (960×600) en .cache/fondos-preview para ir probando.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PREVIEW = os.environ.get("BLAKZEN_PREVIEW") == "1"
OUT = os.path.join(ROOT, ".cache/fondos-preview" if PREVIEW else "iso/airootfs/usr/share/backgrounds/blakzen")
W, H = (960, 600) if PREVIEW else (3840, 2400)
A = W / H
PX = 1.0 / H                               # un píxel, en unidades de altura

Y, X = np.mgrid[0:H, 0:W].astype(np.float32)
U, V = X / W, Y / H                        # 0…1
P, Q = U * A, V                            # en unidades de altura (P va de 0 a A)


# ── color ─────────────────────────────────────────────────
def lin(h):
    """#rrggbb → RGB lineal (las mezclas en lineal no se ensucian)."""
    h = h.lstrip("#")
    c = np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def ramp(t, stops):
    """Degradado por paradas [(pos, '#hex'), …] evaluado en t (array)."""
    t = np.clip(t, 0, 1)
    pos = np.array([s[0] for s in stops], np.float32)
    cols = np.stack([lin(s[1]) for s in stops])
    out = np.empty(t.shape + (3,), np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(t, pos, cols[:, ch])
    return out


def mix(a, b, k):
    k = np.asarray(k, np.float32)
    if k.ndim == 2:
        k = k[..., None]
    return a * (1 - k) + b * k


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def curve(x, seed, amp, freqs=(0.6, 1.1, 1.9), decay=0.55):
    """Curva suave: suma de senos con fases fijas."""
    r = np.random.default_rng(seed)
    y = np.zeros_like(x)
    a = amp
    for f in freqs:
        y += a * np.sin(x * f * 2 * np.pi + r.random() * 6.28)
        a *= decay
    return y


def rot(angle):
    """Coordenadas giradas alrededor del centro (grados)."""
    t = np.radians(angle)
    px, qy = P - A / 2, Q - 0.5
    return px * np.cos(t) - qy * np.sin(t), px * np.sin(t) + qy * np.cos(t)


def save(img, name, mode):
    rng = np.random.default_rng(abs(hash((name, mode))) % 2**32)
    s = to_srgb(img)
    s = s + (rng.random(s.shape, dtype=np.float32) - 0.5) / 255 * 2.0      # sin bandas
    im = Image.fromarray((np.clip(s, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, f"{name}-{mode}.jpg")
    im.save(path, quality=92 if not PREVIEW else 90, optimize=True, progressive=True, subsampling=0)
    if not PREVIEW:
        im.resize((480, 300), Image.LANCZOS).save(os.path.join(OUT, f"{name}-{mode}.thumb.jpg"), quality=88)
    print(path, os.path.getsize(path) // 1024, "KB")


# ── capas: láminas superpuestas con su sombra ─────────────
def sheets(base, layers, angle, shadow=0.06, shadow_a=0.45, rim=0.5, rim_col=None):
    """layers: [(offset, seed, amp, (claro, profundo))] de atrás adelante. Cada lámina ocupa
    lo que queda por debajo de su curva (en las coordenadas giradas)."""
    img = base
    p, q = rot(angle)
    for off, seed, amp, (c_edge, c_deep) in layers:
        b = off + curve(p, seed, amp)
        db = np.gradient(b, axis=1) / (np.gradient(p, axis=1) + 1e-9)
        d = (q - b) / np.sqrt(1 + db ** 2)            # >0 dentro de la lámina
        inside = smooth(-PX, PX, d)
        # sombra que la lámina proyecta sobre lo que tiene detrás (por encima de su borde)
        sh = np.exp(-np.maximum(-d, 0) / shadow) * (d < 0) * shadow_a
        img = img * (1 - sh[..., None])
        # cuerpo: claro en el borde, más hondo hacia dentro; un poco de luz a lo largo
        depth = smooth(0, 0.42, d)
        along = 0.5 + 0.5 * np.sin(p * 1.3 + seed)
        body = mix(lin(c_edge), lin(c_deep), np.clip(depth * (0.75 + 0.35 * along), 0, 1))
        # filo iluminado
        if rim:
            glint = np.exp(-np.maximum(d, 0) / 0.006) * rim * inside
            body = mix(body, lin(rim_col or c_edge) * 1.25, np.clip(glint, 0, 1))
        img = mix(img, body, inside)
    return img


# ── fondos ────────────────────────────────────────────────
def pliegues(mode):
    """Láminas de color que caen en diagonal, unas sobre otras."""
    dark = mode == "dark"
    if dark:
        base = ramp(V, [(0, "#05061a"), (1, "#10082a")])
        cols = [("#2a2f9c", "#0b0c3a"), ("#5b2bc4", "#1a0c55"), ("#b13bd0", "#3c0f6e"),
                ("#ff5d8f", "#7a1650"), ("#ff9a5a", "#b23a3a"), ("#ffc36b", "#e0673e")]
    else:
        base = ramp(V, [(0, "#eef0ff"), (1, "#fbeef6")])
        cols = [("#c9d4ff", "#9fb0f5"), ("#d9c6ff", "#a98ef0"), ("#f3c3f0", "#d48fdc"),
                ("#ffc4d2", "#f28aa8"), ("#ffd2b3", "#f6a07a"), ("#ffe6b8", "#ffc07a")]
    layers = [(-0.62 + i * 0.2, 100 + i, 0.11 - i * 0.008, c) for i, c in enumerate(cols)]
    img = sheets(base, layers, -24, shadow=0.05, shadow_a=0.55 if dark else 0.22,
                 rim=0.35 if dark else 0.55, rim_col=None if dark else "#ffffff")
    return img


def seda(mode):
    """Una tela de seda con pliegues largos y brillo."""
    dark = mode == "dark"
    p, q = rot(-28)
    # los pliegues se abren y se juntan a lo largo de la tela
    w = 0.18 * np.sin(q * 1.6 + 0.4) + 0.07 * np.sin(q * 3.7 + p * 0.8)
    s = p + w
    h = 0.60 * np.sin(s * 4.2) + 0.28 * np.sin(s * 8.9 + 1.1) + 0.10 * np.sin(s * 17.0 + 2.3)
    gx = np.gradient(h, axis=1) / PX
    gy = np.gradient(h, axis=0) / PX
    n = np.stack([-gx * 0.11, -gy * 0.11, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    L = np.array([-0.5, -0.6, 0.62], np.float32)
    L /= np.linalg.norm(L)
    diff = np.clip((n * L).sum(-1), 0, 1)
    Hh = L + np.array([0, 0, 1], np.float32)
    Hh /= np.linalg.norm(Hh)
    spec = np.clip((n * Hh).sum(-1), 0, 1) ** 16
    t = np.clip(0.5 + 0.32 * (U * 2 - 1) - 0.18 * (V * 2 - 1) + 0.08 * h, 0, 1)
    if dark:
        col = ramp(t, [(0, "#020716"), (0.3, "#06204a"), (0.6, "#0f4f86"), (0.85, "#2a8fb8"), (1, "#7fd6e0")])
        img = col * (0.2 + 1.15 * diff[..., None] ** 2.2) + lin("#8fdcff") * (spec * 0.35)[..., None]
    else:
        col = ramp(t, [(0, "#e6d6f2"), (0.35, "#f1d4e2"), (0.7, "#f8dfcc"), (1, "#fff1dc")])
        img = col * (0.6 + 0.4 * diff[..., None] ** 1.5) + lin("#fff4ec") * (spec * 0.18)[..., None]
    return img


def brisa(mode):
    """Manchas de color grandes y desenfocadas que se funden entre sí."""
    dark = mode == "dark"
    wp = P + 0.08 * np.sin(Q * 4.1 + 1.0) + 0.05 * np.sin(Q * 7.3 + P * 2.0)
    wq = Q + 0.08 * np.sin(P * 3.3 + 2.0) + 0.05 * np.sin(P * 6.1 + Q * 1.7)
    blobs = ([(0.15, 0.2, 0.55, "#1b1f6b"), (1.25, 0.15, 0.5, "#6b1d8f"), (0.6, 0.9, 0.5, "#0f5d8c"),
              (1.45, 0.85, 0.45, "#d0306f"), (0.9, 0.5, 0.35, "#3a2cb8"), (0.25, 0.85, 0.35, "#0b1030")]
             if dark else
             [(0.15, 0.2, 0.55, "#9fbcff"), (1.25, 0.15, 0.5, "#ffb8dc"), (0.6, 0.9, 0.5, "#a8ead8"),
              (1.45, 0.85, 0.45, "#ffc79a"), (0.9, 0.5, 0.35, "#cdb8ff"), (0.25, 0.85, 0.35, "#eef0ff")])
    acc = np.zeros((H, W, 3), np.float32)
    wsum = np.zeros((H, W), np.float32)
    for cx, cy, r, c in blobs:
        w = np.exp(-((wp - cx * A / 1.6) ** 2 + (wq - cy) ** 2) / (r * r)) + 1e-4
        acc += w[..., None] * lin(c)
        wsum += w
    img = acc / wsum[..., None]
    return img


def colinas(mode):
    """Colinas suaves que se pierden en la bruma bajo un cielo limpio."""
    dark = mode == "dark"
    if dark:
        img = ramp(V, [(0, "#070a1f"), (0.45, "#1b1c4a"), (0.62, "#4a2a63"), (0.75, "#a0476a")])
        sun = np.exp(-((P - 1.05) ** 2 / 0.06 + (Q - 0.6) ** 2 / 0.02))
        img = img + lin("#ff8f6b") * (sun * 0.35)[..., None]
        far, near, haze = lin("#4b3c7e"), lin("#04061a"), lin("#9a4f86")
    else:
        img = ramp(V, [(0, "#9cc6f2"), (0.5, "#cfe3f6"), (0.7, "#fbe8de")])
        sun = np.exp(-((P - 1.05) ** 2 / 0.08 + (Q - 0.55) ** 2 / 0.03))
        img = img + lin("#fff1d6") * (sun * 0.5)[..., None]
        far, near, haze = lin("#b9c3e6"), lin("#3e6f74"), lin("#f6e6e2")
    n = 7
    for i in range(n):
        t = i / (n - 1)
        ridge = 0.56 + t * 0.36 + curve(P, 300 + i, 0.05 - t * 0.012, (0.35, 0.8, 1.7))
        d = Q - ridge
        inside = smooth(-PX, PX, d)
        col = mix(far, near, t ** 0.8)
        col = mix(col, haze, (1 - t) * 0.35)
        shade = smooth(0, 0.25, d)
        body = col[None, None, :] * (1.08 - 0.3 * shade[..., None])
        mist = np.exp(-np.maximum(d, 0) / 0.05) * (0.25 * (1 - t) + 0.08)
        body = mix(body, haze * (1.1 if dark else 1.02), mist)
        img = mix(img, body, inside)
    return img


def cristal(mode):
    """Aros de cristal concéntricos que doblan la luz de colores."""
    dark = mode == "dark"
    cx, cy = A * 0.78, 1.05
    r = np.hypot(P - cx, Q - cy)
    ang = np.arctan2(Q - cy, P - cx)
    if dark:
        img = ramp(V, [(0, "#04050d"), (1, "#0a0b18")])
        hue = [(0, "#1a2a8a"), (0.3, "#5a2bd0"), (0.55, "#c13fb0"), (0.8, "#ff7a6b"), (1, "#ffc78a")]
    else:
        img = ramp(V, [(0, "#f4f6fb"), (1, "#eef0f7")])
        hue = [(0, "#a9c1ff"), (0.3, "#c9b2ff"), (0.55, "#f5b5e2"), (0.8, "#ffc2b0"), (1, "#ffe2b5")]
    radii = [0.32, 0.5, 0.7, 0.92, 1.16, 1.42]
    for i, R in enumerate(radii[::-1]):
        wdt = 0.09 + 0.02 * i
        inside = smooth(R + PX, R - PX, r)
        tt = np.clip((ang + np.pi) / (np.pi) - 0.25 + i * 0.06 + (R - r) * 0.8, 0, 1)
        col = ramp(tt, hue)
        k = np.clip((R - r) / wdt, 0, 1)
        col = col * (0.55 + 0.6 * k[..., None] ** 0.7) if dark else mix(col, lin("#ffffff"), (1 - k) * 0.35)
        edge = np.exp(-np.abs(r - R) / 0.004) * (0.5 if dark else 0.7)
        sh = np.exp(-np.maximum(r - R, 0) / 0.035) * (r > R) * (0.5 if dark else 0.18)
        img = img * (1 - sh[..., None])
        img = mix(img, col, inside)
        img = mix(img, lin("#ffffff"), edge * inside)
    return img


def marea(mode):
    """Bandas de color que ondean despacio, como el agua con la última luz."""
    dark = mode == "dark"
    if dark:
        base = ramp(V, [(0, "#03101a"), (1, "#061826")])
        cols = [("#0e4d6a", "#062438"), ("#127a85", "#08384a"), ("#1fa79a", "#0b5560"),
                ("#56d1b0", "#137168"), ("#b8f0c8", "#3aa48a")]
    else:
        base = ramp(V, [(0, "#eaf6f7"), (1, "#f4faf8")])
        cols = [("#bfe6ee", "#8fcfdc"), ("#a5e0dc", "#6fc4c2"), ("#9ad9c3", "#5fbfa4"),
                ("#c4ecc9", "#88d1a2"), ("#eaf7d8", "#b9e3a8")]
    layers = [(-0.5 + i * 0.22, 500 + i, 0.07, c) for i, c in enumerate(cols)]
    return sheets(base, layers, 8, shadow=0.04, shadow_a=0.5 if dark else 0.15,
                  rim=0.4 if dark else 0.6, rim_col=None if dark else "#ffffff")


ALL = {"pliegues": pliegues, "seda": seda, "brisa": brisa, "colinas": colinas, "cristal": cristal, "marea": marea}

if __name__ == "__main__":
    names = sys.argv[1:] or list(ALL)
    for name in names:
        for mode in ("dark", "light"):
            save(ALL[name](mode), name, mode)
