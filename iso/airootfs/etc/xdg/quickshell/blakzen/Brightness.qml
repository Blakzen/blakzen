pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Brillo de la pantalla, el mismo control para el panel rápido, las teclas de brillo y Ajustes:
//  · portátil: la pantalla integrada, de /sys/class/backlight, cambiada a través de logind
//    (SetBrightness de la propia sesión), sin permisos extra;
//  · monitores externos con DDC/CI (Ddc.qml): su brillo de verdad, todos a la vez;
//  · si no hay ninguno de los dos: se oscurece la imagen por software (ScreenColor.qml). No ahorra energía.
// value, minimum y max van en las unidades del modo (las del portátil, o 0–100).
Singleton {
    id: bl

    readonly property string mode: blMax > 0 ? "backlight" : Ddc.available ? "ddc" : Ddc.searched ? "software" : ""
    readonly property bool available: mode !== ""

    // portátil
    property string name: ""
    property real blValue: 0
    property real blMax: 0

    readonly property real max: mode === "backlight" ? blMax : 100
    // nunca del todo a cero en un portátil: la pantalla quedaría negra
    readonly property real minimum: mode === "backlight" ? Math.max(1, blMax * 0.02) : 0
    readonly property real percent: mode === "backlight" ? blValue / blMax
                                  : mode === "ddc" ? Ddc.brightness
                                  : (ScreenColor.brightness - 0.3) / 0.7
    readonly property real value: mode === "backlight" ? blValue : percent * 100

    function read() { reader.running = true; Ddc.read(); }
    Component.onCompleted: reader.running = true
    Process {
        id: reader
        command: ["sh", "-c", "d=$(ls -d /sys/class/backlight/* 2>/dev/null | head -1); [ -n \"$d\" ] && echo \"$(basename \"$d\") $(cat \"$d/brightness\") $(cat \"$d/max_brightness\")\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(" ");
                if (p.length === 3) { bl.name = p[0]; bl.blValue = +p[1]; bl.blMax = +p[2]; }
            }
        }
    }

    function set(v) {
        if (!available) return;
        v = Math.max(minimum, Math.min(max, v));
        if (mode === "backlight") { blValue = v; send.restart(); }
        else if (mode === "ddc") Ddc.setAll("brightness", v / 100);
        else Prefs.data.colorBrightness = 0.3 + 0.7 * v / 100;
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
            "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", bl.name, String(Math.round(bl.blValue))])
    }
}
