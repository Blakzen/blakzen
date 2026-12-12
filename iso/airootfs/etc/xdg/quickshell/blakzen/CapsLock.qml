import QtQuick
import Quickshell.Io

// Estado de Bloq Mayús, para avisar en los campos de contraseña (inicio de sesión y bloqueo).
// Hyprland no avisa cuando cambia: se pregunta a `hyprctl devices` mientras `active` y tras
// cada pulsación de la tecla (check()).
Item {
    id: caps
    property bool active: true
    property bool on: false
    // distribución del teclado en uso («es», «cat»): el inicio y el bloqueo la enseñan en su barra
    property string layout: ""
    property string variant: ""
    readonly property string layoutName: {
        const l = Prefs.layouts.find(x => x.layout === layout && x.variant === variant) ?? Prefs.layouts.find(x => x.layout === layout);
        return l ? l.name : layout.toUpperCase();
    }

    function check() { if (!probe.running) probe.running = true }

    Process {
        id: probe
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kb = JSON.parse(text).keyboards ?? [];
                    caps.on = kb.some(k => k.capsLock);
                    const main = kb.find(k => k.main) ?? kb[0];
                    if (main) { caps.layout = (main.layout || "").split(",")[0]; caps.variant = (main.variant || "").split(",")[0]; }
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: 600; repeat: true; triggeredOnStart: true
        running: caps.active
        onTriggered: caps.check()
    }
}
