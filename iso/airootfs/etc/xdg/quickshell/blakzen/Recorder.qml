pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Grabar la pantalla con wf-recorder: un clic graba la pantalla entera; arrastrar, un área (Esc cancela).
// Mientras graba, la barra muestra el tiempo y un clic la para. Se guarda en Vídeos/Grabaciones y avisa
// con «Abrir» y «Ver en carpeta», como las capturas.
Singleton {
    id: rec

    property bool choosing: false
    readonly property bool recording: job.running
    property int seconds: 0
    property string name: ""
    property string geom: ""
    property string output: ""
    property string path: ""
    readonly property string elapsed: Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")

    function toggle() { if (recording) stop(); else if (!choosing) { choosing = true; pick.running = true; } }
    function screen() { if (!recording && !choosing) begin("", Hyprland.focusedMonitor?.name ?? ""); }
    function stop() { if (job.running) job.signal(2); }      // SIGINT: wf-recorder cierra el vídeo bien

    // x264 necesita ancho y alto pares
    function even(g) {
        const m = /^(-?\d+),(-?\d+) (\d+)x(\d+)$/.exec(g);
        return m ? m[1] + "," + m[2] + " " + (m[3] - m[3] % 2) + "x" + (m[4] - m[4] % 2) : g;
    }
    function begin(g, out) {
        const d = new Date(), p = n => String(n).padStart(2, "0");
        name = "Grabación " + d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate())
             + " " + p(d.getHours()) + "." + p(d.getMinutes()) + "." + p(d.getSeconds()) + ".mp4";
        geom = g ? even(g) : "";
        output = out;
        path = "";
        seconds = 0;
        job.running = true;
    }

    Process {
        id: pick
        // sin terminal, slurp lee de la entrada zonas sugeridas: con /dev/null no se queda esperando
        command: ["sh", "-c", 'acc="$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/blakzen/accent" 2>/dev/null || echo 7cf5c8)"; acc="${acc#\\#}"; '
                  + 'exec slurp -o -d -b 0000007a -c "${acc}ff" -s "${acc}22" -w 2 -F Inter </dev/null']
        stdout: StdioCollector {
            onStreamFinished: { const g = text.trim(); if (g) rec.begin(g, ""); }
        }
        onExited: rec.choosing = false
    }

    Process {
        id: job
        command: ["sh", "-c", 'dir="$(xdg-user-dir VIDEOS 2>/dev/null)"; { [ -n "$dir" ] && [ "$dir" != "$HOME" ]; } || dir="$HOME/Vídeos"; '
                  + 'dir="$dir/Grabaciones"; mkdir -p "$dir" || exit 1; echo "FILE $dir/$1"; '
                  + 'if [ -n "$2" ]; then exec wf-recorder -y -g "$2" -f "$dir/$1"; else exec wf-recorder -y ${3:+-o "$3"} -f "$dir/$1"; fi',
                  "sh", rec.name, rec.geom, rec.output]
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
