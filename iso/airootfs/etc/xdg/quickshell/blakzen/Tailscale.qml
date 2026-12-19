pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Tailscale, para el botón de la barra: estado (tailscale status --json) y lo que se puede hacer desde
// su menú, como el icono de la bandeja en Windows. Sin contraseña hace falta ser su «operador»: lo pone
// bzn-deb al instalarlo desde la Tienda; si no (por ejemplo, instalado a mano), el menú ofrece ponerlo.
Singleton {
    id: ts

    property bool installed: false
    property bool daemon: false          // tailscaled en marcha
    property string backend: ""          // Running · Stopped · NeedsLogin · NeedsMachineAuth · Starting · NoState
    property string authUrl: ""
    property var self: null              // { name, ip, dns }
    property string user: ""
    property string tailnet: ""
    property var peers: []               // { id, name, ip, dns, os, online, exitOption, exitActive }
    property string error: ""            // lo último que falló, en una frase
    property bool needsOperator: false
    property bool working: false         // una orden en marcha
    property bool menuOpen: false        // con el menú abierto se mira más a menudo

    readonly property bool connected: backend === "Running"
    readonly property bool needsLogin: backend === "NeedsLogin" || backend === "NoState" && daemon
    readonly property var exitNode: peers.find(p => p.exitActive) ?? null
    readonly property var exitOptions: peers.filter(p => p.exitOption)
    readonly property string summary: !daemon ? "Servicio parado" : connected ? (exitNode ? "Conectado, salida por " + exitNode.name : "Conectado")
        : needsLogin ? "Sin iniciar sesión" : backend === "NeedsMachineAuth" ? "Pendiente de aprobar" : backend === "Starting" ? "Conectando…" : "Desconectado"

    function shortName(dns, host) {
        const d = String(dns || "").replace(/\.$/, "");
        return d ? d.split(".")[0] : (host || "");
    }
    function v4(ips) { return (ips || []).find(i => i.indexOf(":") < 0) || (ips || [])[0] || ""; }

    Process {
        id: poll
        // 127: no está instalado; otro error: el servicio no responde
        command: ["sh", "-c", "command -v tailscale >/dev/null || exit 127; exec tailscale status --json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = null;
                try { d = JSON.parse(text); } catch (e) {}
                if (!d) return;
                ts.daemon = true;
                ts.backend = d.BackendState || "";
                ts.authUrl = d.AuthURL || "";
                const s = d.Self;
                ts.self = s ? { name: ts.shortName(s.DNSName, s.HostName), ip: ts.v4(s.TailscaleIPs), dns: String(s.DNSName || "").replace(/\.$/, "") } : null;
                const u = d.User && s ? d.User[String(s.UserID)] : null;
                ts.user = u ? (u.LoginName || u.DisplayName || "") : "";
                ts.tailnet = d.CurrentTailnet ? d.CurrentTailnet.Name || "" : "";
                // en línea primero, después por nombre
                ts.peers = Object.values(d.Peer || {}).map(p => ({
                    id: p.ID, name: ts.shortName(p.DNSName, p.HostName), ip: ts.v4(p.TailscaleIPs),
                    dns: String(p.DNSName || "").replace(/\.$/, ""), os: p.OS || "", online: !!p.Online,
                    exitOption: !!p.ExitNodeOption, exitActive: !!p.ExitNode
                })).filter(p => p.ip).sort((a, b) => (b.online - a.online) || a.name.localeCompare(b.name));
            }
        }
        onExited: code => {
            ts.installed = code !== 127;
            if (code !== 0) { ts.daemon = false; ts.backend = ""; ts.peers = []; ts.self = null; }
        }
    }
    function refresh() { if (!poll.running) poll.running = true; }
    Timer {
        running: true; repeat: true; triggeredOnStart: true
        // sin instalar se mira de tarde en tarde (por si se instala); con el menú abierto, a menudo
        interval: !ts.installed ? 30000 : ts.menuOpen || ts.working ? 2000 : 8000
        onTriggered: ts.refresh()
    }

    // ── órdenes ──
    property string out: ""
    Process {
        id: cmd
        stdout: StdioCollector { id: cmdOut }
        stderr: StdioCollector { id: cmdErr }
        onExited: code => {
            const e = (cmdErr.text + "\n" + cmdOut.text).trim();
            ts.working = false;
            if (code === 0) ts.needsOperator = false;
            else {
                ts.needsOperator = /access denied|permission denied|requires root|use 'sudo/i.test(e);
                ts.error = ts.needsOperator ? "" : (e.split("\n").filter(l => l.trim()).pop() || "No se pudo.");
            }
            ts.refresh();
        }
    }
    function run(args) {
        if (cmd.running) return;
        error = "";
        working = true;
        cmd.command = ["tailscale"].concat(args);
        cmd.running = true;
    }
    function setConnected(on) { run(on ? ["up"] : ["down"]); }
    function useExit(peer) { run(["set", "--exit-node=" + (peer ? peer.ip : "")]); }

    // iniciar sesión: «tailscale up» escribe la dirección y espera a que se complete en el navegador.
    // No «tailscale login», que empieza un perfil nuevo y vacío (sin el operador: ya no se podría manejar)
    Process {
        id: login
        command: ["tailscale", "up"]
        stderr: SplitParser { onRead: l => ts.openAuth(l) }
        stdout: SplitParser { onRead: l => ts.openAuth(l) }
        onExited: code => {
            ts.working = false;
            if (code !== 0 && !ts.connected) ts.error = "No se completó el inicio de sesión.";
            ts.refresh();
        }
    }
    function openAuth(l) {
        const m = String(l).match(/https:\/\/login\.tailscale\.com\/\S+/);
        if (m) Quickshell.execDetached(["xdg-open", m[0]]);
        if (/access denied|permission denied/i.test(l)) ts.needsOperator = true;
    }
    function signIn() {
        error = "";
        if (authUrl) { Quickshell.execDetached(["xdg-open", authUrl]); return; }
        if (login.running) return;
        working = true;
        login.running = true;
    }
    // que el usuario de la sesión lo maneje sin contraseña. Tailscale no guarda sus ajustes hasta que se
    // inicia sesión: si se reinicia antes, hay que volver a darlo (por eso, después, sigue con el inicio)
    Process {
        id: operator
        command: ["sh", "-c", "exec pkexec /usr/bin/tailscale set --operator=\"$(id -un)\""]
        onExited: code => {
            ts.working = false;
            if (code !== 0) return;
            ts.needsOperator = false;
            if (ts.needsLogin) ts.signIn();
            else ts.refresh();
        }
    }
    function allowOperator() {
        if (operator.running) return;
        Ui.authHint = "Para manejar Tailscale desde la barra.";
        working = true;
        operator.running = true;
    }
    Timer { id: operatorAgain; interval: 4000; onTriggered: ts.refresh() }
    function startService() {
        Ui.authHint = "Para poner en marcha Tailscale.";
        Quickshell.execDetached(["sh", "-c", "pkexec /usr/bin/systemctl enable --now tailscaled; true"]);
        operatorAgain.restart();
    }

    function copy(text) { Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", text]); }
    function admin() { Quickshell.execDetached(["xdg-open", "https://login.tailscale.com/admin/machines"]); }
}
