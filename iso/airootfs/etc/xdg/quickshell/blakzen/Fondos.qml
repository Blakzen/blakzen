pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Catálogo de fondos, por secciones como en Ajustes → Apariencia:
//  · los de Blakzen, abstractos, con variante clara y oscura (tools/gen_wallpapers.py)
//  · fotos de naturaleza de Wikimedia Commons, con licencia libre; autores y licencias en
//    /usr/share/backgrounds/blakzen/naturaleza/CREDITOS.txt (tools/fondos_naturaleza.py)
//  · «lienzo»: el dibujo que sigue al color de acento
//  · fotos propias: una ruta absoluta (las que se eligen en Ajustes se copian a ~/.local/share/blakzen/fondos)
// Prefs.data.wallpaper guarda la clave: «pliegues», «naturaleza/montes-1», «lienzo» o «/ruta/foto.jpg».
Singleton {
    id: fondos

    readonly property string dir: "/usr/share/backgrounds/blakzen/"
    readonly property string fallback: "pliegues"
    readonly property string userDir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/blakzen/fondos"

    readonly property var blakzen: [
        { key: "pliegues", name: "Pliegues" }, { key: "seda", name: "Seda" }, { key: "brisa", name: "Brisa" },
        { key: "colinas", name: "Colinas" }, { key: "cristal", name: "Cristal" }, { key: "marea", name: "Marea" },
        { key: "lienzo", name: "Lienzo" }
    ]

    // fotos de naturaleza: [sección, [[clave, nombre], …]]
    readonly property var nature: [
        ["Montañas", [["montes-1", "Lago Louise"], ["montes-2", "Lago Mystery"], ["montes-3", "Watzmann"], ["montes-4", "Flatirons"], ["montes-5", "Rainier"]]],
        ["Mar y costa", [["mar-1", "Atardecer"], ["mar-2", "Cayo Coco"], ["mar-3", "Báltico"], ["mar-4", "Doce Apóstoles"], ["mar-5", "Second Beach"]]],
        ["Bosques y lagos", [["bosque-1", "Hallasan"], ["bosque-2", "Montriond"], ["bosque-3", "Tahoe"], ["bosque-4", "Niebla"], ["bosque-5", "Almsee"]]],
        ["Cielos", [["cielo-1", "Lofoten"], ["cielo-2", "Mývatn"], ["cielo-3", "Øksfjorden"], ["cielo-4", "Sobre las nubes"], ["cielo-5", "Cirros"]]]
    ]

    readonly property var sections: [{ title: "Blakzen", items: blakzen }]
        .concat(nature.map(s => ({ title: s[0], items: s[1].map(i => ({ key: "naturaleza/" + i[0], name: i[1] })) })))

    // créditos de las fotos de naturaleza (creditos.json, de tools/fondos_naturaleza.py): sus licencias
    // CC BY y CC BY-SA piden citar al autor, y Ajustes → Apariencia lo hace con la foto elegida
    property var credits: ({})
    FileView {
        path: fondos.dir + "naturaleza/creditos.json"
        printErrors: false
        onLoaded: { try { fondos.credits = JSON.parse(text()); } catch (e) { fondos.credits = {}; } }
    }
    // { nombre, autor, licencia, original } de una foto de naturaleza; null para el resto
    function credit(key) {
        const k = resolve(key);
        return k.startsWith("naturaleza/") ? (credits[k.slice(11)] || null) : null;
    }

    readonly property var known: sections.reduce((acc, s) => acc.concat(s.items.map(i => i.key)), [])

    // la clave que de verdad se usa: las de fondos que ya no existen (de versiones anteriores) pasan al de por defecto
    function resolve(key) {
        if (!key) return fallback;
        if (key.startsWith("/")) return key;
        return known.indexOf(key) >= 0 ? key : fallback;
    }

    function hasModes(key) { return blakzen.some(i => i.key === key) && key !== "lienzo"; }

    // imagen a pantalla completa ("" para el lienzo)
    function image(key, light) {
        const k = resolve(key);
        if (k === "lienzo") return "";
        if (k.startsWith("/")) return "file://" + k;
        return "file://" + dir + k + (hasModes(k) ? (light ? "-light" : "-dark") : "") + ".jpg";
    }

    // miniatura ("" para el lienzo, que se dibuja)
    function thumb(key, light) {
        const k = resolve(key);
        if (k === "lienzo") return "";
        if (k.startsWith("/")) return "file://" + k;
        return "file://" + dir + k + (hasModes(k) ? (light ? "-light" : "-dark") : "") + ".thumb.jpg";
    }
}
