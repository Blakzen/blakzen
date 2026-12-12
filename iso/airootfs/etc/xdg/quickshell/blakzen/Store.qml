import Quickshell
import Quickshell.Io
import QtQuick

// Tienda: apps de Flathub (catálogo por su API web) instaladas con Flatpak en la cuenta del usuario,
// así no hace falta clave de administrador. Secciones: Descubrir, categorías, Instaladas y Actualizaciones.
FloatingWindow {
    id: store
    title: "Tienda"
    visible: Ui.storeOpen
    implicitWidth: 1080
    implicitHeight: 720
    // por debajo de esto la barra lateral no deja sitio al contenido
    minimumSize: Qt.size(760, 480)
    color: Theme.window
    onVisibleChanged: {
        if (!visible) { Ui.storeOpen = false; return; }
        refreshInstalled();
        if (!homeLoaded) loadSection(section);
    }

    readonly property string api: "https://flathub.org/api/v2"
    readonly property string lang: (Qt.locale().name || "es").split("_")[0]

    readonly property var sections: [
        { key: "inicio", name: "Descubrir", icon: "store" },
        { key: "instaladas", name: "Instaladas", icon: "apps" },
        { key: "actualizaciones", name: "Actualizaciones", icon: "install" }
    ]
    readonly property var categories: [
        { key: "office", name: "Oficina" }, { key: "graphics", name: "Gráficos y fotos" },
        { key: "audiovideo", name: "Música y vídeo" }, { key: "network", name: "Internet" },
        { key: "game", name: "Juegos" }, { key: "development", name: "Desarrollo" },
        { key: "education", name: "Educación" }, { key: "science", name: "Ciencia" },
        { key: "utility", name: "Utilidades" }, { key: "system", name: "Sistema" }
    ]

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
    readonly property var nativeApps: [{
        id: "claude-desktop", name: "Claude", native: true, verified: true, dev: "Anthropic", installs: 0,
        summary: "El asistente de IA de Anthropic: chat, documentos y Claude Code",
        icon: "https://claude.ai/apple-touch-icon.png", cats: ["development", "office", "utility"],
        script: "/usr/local/bin/bzn-claude",
        info: { project_license: "Propietaria (Anthropic)", screenshots: [], description:
            "<p>La app de escritorio de Claude, el asistente de IA de Anthropic. Conversa, trabaja con tus documentos e imágenes y usa Claude Code para programar en las carpetas de tu equipo.</p>"
            + "<p>Anthropic la publica para Debian y Ubuntu: Blakzen la descarga de su servidor (downloads.claude.ai), comprueba que está firmada por Anthropic y la instala para todo el equipo. Se actualiza con las demás apps. Hace falta una cuenta de Claude.</p>" } },
      { id: "visual-studio-code", name: "Visual Studio Code", native: true, verified: true, dev: "Microsoft", installs: 0,
        summary: "El editor de código de Microsoft, con su tienda de extensiones",
        icon: "https://code.visualstudio.com/assets/images/code-stable.png", cats: ["development"],
        script: "/usr/local/bin/bzn-vscode", cmd: "code",
        info: { project_license: "Propietaria (Microsoft)", screenshots: [], description:
            "<p>Editor de código ligero y potente: depuración, Git integrado, terminal y miles de extensiones (lenguajes, Copilot, desarrollo remoto…).</p>"
            + "<p>Es la versión oficial de Microsoft, con su tienda de extensiones. Microsoft la publica para Debian y Ubuntu: Blakzen la descarga de su servidor (packages.microsoft.com), comprueba que está firmada por Microsoft y la instala para todo el equipo. Se actualiza con las demás apps.</p>" } }]
    function nativeApp(id) { return nativeApps.find(a => a.id === id); }
    function nativeMatch(q) { q = q.toLowerCase(); return nativeApps.filter(a => (a.name + " " + a.dev + " " + a.summary).toLowerCase().includes(q)); }

    property var detail: null      // app abierta (lo que viene en las listas)
    property var info: null        // su ficha completa (appstream)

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
    function go(key) {
        detail = null;
        query = "";
        searchField.text = "";
        section = key;
        loadSection(key);
    }
    function search(q) {
        query = q.trim();
        detail = null;
        if (query === "") { loadSection(section); return; }
        list = [];
        const nat = nativeMatch(query);
        request("POST", api + "/search?locale=" + lang, { query: query, filters: [], hl: lang }, d => store.list = nat.concat(apps(d.hits)));
    }
    Timer { id: searchLater; interval: 350; onTriggered: store.search(searchField.text) }

    function open(app) {
        detail = app;
        info = null;
        if (app.native || nativeApp(app.id)) { info = (app.native ? app : nativeApp(app.id)).info; if (!app.native) detail = nativeApp(app.id); return; }
        const x = new XMLHttpRequest();
        const id = app.id;
        x.onreadystatechange = () => {
            if (x.readyState === XMLHttpRequest.DONE && x.status === 200 && store.detail && store.detail.id === id)
                try { store.info = JSON.parse(x.responseText); } catch (e) {}
        };
        x.open("GET", api + "/appstream/" + id + "?locale=" + lang);
        x.send();
    }
    // la captura de tamaño medio (o la primera que haya)
    function screenshot(i) {
        const s = (i && i.screenshots || [])[0];
        if (!s || !s.sizes) return "";
        const mid = s.sizes.find(z => Number(z.width) >= 700 && Number(z.width) <= 1300);
        return (mid || s.sizes[0]).src;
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
                    if (f.length >= 4 && f[0]) m[f[0]] = { name: f[1], version: f[2], system: f[3] !== "user" };
                }
                for (const k in store.nativeInstalled) m[k] = store.nativeInstalled[k];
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
                    if (a && f[1]) m[a.id] = { name: a.name, version: f[1], system: true, native: true };
                }
                store.nativeInstalled = m;
                listProc.running = true;
            }
        }
    }
    function refreshInstalled() { nativeProc.running = true; }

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

    function enqueue(op, id, name) {
        if (busy(id)) return;
        jobError = "";
        queue = queue.concat([{ op: op, id: id, name: name }]);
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
            if (code !== 0 && c && nat) {
                // el script dice qué pasó en su última «LINEA»
                const ls = store.jobOut.split("\n").filter(l => l.startsWith("LINEA ")).map(l => l.slice(6));
                store.jobError = code === 126 || code === 127 ? "No se autorizó."
                    : (c.op === "remove" ? "No se pudo quitar " : "No se pudo instalar ") + nat.name + (ls.length ? ": " + ls[ls.length - 1] : ".");
            } else if (code !== 0 && c) {
                const e = store.jobOut;
                store.jobError = (c.op === "install" ? "No se pudo instalar " : c.op === "remove" ? "No se pudo quitar " : "No se pudo actualizar ")
                    + (c.id === "*" ? "las apps" : c.name)
                    + (/resolve|network|Could not connect|Temporary failure/i.test(e) ? ": no hay conexión con Flathub."
                       : /disk space|No space|min-free-space/i.test(e) ? ": no queda espacio en el disco." : ".");
            } else if (c && c.op === "install") {
                // navegadores basados en Chromium: con la barra de Blakzen (bzn-navegador; no hace nada con el resto)
                Quickshell.execDetached(["bzn-navegador", "preparar", c.id]);
                Quickshell.execDetached(["notify-send", "-a", "Tienda", "-i", "blakzen-store", c.name + " está instalada", "Ya la tienes en el lanzador de apps."]);
            }
            store.current = null;
            store.progress = -1;
            store.refreshInstalled();
            if (c && c.op === "update") store.checkUpdates();
            store.next();
        }
    }
    function launch(id) { Quickshell.execDetached(nativeApp(id) ? [nativeApp(id).cmd || id] : ["flatpak", "run", id]); }

    // ── piezas ──────────────────────────────────────────────
    component Btn: Rectangle {
        id: btn
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        width: Math.max(92, btnText.implicitWidth + 28); height: 34; radius: 10
        color: primary ? (btnArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
             : btnArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
        Text { id: btnText; anchors.centerIn: parent; text: btn.text
            color: btn.primary ? Theme.onAccent : btn.danger ? "#ff8a8a" : Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
        MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    // botón de la app según su estado: Instalar / progreso / Abrir
    component Action: Item {
        id: act
        required property var app
        readonly property var job: store.jobFor(app.id)
        width: job ? 120 : actBtn.width; height: 34
        Btn {
            id: actBtn
            visible: !act.job
            primary: !store.isInstalled(act.app.id)
            text: store.isInstalled(act.app.id) ? "Abrir" : "Instalar"
            onClicked: store.isInstalled(act.app.id) ? store.launch(act.app.id) : store.enqueue("install", act.app.id, act.app.name)
        }
        Rectangle {
            visible: !!act.job
            anchors.fill: parent; radius: 10
            color: Theme.alpha(Theme.text, 0.07)
            Rectangle {
                height: parent.height; radius: 10
                width: store.current === act.job && store.progress >= 0 ? parent.width * store.progress / 100 : 0
                color: Theme.alpha(Theme.accent, 0.28)
                Behavior on width { NumberAnimation { duration: Theme.dur(200) } }
            }
            Text {
                anchors.centerIn: parent
                text: store.current !== act.job ? "En cola"
                    : act.job.op === "install" ? (store.progress >= 0 ? store.progress + " %" : "Instalando…")
                    : act.job.op === "remove" ? "Quitando…" : "Actualizando…"
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
            }
        }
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
            source: Quickshell.iconPath(parent.appId, "application-x-executable")
            sourceSize { width: parent.width * 2; height: parent.height * 2 }
        }
    }

    component Card: Rectangle {
        id: card
        required property var modelData
        readonly property int cols: Math.max(1, Math.floor(((parent ? parent.width : 900) + 14) / 290))
        width: ((parent ? parent.width : 900) - (cols - 1) * 14) / cols; height: 96; radius: 14
        color: cardArea.containsMouse ? Theme.alpha(Theme.text, 0.075) : Theme.alpha(Theme.text, 0.045)
        border { width: 1; color: Theme.alpha(Theme.text, 0.06) }
        MouseArea { id: cardArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.open(card.modelData) }
        AppIcon { id: ic; x: 16; anchors.verticalCenter: parent.verticalCenter; width: 56; height: 56; source: card.modelData.icon; appId: card.modelData.id }
        Column {
            anchors { left: ic.right; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 4
            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.StyledText
                text: card.modelData.name.replace(/&/g, "&amp;").replace(/</g, "&lt;")
                    + (store.isInstalled(card.modelData.id) ? "  <font color='" + Theme.accent + "'>✓</font>" : "")
                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold } }
            Text { width: parent.width; text: card.modelData.summary; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.WordWrap
                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
        }
    }

    component Heading: Text {
        color: Theme.text
        topPadding: 8
        font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Bold }
    }

    // ── ventana ─────────────────────────────────────────────
    // marco (debajo de todo: la búsqueda va en la franja de arriba, que se arrastra por los huecos)
    WinChrome {
        id: chrome
        window: store
        strip: 60
        onCloseRequested: Ui.storeOpen = false
    }

    Rectangle {
        id: side
        // panel redondeado dentro de la ventana, sin barra de título encima (WinChrome)
        width: 222
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; margins: 8 }
        radius: 10
        color: Theme.sidebar
        border { width: 1; color: Theme.sidebarEdge }

        Flickable {
            anchors { fill: parent; topMargin: 16; bottomMargin: 16 }
            contentHeight: sideCol.height
            clip: true
            Column {
                id: sideCol
                x: 16; width: parent.width - 32
                spacing: 2
                Row {
                    spacing: 10; leftPadding: 8
                    Image { anchors.verticalCenter: parent.verticalCenter; source: Quickshell.iconPath("blakzen-store"); width: 26; height: 26; sourceSize { width: 52; height: 52 } }
                    Text { text: "Tienda"; color: Theme.text; anchors.verticalCenter: parent.verticalCenter; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.Bold } }
                }
                Item { width: 1; height: 16 }
                Repeater {
                    model: store.sections.concat([{ key: "", name: "Categorías", header: true }]).concat(store.categories)
                    Rectangle {
                        required property var modelData
                        readonly property bool on: !modelData.header && store.section === modelData.key && store.query === "" && !store.detail
                        width: sideCol.width; height: modelData.header ? 38 : 38; radius: 10
                        color: modelData.header ? "transparent" : on ? Theme.alpha(Theme.text, 0.08) : itemArea.containsMouse ? Theme.hover : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter; verticalCenterOffset: modelData.header ? 6 : 0 }
                            text: modelData.name
                                + (modelData.key === "actualizaciones" && store.updates.length ? "  ·  " + store.updates.length : "")
                            color: modelData.header ? Theme.dim : parent.on ? Theme.accent : Theme.text
                            font: modelData.header ? Qt.font({ family: Theme.mono, pixelSize: Theme.px(11), letterSpacing: 1.3, capitalization: Font.AllUppercase })
                                                   : Qt.font({ family: Theme.ui, pixelSize: Theme.px(14), weight: parent.on ? Font.DemiBold : Font.Normal })
                        }
                        MouseArea { id: itemArea; anchors.fill: parent; enabled: !modelData.header; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.go(modelData.key) }
                    }
                }
            }
        }
    }

    Item {
        id: main
        anchors { top: parent.top; bottom: parent.bottom; left: side.right; leftMargin: 8; right: parent.right }

        // búsqueda
        Rectangle {
            id: searchBox
            anchors { top: parent.top; topMargin: 10; left: parent.left; leftMargin: 24; right: parent.right; rightMargin: 88 }
            height: 40; radius: 12
            color: Theme.hover
            border { width: 1; color: searchField.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
            Image { id: lens; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18
                source: Quickshell.shellDir + "/icons/search.svg"; sourceSize { width: 36; height: 36 }
                opacity: 0.7 }
            TextInput {
                id: searchField
                anchors { left: lens.right; leftMargin: 10; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15) }
                clip: true
                onTextEdited: searchLater.restart()
                onAccepted: { searchLater.stop(); store.search(text); }
                Keys.onEscapePressed: { text = ""; store.search(""); }
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar apps en Flathub"; color: Theme.alpha(Theme.dim, 0.8); font: parent.font }
            }
        }

        // aviso de la tarea en curso o del último error
        Rectangle {
            id: banner
            visible: store.jobError !== ""
            anchors { top: searchBox.bottom; topMargin: 12; left: searchBox.left; right: searchBox.right }
            height: visible ? 40 : 0; radius: 10
            color: Theme.alpha("#ff6b6b", 0.12)
            Text { anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } text: store.jobError; color: "#ff8a8a"; font { family: Theme.ui; pixelSize: Theme.px(13) } }
            Text { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: "×"; color: Theme.dim; font.pixelSize: Theme.px(18)
                MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: store.jobError = "" } }
        }

        Flickable {
            id: page
            anchors { top: banner.visible ? banner.bottom : searchBox.bottom; topMargin: 16; left: parent.left; right: parent.right; bottom: parent.bottom }
            contentHeight: content.height + 40
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: content
                x: 32; width: page.width - 64
                spacing: 14

                // ── ficha de una app ──
                Column {
                    visible: !!store.detail
                    width: parent.width; spacing: 18
                    Text {
                        text: "‹  Volver"; color: Theme.accent
                        font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                        MouseArea { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: store.detail = null }
                    }
                    Row {
                        spacing: 20; width: parent.width
                        AppIcon { width: 96; height: 96; source: store.detail ? store.detail.icon : ""; appId: store.detail ? store.detail.id : "" }
                        Column {
                            spacing: 6; width: parent.width - 96 - 20 - actions.width - 20
                            anchors.verticalCenter: parent.verticalCenter
                            Text { width: parent.width; text: store.detail ? store.detail.name : ""; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(24); weight: Font.Bold } }
                            Text { width: parent.width; text: store.detail ? store.detail.summary : ""; wrapMode: Text.WordWrap; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(15) } }
                            Text {
                                visible: text !== ""
                                text: store.detail ? (store.detail.dev ? store.detail.dev : "") + (store.detail.verified ? "  ·  ✓ Verificada" : "") : ""
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                        }
                        Row {
                            id: actions
                            spacing: 10
                            anchors.verticalCenter: parent.verticalCenter
                            Btn {
                                visible: !!store.detail && store.isInstalled(store.detail.id) && !store.busy(store.detail.id)
                                text: "Quitar"; danger: true
                                onClicked: store.enqueue("remove", store.detail.id, store.detail.name)
                            }
                            Loader {
                                active: !!store.detail
                                sourceComponent: Action { app: store.detail }
                            }
                        }
                    }
                    Rectangle {
                        visible: shot.source != ""
                        width: parent.width; height: Math.min(440, width * 9 / 16); radius: 14
                        color: Theme.alpha(Theme.text, 0.04)
                        clip: true
                        Image {
                            id: shot
                            anchors { fill: parent; margins: 10 }
                            source: store.screenshot(store.info)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        Text { anchors.centerIn: parent; visible: shot.status === Image.Loading; text: "Cargando captura…"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                    }
                    Text {
                        width: parent.width
                        visible: !!store.info
                        text: store.info ? store.cleanHtml(store.info.description) : ""
                        textFormat: Text.StyledText
                        wrapMode: Text.WordWrap
                        lineHeight: 1.3
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }
                    Text {
                        visible: !store.info
                        text: "Cargando la ficha…"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Text {
                        visible: !!store.info
                        width: parent.width; wrapMode: Text.WordWrap
                        text: store.info ? ["Licencia: " + (store.info.project_license || "desconocida"),
                                            store.detail && store.detail.installs ? store.detail.installs.toLocaleString(Qt.locale("es_ES"), "f", 0) + " descargas el último mes" : "",
                                            store.isInstalled(store.detail ? store.detail.id : "") ? "Versión instalada: " + (store.installed[store.detail.id].version || "?") : ""]
                                            .filter(s => s).join("   ·   ") : ""
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                }

                // ── listas ──
                Column {
                    visible: !store.detail
                    width: parent.width; spacing: 14

                    Heading { visible: store.query === "" && store.section === "inicio"; text: "Destacadas" }
                    Flow {
                        visible: store.query === "" && store.section === "inicio"
                        width: parent.width; spacing: 14
                        Repeater { model: parent.visible ? store.nativeApps : []; Card {} }
                    }
                    Heading {
                        text: store.query !== "" ? "Resultados de «" + store.query + "»"
                            : store.section === "inicio" ? "Populares"
                            : store.section === "instaladas" ? "Instaladas"
                            : store.section === "actualizaciones" ? "Actualizaciones"
                            : (store.categories.find(c => c.key === store.section) || {}).name || ""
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
                    Flow {
                        id: grid
                        visible: store.section !== "instaladas" && store.section !== "actualizaciones" || store.query !== ""
                        width: parent.width; spacing: 14
                        Repeater {
                            model: grid.visible ? (store.query === "" && store.section === "inicio" ? store.popular : store.list) : []
                            Card {}
                        }
                    }
                    Text {
                        visible: grid.visible && !store.loading && !store.netError && store.query !== "" && store.list.length === 0
                        text: "No hay apps que coincidan."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }
                    Heading { visible: store.query === "" && store.section === "inicio" && store.trending.length > 0; text: "En tendencia" }
                    Flow {
                        visible: store.query === "" && store.section === "inicio"
                        width: parent.width; spacing: 14
                        Repeater { model: parent.visible ? store.trending : []; Card {} }
                    }

                    // Instaladas y Actualizaciones
                    Row {
                        visible: store.query === "" && store.section === "actualizaciones"
                        spacing: 12
                        Btn { text: store.checkingUpdates ? "Buscando…" : "Buscar de nuevo"; onClicked: store.checkUpdates() }
                        Btn { visible: store.updates.length > 0; primary: true; text: "Actualizar todo"; onClicked: {
                            store.enqueue("update", "*", "todo");
                            for (const id of store.updates) { const a = store.nativeApp(id); if (a) store.enqueue("update", id, a.name); }
                        } }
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
                            readonly property var app: store.nativeApp(modelData) || ({ id: modelData, name: (store.installed[modelData] || {}).name || modelData, summary: "", icon: "", dev: "", verified: false })
                            width: content.width; height: 64; radius: 12
                            color: Theme.alpha(Theme.text, 0.04)
                            AppIcon { id: rowIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; source: row.app.native ? row.app.icon : ""; appId: row.modelData }
                            Column {
                                anchors { left: rowIcon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                Text { text: row.app.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold } }
                                Text { text: ((store.installed[row.modelData] || {}).version || "") + (row.app.native ? "  ·  de " + row.app.dev : (store.installed[row.modelData] || {}).system ? "  ·  para todo el equipo" : "")
                                    visible: text !== ""; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                            }
                            Row {
                                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                Btn { visible: !store.busy(row.modelData) && store.section === "instaladas"; text: "Quitar"; danger: true
                                    onClicked: store.enqueue("remove", row.modelData, row.app.name) }
                                Btn { visible: !store.busy(row.modelData) && store.section === "actualizaciones"; text: "Actualizar"; primary: true
                                    onClicked: store.enqueue("update", row.modelData, row.app.name) }
                                Loader { active: store.busy(row.modelData) || store.section === "instaladas"; sourceComponent: Action { app: row.app } }
                            }
                        }
                    }
                }
            }
        }
    }
}
