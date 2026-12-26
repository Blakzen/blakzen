import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Tienda: apps de Flathub (catálogo por su API web) instaladas con Flatpak en la cuenta del usuario,
// así no hace falta clave de administrador. Secciones: Descubrir, categorías, Instaladas y Actualizaciones.
// Si una app también está en los repositorios de Arch (bzn-paquete, con los datos de archlinux-appstream-data),
// la ficha deja elegir instalarla «Del sistema» con pacman; las que trae Blakzen salen como incluidas.
FloatingWindow {
    id: store
    title: "Tienda"
    visible: Ui.storeOpen
    implicitWidth: 1180
    implicitHeight: 760
    // por debajo de esto la barra lateral no deja sitio al contenido
    minimumSize: Qt.size(760, 480)
    surfaceFormat.opaque: false      // para poder poner y quitar el cristal con la ventana abierta
    color: Theme.winGlass ? "transparent" : Theme.window
    onVisibleChanged: {
        if (!visible) { Ui.storeOpen = false; return; }
        refreshInstalled();
        if (!homeLoaded) loadSection(section);
    }

    readonly property string api: "https://flathub.org/api/v2"
    readonly property string lang: (Qt.locale().name || "es").split("_")[0]

    readonly property var sections: [
        { key: "inicio", name: "Descubrir", icon: "compass" },
        { key: "instaladas", name: "Instaladas", icon: "check-circle" },
        { key: "actualizaciones", name: "Actualizaciones", icon: "refresh" }
    ]
    readonly property var categories: [
        { key: "office", name: "Oficina", icon: "document" }, { key: "graphics", name: "Gráficos y fotos", icon: "image" },
        { key: "audiovideo", name: "Música y vídeo", icon: "video" }, { key: "network", name: "Internet", icon: "globe" },
        { key: "game", name: "Juegos", icon: "gamepad" }, { key: "development", name: "Desarrollo", icon: "code" },
        { key: "education", name: "Educación", icon: "book" }, { key: "science", name: "Ciencia", icon: "flask" },
        { key: "utility", name: "Utilidades", icon: "sliders" }, { key: "system", name: "Sistema", icon: "chip" }
    ]
    // nombre de lo que se está viendo (título de la cabecera y destino del botón de volver)
    readonly property string sectionName: (sections.concat(categories).find(c => c.key === section) || {}).name || ""

    property string section: "inicio"
    property string query: ""
    property var popular: []
    property var trending: []
    property var list: []          // lo que se ve en una categoría o en la búsqueda
    property bool homeLoaded: false
    property bool loading: false
    property bool netError: false
    property int token: 0          // las respuestas de peticiones viejas se descartan

    // Apps que no están en Flathub y Blakzen instala de su fabricante (con su propio script, que comprueba
    // la firma): se ven y se manejan como las demás. id = paquete de pacman = icono del tema.
    // Van en este orden en las destacadas de Descubrir.
    readonly property var nativeApps: [{
        id: "tailscale", name: "Tailscale", native: true, verified: true, dev: "Tailscale", installs: 0,
        summary: "Tus equipos en una red privada, estén donde estén, sin abrir puertos",
        icon: "https://tailscale.com/favicon.png", cats: ["network", "utility"],
        script: "/usr/local/bin/bzn-tailscale", bar: true,
        info: { project_license: "BSD-3-Clause", screenshots: [], description:
            "<p>Une tu ordenador, tu móvil, tu servidor o la Raspberry de casa en una red privada cifrada (WireGuard), como si estuvieran en la misma oficina: entras a uno desde otro con su nombre, compartes archivos o usas otro equipo como salida a internet. Inicias sesión con tu cuenta de Google, Microsoft, GitHub o Apple; es gratis para uso personal.</p>"
            + "<p>En Blakzen se maneja desde su botón en la barra, como en Windows: conectar y desconectar, ver tus dispositivos y copiar su dirección, y elegir el nodo de salida.</p>"
            + "<p>Es la versión oficial de Tailscale: Blakzen la descarga de su servidor (pkgs.tailscale.com), comprueba que está firmada por Tailscale y la instala para todo el equipo, con su servicio en marcha. Sale antes que la de los repositorios de Arch y se actualiza con las demás apps.</p>" } },
      { id: "claude-desktop", name: "Claude", native: true, verified: true, dev: "Anthropic", installs: 0,
        summary: "El asistente de IA de Anthropic: chat, documentos y Claude Code",
        icon: "https://claude.ai/apple-touch-icon.png", cats: ["development", "office", "utility"],
        script: "/usr/local/bin/bzn-claude",
        info: { project_license: "Propietaria (Anthropic)", screenshots: [], description:
            "<p>La app de escritorio de Claude, el asistente de IA de Anthropic. Conversa, trabaja con tus documentos e imágenes y usa Claude Code para programar en las carpetas de tu equipo.</p>"
            + "<p>Anthropic la publica para Debian y Ubuntu: Blakzen la descarga de su servidor (downloads.claude.ai), comprueba que está firmada por Anthropic y la instala para todo el equipo. Se actualiza con las demás apps. Hace falta una cuenta de Claude.</p>" } },
      { id: "visual-studio-code", name: "Visual Studio Code", native: true, verified: true, dev: "Microsoft", installs: 0,
        summary: "El editor de código de Microsoft, con su tienda de extensiones",
        icon: "https://code.visualstudio.com/apple-touch-icon.png", cats: ["development"],
        script: "/usr/local/bin/bzn-vscode", cmd: "code",
        info: { project_license: "Propietaria (Microsoft)", screenshots: [], description:
            "<p>Editor de código ligero y potente: depuración, Git integrado, terminal y miles de extensiones (lenguajes, Copilot, desarrollo remoto…).</p>"
            + "<p>Es la versión oficial de Microsoft, con su tienda de extensiones. Microsoft la publica para Debian y Ubuntu: Blakzen la descarga de su servidor (packages.microsoft.com), comprueba que está firmada por Microsoft y la instala para todo el equipo. Se actualiza con las demás apps.</p>" } },
      { id: "tailremote", name: "TailRemote", native: true, verified: false, dev: "Lewis Orton", installs: 0,
        summary: "Tu escritorio desde cualquier navegador, por Tailscale y sin instalar nada en el otro equipo",
        icon: "https://raw.githubusercontent.com/LewisOrton/tailremote/main/docs/assets/logo.png", cats: ["network", "utility"],
        script: "/usr/local/bin/bzn-tailremote", cmd: ["tailremote", "panel"],
        info: { project_license: "AGPL-3.0", screenshots: [], description:
            "<p>Escritorio remoto sin cliente: abre la dirección del equipo en el navegador del móvil, la tableta u otro ordenador (o escanea su código QR) y lo ves y lo manejas como si estuvieras delante. Va directo de un equipo a otro, sin servidores intermedios.</p>"
            + "<p>Funciona dentro de tu red de Tailscale, que se instala desde la Tienda, o en modo red local / VPN propia. Al instalarlo no queda compartiendo nada: lo enciendes tú con «tailremote up» y su panel te dice la dirección y quién está conectado. Si tienes un cortafuegos, tiene que dejar pasar el puerto 7443.</p>"
            + "<p>Es de código abierto. Su autor publica el paquete de Arch en GitHub: Blakzen lo descarga de allí, comprueba que coincide con el que publica (no lleva firma del autor) y lo instala para todo el equipo. Se actualiza con las demás apps.</p>" } },
      { id: "tabularis", name: "Tabularis", native: true, verified: false, dev: "Debba", installs: 0,
        summary: "Tus bases de datos SQL en un solo sitio: MySQL, PostgreSQL, SQLite y más",
        icon: "https://tabularis.dev/apple-touch-icon.png", cats: ["development", "office"],
        script: "/usr/local/bin/bzn-tabularis", cmd: "tabularis",
        info: { project_license: "Apache-2.0", screenshots: [], description:
            "<p>Espacio de trabajo SQL para MySQL/MariaDB, PostgreSQL y SQLite, con más de 30 motores más mediante complementos: explora tablas y esquemas, escribe consultas con autocompletado, edita los datos como en una hoja de cálculo y abre CSV, JSON o Parquet.</p>"
            + "<p>Trae un servidor MCP para que asistentes de IA como Claude vean el esquema y lancen consultas; las que cambian datos piden tu permiso.</p>"
            + "<p>Es de código abierto. Su autor publica un paquete para Debian y Ubuntu en GitHub: Blakzen lo descarga de allí, comprueba que coincide con el que publica (no lleva firma del autor que se pueda comprobar) y lo instala para todo el equipo. Se actualiza con las demás apps.</p>" } }]
    function nativeApp(id) { return nativeApps.find(a => a.id === id); }
    function nativeMatch(q) { q = q.toLowerCase(); return nativeApps.filter(a => (a.name + " " + a.dev + " " + a.summary).toLowerCase().includes(q)); }

    property var detail: null      // app abierta (lo que viene en las listas)
    property var info: null        // su ficha completa (appstream)
    property var size: null        // { download, installed } en bytes, si Flathub lo da
    property int featured: 0       // cuál de las destacadas se ve
    property bool allPopular: false
    property bool descOpen: false
    property string shotOpen: ""   // captura ampliada
    property real backY: 0         // por dónde iba la lista al abrir una ficha

    // ── catálogo (API de Flathub) ─────────────────────────────
    function request(method, url, body, cb) {
        const t = ++token;
        loading = true;
        netError = false;
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return;
            if (t !== store.token) return;
            store.loading = false;
            let data = null;
            if (x.status === 200) { try { data = JSON.parse(x.responseText); } catch (e) {} }
            store.netError = data === null;
            if (data !== null) cb(data);
        };
        x.open(method, url);
        if (body) x.setRequestHeader("Content-Type", "application/json");
        x.send(body ? JSON.stringify(body) : null);
    }
    function apps(hits) {
        return (hits || []).filter(h => h.app_id && h.type !== "console-application").map(h => ({
            id: h.app_id, name: h.name, summary: h.summary || "", icon: h.icon || "",
            dev: h.developer_name || "", verified: !!h.verification_verified, installs: h.installs_last_month || 0
        }));
    }
    function loadSection(key) {
        if (key === "inicio") {
            request("GET", api + "/collection/popular?page=1&per_page=24&locale=" + lang, null, d => {
                store.popular = apps(d.hits);
                store.homeLoaded = true;
                // la segunda lista no corta a la primera: va después
                const x = new XMLHttpRequest();
                x.onreadystatechange = () => {
                    if (x.readyState === XMLHttpRequest.DONE && x.status === 200)
                        try { store.trending = apps(JSON.parse(x.responseText).hits); } catch (e) {}
                };
                x.open("GET", api + "/collection/trending?page=1&per_page=12&locale=" + lang);
                x.send();
            });
        } else if (categories.some(c => c.key === key)) {
            list = [];
            request("GET", api + "/collection/category/" + key + "?page=1&per_page=48&locale=" + lang, null, d => store.list = nativeApps.filter(a => a.cats.includes(key)).concat(apps(d.hits)));
        } else if (key === "actualizaciones") {
            checkUpdates();
        }
    }
    function back() {
        detail = null;
        shotOpen = "";
        page.contentY = backY;
    }
    function go(key) {
        detail = null;
        shotOpen = "";
        allPopular = false;
        page.contentY = 0;
        query = "";
        searchField.text = "";
        section = key;
        loadSection(key);
    }
    function search(q) {
        query = q.trim();
        detail = null;
        shotOpen = "";
        page.contentY = 0;
        if (query === "") { loadSection(section); return; }
        list = [];
        const nat = nativeMatch(query);
        request("POST", api + "/search?locale=" + lang, { query: query, filters: [], hl: lang }, d => store.list = nat.concat(apps(d.hits)));
    }
    Timer { id: searchLater; interval: 350; onTriggered: store.search(searchField.text) }

    function open(app) {
        if (!detail) backY = page.contentY;
        page.contentY = 0;
        detail = app;
        info = null;
        size = null;
        descOpen = false;
        shotOpen = "";
        method = "flatpak";
        if (app.native || nativeApp(app.id)) { info = (app.native ? app : nativeApp(app.id)).info; if (!app.native) detail = nativeApp(app.id); return; }
        const x = new XMLHttpRequest();
        const id = app.id;
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || !store.detail || store.detail.id !== id) return;
            let d = null;
            if (x.status === 200) try { d = JSON.parse(x.responseText); } catch (e) {}
            // no está en Flathub (o no hay conexión): lo que dice el catálogo de Arch, si la tiene
            const sp = store.sysApps[id];
            if (!d && sp) d = { description: "<p>" + sp.summary.replace(/[<&]/g, c => c === "<" ? "&lt;" : "&amp;") + ".</p>"
                + "<p>Es un paquete de los repositorios de Arch: se actualiza con el sistema, desde Ajustes › Actualizaciones.</p>",
                project_license: sp.license, screenshots: [] };
            if (d) store.info = d;
        };
        x.open("GET", api + "/appstream/" + id + "?locale=" + lang);
        x.send();
        // el tamaño va aparte (summary); si no llega, la ficha sale sin él
        const y = new XMLHttpRequest();
        y.onreadystatechange = () => {
            if (y.readyState !== XMLHttpRequest.DONE || y.status !== 200 || !store.detail || store.detail.id !== id) return;
            try {
                const d = JSON.parse(y.responseText);
                const b = d.download_size ? d : d.branches ? (d.branches.stable || d.branches[Object.keys(d.branches)[0]]) : null;
                if (b && b.download_size) store.size = { download: b.download_size, installed: b.installed_size || 0 };
            } catch (e) {}
        };
        y.open("GET", api + "/summary/" + id);
        y.send();
    }
    // capturas: la miniatura (la más pequeña que no se vea borrosa) y la grande para ampliarla
    function shots(i) {
        return (i && i.screenshots || []).filter(s => s.sizes && s.sizes.length).map(s => {
            const by = s.sizes.slice().sort((a, b) => Number(a.width) - Number(b.width));
            const thumb = by.find(z => Number(z.width) >= 600) || by[by.length - 1];
            const full = by.find(z => Number(z.width) >= 1100) || by[by.length - 1];
            return { thumb: thumb.src, full: full.src, caption: s.caption || "" };
        });
    }
    function sizeStr(b) {
        const u = ["B", "kB", "MB", "GB"];
        let i = 0;
        while (b >= 1000 && i < u.length - 1) { b /= 1000; i++; }
        return Number(b).toLocaleString(Qt.locale("es_ES"), "f", b >= 100 || i < 2 ? 0 : 1) + " " + u[i];
    }
    function license(i) {
        const l = String(i && i.project_license || "");
        if (l === "") return "Desconocida";
        if (/^LicenseRef-proprietary/i.test(l)) return "Propietaria";
        return l.replace(/-(only|or-later)\b/g, "") + (i.is_free_license ? ", software libre" : "");
    }
    // datos de la ficha, arriba: solo los que se saben
    readonly property var facts: {
        if (!detail) return [];
        const f = [], inst = installed[detail.id];
        // el tamaño y la versión de Flathub son los del Flatpak
        const flat = inst ? inst.via === "flatpak" : method !== "sistema";
        if (size && flat) f.push({ k: "Tamaño", v: sizeStr(size.download) + " de descarga" });
        const rel = info && info.releases && info.releases[0] ? info.releases[0].version : "";
        if (inst && inst.version) f.push({ k: "Versión instalada", v: inst.version });
        else if (rel && flat) f.push({ k: "Versión", v: rel });
        if (inst) f.push({ k: "Origen", v: originLabel(inst) });
        if (info) f.push({ k: "Licencia", v: license(info) });
        if (detail.installs) f.push({ k: "Descargas", v: detail.installs.toLocaleString(Qt.locale("es_ES"), "f", 0) + " al mes" });
        return f;
    }
    // Text.StyledText entiende p, ul, li, b, i y em; lo demás se quita
    function cleanHtml(h) {
        return String(h || "").replace(/<\/?(code|ol)>/g, "").replace(/\s+/g, " ").replace(/<p>\s*/g, "<p>").trim();
    }

    // ── Flatpak ─────────────────────────────────────────────
    property var installed: ({})   // id → { name, version, system }
    property var updates: []
    property bool checkingUpdates: false
    property var queue: []         // [{ op, id, name }]
    property var current: null
    property int progress: -1
    property string jobError: ""

    function isInstalled(id) { return installed[id] !== undefined; }
    // las que trae Blakzen no se quitan
    function removable(id) { return isInstalled(id) && !installed[id].included; }
    function originLabel(inst) {
        return inst.via === "nativa" ? "Del fabricante" : inst.via === "sistema" ? (inst.included ? "Incluida en Blakzen" : "Del sistema")
            : (inst.alsoSys ? "Flatpak (y del sistema)" : "Flatpak");
    }
    // la app de una fila de Instaladas o Actualizaciones (no viene de Flathub: se arma con lo que se sabe)
    function rowApp(id) {
        const nat = nativeApp(id);
        if (nat) return nat;
        const inst = installed[id] || {}, sp = sysApps[id];
        return { id: id, name: inst.name || (sp ? sp.name : id), summary: sp ? sp.summary : "", icon: "",
                 iconName: inst.iconName || "", dev: "", verified: false };
    }
    function busy(id) { return (current && current.id === id) || queue.some(j => j.id === id); }
    function jobFor(id) { return current && current.id === id ? current : queue.find(j => j.id === id); }

    Process {
        id: listProc
        command: ["flatpak", "list", "--app", "--columns=application,name,version,installation"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                for (const l of text.split("\n")) {
                    const f = l.split("\t");
                    if (f.length >= 4 && f[0]) m[f[0]] = { name: f[1], version: f[2], system: f[3] !== "user", via: "flatpak" };
                }
                for (const k in store.nativeInstalled) m[k] = store.nativeInstalled[k];
                // del sistema: solo las que salen en el lanzador (un paquete puede traer piezas ocultas)
                for (const id in store.sysApps) {
                    const a = store.sysApps[id], p = store.sysInstalled[a.pkg];
                    if (!p || store.nativeApp(id)) continue;
                    const e = DesktopEntries.byId(a.desktop || id);
                    if (!e || e.noDisplay) continue;
                    if (m[id]) { m[id].alsoSys = true; continue; }
                    m[id] = { name: e.name || a.name, version: p.version, system: true, via: "sistema", pkg: a.pkg,
                              included: p.included, desktop: a.desktop || id, iconName: e.icon || "" };
                }
                store.installed = m;
            }
        }
    }
    // versión instalada de cada nativa: «id versión» por línea
    property var nativeInstalled: ({})
    Process {
        id: nativeProc
        command: ["sh", "-c", "for s in \"$@\"; do v=$(\"$s\" version 2>/dev/null); [ -n \"$v\" ] && echo \"$s $v\"; done; true", "sh"].concat(store.nativeApps.map(a => a.script))
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                for (const l of text.split("\n")) {
                    const f = l.split(" ");
                    const a = store.nativeApps.find(n => n.script === f[0]);
                    if (a && f[1]) m[a.id] = { name: a.name, version: f[1], system: true, native: true, via: "nativa" };
                }
                store.nativeInstalled = m;
                sysProc.running = true;
            }
        }
    }
    // apps de los repositorios de Arch: el catálogo (id de Flathub → paquete) y lo instalado
    property var sysApps: ({})       // id → { pkg, desktop, name, summary, license }
    property var sysInstalled: ({})  // paquete → { version, included }
    property string method: "flatpak" // cómo instalar la app abierta, si existe de las dos formas
    Process {
        id: sysProc
        command: ["bzn-paquete", "lista"]
        stdout: StdioCollector {
            onStreamFinished: {
                const apps = {}, inst = {};
                for (const l of text.split("\n")) {
                    const f = l.split("\t");
                    if (f[0] === "A" && f.length >= 7) apps[f[1]] = { pkg: f[2], desktop: f[3], name: f[4], summary: f[5], license: f[6] };
                    else if (f[0] === "I" && f.length >= 4) inst[f[1]] = { version: f[2], included: f[3] === "1" };
                }
                store.sysApps = apps;
                store.sysInstalled = inst;
                listProc.running = true;
            }
        }
        // sin bzn-paquete o sin catálogo: solo Flatpak
        onExited: code => { if (code !== 0) listProc.running = true; }
    }
    function refreshInstalled() { nativeProc.running = true; }
    Timer { id: sysAgain; interval: 2500; onTriggered: store.refreshInstalled() }

    Process {
        id: updProc
        // las nativas instaladas: «NATIVA id última» si el fabricante tiene una más nueva
        command: ["sh", "-c", "flatpak remote-ls --updates --app --columns=application 2>/dev/null; "
            + "for s in \"$@\"; do v=$(\"$s\" version 2>/dev/null); [ -n \"$v\" ] || continue; "
            + "u=$(\"$s\" ultima 2>/dev/null | cut -d'|' -f1); [ -n \"$u\" ] && [ \"$u\" != \"$v\" ] "
            + "&& [ \"$(printf '%s\\n%s\\n' \"$v\" \"$u\" | sort -V | tail -1)\" = \"$u\" ] && echo \"NATIVA $s $u\"; done; true", "sh"]
            .concat(store.nativeApps.map(a => a.script))
        stdout: StdioCollector { onStreamFinished: {
            store.updates = text.split("\n").filter(l => l.length).map(l => {
                if (!l.startsWith("NATIVA ")) return l;
                const a = store.nativeApps.find(n => n.script === l.split(" ")[1]);
                return a ? a.id : "";
            }).filter(l => l);
            store.checkingUpdates = false; } }
    }
    function checkUpdates() { checkingUpdates = true; updProc.running = true; }

    // via: «sistema» para instalar con pacman; si no, Flatpak (o la nativa). Al quitar, lo que esté instalado.
    function enqueue(op, id, name, via) {
        if (busy(id)) return;
        jobError = "";
        if (op !== "install") via = installed[id] ? installed[id].via : "flatpak";
        queue = queue.concat([{ op: op, id: id, name: name, via: via === "sistema" && sysApps[id] ? "sistema" : "flatpak" }]);
        next();
    }
    function next() {
        if (current || queue.length === 0) return;
        current = queue[0];
        queue = queue.slice(1);
        progress = -1;
        const id = current.id;
        const sys = installed[id] && installed[id].system;
        // los id de Flatpak solo llevan letras, números, «.», «_» y «-»: van tal cual en la orden
        if (id !== "*" && !/^[A-Za-z0-9._-]+$/.test(id)) { current = null; next(); return; }
        const sp = current.via === "sistema" ? sysApps[id] : null;
        if (sp) {
            if (current.op === "update" || !/^[a-z0-9@_+][a-z0-9@._+-]*$/.test(sp.pkg)) { current = null; next(); return; }
            jobOut = "";
            Ui.authHint = current.op === "remove" ? "Para quitar " + current.name + "." : "Para instalar " + current.name + ".";
            job.command = ["sh", "-c", "LC_ALL=C.UTF-8 exec script -qfec \"$1\" /dev/null", "sh",
                "pkexec /usr/local/bin/bzn-paquete " + (current.op === "remove" ? "quitar " : "instalar ") + sp.pkg];
            job.running = true;
            return;
        }
        const nat = nativeApp(id);
        if (nat) {
            jobOut = "";
            Ui.authHint = current.op === "remove" ? "Para quitar " + nat.name + "." : "Para instalar " + nat.name + ".";
            // por una terminal falsa, como Flatpak: así cada línea acaba en «\r» y la barra avanza
            job.command = ["sh", "-c", "LC_ALL=C.UTF-8 exec script -qfec \"$1\" /dev/null", "sh",
                "pkexec " + nat.script + " " + (current.op === "remove" ? "quitar" : "instalar")];
            job.running = true;
            return;
        }
        const where = sys ? "--system" : "--user";
        let cmd;
        if (current.op === "install") cmd = "flatpak install --user -y flathub " + id;
        else if (current.op === "remove") cmd = "flatpak uninstall " + where + " -y " + id;
        else if (id === "*") cmd = "flatpak update -y";
        else cmd = "flatpak update " + where + " -y " + id;
        jobOut = "";
        // con una terminal falsa (script) flatpak escribe el porcentaje; en inglés, para reconocer los errores
        job.command = ["sh", "-c", "flatpak remote-add --user --if-not-exists flathub /usr/share/blakzen/flathub.flatpakrepo; "
            + "LC_ALL=C.UTF-8 exec script -qfec \"$1\" /dev/null", "sh", cmd];
        job.running = true;
    }
    property string jobOut: ""
    Process {
        id: job
        stdout: SplitParser {
            splitMarker: "\r"
            onRead: line => {
                store.jobOut = (store.jobOut + line).slice(-3000);
                const m = line.match(/(\d{1,3})%/g) || (line.match(/PROGRESO \d+/g) || []).map(x => x.slice(9) + "%");
                if (m.length) store.progress = Math.min(100, parseInt(m[m.length - 1]));
            }
        }
        onExited: code => {
            const c = store.current;
            const nat = c && store.nativeApp(c.id);
            const script = c && (nat || c.via === "sistema");
            if (code !== 0 && script) {
                // el script dice qué pasó en su última «LINEA»
                const ls = store.jobOut.split("\n").map(l => l.replace(/^[\r\n]+/, "")).filter(l => l.startsWith("LINEA ")).map(l => l.slice(6).trim());
                store.jobError = code === 126 || code === 127 ? "No se autorizó."
                    : (c.op === "remove" ? "No se pudo quitar " : "No se pudo instalar ") + (nat ? nat.name : c.name) + (ls.length ? ": " + ls[ls.length - 1] : ".");
            } else if (code !== 0 && c) {
                const e = store.jobOut;
                store.jobError = (c.op === "install" ? "No se pudo instalar " : c.op === "remove" ? "No se pudo quitar " : "No se pudo actualizar ")
                    + (c.id === "*" ? "las apps" : c.name)
                    + (/resolve|network|Could not connect|Temporary failure/i.test(e) ? ": no hay conexión con Flathub."
                       : /disk space|No space|min-free-space/i.test(e) ? ": no queda espacio en el disco." : ".");
            } else if (c && c.op === "install") {
                // navegadores basados en Chromium: con la barra de Blakzen (bzn-navegador; no hace nada con el resto)
                if (c.via !== "sistema") Quickshell.execDetached(["bzn-navegador", "preparar", c.id]);
                Quickshell.execDetached(["notify-send", "-a", "Tienda", "-i", "blakzen-store", c.name + " está instalada", "Ya la tienes en el lanzador de apps."]);
            }
            store.current = null;
            store.progress = -1;
            store.refreshInstalled();
            // el lanzador tarda un momento en ver el .desktop nuevo: otra vuelta después
            if (c && c.via === "sistema") sysAgain.restart();
            if (c && c.op === "update") store.checkUpdates();
            store.next();
        }
    }
    function launch(id) {
        const inst = installed[id];
        if (inst && inst.via === "sistema") { const e = DesktopEntries.byId(inst.desktop); if (e) { e.execute(); return; } }
        // Tailscale no tiene ventana: «Abrir» despliega su menú en la barra
        if (nativeApp(id) && nativeApp(id).bar) { Ui.storeOpen = false; Ui.tailscaleMenu(); return; }
        Quickshell.execDetached(nativeApp(id) ? [].concat(nativeApp(id).cmd || id) : ["flatpak", "run", id]);
    }

    // ── piezas ──────────────────────────────────────────────
    readonly property color danger: Theme.light ? "#b3261e" : "#ff8a8a"
    // el contenido no se estira con la ventana: columna centrada de ancho cómodo
    readonly property real colW: Math.max(200, Math.min(main.width - 56, 1100))
    readonly property real colX: Math.round((main.width - colW) / 2)

    // icono de trazo de shell/icons, teñido
    component Glyph: Item {
        id: icon
        property string name
        property color color: Theme.text
        property int size: 16
        width: size; height: size
        Image {
            anchors.fill: parent
            source: icon.name ? Qt.resolvedUrl("icons/" + icon.name + ".svg") : ""
            sourceSize { width: icon.size * 2; height: icon.size * 2 }
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: icon.color }
        }
    }

    component Btn: Rectangle {
        id: btn
        property string text
        property bool primary: false
        property bool danger: false
        property int h: 32
        signal clicked()
        width: Math.max(84, btnText.implicitWidth + (h >= 38 ? 32 : 28)); height: h; radius: h >= 42 ? 12 : h >= 38 ? 11 : 10
        color: primary ? (btnArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
             : Theme.alpha(Theme.text, btnArea.pressed ? 0.18 : btnArea.containsMouse ? 0.14 : 0.08)
        border { width: Theme.contrast ? 1 : 0; color: Theme.border }
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Text { id: btnText; anchors.centerIn: parent; text: btn.text
            color: btn.primary ? Theme.onAccent : btn.danger ? store.danger : Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(btn.h >= 42 ? 15 : 13); weight: btn.primary ? Font.DemiBold : Font.Medium } }
        MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    // «Quitar» pide un segundo clic: borra la app sin más preguntas
    component RemoveBtn: Btn {
        id: rm
        required property var app
        property bool sure: false
        danger: true
        text: sure ? "¿Quitar " + app.name + "?" : "Quitar"
        onClicked: { if (sure) { sure = false; store.enqueue("remove", app.id, app.name); } else { sure = true; unsure.restart(); } }
        Timer { id: unsure; interval: 4000; onTriggered: rm.sure = false }
    }

    // botón de la app según su estado: Instalar / progreso con relleno / En cola / Abrir.
    // Neutro en las tarjetas; de acento (primary) solo el de la destacada y el de la ficha.
    component Action: Item {
        id: act
        required property var app
        property bool primary: false
        property int h: 32
        property string via: "flatpak"
        readonly property var job: store.jobFor(app.id)
        readonly property bool mine: !!job && store.current === job
        readonly property bool inst: store.isInstalled(app.id)
        readonly property string label: !job ? (inst ? "Abrir" : "Instalar")
            : !mine ? "En cola"
            : job.op === "install" ? (store.progress >= 0 ? store.progress + " %" : "Instalando…")
            : job.op === "remove" ? "Quitando…" : "Actualizando…"
        width: Math.max(84, actText.implicitWidth + (h >= 42 ? 52 : h >= 38 ? 40 : 28)); height: h
        Accessible.role: Accessible.Button
        Accessible.name: label + ": " + app.name
        Accessible.onPressAction: if (!job) run()
        function run() { if (inst) store.launch(app.id); else store.enqueue("install", app.id, app.name, via); }
        ClippingRectangle {
            anchors.fill: parent
            radius: act.h >= 42 ? 12 : act.h >= 38 ? 11 : 10
            color: act.job ? Theme.alpha(Theme.text, 0.08)
                 : act.primary ? (actArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
                 : Theme.alpha(Theme.text, actArea.pressed ? 0.18 : actArea.containsMouse ? 0.14 : 0.08)
            border { width: Theme.contrast ? 1 : 0; color: Theme.border }
            Rectangle {
                height: parent.height
                width: act.mine && store.progress >= 0 ? parent.width * store.progress / 100 : 0
                color: Theme.alpha(Theme.accent, 0.28)
                Behavior on width { NumberAnimation { duration: Theme.dur(200) } }
            }
        }
        Text {
            id: actText
            anchors.centerIn: parent
            text: act.label
            color: act.job ? (act.mine ? Theme.text : Theme.dim) : act.primary ? Theme.onAccent : Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(act.h >= 42 ? 15 : 13); weight: Font.DemiBold; features: { "tnum": 1 } }
        }
        MouseArea { id: actArea; anchors.fill: parent; enabled: !act.job; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: act.run() }
    }

    component AppIcon: Item {
        property string source
        property string appId
        Image {
            id: img
            anchors.fill: parent
            source: parent.source
            sourceSize { width: parent.width * 2; height: parent.height * 2 }
            asynchronous: true
            fillMode: Image.PreserveAspectFit
        }
        // sin icono de Flathub: el del tema (apps instaladas) o una baldosa
        Image {
            anchors.fill: parent
            visible: img.status !== Image.Ready
            source: Dock.appIcon(parent.appId)
            sourceSize { width: parent.width * 2; height: parent.height * 2 }
        }
    }

    // tarjeta ancha: icono, nombre, resumen en una línea y la acción; el clic en el resto abre la ficha
    component Card: Rectangle {
        id: card
        required property var modelData
        height: 72; radius: 14
        color: Theme.alpha(Theme.text, cardArea.containsMouse ? 0.075 : 0.045)
        border { width: Theme.contrast ? 1 : 0; color: Theme.border }
        Accessible.role: Accessible.Button
        Accessible.name: modelData.name + ". " + modelData.summary
        Accessible.onPressAction: store.open(modelData)
        MouseArea { id: cardArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.open(card.modelData) }
        AppIcon { id: ic; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 44; height: 44; source: card.modelData.icon; appId: card.modelData.id }
        Column {
            anchors { left: ic.right; leftMargin: 12; right: cardAct.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 1
            Text { width: parent.width; elide: Text.ElideRight; text: card.modelData.name
                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14.5); weight: Font.DemiBold } }
            Text { width: parent.width; text: card.modelData.summary; elide: Text.ElideRight; maximumLineCount: 1
                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
        }
        Action { id: cardAct; app: card.modelData; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } }
    }

    // rejilla de tarjetas: 2 columnas a 1180 px, las que quepan con otro ancho
    component Cards: Grid {
        id: cards
        property var apps: []
        width: parent.width
        columns: Math.max(1, Math.floor((width + 12) / 340))
        columnSpacing: 12; rowSpacing: 10
        Repeater {
            model: cards.visible ? cards.apps : []
            Card { width: (cards.width - (cards.columns - 1) * 12) / cards.columns }
        }
    }

    component Heading: Text {
        color: Theme.text
        topPadding: 8
        font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold }
    }

    // ── ventana ─────────────────────────────────────────────
    // marco (debajo de todo: la cabecera es la barra de la ventana y se arrastra por los huecos)
    WinGlass { side: side }
    WinChrome {
        id: chrome
        window: store
        strip: 52
        onCloseRequested: Ui.storeOpen = false
    }

    Rectangle {
        id: side
        // panel redondeado dentro de la ventana, sin barra de título encima (WinChrome); con cristal,
        // franja entera hasta el borde (WinGlass). Mismas casillas que la de Ajustes
        width: 236
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; margins: Theme.winGlass ? 0 : 8 }
        radius: 12
        color: Theme.winGlass ? "transparent" : Theme.sidebar
        border { width: Theme.contrast ? 1 : 0; color: Theme.sidebarEdge }

        // búsqueda
        Rectangle {
            id: searchBox
            x: 10; y: Theme.winGlass ? 14 : 10
            width: parent.width - 20; height: 36; radius: 10
            color: Theme.sideTile
            border { width: searchField.activeFocus ? 2 : Theme.contrast ? 1 : 0; color: searchField.activeFocus ? Theme.accent : Theme.border }
            Glyph { id: lens; x: 11; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 16; color: Theme.sideDim }
            TextInput {
                id: searchField
                anchors { left: lens.right; leftMargin: 9; right: clearBtn.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                selectionColor: Theme.alpha(Theme.accent, 0.4); selectedTextColor: Theme.text
                clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: "Buscar apps"
                onTextEdited: searchLater.restart()
                onAccepted: { searchLater.stop(); store.search(text); }
                Keys.onEscapePressed: { text = ""; store.search(""); }
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar apps…"; color: Theme.sideDim; font: parent.font }
            }
            Item {
                id: clearBtn
                visible: searchField.text !== ""
                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                width: visible ? 26 : 0; height: 26
                Accessible.role: Accessible.Button
                Accessible.name: "Borrar la búsqueda"
                Accessible.onPressAction: { searchField.text = ""; store.search(""); }
                Glyph { anchors.centerIn: parent; name: "x"; size: 14; color: Theme.sideDim }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { searchField.text = ""; store.search(""); } }
            }
        }

        Flickable {
            anchors { top: searchBox.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: jobCard.visible ? jobCard.top : parent.bottom; bottomMargin: 10 }
            contentHeight: sideCol.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: sideCol
                x: 10; width: parent.width - 20; spacing: 2
                Repeater {
                    model: store.sections.concat([{ key: "", name: "Categorías", header: true }]).concat(store.categories)
                    Rectangle {
                        id: nav
                        required property var modelData
                        readonly property bool head: !!modelData.header
                        readonly property bool on: !head && store.section === modelData.key && store.query === "" && !store.detail
                        readonly property bool badge: modelData.key === "actualizaciones" && store.updates.length > 0
                        width: sideCol.width; height: head ? Math.max(32, headText.implicitHeight + 4) : Math.max(36, navName.implicitHeight + 14); radius: 9
                        // la elegida: casilla más marcada, sin tinte de acento (salvo con alto contraste)
                        color: head ? "transparent" : on ? (Theme.contrast ? Theme.alpha(Theme.accent, 0.28) : Theme.sideTileOn) : itemArea.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: head ? Accessible.StaticText : Accessible.Button
                        Accessible.name: modelData.name + (badge ? ", " + store.updates.length + " pendientes" : "")
                        Accessible.onPressAction: if (!head) store.go(modelData.key)
                        Text {
                            id: headText
                            visible: nav.head
                            x: 12; y: nav.height - height - 4
                            text: nav.modelData.name; color: Theme.sideDim
                            font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                        }
                        Glyph { id: navIcon; visible: !nav.head; x: 12; size: 17; anchors.verticalCenter: parent.verticalCenter; name: nav.modelData.icon || ""; color: Theme.text }
                        Text {
                            id: navName
                            visible: !nav.head
                            anchors { left: navIcon.right; leftMargin: 11; right: pill.visible ? pill.left : parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: nav.modelData.name; color: Theme.text; elide: Text.ElideRight
                            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: nav.on ? Font.DemiBold : Font.Normal }
                        }
                        Rectangle {
                            id: pill
                            visible: nav.badge
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            width: Math.max(20, pillText.implicitWidth + 12); height: 18; radius: 9
                            color: Theme.accent
                            Text { id: pillText; anchors.centerIn: parent; text: store.updates.length; color: Theme.onAccent
                                font { family: Theme.ui; pixelSize: Theme.px(11.5); weight: Font.Bold } }
                        }
                        MouseArea { id: itemArea; anchors.fill: parent; enabled: !nav.head; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.go(nav.modelData.key) }
                    }
                }
            }
        }

        // lo que se está instalando, siempre a la vista mientras haya algo en cola
        Rectangle {
            id: jobCard
            readonly property var doing: store.current || store.queue[0] || null
            visible: !!doing
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
            height: jobCol.height + 20; radius: 10
            color: Theme.alpha(Theme.text, 0.06)
            border { width: Theme.contrast ? 1 : 0; color: Theme.border }
            Column {
                id: jobCol
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 10 }
                spacing: 7
                Item {
                    width: parent.width; height: jobName.height
                    Text {
                        id: jobName
                        anchors { left: parent.left; right: jobPct.left; rightMargin: jobPct.text ? 8 : 0 }
                        elide: Text.ElideRight
                        text: !jobCard.doing ? "" : (jobCard.doing.op === "install" ? "Instalando " : jobCard.doing.op === "remove" ? "Quitando " : "Actualizando ")
                            + (jobCard.doing.id === "*" ? "las apps" : jobCard.doing.name)
                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.DemiBold }
                    }
                    Text {
                        id: jobPct
                        anchors.right: parent.right
                        text: store.current && store.progress >= 0 ? store.progress + " %" : ""
                        color: Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(12.5); features: { "tnum": 1 } }
                    }
                }
                Rectangle {
                    id: jobBar
                    width: parent.width; height: 4; radius: 2
                    color: Theme.alpha(Theme.text, 0.12)
                    clip: true
                    // con porcentaje, la barra; sin él (preparando, quitando), un tramo que va y viene
                    Rectangle {
                        visible: store.progress >= 0
                        width: parent.width * Math.max(0, store.progress) / 100; height: parent.height; radius: 2
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.dur(200) } }
                    }
                    Rectangle {
                        id: runner
                        property real phase: 0
                        visible: store.progress < 0
                        x: (parent.width - width) * phase
                        width: parent.width * 0.3; height: parent.height; radius: 2
                        color: Theme.accent
                        opacity: Theme.reduceMotion ? 0.5 : 1
                        SequentialAnimation on phase {
                            running: store.progress < 0 && (!!store.current || store.queue.length > 0) && store.visible && !Theme.reduceMotion
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: 1; duration: 900; easing.type: Easing.InOutQuad }
                            NumberAnimation { from: 1; to: 0; duration: 900; easing.type: Easing.InOutQuad }
                        }
                    }
                }
                Text {
                    readonly property var rest: store.current ? store.queue : store.queue.slice(1)
                    visible: rest.length > 0
                    width: parent.width; elide: Text.ElideRight
                    text: rest.length ? "Después: " + (rest[0].id === "*" ? "actualizar las apps" : rest[0].name) + (rest.length > 1 ? " y " + (rest.length - 1) + " más" : "") : ""
                    color: Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                }
            }
        }
    }

    Item {
        id: main
        anchors { top: parent.top; bottom: parent.bottom; left: side.right; leftMargin: 8; right: parent.right }
        focus: true
        Keys.onEscapePressed: { if (store.shotOpen) store.shotOpen = ""; else if (store.detail) store.back(); }

        // cabecera: el título de lo que se ve o, en una ficha, el botón que vuelve (y dice adónde).
        // La esquina derecha (115 px) es de los botones de la ventana
        Item {
            id: header
            anchors { top: parent.top; left: parent.left; right: parent.right; rightMargin: 115 }
            height: 52
            Text {
                visible: !store.detail
                x: store.colX; width: Math.max(0, parent.width - x)
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: store.query !== "" ? "Resultados de «" + store.query + "»" : store.sectionName
                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(17); weight: Font.DemiBold }
            }
            Rectangle {
                id: backBtn
                visible: !!store.detail
                x: store.colX - 6
                anchors.verticalCenter: parent.verticalCenter
                width: backRow.width + 18; height: 30; radius: 15
                color: Theme.alpha(Theme.text, backArea.pressed ? 0.18 : backArea.containsMouse ? 0.14 : 0.08)
                border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                Accessible.role: Accessible.Button
                Accessible.name: "Volver a " + backLabel.text
                Accessible.onPressAction: store.back()
                Row {
                    id: backRow
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Glyph { name: "chevron"; size: 18; rotation: 180; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
                    Text { id: backLabel; anchors.verticalCenter: parent.verticalCenter
                        text: store.query !== "" ? "Resultados" : store.sectionName
                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
                }
                MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.back() }
            }
        }

        // aviso del último error
        Rectangle {
            id: banner
            visible: store.jobError !== ""
            x: store.colX; width: store.colW
            anchors { top: header.bottom; topMargin: 2 }
            height: visible ? Math.max(40, bannerText.implicitHeight + 16) : 0; radius: 10
            color: Theme.alpha(store.danger, 0.12)
            Text { id: bannerText; anchors { left: parent.left; leftMargin: 14; right: bannerX.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: store.jobError; wrapMode: Text.WordWrap; color: store.danger; font { family: Theme.ui; pixelSize: Theme.px(13) } }
            Item {
                id: bannerX
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                width: 28; height: 28
                Accessible.role: Accessible.Button
                Accessible.name: "Cerrar el aviso"
                Accessible.onPressAction: store.jobError = ""
                Glyph { anchors.centerIn: parent; name: "x"; size: 14; color: Theme.dim }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: store.jobError = "" }
            }
        }

        Flickable {
            id: page
            anchors { top: banner.visible ? banner.bottom : header.bottom; topMargin: banner.visible ? 12 : 0; left: parent.left; right: parent.right; bottom: parent.bottom }
            contentHeight: content.height + 40
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: content
                x: store.colX; width: store.colW
                spacing: 14

                // ── ficha de una app ──
                Column {
                    visible: !!store.detail
                    width: parent.width; spacing: 22
                    topPadding: 8
                    Item {
                        width: parent.width; height: Math.max(88, heroText.height)
                        AppIcon { id: bigIcon; width: 88; height: 88; anchors.verticalCenter: parent.verticalCenter; source: store.detail ? store.detail.icon : ""; appId: store.detail ? store.detail.iconName || store.detail.id : "" }
                        Column {
                            id: heroText
                            spacing: 3
                            anchors { left: bigIcon.right; leftMargin: 22; right: actions.left; rightMargin: 22; verticalCenter: parent.verticalCenter }
                            Text { width: parent.width; text: store.detail ? store.detail.name : ""; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(24); weight: Font.DemiBold } }
                            Text { width: parent.width; text: store.detail ? store.detail.summary : ""; wrapMode: Text.WordWrap; color: Theme.alpha(Theme.text, 0.86); font { family: Theme.ui; pixelSize: Theme.px(14) } }
                            Row {
                                spacing: 6
                                visible: !!store.detail && (!!store.detail.dev || store.detail.verified)
                                Text { visible: text !== ""; text: store.detail ? store.detail.dev || "" : ""; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                                Glyph { visible: !!store.detail && store.detail.verified; name: "check-circle"; size: 15; color: Theme.accent; anchors.verticalCenter: parent.verticalCenter }
                                Text { visible: !!store.detail && store.detail.verified; text: "Verificada"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                            }
                        }
                        Row {
                            id: actions
                            spacing: 8
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            Loader {
                                active: !!store.detail && store.removable(store.detail.id) && !store.busy(store.detail.id)
                                visible: active
                                sourceComponent: RemoveBtn { app: store.detail; h: 42 }
                            }
                            Loader {
                                active: !!store.detail
                                sourceComponent: Action { app: store.detail; primary: true; h: 42; via: store.method }
                            }
                        }
                    }

                    // está en Flathub y en los repositorios de Arch: cómo instalarla
                    Column {
                        id: methods
                        visible: !!store.detail && !store.detail.native && !!store.sysApps[store.detail.id]
                                 && !store.isInstalled(store.detail.id) && !store.busy(store.detail.id)
                        width: parent.width; spacing: 10
                        Text { text: "Cómo instalarla"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
                        Row {
                            width: parent.width; spacing: 12
                            Repeater {
                                model: [
                                    { key: "flatpak", name: "Flatpak", tag: "Recomendado",
                                      text: "Aislada del resto del sistema, con sus propias librerías. No pide contraseña y se actualiza aquí, en la Tienda." },
                                    { key: "sistema", name: "Del sistema", tag: "Paquete de Arch",
                                      text: "Más integrada con el equipo y más ligera. Pide la contraseña de administrador y se actualiza con el sistema, en Ajustes › Actualizaciones." }
                                ]
                                Rectangle {
                                    id: opt
                                    required property var modelData
                                    readonly property bool on: store.method === modelData.key
                                    width: (methods.width - 12) / 2; height: optCol.implicitHeight + 28; radius: 14
                                    color: on ? Theme.alpha(Theme.accent, 0.12) : Theme.alpha(Theme.text, optArea.containsMouse ? 0.075 : 0.045)
                                    border { width: on || Theme.contrast ? 1.5 : 0; color: on ? Theme.accent : Theme.border }
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: modelData.name + ". " + modelData.text
                                    Accessible.checked: on
                                    Accessible.onPressAction: store.method = modelData.key
                                    MouseArea { id: optArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.method = opt.modelData.key }
                                    // botón de radio
                                    Rectangle {
                                        id: radio
                                        x: 16; y: 16
                                        width: 18; height: 18; radius: 9
                                        color: "transparent"
                                        border { width: 1.5; color: opt.on ? Theme.accent : Theme.dim }
                                        Rectangle { anchors.centerIn: parent; visible: opt.on; width: 9; height: 9; radius: 4.5; color: Theme.accent }
                                    }
                                    Column {
                                        id: optCol
                                        anchors { left: radio.right; leftMargin: 12; right: parent.right; rightMargin: 16; top: parent.top; topMargin: 14 }
                                        spacing: 4
                                        Row {
                                            spacing: 8
                                            Text { id: optName; text: opt.modelData.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14.5); weight: Font.DemiBold } }
                                            Text { anchors.baseline: optName.baseline; text: opt.modelData.tag; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                        }
                                        Text { width: parent.width; text: opt.modelData.text; wrapMode: Text.WordWrap; color: Theme.alpha(Theme.text, 0.8); lineHeight: 1.25
                                            font { family: Theme.ui; pixelSize: Theme.px(13) } }
                                    }
                                }
                            }
                        }
                    }

                    // datos, arriba
                    Rectangle {
                        visible: store.facts.length > 0
                        width: parent.width; height: 62; radius: 14
                        color: Theme.alpha(Theme.text, 0.045)
                        border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                        Row {
                            anchors.fill: parent
                            Repeater {
                                model: store.facts
                                Item {
                                    required property var modelData
                                    required property int index
                                    width: parent.width / store.facts.length; height: parent.height
                                    Rectangle { visible: parent.index > 0; width: 1; height: parent.height; color: Theme.alpha(Theme.text, Theme.contrast ? 0.5 : 0.1) }
                                    Column {
                                        anchors { left: parent.left; right: parent.right; leftMargin: 18; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                        spacing: 2
                                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.k; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.v; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14.5); weight: Font.DemiBold } }
                                    }
                                }
                            }
                        }
                    }

                    // capturas en fila (se arrastran; el clic amplía)
                    Item {
                        visible: shotList.count > 0
                        width: main.width - store.colX; height: 236
                        ListView {
                            id: shotList
                            anchors.fill: parent
                            orientation: ListView.Horizontal
                            spacing: 12
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            rightMargin: 28
                            model: store.detail ? store.shots(store.info) : []
                            delegate: ClippingRectangle {
                                id: shot
                                required property var modelData
                                required property int index
                                width: 420; height: 236; radius: 12
                                color: Theme.alpha(Theme.text, 0.05)
                                border { width: 1; color: Theme.alpha(Theme.text, Theme.contrast ? 0.5 : 0.08) }
                                Accessible.role: Accessible.Button
                                Accessible.name: "Captura " + (index + 1) + " de " + shotList.count + (modelData.caption ? ": " + modelData.caption : "")
                                Accessible.onPressAction: store.shotOpen = modelData.full
                                Image { id: shotImg; anchors.fill: parent; source: shot.modelData.thumb; fillMode: Image.PreserveAspectCrop; asynchronous: true
                                    sourceSize { width: 840; height: 472 } }
                                Text { anchors.centerIn: parent; visible: shotImg.status !== Image.Ready
                                    text: shotImg.status === Image.Error ? "No se pudo cargar" : "Captura " + (shot.index + 1) + " de " + shotList.count
                                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: store.shotOpen = shot.modelData.full }
                            }
                        }
                        // con ratón de rueda no hay cómo pasar de lado: flechas
                        Repeater {
                            model: [-1, 1]
                            Rectangle {
                                required property int modelData
                                visible: modelData < 0 ? shotList.contentX > shotList.originX + 1 : shotList.contentX < shotList.originX + shotList.contentWidth + 28 - shotList.width - 1
                                x: modelData < 0 ? 10 : Math.min(parent.width, store.colW) - width - 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 34; height: 34; radius: 17
                                color: Theme.alpha(Theme.window, 0.86)
                                border { width: 1; color: Theme.border }
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData < 0 ? "Capturas anteriores" : "Más capturas"
                                Accessible.onPressAction: shotList.flick(-modelData * 1600, 0)
                                Glyph { anchors.centerIn: parent; name: "chevron"; size: 18; rotation: parent.modelData < 0 ? 180 : 0 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: shotList.flick(-parent.modelData * 1600, 0) }
                            }
                        }
                    }

                    // descripción, a un ancho que se lee
                    Column {
                        width: Math.min(parent.width, 640); spacing: 10
                        Text {
                            id: desc
                            width: parent.width
                            visible: !!store.info
                            text: store.info ? store.cleanHtml(store.info.description) : ""
                            textFormat: Text.StyledText
                            wrapMode: Text.WordWrap
                            maximumLineCount: store.descOpen ? 2000 : 6
                            elide: Text.ElideRight
                            lineHeight: 1.5
                            color: Theme.alpha(Theme.text, 0.86)
                            font { family: Theme.ui; pixelSize: Theme.px(14) }
                        }
                        Text {
                            visible: !!store.info && (desc.truncated || store.descOpen)
                            text: store.descOpen ? "Leer menos" : "Leer más"
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold; underline: true }
                            Accessible.role: Accessible.Button
                            Accessible.name: text
                            Accessible.onPressAction: store.descOpen = !store.descOpen
                            MouseArea { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: store.descOpen = !store.descOpen }
                        }
                        Text {
                            visible: !store.info
                            text: "Cargando la ficha…"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                    }
                }

                // ── listas ──
                Column {
                    id: lists
                    visible: !store.detail
                    width: parent.width; spacing: 10
                    readonly property bool home: store.query === "" && store.section === "inicio"

                    // destacada, a lo ancho (las apps que Blakzen instala de su fabricante)
                    Rectangle {
                        id: hero
                        readonly property var app: store.nativeApps[Math.min(store.featured, store.nativeApps.length - 1)]
                        visible: lists.home
                        width: parent.width; height: 164; radius: 16
                        color: Theme.alpha(Theme.text, heroArea.containsMouse ? 0.065 : 0.05)
                        border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                        MouseArea { id: heroArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.open(hero.app) }
                        AppIcon { id: heroIcon; x: 26; anchors.verticalCenter: parent.verticalCenter; width: 88; height: 88; source: hero.app.icon; appId: hero.app.id }
                        Column {
                            anchors { left: heroIcon.right; leftMargin: 22; right: heroSide.left; rightMargin: 22; verticalCenter: parent.verticalCenter }
                            spacing: 3
                            Text { text: "Destacada"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold } }
                            Text { width: parent.width; elide: Text.ElideRight; text: hero.app.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(24); weight: Font.DemiBold } }
                            Text { width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; text: hero.app.summary
                                color: Theme.alpha(Theme.text, 0.86); font { family: Theme.ui; pixelSize: Theme.px(14) } }
                        }
                        Column {
                            id: heroSide
                            anchors { right: parent.right; rightMargin: 26; verticalCenter: parent.verticalCenter }
                            spacing: 18
                            Row {
                                anchors.right: parent.right
                                spacing: 8
                                Btn { h: 38; text: "Ver ficha"; onClicked: store.open(hero.app) }
                                Loader { sourceComponent: Action { app: hero.app; primary: true; h: 38 } }
                            }
                            // de una destacada a otra, a mano (no gira sola)
                            Row {
                                visible: store.nativeApps.length > 1
                                anchors.right: parent.right
                                spacing: 6
                                Repeater {
                                    model: store.nativeApps.length
                                    Rectangle {
                                        required property int index
                                        readonly property bool on: index === store.featured
                                        width: on ? 18 : 6; height: 6; radius: 3
                                        color: on ? Theme.text : Theme.alpha(Theme.text, dotArea.containsMouse ? 0.5 : 0.3)
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Destacada " + (index + 1) + " de " + store.nativeApps.length + ": " + store.nativeApps[index].name
                                        Accessible.onPressAction: store.featured = index
                                        Behavior on width { NumberAnimation { duration: Theme.dur(140) } }
                                        MouseArea { id: dotArea; anchors { fill: parent; margins: -7 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.featured = parent.index }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        visible: lists.home
                        width: parent.width; height: popHead.height
                        Heading { id: popHead; text: "Populares"; topPadding: 12 }
                        Text {
                            visible: store.popular.length > 8
                            anchors { right: parent.right; baseline: popHead.baseline }
                            text: store.allPopular ? "Ver menos" : "Ver todas"
                            color: allArea.containsMouse ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                            Accessible.role: Accessible.Button
                            Accessible.name: text + " las populares"
                            Accessible.onPressAction: store.allPopular = !store.allPopular
                            MouseArea { id: allArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.allPopular = !store.allPopular }
                        }
                    }

                    Text {
                        visible: store.netError && store.query + store.section !== "instaladas" && store.section !== "actualizaciones"
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "No se pudo conectar con Flathub. Comprueba la conexión a internet y vuelve a intentarlo."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }
                    Btn { visible: store.netError && store.section !== "instaladas"; text: "Reintentar"
                        onClicked: store.query !== "" ? store.search(store.query) : store.loadSection(store.section) }
                    Text {
                        visible: store.loading
                        text: "Cargando…"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }

                    // Descubrir, categorías y búsqueda
                    Cards {
                        id: grid
                        visible: store.section !== "instaladas" && store.section !== "actualizaciones" || store.query !== ""
                        apps: lists.home ? (store.allPopular ? store.popular : store.popular.slice(0, 8)) : store.list
                    }
                    Text {
                        visible: grid.visible && !store.loading && !store.netError && store.query !== "" && store.list.length === 0
                        text: "No hay apps que coincidan."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }
                    Heading { visible: lists.home && store.trending.length > 0; text: "En tendencia"; topPadding: 12 }
                    Cards {
                        visible: lists.home
                        apps: store.trending
                    }

                    // Instaladas y Actualizaciones
                    Row {
                        visible: store.query === "" && store.section === "actualizaciones"
                        spacing: 8
                        Btn { visible: store.updates.length > 0; primary: true; text: "Actualizar todo"; onClicked: {
                            store.enqueue("update", "*", "todo");
                            for (const id of store.updates) { const a = store.nativeApp(id); if (a) store.enqueue("update", id, a.name); }
                        } }
                        Btn { text: store.checkingUpdates ? "Buscando…" : "Buscar de nuevo"; onClicked: store.checkUpdates() }
                    }
                    Text {
                        visible: store.query === "" && store.section === "actualizaciones" && Object.keys(store.installed).some(k => store.installed[k].via === "sistema")
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Las apps del sistema (las que vienen con Blakzen y las que instalas como paquete de Arch) se actualizan con el sistema, en Ajustes › Actualizaciones."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Text {
                        visible: store.query === "" && (store.section === "instaladas" && Object.keys(store.installed).length === 0
                                 || store.section === "actualizaciones" && !store.checkingUpdates && store.updates.length === 0)
                        text: store.section === "instaladas" ? "Aún no has instalado apps de la tienda." : "Todas tus apps están al día."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }
                    Repeater {
                        model: store.query !== "" ? [] : store.section === "instaladas" ? Object.keys(store.installed).sort((a, b) => store.installed[a].name.localeCompare(store.installed[b].name))
                             : store.section === "actualizaciones" ? store.updates : []
                        Rectangle {
                            id: row
                            required property string modelData
                            readonly property var app: store.rowApp(modelData)
                            width: content.width; height: 64; radius: 14
                            color: Theme.alpha(Theme.text, rowArea.containsMouse ? 0.075 : 0.045)
                            border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                            MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.open(row.app) }
                            AppIcon { id: rowIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; source: row.app.native ? row.app.icon : ""; appId: row.app.iconName || row.modelData }
                            Column {
                                anchors { left: rowIcon.right; leftMargin: 12; right: rowBtns.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 1
                                Text { width: parent.width; elide: Text.ElideRight; text: row.app.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14.5); weight: Font.DemiBold } }
                                Text { width: parent.width; elide: Text.ElideRight
                                    readonly property var inst: store.installed[row.modelData] || {}
                                    text: (inst.version || "") + (row.app.native ? "  ·  de " + row.app.dev
                                        : inst.via === "sistema" ? (inst.included ? "  ·  incluida en Blakzen" : "  ·  del sistema")
                                        : inst.system ? "  ·  para todo el equipo" : "")
                                    visible: text !== ""; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                            }
                            Row {
                                id: rowBtns
                                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                spacing: 8
                                Loader { active: !store.busy(row.modelData) && store.section === "instaladas" && store.removable(row.modelData); visible: active
                                    sourceComponent: RemoveBtn { app: row.app } }
                                Btn { visible: !store.busy(row.modelData) && store.section === "actualizaciones"; text: "Actualizar"
                                    onClicked: store.enqueue("update", row.modelData, row.app.name) }
                                Loader { active: store.busy(row.modelData) || store.section === "instaladas"; visible: active; sourceComponent: Action { app: row.app } }
                            }
                        }
                    }
                }
            }
        }

        // captura ampliada: clic o Esc para cerrarla
        Rectangle {
            visible: store.shotOpen !== ""
            anchors.fill: parent
            color: Theme.alpha(Theme.window, 0.96)
            MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.shotOpen = ""; onWheel: wheel => wheel.accepted = true }
            Image { id: bigShot; anchors { fill: parent; margins: 28; topMargin: 56 } source: store.shotOpen; fillMode: Image.PreserveAspectFit; asynchronous: true }
            Text { anchors.centerIn: parent; visible: bigShot.status === Image.Loading; text: "Cargando captura…"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
            Text { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 20 } text: "Clic o Esc para cerrar"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
        }
    }
}
