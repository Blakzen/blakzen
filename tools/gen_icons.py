#!/usr/bin/env python3
"""Genera el tema de iconos Blakzen (carpetas propias; el resto hereda de Adwaita)."""
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "iso/airootfs/usr/share/icons/Blakzen")
ACC = "#7cf5c8"

S = f'fill="none" stroke="{ACC}" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"'
F = f'fill="{ACC}"'

# Glifos dibujados alrededor de (64, 76), dentro del frontal de la carpeta.
GLYPHS = {
    "folder": "",
    "folder-open": "",
    "folder-drag-accept": f'<path {S} d="M64 62v28M50 76h28"/>',
    "folder-download": f'<path {S} d="M64 58v26M52 73l12 12 12-12M50 96h28"/>',
    "folder-documents": f'<path {S} d="M52 56h16l10 10v30H52z"/><path {S} d="M60 78h10M60 87h10"/>',
    "folder-music": f'<path {S} d="M58 90V62l22-5v28"/><circle {F} cx="52" cy="90" r="7"/><circle {F} cx="74" cy="85" r="7"/>',
    "folder-pictures": f'<rect {S} x="46" y="58" width="36" height="36" rx="6"/><path {S} d="M48 88l11-11 8 8 5-5 8 8"/><circle {F} cx="71" cy="68" r="3.5"/>',
    "folder-videos": f'<rect {S} x="44" y="60" width="40" height="32" rx="6"/><path {F} d="M59 68v16l14-8z"/>',
    "folder-templates": f'<path {S} stroke-dasharray="1 10" d="M52 56h16l10 10v30H52z"/>',
    "folder-publicshare": f'<path {S} d="M54 76l20-12M54 76l20 12"/><circle {F} cx="52" cy="76" r="7"/><circle {F} cx="76" cy="63" r="7"/><circle {F} cx="76" cy="89" r="7"/>',
    "folder-remote": f'<circle {S} cx="64" cy="76" r="19"/><path {S} d="M45 76h38M64 57c-9 10-9 28 0 38M64 57c9 10 9 28 0 38"/>',
    "folder-projects": f'<path {S} d="M50 94l4-14 24-24 10 10-24 24z"/><path {S} d="M72 62l10 10"/>',
    "user-desktop": f'<rect {S} x="44" y="58" width="40" height="27" rx="5"/><path {S} d="M56 96h16M64 85v11"/>',
    "user-home": f'<path {S} d="M46 76l18-17 18 17M51 72v23h26V72"/>',
    "user-bookmarks": f'<path {S} d="M53 57h22v38l-11-9-11 9z"/>',
}

def folder(glyph, open_=False):
    front = ("M10 54a8 8 0 0 1 8-8h92a8 8 0 0 1 8 8v48a10 10 0 0 1-10 10H20a10 10 0 0 1-10-10z"
             if not open_ else
             "M4 60a8 8 0 0 1 8-8h104a8 8 0 0 1 8 8l-6 44a10 10 0 0 1-10 8H20a10 10 0 0 1-10-8z")
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
<defs>
<linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2f3545"/><stop offset="1" stop-color="#252a37"/></linearGradient>
<linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#525b72"/><stop offset="1" stop-color="#3a4153"/></linearGradient>
</defs>
<path fill="url(#b)" d="M10 28a10 10 0 0 1 10-10h26c4 0 6 1 9 4l5 5c2 2 4 3 7 3h41a10 10 0 0 1 10 10v62a10 10 0 0 1-10 10H20a10 10 0 0 1-10-10z"/>
<path fill="{ACC}" opacity=".85" d="M22 24h22a3 3 0 0 1 0 6H22a3 3 0 0 1 0-6z"/>
<path fill="url(#f)" d="{front}"/>
<path fill="#ffffff" opacity=".10" d="M18 46h92a8 8 0 0 1 8 8v2a8 8 0 0 0-8-8H18a8 8 0 0 0-8 8v-2a8 8 0 0 1 8-8z"/>
{glyph}
</svg>
'''

# Iconos de apps: baldosa redondeada con el color propio de cada app y el glifo en blanco, para que
# convivan con los iconos de marca (Firefox, Claude…) en la barra y el lanzador: todos son «iconos de
# app» a color. Antes eran baldosas oscuras con el glifo en el acento y, junto a los de marca y a los
# glifos sueltos de la barra, había tres estilos mezclados.
W = 'fill="none" stroke="#ffffff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"'
WF = 'fill="#ffffff"'
APPS = {
    "org.gnome.Nautilus": f'<path {W} d="M34 50a6 6 0 0 1 6-6h14l8 8h26a6 6 0 0 1 6 6v28a6 6 0 0 1-6 6H40a6 6 0 0 1-6-6z"/>',
    "foot": f'<path {W} d="M40 48l18 16-18 16M66 82h22"/>',
    "blakzen-monitor": f'<path {W} d="M30 70h16l8-20 12 36 10-24 6 8h16"/>',
    "blakzen-settings": f'<circle {W} cx="64" cy="64" r="23"/><circle {W} cx="64" cy="64" r="9"/><path fill="none" stroke="#ffffff" stroke-width="9" stroke-linecap="round" d="M87.1 73.6L95.4 77.0 M73.6 87.1L77.0 95.4 M54.4 87.1L51.0 95.4 M40.9 73.6L32.6 77.0 M40.9 54.4L32.6 51.0 M54.4 40.9L51.0 32.6 M73.6 40.9L77.0 32.6 M87.1 54.4L95.4 51.0"/>',
    # bolsa de la tienda con el orbe (el círculo del logo) dentro
    "blakzen-store": f'<path {W} d="M38 52h52l-4 38a6 6 0 0 1-6 5H48a6 6 0 0 1-6-5z"/><path {W} d="M52 52v-6a12 12 0 0 1 24 0v6"/><circle fill="#ffffff" cx="64" cy="73" r="6"/>',
    # apps de Blakzen
    "blakzen-calculator": f'<rect {W} x="40" y="30" width="48" height="68" rx="9"/><path {W} d="M50 46h28"/>'
                       + "".join(f'<circle {WF} cx="{x}" cy="{y}" r="4"/>' for y in (64, 76, 88) for x in (52, 64, 76)),
    "blakzen-welcome": f'<path {W} d="M64 30c3 18 9 24 27 27-18 3-24 9-27 27-3-18-9-24-27-27 18-3 24-9 27-27z"/><circle fill="#ffffff" cx="92" cy="88" r="6"/>',
    "blakzen-archive": f'<rect {W} x="32" y="36" width="64" height="16" rx="5"/><path {W} d="M38 52v34a6 6 0 0 0 6 6h40a6 6 0 0 0 6-6V52"/><path {W} d="M56 66h16"/>',
    "blakzen-installer": f'<path {W} d="M64 30v34M50 50l14 14 14-14"/><path {W} d="M34 74v12a8 8 0 0 0 8 8h44a8 8 0 0 0 8-8V74"/>',
    # apps de GNOME que lleva Blakzen, con la misma baldosa que el resto
    "org.gnome.Loupe": f'<rect {W} x="32" y="38" width="64" height="52" rx="9"/><path {W} d="M38 84l17-17 12 12 8-8 15 15"/><circle {WF} cx="79" cy="55" r="5.5"/>',
    "org.gnome.Papers": f'<path {W} d="M44 32h26l16 16v48H44z"/><path {W} d="M70 32v16h16M54 68h22M54 80h22"/>',
    "org.gnome.TextEditor": f'<path {W} d="M36 46h44M36 62h56M36 78h30"/><path {W} d="M80 92l4-12 12-12 8 8-12 12z"/>',
    "org.gnome.Showtime": f'<rect {W} x="30" y="40" width="68" height="48" rx="9"/><path {WF} d="M57 52v24l20-12z"/>',
    "org.gnome.Decibels": f'<path {W} d="M38 58v12M51 48v32M64 38v52M77 50v28M90 58v12"/>',
    "qt6ct": f'<path {W} d="M36 48h56M36 80h56"/><circle fill="#3a404e" stroke="#ffffff" stroke-width="6" cx="54" cy="48" r="9"/><circle fill="#3a404e" stroke="#ffffff" stroke-width="6" cx="76" cy="80" r="9"/>',
}
# color de cada baldosa (arriba, abajo). Ninguno coincide con los que bzn-style cambia por modo o acento:
# el icono de una app no cambia con el tema, como los de marca
TILES = {
    "org.gnome.Nautilus": ("#5a9bff", "#2f6fe0"), "foot": ("#3b4150", "#1b1e26"),
    "blakzen-monitor": ("#43d39b", "#1c9a6b"), "blakzen-settings": ("#959cab", "#5d6475"),
    "blakzen-store": ("#38d9a5", "#0f9f74"), "blakzen-calculator": ("#ffa36f", "#e7642b"),
    "blakzen-welcome": ("#b893ff", "#7a4fd6"), "blakzen-archive": ("#f4c04e", "#d6911a"),
    "blakzen-installer": ("#5fd0ff", "#1f8fc9"),
    "org.gnome.Loupe": ("#52c7ee", "#1b8fc2"), "org.gnome.Papers": ("#ff8080", "#d8434d"),
    "org.gnome.TextEditor": ("#ffcf5c", "#e39b22"), "org.gnome.Showtime": ("#6f63ee", "#3d31b0"),
    "org.gnome.Decibels": ("#ff7fb8", "#d6458a"), "qt6ct": ("#959cab", "#5d6475"),
}

APP_ALIASES = {"system-file-manager": "org.gnome.Nautilus", "utilities-terminal": "foot",
               "foot-symbolic": None, "preferences-desktop-theme": "qt6ct",
               "preferences-system": "blakzen-settings",
               "system-software-install": "blakzen-store",
               "accessories-calculator": "blakzen-calculator",
               "org.gnome.Loupe.Devel": None}

def app(glyph, tile):
    top, bottom = tile
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">
<defs><linearGradient id="t" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>
<rect x="8" y="8" width="112" height="112" rx="30" fill="url(#t)"/>
<rect x="9" y="9" width="110" height="110" rx="29" fill="none" stroke="#ffffff" stroke-opacity=".16" stroke-width="2"/>
{glyph}
</svg>
'''

INDEX = """[Icon Theme]
Name=Blakzen
Comment=Iconos de Blakzen OS
Inherits=Adwaita,hicolor
Directories=scalable/places,scalable/apps

[scalable/places]
Context=Places
Size=128
MinSize=8
MaxSize=512
Type=Scalable

[scalable/apps]
Context=Applications
Size=128
MinSize=8
MaxSize=512
Type=Scalable
"""

def main():
    d = os.path.join(OUT, "scalable/places")
    os.makedirs(d, exist_ok=True)
    for name, g in GLYPHS.items():
        with open(os.path.join(d, name + ".svg"), "w") as f:
            f.write(folder(g, open_=name in ("folder-open", "folder-drag-accept")))
    # inode-directory es el tipo MIME de carpeta
    link = os.path.join(d, "inode-directory.svg")
    if os.path.lexists(link): os.remove(link)
    os.symlink("folder.svg", link)
    a = os.path.join(OUT, "scalable/apps")
    os.makedirs(a, exist_ok=True)
    for name, g in APPS.items():
        with open(os.path.join(a, name + ".svg"), "w") as f:
            f.write(app(g, TILES[name]))
    for alias, target in APP_ALIASES.items():
        if not target: continue
        link = os.path.join(a, alias + ".svg")
        if os.path.lexists(link): os.remove(link)
        os.symlink(target + ".svg", link)
    with open(os.path.join(OUT, "index.theme"), "w") as f:
        f.write(INDEX)
    print(OUT, len(GLYPHS), "iconos")

if __name__ == "__main__":
    main()
