pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Monitores externos que aceptan DDC/CI: su brillo y su contraste de verdad (los del propio monitor),
// con bzn-ddc (ddcutil). Hablar con un monitor tarda: se busca una vez al empezar, se vuelve a leer al
// abrir el panel o Ajustes, y los cambios se mandan con un pequeño retraso y de uno en uno.
// Con el HDR puesto el brillo es otra cosa: el monitor va al máximo (casi todos lo fijan) y la barra mueve
// el blanco de lo que no es HDR, en Hyprland (Prefs.whiteNits). Lo que sí es HDR trae su propio brillo.
Singleton {
    id: ddc

    // [{ bus, output, model, brightness, brightnessMax, contrast, contrastMax }]
    property var monitors: []
    property bool searched: false
    readonly property bool available: monitors.length > 0

    function find(output) { return monitors.find(m => m.output === output) || null; }
    function percent(m, what) {
        if (what === "brightness" && hdr(m.output)) return white(m.output);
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
                ddc.follow();
            }
        }
    }

    // what: "brightness" o "contrast"; p de 0 a 1
    function set(m, what, p) {
        if (!m) return;
        if (what === "brightness" && hdr(m.output)) { setWhite(m.output, p); return; }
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
    // ── con HDR ───────────────────────────────────────────────
    function hdr(output) { return !!Prefs.monitorOf(output).hdr; }
    property var moving: ({})       // salida → 0-1 mientras se mueve la barra, todavía sin guardar
    function white(output) { return moving[output] ?? Prefs.monitorOf(output).white ?? 1; }
    function setWhite(output, p) {
        const w = Object.assign({}, moving);
        w[output] = Math.round(Math.max(0, Math.min(1, p)) * 100) / 100;
        moving = w;
        if (!whiteNow.running) whiteNow.start();
        whiteSave.restart();
    }
    // mientras se mueve, solo el dato que cambia (Hyprland conserva el resto de la regla); al parar, se guarda
    Timer {
        id: whiteNow
        interval: 60
        onTriggered: Quickshell.execDetached(["hyprctl", "eval", Object.keys(ddc.moving).map(o =>
            "hl.monitor({ output = " + Prefs.q(o) + ", sdr_max_luminance = " + Prefs.whiteNits(o, ddc.moving[o]) + " })").join("\n")])
    }
    Timer {
        id: whiteSave
        interval: 400
        onTriggered: {
            const w = ddc.moving;
            for (const o in w) if (ddc.hdr(o)) Prefs.setMonitor(o, Object.assign({}, Prefs.monitorOf(o), { white: w[o] }));
            ddc.moving = {};
        }
    }
    // al poner el HDR, el monitor al máximo; al quitarlo, a lo que marque la barra. Al monitor se lo
    // manda solo el escritorio, y con calma: al cambiar de señal el monitor tarda unos segundos en volver a contestar
    property var hdrWas: ({})       // salida → { on, white }
    function follow() {
        for (const m of monitors) {
            if (m.brightnessMax <= 0) continue;
            const on = hdr(m.output), was = hdrWas[m.output];
            if (was && was.on !== on) {
                const v = on ? m.brightnessMax : Math.round(was.white * m.brightnessMax);
                monitors = monitors.map(x => x.bus === m.bus ? Object.assign({}, x, { brightness: v }) : x);
                if (Proc.core) {
                    const q = Object.assign({}, pending);
                    q[m.bus] = Object.assign({}, q[m.bus] || {}, { "10": v });
                    pending = q;
                    sendLater.restart();
                }
            }
            hdrWas[m.output] = { on: on, white: on ? white(m.output) : 1 };
        }
    }
    Connections { target: Prefs.data; function onMonitorsChanged() { ddc.follow(); } }
    Timer { id: sendLater; interval: 4000; onTriggered: ddc.flush() }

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
