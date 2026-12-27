pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Fuente única de colores, tipografías y medidas del shell.
// Modo (oscuro/claro) y acento se eligen en el panel rápido; bzn-style los lleva al resto del sistema.
Singleton {
    id: theme

    property string mode: "dark"
    readonly property bool light: mode === "light"
    // automático: claro de día y oscuro de noche, con el sol (Sun) o con un horario fijo (Prefs:
    // themeWhen, themeDarkFrom, themeDarkTo); elegir uno a mano lo quita
    readonly property bool auto: !greeter && Prefs.data.themeAuto
    readonly property bool bySchedule: Prefs.data.themeWhen === "horario"
    function setMode(m) { Prefs.data.themeAuto = false; mode = m; }
    function setAuto() { Prefs.data.themeAuto = true; syncSun(); }
    function darkHours(now) {
        const f = Prefs.data.themeDarkFrom, t = Prefs.data.themeDarkTo;
        return f <= t ? now >= f && now < t : now >= f || now < t;
    }
    // el modo automático lo lleva el escritorio; los demás procesos lo ven por el archivo
    function syncSun() {
        if (!auto || !Proc.core) return;
        if (bySchedule) mode = darkHours(Sun.now) ? "dark" : "light";
        else if (Sun.ready) mode = Sun.day ? "light" : "dark";
    }
    onAutoChanged: syncSun()
    onByScheduleChanged: syncSun()
    Connections {
        target: theme.auto && Proc.core ? Sun : null
        function onDayChanged() { theme.syncSun() }
        function onReadyChanged() { theme.syncSun() }
        function onNowChanged() { if (theme.bySchedule) theme.syncSun() }
    }
    Connections {
        target: theme.auto && Proc.core ? Prefs.data : null
        function onThemeDarkFromChanged() { theme.syncSun() }
        function onThemeDarkToChanged() { theme.syncSun() }
    }
    property int accentIndex: 0

    // Cada acento tiene dos tonos: el claro luce sobre fondo oscuro y el profundo sobre fondo claro.
    readonly property list<color> accentsDark: ["#7cf5c8", "#8ab4ff", "#c6a8ff", "#ff9d6e", "#f2f2f2"]
    // (menta y naranja, oscurecidos para que el texto blanco encima llegue a 4,5:1)
    readonly property list<color> accentsLight: ["#09805e", "#2f6fe0", "#7a4fd6", "#bd4c18", "#2c3039"]
    readonly property list<color> accents: light ? accentsLight : accentsDark
    readonly property color accent: accents[Math.max(0, Math.min(accents.length - 1, accentIndex))]
    // tinta sobre el acento. Con una propiedad «accent» al lado, Qt 6.12 toma «onAccent: …» por un
    // manejador de señal y deja el color en negro: el valor va en accentInk y onAccent es su alias
    readonly property color accentInk: light ? "#ffffff" : "#06120d"
    readonly property alias onAccent: theme.accentInk

    // accesibilidad (Ajustes › Accesibilidad); en la pantalla de inicio, los del usuario elegido
    // (greeter.qml los pone en sus propios Prefs, que viven en /tmp)
    readonly property real textScale: Prefs.data.textScale || 1
    readonly property bool contrast: Prefs.data.highContrast
    readonly property bool reduceMotion: Prefs.data.reduceMotion
    function px(n) { return Math.round(n * textScale) }       // tamaños de letra
    function dur(ms) { return reduceMotion ? 0 : ms }          // duración de las animaciones

    readonly property color bg: light ? "#eef0f4" : "#07080b"
    // con alto contraste: fondos casi opacos, bordes y texto secundario mucho más marcados
    readonly property color surface: contrast ? (light ? Qt.rgba(1, 1, 1, 0.97) : Qt.rgba(0.02, 0.02, 0.03, 0.97))
                                              : (light ? Qt.rgba(1, 1, 1, 0.70) : Qt.rgba(0.063, 0.071, 0.094, 0.66))
    readonly property color surfaceSolid: contrast ? (light ? Qt.rgba(1, 1, 1, 0.99) : Qt.rgba(0, 0, 0, 0.98))
                                                   : (light ? Qt.rgba(0.976, 0.979, 0.987, 0.92) : Qt.rgba(0.035, 0.04, 0.055, 0.86))
    readonly property color window: contrast ? (light ? "#ffffff" : "#000000") : (light ? "#f7f8fa" : "#0b0c11")
    // barra lateral de las ventanas de Blakzen: panel redondeado dentro de la ventana (WinChrome)
    readonly property color sidebar: light ? Qt.rgba(0.08, 0.09, 0.12, 0.045) : Qt.rgba(1, 1, 1, 0.04)
    readonly property color sidebarEdge: light ? Qt.rgba(0, 0, 0, contrast ? 0.45 : 0.05) : Qt.rgba(1, 1, 1, contrast ? 0.5 : 0.05)
    readonly property color hover: light ? Qt.rgba(0, 0, 0, contrast ? 0.14 : 0.055) : Qt.rgba(1, 1, 1, contrast ? 0.18 : 0.07)
    readonly property color line: light ? Qt.rgba(0, 0, 0, contrast ? 0.45 : 0.10) : Qt.rgba(1, 1, 1, contrast ? 0.5 : 0.12)
    readonly property color border: light ? Qt.rgba(0, 0, 0, contrast ? 0.7 : 0.12) : Qt.rgba(1, 1, 1, contrast ? 0.75 : 0.16)
    readonly property color veil: light ? Qt.rgba(0.05, 0.06, 0.09, 0.16) : Qt.rgba(0, 0, 0, 0.3)
    readonly property color text: contrast ? (light ? "#000000" : "#ffffff") : (light ? "#14161d" : "#e9ebf1")
    // en los procesos con superficies de cristal (escritorio y menú) el texto secundario se marca más
    readonly property color dim: contrast ? (light ? "#23262e" : "#dde0e8") : glass && (Proc.core || Proc.name === "menu") ? glassDim : (light ? "#5c6271" : "#9ba1b1")
    // segundo color de las gráficas (subida de red, escritura de disco)
    readonly property color second: light ? "#8a90a0" : "#6f7689"

    // ── cristal (Ajustes › Apariencia) ───────────────────────
    // «solido» (sin cristal), «esmerilado» (desenfoque de Hyprland) o «liquido» (además, refracción en el
    // canto con el plugin hyprglass). Con alto contraste y en la pantalla de inicio, siempre sin cristal.
    readonly property string glassLevel: contrast || greeter || ["esmerilado", "liquido"].indexOf(Prefs.data.glass) < 0 ? "solido" : Prefs.data.glass
    readonly property bool glass: glassLevel !== "solido"
    readonly property bool liquid: glassLevel === "liquido"
    readonly property bool winGlass: glass && Prefs.data.glassWindows
    // opacidad del tinte según la transparencia elegida (0-100): al 60 % (de serie) el texto secundario
    // llega a 4,5:1 también sobre un fondo blanco (o negro, en claro)
    readonly property real glassAlpha: {
        const t = Math.max(0, Math.min(100, Prefs.data.glassAmount)) / 100;
        return light ? 0.88 - 0.36 * t : 0.88 - 0.38 * t;
    }
    readonly property color glassFull: light ? Qt.rgba(1, 1, 1, glassAlpha) : Qt.rgba(0.043, 0.047, 0.067, glassAlpha)
    readonly property color glassEdge: light ? Qt.rgba(1, 1, 1, liquid ? 0.75 : 0.6) : Qt.rgba(1, 1, 1, liquid ? 0.3 : 0.2)
    readonly property color sideDim: winGlass ? glassDim : dim      // en las barras laterales de cristal
    // casillas y botones sobre el cristal: blanco translúcido (en gris, las superficies pierden la luz)
    readonly property color tile: glass ? Qt.rgba(1, 1, 1, light ? 0.38 : 0.10) : hover
    readonly property color tileOn: glass ? Qt.rgba(1, 1, 1, light ? 0.6 : 0.17) : alpha(text, 0.10)
    // en claro, un contorno muy fino: sobre una ventana blanca las casillas blancas no se distinguirían
    readonly property color tileEdge: glass && light ? Qt.rgba(0, 0, 0, 0.08) : "transparent"
    // casillas de la barra lateral de Ajustes: el buscador y la sección elegida
    readonly property color sideTile: winGlass ? Qt.rgba(1, 1, 1, light ? 0.38 : 0.10) : light ? Qt.rgba(0, 0, 0, 0.055) : Qt.rgba(1, 1, 1, 0.07)
    readonly property color sideTileOn: winGlass ? Qt.rgba(1, 1, 1, light ? 0.6 : 0.17) : light ? Qt.rgba(0, 0, 0, 0.09) : Qt.rgba(1, 1, 1, 0.12)
    readonly property color glassDim: light ? "#2b2f3a" : "#dde0e9"

    // las reglas del compositor (qué se desenfoca o se refracta) las pone windows.lua
    onGlassLevelChanged: glassLater.restart()
    onWinGlassChanged: glassLater.restart()
    onLoadedChanged: glassLater.restart()
    Timer {
        id: glassLater
        interval: 250
        onTriggered: if (theme.loaded && !theme.greeter && Proc.core)
            // recién actualizado, Hyprland puede seguir con las reglas de antes, sin cristal: se recargan y se repite
            Quickshell.execDetached(["sh", "-c", "hyprctl eval \"$1\" | grep -q sin-reglas && [ \"$2\" != solido ] && bzn-escritorio reglas && sleep 1 && hyprctl eval \"$1\"", "sh",
                "if blakzen and blakzen.set_glass then blakzen.set_glass('" + theme.glassLevel + "', " + theme.winGlass + ") else error('sin-reglas') end", theme.glassLevel])
    }

    readonly property string ui: "Inter"
    readonly property string mono: "JetBrains Mono"

    readonly property int gap: 10
    readonly property int barHeight: 50

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    // ── aplicar y recordar ───────────────────────────────────
    property bool loaded: false
    // lo que llega del archivo ya está aplicado (lo ha cambiado otro proceso)
    onModeChanged: if (!fromFile) applyLater.restart()
    onAccentIndexChanged: if (!fromFile) applyLater.restart()

    Timer {
        id: applyLater
        interval: 60
        onTriggered: if (theme.loaded) theme.apply()
    }

    // en la pantalla de inicio (usuario «greeter») solo se usa el tema, no se aplica al sistema
    readonly property bool greeter: Quickshell.env("BLAKZEN_GREETER") === "1"

    function apply() {
        if (greeter) return;
        const i = Math.max(0, Math.min(accentsDark.length - 1, accentIndex));
        Quickshell.execDetached(["bzn-style", mode, String(i), accentsDark[i].toString(), accentsLight[i].toString()]);
    }

    // Lo guardado (bzn-style lo escribe en ~/.config/blakzen) se lee al arrancar y se sigue: así todos
    // los procesos (Proc) ven el mismo modo y acento aunque lo cambie otro. Al arrancar, el escritorio lo
    // reaplica (el compositor puede ser nuevo).
    readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/blakzen"
    property bool fromFile: false
    property int filesRead: 0
    function readFiles() {
        const m = modeFile.text().trim(), n = parseInt(accentFile.text());
        fromFile = true;
        if (m === "light" || m === "dark") mode = m;
        if (n >= 0 && n < accentsDark.length) accentIndex = n;
        fromFile = false;
        if (loaded || filesRead < 2) return;
        loaded = true;
        syncSun();
        if (Proc.core) apply();
    }
    FileView {
        id: modeFile
        path: theme.dir + "/mode"
        printErrors: false
        watchChanges: !theme.greeter
        onFileChanged: reload()
        onLoaded: { if (!theme.loaded) theme.filesRead++; theme.readFiles(); }
        onLoadFailed: { if (!theme.loaded) theme.filesRead++; theme.readFiles(); }
    }
    FileView {
        id: accentFile
        path: theme.dir + "/accent-index"
        printErrors: false
        watchChanges: !theme.greeter
        onFileChanged: reload()
        onLoaded: { if (!theme.loaded) theme.filesRead++; theme.readFiles(); }
        onLoadFailed: { if (!theme.loaded) theme.filesRead++; theme.readFiles(); }
    }
}
