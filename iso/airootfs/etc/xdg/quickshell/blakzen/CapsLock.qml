import QtQuick
import Quickshell.Io

// Estado de Bloq Mayús, para avisar en los campos de contraseña (inicio de sesión y bloqueo).
// Hyprland no avisa cuando cambia: se pregunta a `hyprctl devices` mientras `active` y tras
// cada pulsación de la tecla (check()).
Item {
    id: caps
    property bool active: true
    property bool on: false

    function check() { if (!probe.running) probe.running = true }

    Process {
        id: probe
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kb = JSON.parse(text).keyboards ?? [];
                    caps.on = kb.some(k => k.capsLock);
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
