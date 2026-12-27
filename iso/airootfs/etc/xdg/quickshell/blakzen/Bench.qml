pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Prueba de rendimiento y análisis en uso real (bzn-bench, Ajustes › Rendimiento). Vive aquí y no en Ajustes
// para que siga aunque se cierre la ventana; al acabar, si Ajustes no está abierto en la página, avisa.
Singleton {
    id: bench

    property var data: null                // lo que da «bzn-bench ultimo»
    readonly property var result: data?.resultado ?? null
    readonly property bool running: runner.running
    property real progress: 0
    property string step: ""
    property var pieces: ({})              // pieza → «midiendo», su nota o «sin medir»
    property string error: ""
    property bool cancelled: false
    readonly property bool slotsBusy: slots.running

    // uso real: segundos que lleva, lo último leído y el resumen al terminar
    readonly property bool analyzing: analyzer.running
    property bool stopping: false
    property int seconds: 0
    property var live: null
    readonly property var summary: data?.uso ?? null      // el último, guardado hasta que se descarta
    readonly property bool busy: running || analyzing || reader.running   // Ajustes no se cierra del todo

    readonly property bool shown: Ui.settingsOpen && Ui.settingsSection === "rendimiento"

    function refresh() { if (!reader.running) reader.running = true; }
    function start() {
        if (runner.running || analyzer.running) return;
        error = ""; cancelled = false; progress = 0; step = "Preparando…"; pieces = {};
        runner.running = true;
    }
    function cancel() { if (runner.running) { cancelled = true; runner.running = false; } }
    function analyze() {
        if (runner.running || analyzer.running) return;
        error = ""; seconds = 0; live = null; stopping = false;
        analyzer.running = true;
    }
    // SIGTERM: bzn-bench deja de medir y escribe el resumen antes de salir
    function stopAnalysis() { if (analyzer.running && !stopping) { stopping = true; analyzer.signal(15); } }
    function discard() { Quickshell.execDetached(["bzn-bench", "descartar-uso"]); if (data) data = Object.assign({}, data, { uso: null }); }
    function scaleSeen() { Quickshell.execDetached(["bzn-bench", "escala-vista"]); if (data) data = Object.assign({}, data, { cambio_escala: null }); }
    function checkSlots() {
        if (slots.running) return;
        Ui.authHint = "Para leer las ranuras de memoria del equipo.";
        slots.running = true;
    }
    function notify(title, text) {
        Quickshell.execDetached(["notify-send", "-a", "Rendimiento", "-i", "utilities-system-monitor", title, text]);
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
                if (d.piezas) bench.pieces = d.piezas;
            }
        }
        onExited: code => {
            if (!bench.cancelled && code === 0 && !bench.shown) bench.notifyWhenRead = true;
            bench.refresh();
            if (!bench.cancelled && code !== 0 && !bench.error) bench.error = "La prueba no ha terminado.";
        }
    }
    // el aviso con la nota, cuando ya está leída
    property bool notifyWhenRead: false
    onDataChanged: if (notifyWhenRead && result) {
        notifyWhenRead = false;
        const u = (data.diagnostico?.usos ?? []);
        const bad = u.find(x => x.cuello !== "");
        notify("Prueba terminada", bad ? bad.nombre + ": " + bad.titulo.toLowerCase() + ". Míralo en Ajustes › Rendimiento."
                                       : "Tu PC está equilibrado. Mira las notas en Ajustes › Rendimiento.");
    }

    Process {
        id: analyzer
        command: ["bzn-bench", "analizar"]
        stdout: SplitParser {
            onRead: line => {
                let d;
                try { d = JSON.parse(line); } catch (e) { return; }
                if (d.error) bench.error = d.error;
                if (d.segundos !== undefined) { bench.seconds = d.segundos; bench.live = d; }
                if (d.resumen && !bench.shown) bench.notify(d.resumen.titulo, "Mira el detalle en Ajustes › Rendimiento.");
            }
        }
        onExited: code => {
            bench.stopping = false;
            bench.refresh();
            if (code !== 0 && !bench.error) bench.error = "El análisis se ha interrumpido.";
        }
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
