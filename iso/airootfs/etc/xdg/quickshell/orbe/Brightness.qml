pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Brillo de la pantalla del portátil: se lee de /sys/class/backlight y se cambia a través de logind
// (SetBrightness de la propia sesión), sin permisos extra.
Singleton {
    id: bl

    property string name: ""
    property real value: 0
    property real max: 0
    readonly property bool available: max > 0
    readonly property real percent: available ? value / max : 0
    // nunca del todo a cero: la pantalla quedaría negra
    readonly property real minimum: Math.max(1, max * 0.02)

    function read() { reader.running = true; }
    Component.onCompleted: read()
    Process {
        id: reader
        command: ["sh", "-c", "d=$(ls -d /sys/class/backlight/* 2>/dev/null | head -1); [ -n \"$d\" ] && echo \"$(basename \"$d\") $(cat \"$d/brightness\") $(cat \"$d/max_brightness\")\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(" ");
                if (p.length === 3) { bl.name = p[0]; bl.value = +p[1]; bl.max = +p[2]; }
            }
        }
    }

    function set(v) {
        if (!available) return;
        value = Math.max(minimum, Math.min(max, v));
        send.restart();
    }
    // pasos del 5 %, más finos por abajo (donde el ojo nota más la diferencia)
    function step(up) {
        const p = percent * 100;
        const d = (up ? p < 10 : p <= 10) ? 2 : 5;
        set(max * (Math.round(p / d) * d + (up ? d : -d)) / 100);
    }
    Timer {
        id: send
        interval: 40
        onTriggered: Quickshell.execDetached(["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
            "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", bl.name, String(Math.round(bl.value))])
    }
}
