pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Prueba de rendimiento (bzn-bench, Ajustes › Sistema). Vive aquí y no en Ajustes para que siga
// aunque se cierre la ventana; al acabar, si Ajustes no está abierto en la página, avisa.
Singleton {
    id: bench

    property var data: null                // lo que da «bzn-bench ultimo»
    readonly property var result: data?.resultado ?? null
    readonly property bool running: runner.running
    property real progress: 0
    property string step: ""
    property string error: ""
    property bool cancelled: false
    readonly property bool slotsBusy: slots.running

    function refresh() { if (!reader.running) reader.running = true; }
    function start() {
        if (runner.running) return;
        error = ""; cancelled = false; progress = 0; step = "Preparando…";
        runner.running = true;
    }
    function cancel() { if (runner.running) { cancelled = true; runner.running = false; } }
    function checkSlots() {
        if (slots.running) return;
        Ui.authHint = "Para leer las ranuras de memoria del equipo.";
        slots.running = true;
    }

    Process {
        id: runner
        command: ["bzn-bench", "pasar"]
        stdout: SplitParser {
            onRead: line => {
                let d;
                try { d = JSON.parse(line); } catch (e) { return; }
                if (d.error) bench.error = d.error;
                if (d.progreso !== undefined) bench.progress = d.progreso;
                if (d.texto) bench.step = d.texto;
            }
        }
        onExited: code => {
            bench.refresh();
            if (bench.cancelled) return;
            if (code !== 0) { if (!bench.error) bench.error = "La prueba no ha terminado."; return; }
            if (!(Ui.settingsOpen && Ui.settingsSection === "acerca")) notifyWhenRead = true;
        }
    }
    // el aviso con la nota, cuando ya está leída
    property bool notifyWhenRead: false
    onDataChanged: if (notifyWhenRead && result) {
        notifyWhenRead = false;
        Quickshell.execDetached(["notify-send", "-a", "Rendimiento", "-i", "utilities-system-monitor",
                                 "Prueba terminada: " + result.puntos.total + " puntos",
                                 "Mira cada componente en Ajustes › Sistema."]);
    }

    Process {
        id: reader
        command: ["bzn-bench", "ultimo"]
        stdout: StdioCollector {
            onStreamFinished: { try { bench.data = JSON.parse(text); } catch (e) {} }
        }
    }

    Process {
        id: slots
        command: ["bzn-bench", "ranuras"]
        onExited: bench.refresh()
    }
}
