pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Fuente única de colores, tipografías y medidas del shell.
// Modo (oscuro/claro) y acento se eligen en el panel rápido; orbe-style los lleva al resto del sistema.
Singleton {
    id: theme

    property string mode: "dark"
    readonly property bool light: mode === "light"
    property int accentIndex: 0

    // Cada acento tiene dos tonos: el claro luce sobre fondo oscuro y el profundo sobre fondo claro.
    readonly property list<color> accentsDark: ["#7cf5c8", "#8ab4ff", "#c6a8ff", "#ff9d6e", "#f2f2f2"]
    readonly property list<color> accentsLight: ["#0b9a72", "#2f6fe0", "#7a4fd6", "#d2591f", "#2c3039"]
    readonly property list<color> accents: light ? accentsLight : accentsDark
    readonly property color accent: accents[Math.max(0, Math.min(accents.length - 1, accentIndex))]
    readonly property color onAccent: light ? "#ffffff" : "#06120d"

    readonly property color bg: light ? "#eef0f4" : "#07080b"
    readonly property color surface: light ? Qt.rgba(1, 1, 1, 0.70) : Qt.rgba(0.063, 0.071, 0.094, 0.66)
    readonly property color surfaceSolid: light ? Qt.rgba(0.976, 0.979, 0.987, 0.92) : Qt.rgba(0.035, 0.04, 0.055, 0.86)
    readonly property color window: light ? "#f7f8fa" : "#0b0c11"
    // barra lateral de las ventanas de Orbe: panel redondeado dentro de la ventana (WinChrome)
    readonly property color sidebar: light ? Qt.rgba(0.08, 0.09, 0.12, 0.045) : Qt.rgba(1, 1, 1, 0.04)
    readonly property color sidebarEdge: light ? Qt.rgba(0, 0, 0, 0.05) : Qt.rgba(1, 1, 1, 0.05)
    readonly property color hover: light ? Qt.rgba(0, 0, 0, 0.055) : Qt.rgba(1, 1, 1, 0.07)
    readonly property color line: light ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.12)
    readonly property color border: light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.16)
    readonly property color veil: light ? Qt.rgba(0.05, 0.06, 0.09, 0.16) : Qt.rgba(0, 0, 0, 0.3)
    readonly property color text: light ? "#14161d" : "#e9ebf1"
    readonly property color dim: light ? "#5c6271" : "#9ba1b1"
    // segundo color de las gráficas (subida de red, escritura de disco)
    readonly property color second: light ? "#8a90a0" : "#6f7689"

    readonly property string ui: "Inter"
    readonly property string mono: "JetBrains Mono"

    readonly property int gap: 10
    readonly property int barHeight: 50

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    // ── aplicar y recordar ───────────────────────────────────
    property bool loaded: false
    onModeChanged: applyLater.restart()
    onAccentIndexChanged: applyLater.restart()

    Timer {
        id: applyLater
        interval: 60
        onTriggered: if (theme.loaded) theme.apply()
    }

    // en la pantalla de inicio (usuario «greeter») solo se usa el tema, no se aplica al sistema
    readonly property bool greeter: Quickshell.env("ORBE_GREETER") === "1"

    function apply() {
        if (greeter) return;
        const i = Math.max(0, Math.min(accentsDark.length - 1, accentIndex));
        Quickshell.execDetached(["orbe-style", mode, String(i), accentsDark[i].toString(), accentsLight[i].toString()]);
    }

    // Al arrancar se recupera lo guardado y se reaplica (el compositor puede ser nuevo).
    Process {
        running: true
        command: ["sh", "-c", "d=\"${XDG_CONFIG_HOME:-$HOME/.config}/orbe\"; echo \"$(cat \"$d/mode\" 2>/dev/null) $(cat \"$d/accent-index\" 2>/dev/null)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const [m, i] = text.trim().split(" ");
                if (m === "light" || m === "dark") theme.mode = m;
                const n = parseInt(i);
                if (n >= 0 && n < theme.accentsDark.length) theme.accentIndex = n;
                theme.loaded = true;
                theme.apply();
            }
        }
    }
}
