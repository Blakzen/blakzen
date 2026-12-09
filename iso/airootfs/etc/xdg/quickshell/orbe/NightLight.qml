pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Luz nocturna: colores más cálidos con hyprsunset, siempre o solo de noche (horario de Ajustes).
// hyprsunset vive mientras la luz está activa; al cerrarse, la pantalla vuelve a su color.
Singleton {
    id: nl

    readonly property bool enabled: Prefs.data.nightLight
    readonly property bool scheduled: Prefs.data.nightAuto
    readonly property int from: Prefs.data.nightFrom
    readonly property int to: Prefs.data.nightTo
    readonly property int temperature: Prefs.data.nightTemp

    property int now: minutesNow()
    readonly property bool inWindow: from <= to ? (now >= from && now < to) : (now >= from || now < to)
    readonly property bool active: enabled && (!scheduled || inWindow)
    readonly property string summary: !enabled ? "apagada" : unsupported ? "no disponible" : !scheduled ? "activada"
                                    : active ? "hasta las " + clock(to) : "desde las " + clock(from)

    function minutesNow() { const d = new Date(); return d.getHours() * 60 + d.getMinutes(); }
    function clock(m) { return Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0"); }
    function setEnabled(v) { Prefs.data.nightLight = v; }

    Timer { interval: 20000; running: true; repeat: true; onTriggered: nl.now = nl.minutesNow() }

    // se arranca y se para a mano (no con un enlace a «running», que se rompe cuando el proceso termina
    // solo); si se cae mientras debería estar puesta, se relanza.
    Process {
        id: sunset
        command: ["hyprsunset", "-t", String(nl.temperature)]
        onExited: if (nl.active) relaunch.restart()
    }
    Timer { id: relaunch; interval: 2000; onTriggered: if (nl.active && !sunset.running) sunset.running = true }
    Component.onCompleted: sunset.running = active
    // algunas gráficas (las virtuales, sobre todo) no permiten cambiar el color de la pantalla: Hyprland lo
    // anota en su registro al intentarlo. Se mira poco después de encenderla.
    property bool unsupported: false
    Timer { id: checkLater; interval: 1500; onTriggered: ctmCheck.running = true }
    onActiveChanged: { sunset.running = active; if (active) checkLater.restart(); }
    Process {
        id: ctmCheck
        command: ["sh", "-c", 'grep -qs "no ctm prop support" "$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.log"']
        onExited: code => nl.unsupported = code === 0
    }

    // con la luz ya puesta, la calidez cambia en vivo
    onTemperatureChanged: if (sunset.running) Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(temperature)])
}
