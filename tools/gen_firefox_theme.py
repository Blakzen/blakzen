#!/usr/bin/env python3
"""Genera los dos temas de Firefox de Blakzen (oscuro y claro) como extensiones de fábrica.
blakzen.cfg activa uno u otro según ~/.config/blakzen/mode; el acento lo pone blakzen.cfg encima."""
import json, os, zipfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "iso/airootfs/usr/lib/firefox/browser/extensions")

def colors(p, acc, on_acc):
    return {
        "frame": p["frame"], "frame_inactive": p["frame"],
        "tab_background_text": p["dim"], "tab_selected": p["tab"], "tab_text": p["text"],
        "tab_line": acc, "tab_loading": acc,
        "toolbar": p["toolbar"], "toolbar_text": p["text"],
        "toolbar_top_separator": p["toolbar"], "toolbar_bottom_separator": p["sep"],
        "toolbar_field": p["field"], "toolbar_field_text": p["text"], "toolbar_field_border": p["sep"],
        "toolbar_field_focus": p["field"], "toolbar_field_border_focus": acc,
        "toolbar_field_highlight": acc, "toolbar_field_highlight_text": on_acc,
        "icons": p["icons"], "icons_attention": acc,
        "button_background_hover": p["hover"], "button_background_active": p["active"],
        "popup": p["popup"], "popup_text": p["text"], "popup_border": p["active"],
        "popup_highlight": acc, "popup_highlight_text": on_acc,
        "sidebar": p["sidebar"], "sidebar_text": p["text"], "sidebar_border": p["sep"],
        "sidebar_highlight": acc, "sidebar_highlight_text": on_acc,
        "ntp_background": p["ntp"], "ntp_card_background": p["card"], "ntp_text": p["text"],
    }

THEMES = {
    "tema@blakzen.os": ("Blakzen", "dark", "#7cf5c8", "#06120d", {
        "frame": "#07080b", "tab": "#14161d", "toolbar": "#0b0c11", "text": "#e9ebf1", "dim": "#9ba1b1",
        "sep": "#1b1e27", "field": "#14161d", "icons": "#c9cdd8", "hover": "#1b1e27", "active": "#242833",
        "popup": "#14161d", "sidebar": "#090a0e", "ntp": "#07080b", "card": "#14161d"}),
    "tema-claro@blakzen.os": ("Blakzen claro", "light", "#0b9a72", "#ffffff", {
        "frame": "#e6e9ef", "tab": "#ffffff", "toolbar": "#f7f8fa", "text": "#14161d", "dim": "#5c6271",
        "sep": "#dde1e8", "field": "#ffffff", "icons": "#3a3f4b", "hover": "#e6e9ef", "active": "#d8dce4",
        "popup": "#ffffff", "sidebar": "#eef0f4", "ntp": "#eef0f4", "card": "#ffffff"}),
}

def main():
    os.makedirs(OUT, exist_ok=True)
    for tid, (name, scheme, acc, on_acc, p) in THEMES.items():
        manifest = {
            "manifest_version": 2, "name": name, "version": "1.1",
            "description": "Paleta de Blakzen OS",
            "browser_specific_settings": {"gecko": {"id": tid}},
            "theme": {"properties": {"color_scheme": scheme, "content_color_scheme": scheme},
                      "colors": colors(p, acc, on_acc)},
        }
        path = os.path.join(OUT, tid + ".xpi")
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("manifest.json", json.dumps(manifest, indent=2, ensure_ascii=False))
        print(path)

if __name__ == "__main__":
    main()
