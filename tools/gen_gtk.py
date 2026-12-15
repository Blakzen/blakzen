#!/usr/bin/env python3
"""Genera los CSS de GTK de Blakzen (modo oscuro y claro) para el perfil del usuario y skel.

GTK 4 lleva las dos paletas en un mismo archivo con @media (prefers-color-scheme), así las apps
cambian de modo en vivo. El acento va aparte (blakzen-accent.css), lo reescribe bzn-style.
GTK 3 no entiende @media: bzn-style copia la paleta del modo activo (con los botones de la ventana)
a gtk-3.0/blakzen-colors.css en cada inicio, así los retoques llegan también a los perfiles de antes.
"""
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
HOMES = ["iso/airootfs/home/blakzen/.config", "iso/airootfs/etc/skel/.config"]
SHARE = "iso/airootfs/usr/share/blakzen/gtk"

DARK = {
    "window-bg": "#0b0c11", "window-fg": "#e9ebf1",
    "view-bg": "#0e1016", "view-fg": "#e9ebf1",
    "headerbar-bg": "#0b0c11", "headerbar-fg": "#e9ebf1", "headerbar-backdrop": "#0b0c11",
    "headerbar-border": "rgba(255, 255, 255, 0.12)", "headerbar-shade": "rgba(0, 0, 0, 0.36)",
    "sidebar-bg": "#090a0e", "sidebar-fg": "#e9ebf1", "sidebar-backdrop": "#090a0e",
    "sidebar-shade": "rgba(0, 0, 0, 0.36)",
    "secondary-sidebar-bg": "#0b0c11", "secondary-sidebar-fg": "#e9ebf1",
    "card-bg": "rgba(255, 255, 255, 0.05)", "card-fg": "#e9ebf1", "card-shade": "rgba(0, 0, 0, 0.36)",
    "dialog-bg": "#111319", "dialog-fg": "#e9ebf1",
    "popover-bg": "#14161d", "popover-fg": "#e9ebf1",
    "shade": "rgba(0, 0, 0, 0.36)", "scrollbar-outline": "rgba(0, 0, 0, 0.5)",
}
LIGHT = {
    "window-bg": "#f7f8fa", "window-fg": "#14161d",
    "view-bg": "#ffffff", "view-fg": "#14161d",
    "headerbar-bg": "#f7f8fa", "headerbar-fg": "#14161d", "headerbar-backdrop": "#f7f8fa",
    "headerbar-border": "rgba(0, 0, 0, 0.10)", "headerbar-shade": "rgba(0, 0, 0, 0.07)",
    "sidebar-bg": "#eef0f4", "sidebar-fg": "#14161d", "sidebar-backdrop": "#f2f3f6",
    "sidebar-shade": "rgba(0, 0, 0, 0.07)",
    "secondary-sidebar-bg": "#f3f4f7", "secondary-sidebar-fg": "#14161d",
    "card-bg": "#ffffff", "card-fg": "#14161d", "card-shade": "rgba(0, 0, 0, 0.07)",
    "dialog-bg": "#fbfbfc", "dialog-fg": "#14161d",
    "popover-bg": "#ffffff", "popover-fg": "#14161d",
    "shade": "rgba(0, 0, 0, 0.07)", "scrollbar-outline": "rgba(255, 255, 255, 0.5)",
}
# Alto contraste (Ajustes › Accesibilidad, que activa prefers-contrast: more): fondos lisos negros o
# blancos, texto puro y bordes mucho más marcados
def contrast(bg, fg, line):
    return {
        "window-bg": bg, "window-fg": fg, "view-bg": bg, "view-fg": fg,
        "headerbar-bg": bg, "headerbar-fg": fg, "headerbar-backdrop": bg, "headerbar-border": line,
        "sidebar-bg": bg, "sidebar-fg": fg, "sidebar-backdrop": bg,
        "secondary-sidebar-bg": bg, "secondary-sidebar-fg": fg,
        "card-bg": bg, "card-fg": fg, "dialog-bg": bg, "dialog-fg": fg, "popover-bg": bg, "popover-fg": fg,
    }
DARK_HC = contrast("#000000", "#ffffff", "rgba(255, 255, 255, 0.75)")
LIGHT_HC = contrast("#ffffff", "#000000", "rgba(0, 0, 0, 0.75)")

ACCENT_DEFAULT = ("#7cf5c8", "#09805e")

def variables(p, indent="    "):
    return "\n".join(f"{indent}--{k}-color: {v};" for k, v in p.items())

def defines(p):
    return "\n".join(f"@define-color {k.replace('-', '_')}_color {v};" for k, v in p.items())

# Retoques de los controles para que las apps se parezcan a las ventanas de Blakzen: los botones de
# la ventana son los mismos círculos que dibuja Blakzen (WinChrome.qml y la barra de Hyprland):
# grises, de 26 px, con el signo siempre a la vista y cerrar sin rojo, como en el diseño v2.
WIN_BUTTON = {  # fondo (normal, encima, pulsado) y signo
    "dark": ("rgba(233, 235, 241, 0.08)", "rgba(233, 235, 241, 0.14)", "rgba(233, 235, 241, 0.20)", "#c9cdd6"),
    "light": ("rgba(20, 22, 29, 0.08)", "rgba(20, 22, 29, 0.14)", "rgba(20, 22, 29, 0.20)", "#3b404c"),
}

def win4(mode):
    bg, hover, press, sign = WIN_BUTTON[mode]
    return f"""windowcontrols > button > image {{ background-color: {bg}; color: {sign}; }}
  windowcontrols > button:hover > image {{ background-color: {hover}; }}
  windowcontrols > button:active > image {{ background-color: {press}; }}"""

WIDGETS4 = f"""
windowcontrols {{ border-spacing: 8px; }}
windowcontrols > button,
windowcontrols > button:hover,
windowcontrols > button:active {{
  min-width: 26px; min-height: 26px; padding: 0; margin: 0;
  background: none; box-shadow: none; border: none;
}}
windowcontrols > button > image {{
  min-width: 0; min-height: 0; padding: 7px; margin: 0;
  -gtk-icon-size: 12px; border-radius: 50%; box-shadow: none;
}}
@media (prefers-color-scheme: dark) {{
  {win4("dark")}
}}
@media (prefers-color-scheme: light) {{
  {win4("light")}
}}
windowcontrols.end {{ margin-right: 4px; }}
"""

# Paleta y retoques de GTK 4: el sistema los lleva en /usr/share/blakzen/gtk/gtk4.css y bzn-style los
# copia al perfil (blakzen-base.css), que también ven las apps de Flatpak.
GTK4 = f"""/* Blakzen · estilo para GTK 4. Generado por tools/gen_gtk.py: no editar a mano. */
@media (prefers-color-scheme: dark) {{
  :root {{
{variables(DARK)}
  }}
}}

@media (prefers-color-scheme: light) {{
  :root {{
{variables(LIGHT)}
  }}
}}

@media (prefers-color-scheme: dark) and (prefers-contrast: more) {{
  :root {{
{variables(DARK_HC)}
    --border-opacity: 75%; --dim-opacity: 92%;
  }}
}}

@media (prefers-color-scheme: light) and (prefers-contrast: more) {{
  :root {{
{variables(LIGHT_HC)}
    --border-opacity: 75%; --dim-opacity: 92%;
  }}
}}
{WIDGETS4}"""

# gtk.css del perfil: solo enlaza (bzn-style mantiene al día los dos archivos)
USER4 = """/* Blakzen: el estilo lo escribe bzn-style (blakzen-base.css, blakzen-accent.css). */
@import url("blakzen-base.css");
@import url("blakzen-accent.css");
"""

def accent4(dark, light):
    return f"""/* Generado por bzn-style: no editar a mano. */
@media (prefers-color-scheme: dark) {{ :root {{ --accent-color: {dark}; --accent-bg-color: {dark}; --accent-fg-color: #06120d; }} }}
@media (prefers-color-scheme: light) {{ :root {{ --accent-color: {light}; --accent-bg-color: {light}; --accent-fg-color: #ffffff; }} }}
"""

# GTK 3: lo mismo, con los colores del modo (bzn-style copia el archivo del modo activo)
def widgets3(mode):
    bg, hover, press, sign = WIN_BUTTON[mode]
    return f"""
/* Botones de la ventana como los del resto de Blakzen: círculos grises de 26 px con el signo a la vista. */
button.titlebutton,
button.titlebutton:hover,
button.titlebutton:active,
button.titlebutton:backdrop {{
  min-width: 26px; min-height: 26px; padding: 0; margin: 0 4px;
  border: none; border-radius: 50%; box-shadow: none; outline: none;
  background-image: none; background-color: {bg};
  color: {sign}; -gtk-icon-shadow: none;
}}
button.titlebutton:hover {{ background-color: {hover}; }}
button.titlebutton:active {{ background-color: {press}; }}
button.titlebutton image {{ -gtk-icon-transform: scale(0.75); }}
"""

def gtk3(p, acc, fg):
    return f"""/* Blakzen · paleta para GTK 3. Generado por bzn-style: no editar a mano. */
@define-color accent_color {acc};
@define-color accent_bg_color {acc};
@define-color accent_fg_color {fg};
{defines(p)}
{widgets3("dark")}"""

def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)

def main():
    for h in HOMES:
        base = os.path.join(ROOT, h)
        write(f"{base}/gtk-4.0/gtk.css", USER4)
        write(f"{base}/gtk-4.0/blakzen-base.css", GTK4)
        write(f"{base}/gtk-4.0/blakzen-accent.css", accent4(*ACCENT_DEFAULT))
        write(f"{base}/gtk-3.0/gtk.css", '/* Blakzen: la paleta la escribe bzn-style según el modo. */\n@import url("blakzen-colors.css");\n')
        write(f"{base}/gtk-3.0/blakzen-colors.css", gtk3(DARK, ACCENT_DEFAULT[0], "#06120d"))
    # Plantillas de GTK 3 para bzn-style (sin acento: lo añade el script).
    share = os.path.join(ROOT, SHARE)
    write(f"{share}/gtk4.css", GTK4)
    write(f"{share}/gtk3-dark.css", defines(DARK) + "\n" + widgets3("dark"))
    write(f"{share}/gtk3-light.css", defines(LIGHT) + "\n" + widgets3("light"))
    print("ok")

if __name__ == "__main__":
    main()
