pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Copias de la carpeta personal en un disco externo (bzn-copias), al estilo de Time Machine:
// con el disco conectado se copia sola cada hora; si una copia automática falla, avisa, y si hace
// una semana que no se copia, lo recuerda una vez por sesión.
Singleton {
    id: bk

    property bool configured: false
    property string name: ""
    property bool present: false
    property bool encrypted: false
    property real last: 0                 // fecha de la última copia (segundos)
    readonly property bool running: job.running
    property int progress: -1             // 0–100 mientras copia
    property string error: ""
    property bool manual: false
    property bool warned: false
    property real lastTry: 0              // último intento automático: tras un fallo se espera una hora
    readonly property bool auto: Prefs.data.backupAuto
    property real now: Date.now() / 1000

    function refresh() { if (!stat.running) stat.running = true; }
    function copyNow(byHand) {
        if (job.running || !configured) return;
        manual = byHand === true;
        error = "";
        progress = 0;
        job.running = true;
    }

    // «hace 5 min», «hoy a las 9:30», «ayer a las 21:30», «el 3 de diciembre»
    function ago(t) {
        if (!t) return "";
        const s = now - t;
        if (s < 90) return "hace un momento";
        if (s < 3600) return "hace " + Math.round(s / 60) + " min";
        const d = new Date(t * 1000), today = new Date(now * 1000);
        const hm = d.getHours() + ":" + String(d.getMinutes()).padStart(2, "0");
        const days = Math.floor((new Date(today.toDateString()) - new Date(d.toDateString())) / 86400000);
        if (days === 0) return "hoy a las " + hm;
        if (days === 1) return "ayer a las " + hm;
        return "el " + d.toLocaleDateString(Qt.locale("es_ES"), "d 'de' MMMM");
    }
    readonly property string summary: !configured ? "Sin disco para copias"
        : running ? (progress > 0 ? "Copiando… " + progress + " %" : "Preparando la copia…")
        : last ? "Última copia: " + ago(last)
        : "Todavía no hay ninguna copia"

    // la copia automática y el recordatorio, solo desde el escritorio
    function check() {
        now = Date.now() / 1000;
        if (!Proc.core) return;
        if (auto && configured && present && !job.running && now - Math.max(last, lastTry) > 3600) {
            lastTry = now;
            copyNow(false);
        }
        if (configured && !warned && last > 0 && now - last > 7 * 86400) {
            warned = true;
            Quickshell.execDetached(["notify-send", "-a", "Copias", "-i", "drive-harddisk",
                "Hace " + Math.floor((now - last) / 86400) + " días que no se hace una copia",
                "Conecta el disco «" + name + "» y se copiará solo."]);
        }
    }

    Process {
        id: stat
        command: ["bzn-copias", "estado"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    bk.configured = j.configured; bk.name = j.name; bk.present = j.present; bk.last = j.last; bk.encrypted = j.encrypted === true;
                } catch (e) {}
                bk.check();
            }
        }
    }

    Process {
        id: job
        command: ["bzn-copias", "copiar"]
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("PROGRESO ")) bk.progress = parseInt(line.slice(9));
                else if (line.startsWith("ERROR ")) bk.error = line.slice(6);
            }
        }
        onExited: {
            bk.progress = -1;
            if (bk.error && !bk.manual)
                Quickshell.execDetached(["notify-send", "-a", "Copias", "-i", "drive-harddisk", "No se pudo hacer la copia", bk.error]);
            bk.refresh();
        }
    }

    // se mira al entrar y cada minuto si toca copiar
    Timer { interval: 60000; running: true; repeat: true; onTriggered: bk.refresh() }
    Component.onCompleted: { stat.running = true; }
}
