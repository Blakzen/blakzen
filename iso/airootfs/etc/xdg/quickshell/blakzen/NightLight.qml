pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Luz nocturna: colores más cálidos con hyprsunset, siempre o solo de noche: con un horario fijo o
// desde que se pone el sol hasta que sale (Sun). De noche entra y sale poco a poco, en media hora,
// para que el ojo no note el cambio. hyprsunset vive mientras la luz está activa; al cerrarse, la
// pantalla vuelve a su color.
Singleton {
    id: nl

    readonly property bool enabled: Prefs.data.nightLight
    readonly property bool scheduled: Prefs.data.nightAuto
    // con el sol, si se sabe dónde está el equipo; si no, el horario
    readonly property bool bySun: Prefs.data.nightSun && Sun.ready && Sun.rise >= 0 && Sun.set >= 0
    readonly property int from: bySun ? Sun.set : Prefs.data.nightFrom
    readonly property int to: bySun ? Sun.rise : Prefs.data.nightTo
    readonly property int target: Prefs.data.nightTemp
    readonly property bool fade: Prefs.data.nightFade
    readonly property int neutral: 6500           // hyprsunset a 6500 K no cambia nada
    readonly property real ramp: 30               // minutos para entrar y para salir

    // minutos desde las 0:00, con fracción: la rampa avanza cada pocos segundos
    property real now: minutesNow()
    readonly property real span: ((to - from) % 1440 + 1440) % 1440 || 1440
    readonly property real elapsed: ((now - from) % 1440 + 1440) % 1440
    readonly property bool inWindow: elapsed < span
    // 0 = apagada, 1 = calidez completa
    readonly property real level: {
        if (!enabled) return 0;
        if (!scheduled) return 1;
        if (!inWindow) return 0;
        if (!fade) return 1;
        const r = Math.min(ramp, span / 2);
        return Math.max(0, Math.min(1, elapsed / r, (span - elapsed) / r));
    }
    readonly property bool active: level > 0
    // en pasos de 50 K: más finos no se notan y así no se llama a hyprctl a cada momento
    readonly property int temperature: Math.round((neutral - (neutral - target) * level) / 50) * 50
    readonly property string summary: !enabled ? "apagada" : unsupported ? "no disponible" : !scheduled ? "activada"
                                    : active ? "hasta las " + clock(to) : "desde las " + clock(from)

    function minutesNow() { const d = new Date(); return d.getHours() * 60 + d.getMinutes() + d.getSeconds() / 60; }
    function clock(m) { m = Math.round(m) % 1440; return Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0"); }
    function setEnabled(v) { Prefs.data.nightLight = v; }

    Timer { interval: 10000; running: true; repeat: true; onTriggered: nl.now = nl.minutesNow() }

    // se arranca y se para a mano (no con un enlace a «running», que se rompe cuando el proceso termina
    // solo); si se cae mientras debería estar puesta, se relanza.
    Process {
        id: sunset
        command: ["hyprsunset", "-t", String(nl.temperature)]
        onExited: if (nl.active) relaunch.restart()
    }
    Timer { id: relaunch; interval: 2000; onTriggered: if (Proc.core && nl.active && !sunset.running) sunset.running = true }
    // hyprsunset solo lo lleva el escritorio; los demás procesos solo miran
    Component.onCompleted: { if (Proc.core) sunset.running = active; else if (active) ctmCheck.running = true; }
    // algunas gráficas (las virtuales, sobre todo) no permiten cambiar el color de la pantalla: Hyprland lo
    // anota en su registro al intentarlo. Se mira poco después de encenderla.
    property bool unsupported: false
    Timer { id: checkLater; interval: 1500; onTriggered: ctmCheck.running = true }
    onActiveChanged: { if (Proc.core) sunset.running = active; if (active) checkLater.restart(); }
    Process {
        id: ctmCheck
        command: ["sh", "-c", 'grep -qs "no ctm prop support" "$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.log"']
        onExited: code => nl.unsupported = code === 0
    }

    // con la luz ya puesta, la calidez cambia en vivo (al mover la barra de Ajustes y durante la rampa)
    onTemperatureChanged: if (Proc.core && sunset.running) Quickshell.execDetached(["hyprctl", "hyprsunset", "temperature", String(temperature)])
}
