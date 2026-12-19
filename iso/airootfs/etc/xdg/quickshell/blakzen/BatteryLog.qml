pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Historial de la batería: carga y si estaba enchufado, guardado en ~/.local/state/blakzen/bateria
// para que siga ahí después de reiniciar. Lo enseñan Ajustes › Energía y el Monitor (BatteryChart).
//
// Una línea por medida, «segundos porcentaje enchufado» («1765800000 83 1»). Se apunta cada vez que
// cambia la carga o el cargador y, si no cambia nada, cada 10 minutos. Se guardan 30 días.
// Con el equipo apagado o suspendido no se apunta nada: la gráfica deja ese hueco.
Singleton {
    id: log

    readonly property string path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/blakzen/bateria"
    readonly property int keepDays: 30
    readonly property int heartbeat: 600          // segundos sin cambios entre dos medidas
    // [{ t: segundos, p: 0…100, c: enchufado }], de más antigua a más nueva
    property var samples: []
    property bool loaded: false

    function nowSecs() { return Math.floor(Date.now() / 1000); }

    FileView {
        id: file
        path: log.path
        printErrors: false
        // sin el archivo todavía, se empieza vacío
        onLoadFailed: { log.loaded = true; log.record(); }
        onLoaded: {
            const from = log.nowSecs() - log.keepDays * 86400;
            const out = [];
            for (const l of text().split("\n")) {
                const f = l.trim().split(" ");
                if (f.length < 3) continue;
                const t = parseInt(f[0]), p = parseInt(f[1]);
                if (t >= from && p >= 0 && p <= 100) out.push({ t: t, p: p, c: f[2] === "1" });
            }
            log.samples = out;
            log.loaded = true;
            log.record();
        }
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", log.path.replace(/\/[^/]*$/, "")])
    function save() {
        file.setText(samples.map(s => s.t + " " + s.p + " " + (s.c ? 1 : 0)).join("\n") + "\n");
    }

    function record() {
        if (!loaded || !Power.hasBattery) return;
        const t = nowSecs(), p = Power.percent, c = !Power.unplugged;
        const last = samples.length ? samples[samples.length - 1] : null;
        if (last && last.p === p && last.c === c && t - last.t < heartbeat) return;
        const from = t - keepDays * 86400;
        const next = samples.filter(s => s.t >= from);
        next.push({ t: t, p: p, c: c });
        samples = next;
        save();
    }

    Connections {
        target: Power
        function onPercentChanged() { log.record() }
        function onUnpluggedChanged() { log.record() }
        function onHasBatteryChanged() { log.record() }
    }
    // apunta solo el escritorio (Ajustes, en su proceso, solo lo lee)
    Timer { interval: log.heartbeat * 1000; running: Proc.core && Power.hasBattery; repeat: true; onTriggered: log.record() }

    // ── cifras para enseñar ──
    // la última vez que se desenchufó (o null si sigue enchufado o no se sabe)
    readonly property var lastUnplug: {
        if (!Power.unplugged) return null;
        for (let i = samples.length - 1; i > 0; i--)
            if (samples[i].c !== samples[i - 1].c) return samples[i];
        return samples.length ? samples[0] : null;
    }
    // tiempo con batería desde que se desenchufó, en segundos
    function sinceUnplug() { return lastUnplug ? nowSecs() - lastUnplug.t : 0; }
}
