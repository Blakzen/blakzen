pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// TailRemote (de la Tienda), para su icono de segundo plano en la barra: si está compartiendo el
// escritorio, la dirección y quién está conectado, y lo que se puede hacer desde su menú (encender o
// apagar, abrir su panel, copiar el enlace, cerrarlo todo). El estado sale de su servidor local
// (127.0.0.1:7442/api/status), como su módulo de Waybar; sin servidor en marcha, está apagado.
Singleton {
    id: tr

    property bool installed: false
    property bool running: false          // el servidor (tailremote up) responde
    property string name: ""              // nombre del equipo
    property string url: ""               // dirección para conectarse
    property int connections: 0
    property var viewers: []              // direcciones de quien está mirando
    property string networkError: ""
    property bool panelOpen: false        // la ventana de su panel está abierta
    property bool working: false          // encendiendo o apagando
    property bool menuOpen: false

    readonly property string summary: working ? "Un momento…"
        : !running ? "Apagado"
        : networkError ? networkError
        : connections > 0 ? (connections === 1 ? "1 persona conectada" : connections + " personas conectadas")
        : "Compartiendo, sin nadie conectado"

    // el puerto y la cabecera local son los de su módulo de Waybar (waybar-tailremote.sh): con la
    // clave de ~/.config/tailremote/local.key responde como al propio equipo
    Process {
        id: poll
        command: ["sh", "-c", "command -v tailremote >/dev/null || exit 127\n"
            + "k=\"${XDG_CONFIG_HOME:-$HOME/.config}/tailremote/local.key\"; key=\n"
            + "[ -f \"$k\" ] && [ ! -L \"$k\" ] && key=$(tr -d '\\r\\n' < \"$k\" 2>/dev/null)\n"
            + "case $key in *[!0-9a-f]*|'') key= ;; esac\n"
            + "if [ ${#key} -eq 64 ]; then printf 'header = \"X-TailRemote-Local: %s\"\\n' \"$key\" | exec curl -fsS --max-time 1 --config - http://127.0.0.1:7442/api/status\n"
            + "else exec curl -fsS --max-time 1 http://127.0.0.1:7442/api/status; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = null;
                try { d = JSON.parse(text); } catch (e) {}
                if (!d) return;
                tr.running = true;
                tr.name = d.name || "";
                tr.url = d.url || "";
                tr.networkError = d.networkError || "";
                tr.connections = Number(d.connections) || 0;
                tr.viewers = (d.sessions || []).map(s => s.clientIp || s.owner || "").filter(s => s);
            }
        }
        onExited: code => {
            tr.installed = code !== 127;
            if (code !== 0) { tr.running = false; tr.connections = 0; tr.viewers = []; tr.url = ""; tr.networkError = ""; }
            if (tr.working && tr.running === tr.wantOn) tr.working = false;
        }
    }
    // ¿está abierta la ventana de su panel? (para «Abrir» o «Ir al panel»)
    Process {
        id: panelPoll
        command: ["sh", "-c", "hyprctl clients -j | grep -q '\"class\": \"tailremote\"'"]
        onExited: code => tr.panelOpen = code === 0
    }
    function refresh() {
        if (!poll.running) poll.running = true;
        if (installed && !panelPoll.running) panelPoll.running = true;
    }
    Timer {
        running: true; repeat: true; triggeredOnStart: true
        interval: !tr.installed ? 30000 : tr.menuOpen || tr.working ? 1500 : 6000
        onTriggered: tr.refresh()
    }
    // si el servidor no llega a arrancar (o a pararse), se deja de esperar
    property bool wantOn: false
    Timer { id: giveUp; interval: 12000; onTriggered: tr.working = false }

    // Encender: con su servicio de usuario si lo trae el paquete (el que usa su «Launch at Login»);
    // si no, «tailremote up» suelto. Apagar: los dos (SIGTERM: quita también su «tailscale serve»).
    function setOn(on) {
        if (working) return;
        wantOn = on;
        working = true;
        giveUp.restart();
        if (on)
            Quickshell.execDetached(["sh", "-c", "systemctl --user start tailremote-host 2>/dev/null || exec setsid -f tailremote up >/dev/null 2>&1"]);
        else
            Quickshell.execDetached(["sh", "-c", "systemctl --user stop tailremote-host 2>/dev/null; pkill -TERM -f '^(/usr/bin/)?tailremote up( |$)'; true"]);
        refresh();
    }
    function openPanel() {
        if (panelOpen) Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "class:^tailremote$"]);
        else Quickshell.execDetached(["tailremote", "panel"]);
    }
    function closePanel() {
        Quickshell.execDetached(["sh", "-c", "pkill -TERM -f '^(/usr/bin/)?tailremote panel( |$)'; true"]);
        panelOpen = false;
    }
    // cerrar del todo: deja de compartir y cierra su panel
    function quit() { closePanel(); if (running) setOn(false); }
    function copy(text) { Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", text]); }
    function openUrl() { if (url) Quickshell.execDetached(["xdg-open", url]); }
}
