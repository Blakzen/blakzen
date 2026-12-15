pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Prueba de rendimiento (bzn-bench, Ajustes › Rendimiento). Vive aquí y no en Ajustes para que siga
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

    // nombre de cada categoría y su detalle en cifras
    function rows(r) {
        if (!r) return [];
        const p = r.puntos, m = r.medidas, out = [];
        const n = (x, d) => Number(x).toLocaleString(Qt.locale("es_ES"), 'f', d ?? 0);
        if (p.cpu1) out.push({ title: "Procesador, un núcleo", score: p.cpu1.total,
                               detail: "Lo que notas al abrir apps y navegar" });
        if (p.cpun) out.push({ title: "Procesador, todos los núcleos", score: p.cpun.total,
                               detail: m.hilos + " hilos · compilar, exportar vídeo, comprimir" });
        if (p.memoria) out.push({ title: "Memoria", score: p.memoria.total,
                                  detail: n(m.memoria.lectura, 1) + " GB/s de lectura · " + n(m.memoria.latencia) + " ns de latencia" });
        if (p.disco) out.push({ title: "Disco", score: p.disco.total,
                                detail: "Lee a " + n(m.disco.lectura) + " MB/s · escribe a " + n(m.disco.escritura) + " MB/s · "
                                        + n(m.disco.iops / 1000) + " mil lecturas pequeñas/s" });
        else if (m.disco?.omitido) out.push({ title: "Disco", score: 0, detail: "Sin medir" });
        return out;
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
            if (!(Ui.settingsOpen && Ui.settingsSection === "rendimiento")) notifyWhenRead = true;
        }
    }
    // el aviso con la nota, cuando ya está leída
    property bool notifyWhenRead: false
    onDataChanged: if (notifyWhenRead && result) {
        notifyWhenRead = false;
        Quickshell.execDetached(["notify-send", "-a", "Rendimiento", "-i", "utilities-system-monitor",
                                 "Prueba terminada: " + result.puntos.total + " puntos",
                                 "Mira las recomendaciones en Ajustes › Rendimiento."]);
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
