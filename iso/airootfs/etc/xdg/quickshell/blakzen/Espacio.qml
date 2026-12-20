pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Ajustes › Apps y almacenamiento: los datos (bzn-espacio) y lo que se hace con ellos. Las apps
// instaladas, las piezas opcionales, lo que ocupa cada disco y la limpieza, a mano y automática.
Singleton {
    id: es

    readonly property string bin: "/usr/local/bin/bzn-espacio"
    property real now: Date.now() / 1000
    Timer { interval: 60000; running: true; repeat: true; onTriggered: es.now = Date.now() / 1000 }

    // ── formato ──
    readonly property var loc: Qt.locale("es_ES")
    // tamaños en base 1000, como el Monitor y los fabricantes de discos
    function size(b) {
        b = Number(b) || 0;
        if (b >= 1e12) return (b / 1e12).toLocaleString(loc, 'f', b >= 1e13 ? 1 : 2) + " TB";
        if (b >= 1e9) return (b / 1e9).toLocaleString(loc, 'f', b >= 1e11 ? 0 : 1) + " GB";
        if (b >= 1e6) return Math.round(b / 1e6) + " MB";
        return b > 0 ? "< 1 MB" : "0 MB";
    }
    // «Hoy», «Ayer», «Hace 5 días», «Hace 3 meses»
    function ago(t) {
        if (!t) return "";
        const d = Math.floor((new Date(now * 1000).setHours(0, 0, 0, 0) - new Date(t * 1000).setHours(0, 0, 0, 0)) / 86400000);
        if (d <= 0) return "Hoy";
        if (d === 1) return "Ayer";
        if (d < 30) return "Hace " + d + " días";
        const m = Math.round(d / 30.4);
        if (m < 12) return m === 1 ? "Hace un mes" : "Hace " + m + " meses";
        return d < 730 ? "Hace más de un año" : "Hace " + Math.floor(d / 365) + " años";
    }
    function date(t) { return t ? new Date(t * 1000).toLocaleDateString(loc, "d 'de' MMMM 'de' yyyy") : ""; }
    // lo que se lee como «hace un momento» o «hace 3 min» en las cabeceras
    function since(t) {
        const s = now - t;
        if (s < 90) return "hace un momento";
        if (s < 3600) return "hace " + Math.round(s / 60) + " min";
        if (s < 86400) return "hace " + Math.round(s / 3600) + " h";
        return ago(t).toLowerCase();
    }

    // ── tarea en marcha (desinstalar, limpiar, añadir una pieza): una cada vez ──
    property var job: null              // { key, text }
    property string jobError: ""
    property string jobDone: ""          // lo último que salió bien («Liberados 3,2 GB»)
    property var steps: []
    property real freed: 0
    readonly property bool busy: job !== null
    // steps: [{ cmd, auth }] en orden; si uno falla se para. done(ok) al final.
    function runSteps(key, text, list, done) {
        if (busy) return;
        jobError = ""; jobDone = ""; freed = 0;
        job = { key: key, text: text, done: done || null };
        steps = list;
        nextStep();
    }
    function nextStep() {
        if (!steps.length) { const j = job; job = null; if (j && j.done) j.done(true); return; }
        const s = steps[0];
        steps = steps.slice(1);
        if (s.auth) Ui.authHint = s.auth;
        stepProc.lines = [];
        stepProc.command = s.cmd;
        stepProc.running = true;
    }
    Process {
        id: stepProc
        property var lines: []
        stdout: SplitParser {
            onRead: l => {
                if (l.startsWith("LINEA ")) { if (es.job) es.job = Object.assign({}, es.job, { text: l.slice(6) }); stepProc.lines = stepProc.lines.concat([l.slice(6)]); }
                else if (l.startsWith("JSON ")) { try { es.freed += JSON.parse(l.slice(5)).liberado || 0; } catch (e) {} }
            }
        }
        stderr: StdioCollector { id: stepErr }
        onExited: code => {
            if (code === 0) { es.nextStep(); return; }
            const last = stepProc.lines.length ? stepProc.lines[stepProc.lines.length - 1] : "";
            es.jobError = code === 126 || code === 127 || /denied|uthoriz/i.test(stepErr.text) ? "No se autorizó."
                : last && !last.endsWith("…") ? last : "No se pudo terminar.";
            if (es.freed > 0) es.jobError += " Antes se liberaron " + es.size(es.freed) + ".";
            const j = es.job;
            es.job = null; es.steps = [];
            if (j && j.done) j.done(false);
        }
    }

    // ── discos y lo que ocupa cada cosa ──
    property var disks: []
    function readDisks() { if (!disksProc.running) disksProc.running = true; }
    Process {
        id: disksProc
        command: [es.bin, "discos"]
        stdout: StdioCollector { onStreamFinished: { try { es.disks = JSON.parse(text); } catch (e) {} } }
    }
    property var measure: null           // lo que devuelve «medir»
    property bool measuring: false
    property string phase: ""
    // lo guardado al momento; y una medida nueva si la guardada es de hace más de 10 minutos (o force)
    function readMeasure(force) {
        readDisks();
        if (!measure && !cacheProc.running) { cacheProc.force = !!force; cacheProc.running = true; return; }
        if (force || !measure || now - measure.t > 600) startMeasure();
    }
    function startMeasure() { if (!measureProc.running) { phase = "Midiendo…"; measuring = true; measureProc.running = true; } }
    Process {
        id: cacheProc
        property bool force: false
        command: [es.bin, "medir", "--cache"]
        stdout: SplitParser { onRead: l => { if (l.startsWith("JSON ")) try { es.measure = JSON.parse(l.slice(5)); } catch (e) {} } }
        onExited: if (force || !es.measure || es.now - es.measure.t > 600) es.startMeasure()
    }
    Process {
        id: measureProc
        command: [es.bin, "medir"]
        stdout: SplitParser {
            onRead: l => {
                if (l.startsWith("FASE ")) es.phase = l.slice(5);
                else if (l.startsWith("JSON ")) try { es.measure = JSON.parse(l.slice(5)); es.now = Date.now() / 1000; } catch (e) {}
            }
        }
        onExited: es.measuring = false
    }

    // carpeta abierta en Almacenamiento: su contenido y sus archivos más grandes
    property string folder: ""
    property var folderData: null
    property var folderStack: []          // de dónde se vino, para «volver»
    function openFolder(path, push) {
        if (push && folder) folderStack = folderStack.concat([folder]);
        if (!push) folderStack = [];
        folder = path; folderData = null;
        folderProc.running = false;
        folderProc.command = [es.bin, "carpeta", path];
        folderProc.running = true;
    }
    function folderBack() {
        if (folderStack.length) { const p = folderStack[folderStack.length - 1]; folderStack = folderStack.slice(0, -1); openFolder(p, false); folderStack = folderStack; }
        else { folder = ""; folderData = null; }
    }
    function closeFolder() { folder = ""; folderData = null; folderStack = []; folderProc.running = false; }
    Process {
        id: folderProc
        stdout: SplitParser { onRead: l => { if (l.startsWith("JSON ")) try { es.folderData = JSON.parse(l.slice(5)); } catch (e) {} } }
    }
    // a la papelera (se puede recuperar), y vuelve a medir la carpeta
    function trash(path) {
        runSteps("trash:" + path, "A la papelera…", [{ cmd: ["gio", "trash", "--", path] }], ok => { if (folder) openFolder(folder, false); });
    }

    // ── limpieza ──
    property var cleanItems: []
    property bool cleanLoading: false
    property var cleanSel: ({})           // clave → marcada (lo de serie, hasta que se toque)
    function readClean() { if (!cleanProc.running) { cleanLoading = true; cleanProc.running = true; } }
    Process {
        id: cleanProc
        command: [es.bin, "limpieza"]
        stdout: StdioCollector { onStreamFinished: { try { es.cleanItems = JSON.parse(text); } catch (e) {} es.cleanLoading = false; } }
    }
    function picked(it) { return it.bytes > 0 && (es.cleanSel[it.key] !== undefined ? es.cleanSel[it.key] : it.defecto); }
    function pick(key, on) { const s = Object.assign({}, cleanSel); s[key] = on; cleanSel = s; }
    readonly property real cleanable: cleanItems.reduce((a, it) => a + (it.bytes || 0), 0)
    readonly property real cleanPicked: cleanItems.reduce((a, it) => a + (picked(it) ? it.bytes : 0), 0)
    function cleanNow() {
        const sel = cleanItems.filter(it => picked(it));
        if (!sel.length) return;
        const user = sel.filter(it => ["cache", "papelera", "runtimes", "restos", "desarrollo"].indexOf(it.key) >= 0).map(it => it.key);
        const root = sel.filter(it => it.root && ["paquetes", "registros", "volcados", "runtimes", "copias", "huerfanos"].indexOf(it.key) >= 0).map(it => it.key);
        const list = [];
        if (user.length) list.push({ cmd: [bin, "limpiar"].concat(user) });
        if (root.length) list.push({ cmd: ["pkexec", bin, "limpiar-sistema"].concat(root), auth: "Para limpiar lo del sistema." });
        runSteps("limpieza", "Limpiando…", list, ok => {
            if (ok) jobDone = "Liberados " + size(freed) + ".";
            cleanSel = ({});
            readClean();
            readDisks();
            if (measure) startMeasure();
        });
    }

    // limpieza automática: lo que hizo (la de tu cuenta y la del sistema)
    FileView {
        id: userState
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/blakzen/limpieza.json"
        printErrors: false; watchChanges: true; onFileChanged: reload()
    }
    FileView { id: sysState; path: "/var/lib/blakzen/limpieza.json"; printErrors: false; watchChanges: true; onFileChanged: reload() }
    // [{ t, bytes }] de las dos, de la más nueva a la más vieja (las del mismo día, juntas)
    readonly property var autoHistory: {
        let a = [];
        try { a = a.concat(JSON.parse(userState.text()).historial || []); } catch (e) {}
        try { a = a.concat(JSON.parse(sysState.text()).historial || []); } catch (e) {}
        a.sort((x, y) => y.t - x.t);
        const out = [];
        for (const h of a) {
            const last = out[out.length - 1];
            if (last && Math.abs(last.t - h.t) < 86400) last.bytes += h.bytes; else out.push({ t: h.t, bytes: h.bytes });
        }
        return out;
    }
    function setAuto(on) {
        Prefs.data.limpiezaAuto = on;
        // la parte del sistema, igual (sin contraseña: regla de polkit)
        Quickshell.execDetached(["pkexec", bin, "sistema-auto", on ? "on" : "off"]);
    }

    // ── apps ──
    property var apps: []
    property bool appsLoading: false
    function readApps() { if (!appsProc.running) { appsLoading = true; appsProc.running = true; } }
    Process {
        id: appsProc
        command: [es.bin, "apps"]
        stdout: StdioCollector { onStreamFinished: { try { es.apps = JSON.parse(text); } catch (e) {} es.appsLoading = false; } }
    }
    // el icono lo da bzn-espacio (al abrir Ajustes, DesktopEntries aún no ha leído los .desktop)
    function iconOf(app) {
        const n = app.icono || app.id;
        return n ? (n.startsWith("/") ? "file://" + n : Quickshell.iconPath(n, true)) : "";
    }
    // para «Abrir»: la entrada del .desktop, o gtk-launch si aún no está
    function launch(app) {
        const e = DesktopEntries.byId(app.desktop);
        if (e) e.execute(); else Quickshell.execDetached(["gtk-launch", app.desktop]);
    }
    function originLabel(app) {
        return ({ flatpak: "Flatpak", sistema: "Sistema", fabricante: "Fabricante", incluida: "Incluida" })[app.origen] || app.origen;
    }
    function uninstall(app, withData) {
        const list = [];
        if (app.origen === "flatpak") {
            if (!/^[A-Za-z0-9._-]+$/.test(app.id)) return;
            list.push({ cmd: ["flatpak", "uninstall", app.sistema ? "--system" : "--user", "-y", "--noninteractive"]
                .concat(withData ? ["--delete-data"] : []).concat([app.id]), auth: "Para quitar " + app.nombre + "." });
        } else if (app.origen === "fabricante" && app.script) {
            list.push({ cmd: ["pkexec", "/usr/local/bin/" + app.script, "quitar"], auth: "Para quitar " + app.nombre + "." });
            if (withData) list.push({ cmd: [bin, "quitar-datos", app.id] });
        } else if (app.origen === "sistema") {
            list.push({ cmd: ["pkexec", "/usr/local/bin/bzn-paquete", "quitar", app.id], auth: "Para quitar " + app.nombre + "." });
            if (withData) list.push({ cmd: [bin, "quitar-datos", app.id] });
        } else return;
        const total = app.bytes + (withData ? app.datos : 0);
        runSteps("app:" + app.id, "Quitando " + app.nombre + "…", list, ok => {
            if (ok) jobDone = app.nombre + " se ha quitado: " + size(total) + " libres.";
            readApps();
        });
    }
    // borra sus ajustes y datos: la app vuelve a empezar como recién instalada
    function reset(app) {
        runSteps("reset:" + app.id, "Borrando sus datos…", [{ cmd: [bin, "quitar-datos", app.id] }], ok => {
            if (ok) jobDone = app.nombre + " empieza de cero: " + size(freed) + " libres.";
            readApps();
        });
    }

    // ── opcionales ──
    property var optional: []
    property bool optLoading: false
    function readOptional() { if (!optProc.running) { optLoading = true; optProc.running = true; } }
    Process {
        id: optProc
        command: [es.bin, "opcionales"]
        stdout: StdioCollector { onStreamFinished: { try { es.optional = JSON.parse(text); } catch (e) {} es.optLoading = false; } }
    }
    function setOptional(o, add) {
        runSteps("opt:" + o.id, (add ? "Añadiendo " : "Quitando ") + o.nombre + "…",
                 [{ cmd: ["pkexec", bin, "opcional", add ? "anadir" : "quitar", o.id], auth: (add ? "Para añadir " : "Para quitar ") + o.nombre + "." }],
                 ok => {
                     if (ok) jobDone = o.nombre + (add ? " está lista." : " se ha quitado.") + ((o.grupos || []).length && add ? " Vuelve a entrar en tu cuenta para usarla." : "");
                     readOptional();
                 });
    }
}
