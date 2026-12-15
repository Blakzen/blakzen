pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Monitores externos que aceptan DDC/CI: su brillo y su contraste de verdad (los del propio monitor),
// con bzn-ddc (ddcutil). Hablar con un monitor tarda: se busca una vez al empezar, se vuelve a leer al
// abrir el panel o Ajustes, y los cambios se mandan con un pequeño retraso y de uno en uno.
Singleton {
    id: ddc

    // [{ bus, output, model, brightness, brightnessMax, contrast, contrastMax }]
    property var monitors: []
    property bool searched: false
    readonly property bool available: monitors.length > 0

    function find(output) { return monitors.find(m => m.output === output) || null; }
    function percent(m, what) {
        const max = what === "contrast" ? m.contrastMax : m.brightnessMax;
        const v = what === "contrast" ? m.contrast : m.brightness;
        return max > 0 && v >= 0 ? v / max : -1;
    }
    // media del brillo de todos (el panel rápido mueve todos a la vez)
    readonly property real brightness: {
        const p = monitors.map(m => percent(m, "brightness")).filter(v => v >= 0);
        return p.length ? p.reduce((a, b) => a + b, 0) / p.length : 0;
    }

    function read() { if (!reader.running && !writer.running) reader.running = true; }
    Component.onCompleted: read()
    Process {
        id: reader
        command: ["bzn-ddc", "lista"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const p = line.split("|");
                    if (p.length < 7) continue;
                    out.push({ bus: p[0], output: p[1], model: p[2].trim(),
                               brightness: p[3] === "" ? -1 : +p[3], brightnessMax: +p[4] || 0,
                               contrast: p[5] === "" ? -1 : +p[5], contrastMax: +p[6] || 0 });
                }
                // lo que se haya movido mientras se leía manda sobre lo leído
                for (const m of out) {
                    const w = ddc.pending[m.bus];
                    if (w && w["10"] !== undefined) m.brightness = w["10"];
                    if (w && w["12"] !== undefined) m.contrast = w["12"];
                }
                ddc.monitors = out;
                ddc.searched = true;
            }
        }
    }

    // what: "brightness" o "contrast"; p de 0 a 1
    function set(m, what, p) {
        if (!m) return;
        const max = what === "contrast" ? m.contrastMax : m.brightnessMax;
        if (max <= 0) return;
        const v = Math.round(Math.max(0, Math.min(1, p)) * max);
        const vcp = what === "contrast" ? "12" : "10";
        // se ve al momento; al monitor le llega después
        monitors = monitors.map(x => {
            if (x.bus !== m.bus) return x;
            const y = Object.assign({}, x);
            y[what] = v;
            return y;
        });
        const q = Object.assign({}, pending);
        q[m.bus] = Object.assign({}, q[m.bus] || {});
        q[m.bus][vcp] = v;
        pending = q;
        send.restart();
    }
    function setAll(what, p) { for (const m of monitors) set(m, what, p); }

    property var pending: ({})      // bus → { vcp: valor } por mandar
    Timer { id: send; interval: 150; onTriggered: ddc.flush() }
    function flush() {
        if (writer.running) return;          // al terminar el que va, se manda lo que quede
        const args = ["bzn-ddc", "poner"];
        for (const bus in pending)
            for (const vcp in pending[bus]) args.push(bus, vcp, String(pending[bus][vcp]));
        if (args.length === 2) return;
        pending = {};
        writer.command = args;
        writer.running = true;
    }
    Process { id: writer; onExited: ddc.flush() }
}
