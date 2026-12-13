pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Grabar la pantalla con wf-recorder: un clic graba la pantalla entera; arrastrar, un área (Esc cancela).
// Antes de empezar cuenta 3-2-1 (Capture.qml la enseña; Esc o un clic la cancelan) y graba cuando la
// cuenta ya no está en pantalla. Mientras graba, la barra muestra el tiempo y un clic la para. Se guarda
// en Vídeos/Grabaciones y avisa con «Abrir» y «Ver en carpeta», como las capturas.
Singleton {
    id: rec

    property bool choosing: false
    readonly property bool recording: job.running
    property int seconds: 0
    property string name: ""
    property string geom: ""
    property string output: ""
    property string path: ""
    // con el sonido del sistema (lo que sale por los altavoces, no el micrófono): lo último elegido en la
    // barra de captura, también para el atajo
    readonly property bool audio: !!(Prefs.data.capture || {}).sonido
    // 3, 2, 1 mientras cuenta; 0 si no
    property int countdown: 0
    readonly property bool counting: countdown > 0
    readonly property bool busy: recording || counting || choosing || starting.running
    readonly property string elapsed: Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")

    function toggle() { if (recording || counting) stop(); else area(); }
    function area() { if (!busy) choose(false, g => begin(g, "")); }
    function screen() { if (!busy) begin("", Hyprland.focusedMonitor?.name ?? ""); }
    function window() { if (!busy) choose(true, g => begin(g, "")); }
    function stop() { if (counting) cancel(); else if (job.running) job.signal(2); }      // SIGINT: wf-recorder cierra el vídeo bien
    function cancel() { countdown = 0; tick.stop(); }

    // x264 necesita ancho y alto pares
    function even(g) {
        const m = /^(-?\d+),(-?\d+) (\d+)x(\d+)$/.exec(g);
        return m ? m[1] + "," + m[2] + " " + (m[3] - m[3] % 2) + "x" + (m[4] - m[4] % 2) : g;
    }
    // empieza la cuenta atrás; la grabación arranca al acabar (go)
    function begin(g, out) {
        if (busy) return;
        geom = g ? even(g) : "";
        output = out;
        countdown = 3;
        tick.restart();
    }
    function go() {
        const d = new Date(), p = n => String(n).padStart(2, "0");
        name = "Grabación " + d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
             + " " + p(d.getHours()) + "." + p(d.getMinutes()) + "." + p(d.getSeconds()) + ".mp4";
        path = "";
        seconds = 0;
        job.running = true;
    }
    Timer { id: tick; interval: 1000; repeat: true; onTriggered: if (--rec.countdown <= 0) { tick.stop(); starting.restart(); } }
    // la cuenta ya se ha ocultado: un momento para que el compositor pinte sin ella antes de grabar
    Timer { id: starting; interval: 350; onTriggered: rec.go() }

    // ── elegir zona: un área arrastrando (o una pantalla con un clic) o una ventana con un clic ──
    // after(geometría) se llama si se elige algo; Esc no llama a nada. La usa también la barra de captura.
    property var after: null
    function choose(windows, fn) {
        if (busy) return;
        choosing = true;
        after = fn;
        if (windows) clients.running = true;
        else { pick.boxes = ""; pick.running = true; }
    }
    // ventanas visibles, las flotantes y las usadas hace menos primero (slurp elige la primera que coincide)
    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let l = [];
                try { l = JSON.parse(text).filter(c => c.mapped && !c.hidden && c.visible !== false && c.size[0] > 0); } catch (e) {}
                l.sort((a, b) => (b.floating - a.floating) || (a.focusHistoryID - b.focusHistoryID));
                pick.boxes = l.map(c => c.at[0] + "," + c.at[1] + " " + c.size[0] + "x" + c.size[1]).join("\n");
                pick.running = true;
            }
        }
        onExited: code => { if (code !== 0) rec.choosing = false; }
    }
    Process {
        id: pick
        property string boxes: ""
        // sin ventanas (o para un área), slurp ofrece las pantallas; con ventanas solo deja elegir una (-r).
        // Sin terminal, slurp lee de la entrada zonas sugeridas: con /dev/null no se queda esperando
        command: ["sh", "-c", 'acc="$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/blakzen/accent" 2>/dev/null || echo 7cf5c8)"; acc="${acc#\\#}"; '
                  + 'if [ -n "$1" ]; then printf "%s\\n" "$1" | slurp -r -d -b 0000007a -c "${acc}ff" -s "${acc}22" -w 2 -F Inter; '
                  + 'else exec slurp -o -d -b 0000007a -c "${acc}ff" -s "${acc}22" -w 2 -F Inter </dev/null; fi',
                  "sh", boxes]
        stdout: StdioCollector {
            onStreamFinished: { const g = text.trim(), f = rec.after; rec.after = null; rec.choosing = false; if (g && f) f(g); }
        }
        onExited: rec.choosing = false
    }

    Process {
        id: job
        // $4: sonido del sistema = el «monitor» de la salida por defecto (sin pactl, sin sonido antes que con micrófono)
        command: ["sh", "-c", 'dir="$(xdg-user-dir VIDEOS 2>/dev/null)"; { [ -n "$dir" ] && [ "$dir" != "$HOME" ]; } || dir="$HOME/Vídeos"; '
                  + 'dir="$dir/Grabaciones"; mkdir -p "$dir" || exit 1; echo "FILE $dir/$1"; '
                  + 'a=""; if [ "$4" = 1 ]; then s="$(pactl get-default-sink 2>/dev/null)"; [ -n "$s" ] && a="--audio=$s.monitor"; fi; '
                  + 'if [ -n "$2" ]; then exec wf-recorder -y $a -g "$2" -f "$dir/$1"; else exec wf-recorder -y $a ${3:+-o "$3"} -f "$dir/$1"; fi',
                  "sh", rec.name, rec.geom, rec.output, rec.audio ? "1" : "0"]
        stdout: SplitParser { onRead: line => { if (line.startsWith("FILE ")) rec.path = line.slice(5); } }
        onExited: {
            if (!rec.path) return;
            Quickshell.execDetached(["sh", "-c", 'f="$1"; '
                + 'if [ -s "$f" ]; then '
                // el aviso lleva un fotograma del vídeo, como las capturas llevan la imagen
                + '  t="${XDG_RUNTIME_DIR:-/tmp}/blakzen-grabacion.png"; ffmpeg -loglevel error -y -i "$f" -frames:v 1 -vf scale=480:-2 "$t" || t=""; '
                + '  act="$(notify-send -a Grabaciones -i "${t:-video-x-generic}" ${t:+-h "string:image-path:$t"} --action=open=Abrir --action=folder="Ver en carpeta" "Grabación guardada" "$(basename "$f")")"; '
                + '  case "$act" in open) xdg-open "$f" ;; folder) nautilus --select "$f" >/dev/null 2>&1 || xdg-open "$(dirname "$f")" ;; esac; '
                + 'else rm -f "$f"; notify-send -a Grabaciones -i video-x-generic "No se pudo grabar la pantalla" "Prueba otra vez; si sigue fallando, crea un informe en Ajustes › Sistema."; fi',
                "sh", rec.path]);
        }
    }

    Timer { interval: 1000; repeat: true; running: rec.recording; onTriggered: rec.seconds++ }
}
