pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Actualizaciones de todo el equipo: sistema (pacman), apps (Flatpak) y firmware (fwupd), con
// bzn-actualizaciones. Busca solo (a los 3 minutos de entrar y cada 6 horas, si hay conexión y no
// están en pausa) y avisa cuando hay algo nuevo. Lo enseña Ajustes → Actualizaciones.
Singleton {
    id: upd

    // idle | checking | ready (hay) | none (al día) | net (sin conexión) | error | working | failed
    property string state: "idle"
    property string error: ""
    property var system: []        // [{ name, from, to }]
    property var apps: []          // [{ id, name, to }]
    property var firmware: []      // [{ id, name, from, to, what }]  what: qué pieza es, en español
    readonly property int count: system.length + apps.length + firmware.length
    // al quedar todo al día (o preparado para el reinicio), el aviso «Hay N actualizaciones» ya no vale
    onCountChanged: if (count === 0) { Notifs.clearApp("Actualizaciones"); Prefs.data.updatesNotified = ""; }
    property real lastCheck: 0     // ms
    property var history: []       // [{ date (ms), count, names }]
    property bool pending: false   // preparadas para el próximo reinicio
    property bool rebootNeeded: false
    // lo que se está haciendo: "system" | "reboot" | "apps" | "firmware" | ""
    property string job: ""
    property string line: ""
    property int progress: -1
    // versión de Blakzen: la del paquete del escritorio (fecha y hora de construcción), que es lo que
    // cambia con cada actualización; os-release es de la ISO y no se mueve
    property string version: ""
    Process {
        id: verProc
        running: true
        command: ["sh", "-c", "pacman -Q blakzen-desktop 2>/dev/null | awk '{ sub(/-[0-9.]+$/, \"\", $2); print $2 }'"]
        stdout: StdioCollector { onStreamFinished: upd.version = text.trim() }
    }

    readonly property bool paused: (Prefs.data.updatesPausedUntil || 0) > Date.now()
    // paquetes que solo se usan de verdad tras reiniciar. El escritorio (blakzen-desktop) no: cada pieza va
    // en su proceso y se vuelve a abrir al acabar (reloadDesktop); la prueba y el llavero tampoco lo necesitan
    readonly property var critical: /^(linux.*|systemd.*|mesa|vulkan-.*|nvidia.*|hyprland|quickshell|qt6-.*|glibc|blakzen-(?!desktop$|bench$|keyring$).*)$/

    function check() {
        if (state === "checking" || job) return;
        state = "checking"; error = "";
        search.running = true;
    }
    Process {
        id: search
        command: ["bzn-actualizaciones", "buscar"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = [], a = [], f = [];
                let st = "ok";
                for (const l of text.split("\n")) {
                    const p = l.split("|");
                    if (p[0] === "SISTEMA") s.push({ name: p[1], from: p[2], to: p[3] });
                    else if (p[0] === "APP") a.push({ id: p[1], name: p[2] || p[1], to: p[3] || "", deb: p[4] || "" });
                    else if (p[0] === "FIRMWARE") f.push({ id: p[1], name: p[2], from: p[3], to: p[4], what: p[5] || "" });
                    else if (l.startsWith("ESTADO ")) st = l.slice(7);
                }
                upd.system = s; upd.apps = a; upd.firmware = f;
                upd.lastCheck = Date.now();
                if (st === "red" && !upd.count) upd.state = "net";
                else if (st.startsWith("error") && !upd.count) { upd.state = "error"; upd.error = st.slice(6); }
                else upd.state = upd.count ? "ready" : "none";
                // también tras reiniciar el escritorio: el aviso guardado en el historial ya no vale
                if (!upd.count) Notifs.clearApp("Actualizaciones");
                upd.share();
                upd.notifyNew();
            }
        }
    }

    // aviso, solo si hay algo que no se había avisado ya
    function notifyNew() {
        if (!Proc.core || !count || Ui.appShown("ajustes")) return;
        const key = system.map(u => u.name + u.to).concat(apps.map(u => u.id + u.to), firmware.map(u => u.id + u.to)).join(",");
        if (key === Prefs.data.updatesNotified) return;
        Prefs.data.updatesNotified = key;
        // qué es cada cosa: del sistema (con o sin versión nueva de Blakzen), apps o firmware
        const list = names => names.length <= 3 ? names.slice(0, -1).join(", ") + (names.length > 1 ? " y " : "") + names[names.length - 1]
            : names.slice(0, 2).join(", ") + " y " + (names.length - 2) + " más";
        const lines = [];
        if (system.length) {
            const bz = system.some(u => /^blakzen-/.test(u.name));
            const others = system.filter(u => !/^blakzen-/.test(u.name)).length;
            lines.push(bz && !others ? "Sistema: versión nueva de Blakzen OS"
                : "Sistema: " + (system.length === 1 ? "1 paquete" : system.length + " paquetes") + (bz ? ", con versión nueva de Blakzen OS" : ""));
        }
        if (apps.length) lines.push((apps.length === 1 ? "App: " : "Apps: ") + list(apps.map(a => a.name)));
        if (firmware.length) lines.push("Firmware: " + list(firmware.map(f => f.what || f.name)));
        // la anterior, si sigue ahí, ya no vale; con la acción «default» la tarjeta entera se puede pulsar
        Notifs.clearApp("Actualizaciones");
        notice.running = false;
        notice.command = ["notify-send", "-a", "Actualizaciones", "-i", "software-update-available", "--action=default=Ver actualizaciones",
            count === 1 ? "Hay 1 actualización" : "Hay " + count + " actualizaciones",
            lines.concat(lines.length < 3 ? ["Pulsa para verlas en Ajustes."] : []).join("\n")];
        notice.running = true;
    }
    // notify-send espera a que se pulse o se cierre el aviso y escribe la acción elegida
    Process {
        id: notice
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() === "default") { Ui.settingsSection = "actualizaciones"; Ui.settingsOpen = true; }
        }
    }

    // ── comprobación automática ──
    Timer {
        id: auto
        interval: 3 * 60 * 1000
        running: Proc.core && !Ui.live && Quickshell.env("BLAKZEN_GREETER") !== "1"
        repeat: true
        onTriggered: {
            interval = 6 * 60 * 60 * 1000;
            if (Prefs.data.updatesAuto !== false && !upd.paused && Net.online) upd.check();
        }
    }

    // ── instalar ──
    function root(kind, args, hint) {
        if (job) return;
        Ui.authHint = hint;
        job = kind; line = "Preparando…"; progress = -1;
        runner.command = ["pkexec", "/usr/local/bin/bzn-actualizaciones"].concat(args);
        runner.running = true;
    }
    function installNow() { root("system", ["ahora"], "Para instalar las actualizaciones."); }
    function prepareReboot() { root("reboot", ["reiniciar"], "Para preparar las actualizaciones."); }
    function installFirmware() { root("firmware", ["firmware"], "Para instalar el firmware."); }
    function cancelPending() { Ui.authHint = "Para cancelar la actualización."; Quickshell.execDetached(["sh", "-c", "pkexec /usr/local/bin/bzn-actualizaciones cancelar; true"]); pendingLater.restart(); }
    function updateApps() {
        if (job) return;
        job = "apps"; line = "Actualizando las apps…"; progress = -1;
        // con una terminal falsa (script) flatpak escribe el porcentaje. Las apps del fabricante (bzn-deb:
        // Claude, VS Code…) van aparte y piden la contraseña: se instalan para todo el equipo
        const debs = apps.filter(a => a.deb);
        if (debs.length) Ui.authHint = "Para actualizar " + debs.map(a => a.name).join(" y ") + ".";
        runner.command = ["sh", "-c", "LC_ALL=C.UTF-8 script -qfec 'flatpak update -y --noninteractive' /dev/null; r=$?; "
            + "[ $# -gt 0 ] && { pkexec /usr/local/bin/bzn-deb --actualizar \"$@\" || r=1; }; exit $r", "sh"]
            .concat(debs.map(a => a.deb));
        runner.running = true;
    }
    Process {
        id: runner
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: l => {
                if (l.startsWith("LINEA ")) upd.line = l.slice(6);
                else if (l.startsWith("PROGRESO ")) upd.progress = parseInt(l.slice(9));
                else if (upd.job === "apps") {
                    const m = l.match(/(\d{1,3})%/g);
                    if (m) upd.progress = Math.min(100, parseInt(m[m.length - 1]));
                }
            }
        }
        onExited: code => {
            const kind = upd.job;
            upd.job = ""; upd.progress = -1;
            if (code === 126 || code === 127) { upd.line = "No se autorizó."; upd.state = upd.count ? "ready" : "idle"; return; }
            if (code !== 0) { upd.state = "failed"; if (!upd.line || upd.line === "Preparando…") upd.line = "Algo falló. Prueba otra vez en un momento."; return; }
            if (kind === "system") {
                if (upd.system.some(u => upd.critical.test(u.name))) upd.rebootNeeded = true;
                if (upd.system.some(u => u.name === "blakzen-desktop")) upd.reloadDesktop();
                upd.system = [];
            } else if (kind === "apps") upd.apps = [];
            else if (kind === "firmware") { upd.firmware = []; upd.rebootNeeded = true; }
            else if (kind === "reboot") upd.pending = true;
            upd.state = upd.count ? "ready" : "none";
            upd.readHistory();
            upd.share();
        }
    }

    // El escritorio nuevo ya está en el disco: se reabren la barra, el menú y el bloqueo (este, si la sesión
    // no está bloqueada) con bzn-escritorio, fuera de este proceso (puede ser el propio escritorio). Las apps
    // abiertas siguen como están y cogen lo nuevo al volver a abrirlas.
    function reloadDesktop() {
        Quickshell.execDetached(["bzn-escritorio", "actualizado"]);
    }

    // ── lo mismo en todos los procesos ──
    // Ajustes (en su proceso) y el escritorio (la barra, el aviso) ven la misma lista: quien busca o
    // instala la deja en este archivo y los demás la leen
    property real sharedAt: 0
    function share() {
        sharedAt = Date.now();
        sharedFile.setText(JSON.stringify({ at: sharedAt, system: system, apps: apps, firmware: firmware, lastCheck: lastCheck,
                                            state: state, error: error, rebootNeeded: rebootNeeded }));
    }
    function fromShared(t) {
        let j;
        try { j = JSON.parse(t); } catch (e) { return; }
        if (!j || !(j.at > sharedAt) || job || state === "checking") return;
        sharedAt = j.at;
        system = j.system || []; apps = j.apps || []; firmware = j.firmware || [];
        lastCheck = j.lastCheck || 0; error = j.error || ""; rebootNeeded = rebootNeeded || !!j.rebootNeeded;
        if (j.state && j.state !== "checking" && j.state !== "working") state = j.state;
    }
    FileView {
        id: sharedFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-actualizaciones.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: upd.fromShared(text())
    }

    // ── historial y estado guardado ──
    function readHistory() { hist.running = true; pend.running = true; verProc.running = true; failed.running = true; }
    // la última actualización preparada para el reinicio no pudo instalar: se dice, con el motivo
    Process {
        id: failed
        command: ["bzn-actualizaciones", "fallo"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!/^\d+\|/.test(text.trim()) || upd.job) return;
                const p = text.trim().split("|");
                const d = new Date(parseInt(p[0]) * 1000);
                upd.state = "failed";
                upd.line = "Al reiniciar el " + d.toLocaleDateString(Qt.locale("es_ES"), "d 'de' MMMM") + " no se pudieron instalar: "
                    + p.slice(1).join("|") + " El sistema sigue como estaba. Vuelve a buscar para intentarlo otra vez.";
            }
        }
    }
    Process {
        id: hist
        command: ["bzn-actualizaciones", "historial"]
        stdout: StdioCollector {
            onStreamFinished: upd.history = text.trim().split("\n").filter(l => l).map(l => {
                const p = l.split("|");
                return { date: parseInt(p[0]) * 1000, count: parseInt(p[1]), names: p[2] || "" };
            })
        }
    }
    Process {
        id: pend
        command: ["bzn-actualizaciones", "pendiente"]
        onExited: code => upd.pending = code === 0
    }
    Timer { id: pendingLater; interval: 4000; onTriggered: pend.running = true }

    function pause(days) { Prefs.data.updatesPausedUntil = days > 0 ? Date.now() + days * 86400000 : 0; }
}
