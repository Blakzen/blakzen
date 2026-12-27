import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Lanzador: escribe para filtrar, Intro abre, Esc cierra, Tab cambia de modo.
//  · Apps: al abrir, lo que más se usa y los últimos archivos (la lista entera, en «Todas las apps»);
//    al escribir, apps, ajustes, acciones, cuentas («2*(3+4)», «15 % de 80» no; «80*15%» sí) y archivos de la carpeta personal.
//  · Portapapeles (Super + Mayús + V): lo último copiado (cliphist); Intro lo vuelve a copiar y
//    Ctrl + P lo fija (se guarda aparte, también después de reiniciar).
//  · Emojis (Super + .): búsqueda en español; Intro lo copia.
// Va en su propio proceso (menu.qml), siempre abierto: si falla, no se lleva la barra.
Scope {
    id: root

    property string mode: "apps"
    property bool allApps: false          // «Todas las apps» en vez de sugeridas y recientes
    // lo que se ve: el buscador centrado (este archivo) o el menú de inicio junto a la barra (StartMenu),
    // según el estilo elegido en Ajustes › Barra y menú. Los dos usan la misma búsqueda (searchApps)
    property string view: "buscador"      // buscador | inicio
    readonly property string startStyle: Prefs.data.menuStyle || "buscador"
    function show(m) { view = "buscador"; mode = m; Ui.launcherOpen = true; recCheck.running = true; }
    function showStart() {
        if (startStyle === "buscador") { show("apps"); return; }
        view = "inicio"; Ui.launcherOpen = true; recCheck.running = true; recentFind.running = true;
    }
    // el botón de la barra y la tecla Super: abrir o cerrar el menú elegido
    function toggleStart() {
        if (Ui.launcherOpen && (view === "inicio" || startStyle === "buscador")) Ui.launcherOpen = false;
        else showStart();
    }

    // si se está grabando la pantalla (la grabación la lleva el escritorio)
    property bool recording: false
    Process {
        id: recCheck
        command: ["pgrep", "-u", Quickshell.env("USER") || "", "-x", "wf-recorder"]
        onExited: code => root.recording = code === 0
    }

    IpcHandler {
        target: "launcher"
        // Super + Espacio: siempre el buscador (con el menú de inicio abierto, pasa al buscador)
        function toggle(): void { if (Ui.launcherOpen && root.view === "buscador") Ui.launcherOpen = false; else root.show("apps") }
        // el menú elegido (botón de la barra); «super», la tecla Super sola, si está activada en Ajustes
        function start(): void { root.toggleStart() }
        function superKey(): void { if (Prefs.data.menuSuper !== false) root.toggleStart() }
        function hide(): void { Ui.launcherOpen = false }
        function shown(): bool { return Ui.launcherOpen }
        function clipboard(): void { root.show("clip") }
        function emoji(): void { root.show("emoji") }
        // abre ya buscando algo (para atajos y guiones)
        function search(text: string): void { root.show("apps"); input.text = text }
    }

    // ── datos ───────────────────────────────────────────────
    property var emojis: []
    FileView {
        path: Quickshell.shellDir + "/emoji.json"
        onLoaded: { try { root.emojis = JSON.parse(text()); } catch (e) {} }
    }

    property var clips: []
    Process {
        id: clipList
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.clips = text.split("\n").filter(l => l.indexOf("\t") > 0).slice(0, 100)
        }
    }

    property var files: []
    property string filesFor: ""
    Process {
        id: fileFind
        property string q: ""
        // sin carpetas ocultas ni de código; como mucho un segundo, para no frenar al escribir
        command: ["sh", "-c", "timeout 1 find \"$HOME\" -maxdepth 6 \\( -name '.*' -o -name node_modules -o -name __pycache__ -o -name venv \\) -prune -o -iname \"*$1*\" -printf '%y\\t%p\\n' 2>/dev/null | head -n 60", "sh", q]
        stdout: StdioCollector { onStreamFinished: { root.files = root.rankFiles(text.split("\n").filter(l => l.length > 2), fileFind.q); root.filesFor = fileFind.q; } }
    }
    Timer {
        id: fileLater
        interval: 220
        onTriggered: if (root.mode === "apps") root.wantFiles(input.text.trim()); else { root.files = []; root.filesFor = input.text.trim(); }
    }
    // busca archivos que se llamen como lo escrito (lo usa también el menú de inicio)
    function wantFiles(q) {
        if (q.length < 2 || /[\/*?\[\]]/.test(q)) { files = []; filesFor = q; return; }
        fileFind.q = q;
        fileFind.running = true;
    }

    // ── cuentas ─────────────────────────────────────────────
    function calc(q) {
        let s = q.replace(/,/g, ".").replace(/[×x]/gi, "*").replace(/÷|:/g, "/").replace(/\^/g, "**")
                 .replace(/(\d+(\.\d+)?)\s*%/g, "($1/100)");
        if (!/^[0-9+\-*/().\s]+$/.test(s) || !/\d/.test(s) || !/[+\-*/]/.test(s.replace(/^\s*-/, ""))) return "";
        try {
            const r = Function("\"use strict\"; return (" + s + ");")();
            if (typeof r !== "number" || !isFinite(r)) return "";
            return String(Number(r.toPrecision(12))).replace(".", ",");
        } catch (e) { return ""; }
    }

    // Secciones de Ajustes que se encuentran escribiendo (como en el buscador de Mac): todo lo que
    // se configura está en Ajustes, así que basta con buscarlo aquí.
    readonly property var settingsIndex: [
        { key: "cuenta", name: "Cuenta", svg: "user", detail: "Nombre, foto y contraseña", words: "cuenta usuario contraseña nombre foto" },
        { key: "red", name: "Red", svg: "wifi-3", detail: "Wi-Fi, cable y VPN", words: "red wifi wi-fi internet cable ethernet vpn conexión" },
        { key: "bluetooth", name: "Bluetooth", svg: "bluetooth", detail: "Auriculares, ratones y mandos", words: "bluetooth auriculares altavoz ratón teclado mando" },
        { key: "impresoras", name: "Impresoras", svg: "printer", detail: "Añadir y gestionar impresoras", words: "impresora impresoras imprimir impresión" },
        { key: "accesibilidad", name: "Accesibilidad", svg: "accessibility", detail: "Tamaño del texto, contraste y lupa", words: "accesibilidad texto letra grande tamaño contraste animaciones movimiento lupa zoom ampliar aumentar lector pantalla voz orca ciego visión" },
        { key: "copias", name: "Copias", svg: "backup", detail: "Copias de seguridad en un disco externo", words: "copias copia seguridad backup restaurar recuperar disco externo time machine" },
        { key: "pantalla", name: "Pantalla", svg: "display", detail: "Resolución, escala y luz nocturna", words: "pantalla monitor resolución brillo escala tamaño luz nocturna" },
        { key: "sonido", name: "Sonido", svg: "volume", detail: "Salida, entrada y volumen", words: "sonido volumen altavoces micrófono audio" },
        { key: "notificaciones", name: "Notificaciones", svg: "bell", detail: "Avisos y No molestar", words: "notificaciones avisos no molestar" },
        { key: "energia", name: "Energía", svg: "bolt", detail: "Batería, suspensión y rendimiento", words: "energía batería suspender hibernar ahorro rendimiento" },
        { key: "apariencia", name: "Apariencia", svg: "palette", detail: "Fondo, modo y color de acento", words: "apariencia fondo fondos tema oscuro claro color acento" },
        { key: "actualizaciones", name: "Actualizaciones", svg: "install", detail: "Sistema, apps y firmware", words: "actualizaciones actualizar update windows update parches versión firmware bios" },
        { key: "dispositivos", name: "Dispositivos", svg: "chip", detail: "Controladores y hardware", words: "dispositivos controladores drivers nvidia gráfica tarjeta broadcom wifi firmware hardware huella impresora hp" },
        { key: "barra", name: "Barra y menú", svg: "apps", detail: "Menú de inicio, botón de la barra y ocultarla", words: "barra menú inicio escritorios virtuales estilo windows clásico ancladas categorías pantalla completa lanzador ocultar super botón iconos bandeja" },
        { key: "panel", name: "Panel rápido", svg: "toggles", detail: "Qué casillas y barras salen", words: "panel rápido casillas barras brillo volumen micrófono ordenar personalizar quitar añadir" },
        { key: "ventanas", name: "Ventanas", svg: "windows", detail: "Mosaico y colocación", words: "ventanas mosaico" },
        { key: "rendimiento", name: "Rendimiento", svg: "gauge", detail: "Notas del equipo y cuello de botella", words: "rendimiento benchmark prueba nota puntos cuello de botella velocidad procesador gráfica memoria disco" },
        { key: "teclado", name: "Teclado y ratón", svg: "keyboard", detail: "Distribución, ratón y panel táctil", words: "teclado ratón touchpad distribución idioma del teclado atajos" },
        { key: "fecha", name: "Idioma y hora", svg: "clock", detail: "Idioma, zona horaria y reloj", words: "idioma hora fecha zona horaria reloj" },
        { key: "apps", name: "Apps por defecto", svg: "apps", detail: "Navegador, correo y otras", words: "apps aplicaciones predeterminadas por defecto navegador correo" },
        { key: "acerca", name: "Sistema", svg: "info", detail: "Versión, equipo e informe de errores", words: "sistema actualizar actualizaciones copias informe errores cierres cuelgues fallos acerca versión" }
    ]
    // acciones del sistema que se encuentran escribiendo
    readonly property var actionsIndex: [
        // las dos abren la barra de captura, cada una con lo suyo elegido
        { name: "Grabar la pantalla", words: "grabar grabación vídeo video pantalla", svg: "record",
          detail: () => root.recording ? "Parar la grabación" : "Área, ventana o pantalla, con cuenta atrás",
          run: () => root.recording ? Proc.call("record", "stop") : Proc.call("capture", "show", ["grabar"]) },
        { name: "Captura de pantalla", words: "captura capturar pantallazo screenshot imagen recortar pantalla", svg: "camera",
          detail: () => "Área, ventana o pantalla",
          run: () => Proc.call("capture", "show", ["captura"]) },
        { name: "Luz nocturna", words: "luz nocturna noche cálida calidez ojos", svg: "moon",
          detail: () => NightLight.enabled ? "Apagar" : "Encender",
          run: () => NightLight.setEnabled(!NightLight.enabled) }
    ]
    // resultados de una búsqueda de apps, cuentas, ajustes, acciones y archivos, el mejor el primero:
    // [{ name, detail, svg | src, group, best, run }] (el buscador y el menú de inicio)
    function searchApps(qq) {
        const q = qq.toLowerCase();
        let out = [];
        const r = root.calc(qq);
        if (r !== "") out.push({ name: "= " + r, detail: "Intro copia el resultado", svg: "calculator", group: "Cuenta", run: () => root.copy(r) });
        const match = e => (e.name + " " + (e.genericName ?? "") + " " + (e.keywords ?? []).join(" ")).toLowerCase().includes(q);
        for (const e of DesktopEntries.applications.values.filter(e => !e.noDisplay && match(e))
                .sort((a, b) => a.name.localeCompare(b.name)).slice(0, q ? 6 : 1000))
            out.push({ name: e.name, detail: e.genericName ?? "", svg: "",
                       src: Dock.appIcon(e.icon),
                       group: q ? "Apps" : "Todas las apps", run: () => { Dock.used(e.id); e.execute(); } });
        if (q.length >= 3) {
            const pq = root.plain(q);
            for (const st of root.settingsIndex.filter(st => {
                    const hay = root.plain(st.name + " " + st.words);
                    return pq.includes(" ") ? hay.includes(pq) : hay.split(/\s+/).some(w => w.startsWith(pq));
                }).slice(0, 2))
                out.push({ name: st.name, detail: st.detail, svg: st.svg, group: "Ajustes",
                           run: () => { Ui.settingsSection = st.key; Ui.settingsOpen = true; } });
        }
        if (q.length >= 3) {
            const pq = root.plain(q);
            for (const ac of root.actionsIndex.filter(ac => root.plain(ac.name + " " + ac.words).split(/\s+/).some(w => w.startsWith(pq))).slice(0, 2))
                out.push({ name: ac.name, detail: ac.detail(), svg: ac.svg, group: "Acciones", run: ac.run });
        }
        if (root.filesFor === qq)
            for (const l of root.files) out.push(root.fileItem(l.slice(0, 1), l.slice(2), "Archivos"));
        // el mejor, arriba y más grande: la cuenta, o lo primero cuyo nombre empieza por lo escrito
        if (q && out.length > 0) {
            const pq = root.plain(q);
            let b = out.findIndex(o => o.group === "Cuenta");
            if (b < 0) b = out.findIndex(o => root.plain(o.name).startsWith(pq));
            if (b < 0) b = 0;
            const best = Object.assign({}, out[b], { best: true });
            out = [best].concat(out.slice(0, b), out.slice(b + 1));
        }
        return out;
    }

    // primero lo que empieza por lo escrito; después, lo que está menos hondo
    function rankFiles(lines, q) {
        const pq = plain(q);
        const score = l => {
            const name = plain(l.slice(l.lastIndexOf("/") + 1));
            return (name.startsWith(pq) ? 0 : 100) + l.split("/").length;
        };
        return lines.sort((a, b) => score(a) - score(b)).slice(0, 6);
    }
    function plain(t) { return t.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, ""); }

    function copy(text) {
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", text]);
    }
    function fileIcon(type, path) {
        if (type === "d") return "folder";
        return /\.(png|jpe?g|gif|webp|svg|avif|heic)$/i.test(path) ? "image" : "document";
    }
    function fileItem(type, path, group) {
        const home = Quickshell.env("HOME");
        return { name: path.split("/").pop(), detail: path.slice(0, path.lastIndexOf("/")).replace(home, "~"), svg: fileIcon(type, path),
                 group: group, run: () => Quickshell.execDetached(["xdg-open", path]) };
    }
    // segunda línea del mejor resultado: de qué es y su detalle («Ajustes · resolución, escala…»)
    function bestNote(r) {
        const kind = ({ "Apps": "App", "Ajustes": "Ajustes", "Acciones": "Acción", "Archivos": "Archivo" })[r.group] || "";
        let d = r.detail || "";
        if (d && (r.group === "Ajustes" || r.group === "Acciones") && !d.startsWith("Wi-Fi")) d = d.charAt(0).toLowerCase() + d.slice(1);
        return [kind, d].filter(x => x).join(" · ");
    }

    // ── reciente ────────────────────────────────────────────
    // Lo último que se abrió (la lista que llevan las apps, recently-used.xbel) y, detrás, lo último que
    // cambió en Documentos, Imágenes, Descargas y el Escritorio. Se mira cada vez que se abre el lanzador.
    property var recent: []
    Process {
        id: recentFind
        command: ["sh", "-c", "f=\"${XDG_DATA_HOME:-$HOME/.local/share}/recently-used.xbel\"; "
            + "[ -r \"$f\" ] && grep -o '<bookmark href=\"file://[^\"]*\"[^>]*modified=\"[^\"]*\"' \"$f\" "
            + "| sed -E 's/.*href=\"file:\\/\\/([^\"]*)\".*modified=\"([^\"]*)\".*/\\2\\t\\1/' | sort -r | head -n 12 | cut -f2 | sed 's/^/X\\t/'; "
            + "for d in DOCUMENTS PICTURES DOWNLOAD DESKTOP; do xdg-user-dir $d 2>/dev/null; done | grep -vxF \"$HOME\" | sort -u | while IFS= read -r d; do "
            + "find \"$d\" -maxdepth 2 -type f -not -name '.*' -printf '%T@\\t%p\\n' 2>/dev/null; done | sort -rn | head -n 6 | cut -f2 | sed 's/^/F\\t/'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = [];
                for (const l of text.split("\n")) {
                    if (l.length < 3) continue;
                    let p = l.slice(2);
                    if (l[0] === "X") { try { p = decodeURIComponent(p.replace(/&amp;/g, "&").replace(/&apos;/g, "'").replace(/&quot;/g, "\"")); } catch (e) { continue; } }
                    if (paths.indexOf(p) < 0) paths.push(p);
                }
                recentCheck.command = ["sh", "-c", "for f; do [ -f \"$f\" ] && printf '%s\\n' \"$f\"; done", "sh"].concat(paths);
                recentCheck.running = true;
            }
        }
    }
    Process {       // de la lista de las apps pueden quedar archivos que ya no existen
        id: recentCheck
        stdout: StdioCollector { onStreamFinished: root.recent = text.split("\n").filter(l => l.length > 0).slice(0, 6) }
    }

    // ── portapapeles fijado ──
    // Lo fijado se guarda aparte (~/.local/share/blakzen/portapapeles: un archivo por elemento, con su
    // contenido tal cual, y fijados.json con el orden y el texto que se enseña), así no se va con los
    // 200 últimos de cliphist, ni al borrar el historial, y sigue ahí después de reiniciar.
    readonly property string pinDir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/blakzen/portapapeles"
    property var pins: []                 // [{ id, label }], el último fijado primero
    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", pinDir])
    FileView {
        id: pinFile
        path: root.pinDir + "/fijados.json"
        printErrors: false
        onLoaded: { try { root.pins = JSON.parse(text()) || []; } catch (e) { root.pins = []; } }
    }
    function savePins() { pinFile.setText(JSON.stringify(pins)); }
    function isPinned(label) { return pins.some(p => p.label === label); }
    Process {
        id: pinWrite
        property var entry: null
        onExited: code => {
            if (code === 0 && entry) { root.pins = [entry].concat(root.pins); root.savePins(); }
            entry = null;
        }
    }
    function pin(line) {
        const label = clipLabel(line);
        if (pinWrite.running || isPinned(label)) return;
        const id = String(Date.now());
        pinWrite.entry = { id: id, label: label };
        pinWrite.command = ["sh", "-c", "mkdir -p \"$2\" && printf '%s' \"$1\" | cliphist decode > \"$2/$3\"", "sh", line, pinDir, id];
        pinWrite.running = true;
    }
    function unpin(id) {
        Quickshell.execDetached(["rm", "-f", "--", pinDir + "/" + id]);
        pins = pins.filter(p => p.id !== id);
        savePins();
    }

    function clipLabel(line) {
        const t = line.slice(line.indexOf("\t") + 1);
        const img = t.match(/^\[\[ binary data .*? (\w+) (\d+)x(\d+) \]\]$/);
        return img ? "Imagen " + img[1].toUpperCase() + " · " + img[2] + "×" + img[3] : t;
    }

    // lo copiado que encaja con la búsqueda, y los emojis (el buscador y el menú de inicio)
    function refreshClips() { clipList.running = true; }
    function wipeClips() { Quickshell.execDetached(["cliphist", "wipe"]); clips = []; }
    function clipItems(qq) {
        const q = qq.toLowerCase(), out = [];
        // primero lo fijado y después lo último copiado (sin repetir lo que ya está fijado)
        const pinned = pins.length > 0;
        for (const p of pins) {
            if (q && !p.label.toLowerCase().includes(q)) continue;
            const file = pinDir + "/" + p.id;
            out.push({ name: p.label.replace(/\s+/g, " ").slice(0, 160), detail: "", svg: p.label.startsWith("Imagen ") ? "image" : "clipboard",
                       group: "Fijado", pinned: true, togglePin: () => root.unpin(p.id),
                       run: () => Quickshell.execDetached(["sh", "-c", "wl-copy < \"$1\"", "sh", file]) });
        }
        let n = 0;
        for (const l of clips) {
            const label = clipLabel(l);
            if (q && !label.toLowerCase().includes(q)) continue;
            if (pinned && isPinned(label)) continue;
            out.push({ name: label.replace(/\s+/g, " ").slice(0, 160), detail: "", svg: label.startsWith("Imagen ") ? "image" : "clipboard",
                       group: pinned ? "Recientes" : "", pinned: false, togglePin: () => root.pin(l),
                       run: () => Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "sh", l]) });
            if (++n >= 9) break;
        }
        return out;
    }
    function emojiItems(qq) {
        const q = qq.toLowerCase();
        return (q ? emojis.filter(e => e[1].toLowerCase().includes(q) || e[2].toLowerCase().includes(q)) : emojis).slice(0, 80);
    }

    // tecla dibujada del pie y del mejor resultado
    component KeyChip: Rectangle {
        property alias text: chipText.text
        property color ink: Theme.dim
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: chipText.implicitWidth + 12; height: chipText.implicitHeight + 2
        radius: 6; color: "transparent"
        border { width: 1; color: Theme.alpha(Theme.text, Theme.contrast ? 0.6 : Theme.light ? 0.2 : 0.14) }
        Text { id: chipText; anchors.centerIn: parent; color: parent.ink; font { family: Theme.ui; pixelSize: Theme.px(11); weight: Font.Medium } }
    }
    // placa neutra con el icono de un resultado: de trazo (item.svg, teñido) o el de la app (item.src)
    component Plate: Rectangle {
        id: plate
        property var item
        property int glyph: 16        // lado del icono de trazo
        property int picture: 20      // lado del icono de una app
        color: Theme.alpha(Theme.text, Theme.light ? 0.06 : 0.07)
        Item {
            anchors.centerIn: parent
            visible: !!plate.item && !!plate.item.svg
            width: plate.glyph; height: plate.glyph
            Image {
                anchors.fill: parent
                source: plate.item && plate.item.svg ? Qt.resolvedUrl("icons/" + plate.item.svg + ".svg") : ""
                sourceSize { width: plate.glyph * 2; height: plate.glyph * 2 }
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
            }
        }
        IconImage {
            anchors.centerIn: parent
            visible: !!plate.item && !plate.item.svg
            implicitSize: plate.picture
            source: plate.item && !plate.item.svg ? (plate.item.src || "") : ""
        }
    }
    component SectionLabel: Text {
        leftPadding: 20; topPadding: 10; bottomPadding: 6
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }

    PanelWindow {
        id: win
        visible: Ui.launcherOpen && root.view === "buscador"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "blakzen-launcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        // con cristal, sin velo ni sombra: contarían como superficie y se desenfocaría toda la pantalla
        color: Theme.glass ? "transparent" : Theme.veil

        property int selected: 0
        readonly property string q: input.text.trim()
        // al abrir (sin escribir nada): sugeridas y reciente
        readonly property bool home: root.mode === "apps" && q === "" && !root.allApps
        readonly property int tiles: home ? Dock.suggested.length : 0

        // lector de pantalla: el foco se queda en la búsqueda, así que se anuncia lo elegido
        // (con una pausa al escribir, para no leer cada letra)
        readonly property string spoken: {
            if (root.mode === "emoji") {
                const e = emojiResults[selected];
                return e ? e[1] : (q ? "Ningún emoji" : "");
            }
            const r = results[selected];
            if (!r) return q ? "Sin resultados" : "";
            return r.name.replace(/^= /, "igual a ") + (r.detail ? ", " + r.detail : "") + ", " + (selected + 1) + " de " + results.length;
        }
        onSpokenChanged: if (visible && A11y.reader) sayLater.restart()
        Timer { id: sayLater; interval: 350; onTriggered: if (win.spoken) input.Accessible.announce(win.spoken) }
        readonly property int cols: 10

        // lo que se ve en Apps y Portapapeles: { name, detail, svg | src, group, label, best, run }
        readonly property var results: {
            const q = win.q.toLowerCase();
            let out = [];
            if (root.mode === "apps" && win.home) {
                for (const id of Dock.suggested)
                    out.push({ name: Dock.name(id), detail: "", svg: "", src: Dock.themeIcon(id),
                               group: "Sugeridas", run: () => Dock.launch(id) });
                for (const p of root.recent.slice(0, 3)) out.push(root.fileItem("f", p, "Reciente"));
            } else if (root.mode === "apps") {
                out = root.searchApps(win.q);
            } else if (root.mode === "clip") {
                out = root.clipItems(win.q);
            }
            // rótulo de cada grupo, sobre su primera fila
            for (let i = 0; i < out.length; i++)
                out[i].label = out[i].best ? "Mejor resultado" : (i === 0 || out[i - 1].best || out[i - 1].group !== out[i].group) ? out[i].group : "";
            return out;
        }
        readonly property var emojiResults: root.mode === "emoji" ? root.emojiItems(win.q) : []
        readonly property int count: root.mode === "emoji" ? emojiResults.length : results.length

        function activate() {
            if (root.mode === "emoji") {
                const e = emojiResults[Math.min(selected, emojiResults.length - 1)];
                if (e) root.copy(e[0]);
            } else if (results.length > 0) {
                results[Math.min(selected, results.length - 1)].run();
            }
            Ui.launcherOpen = false;
        }
        function move(d) { if (count > 0) selected = (selected + d + count) % count; }
        // arriba y abajo: en la vista de inicio, las sugeridas son una fila y debajo va la lista
        function down() {
            if (root.mode === "emoji") move(cols);
            else if (home && selected < tiles) { if (count > tiles) selected = tiles; }
            else move(1);
        }
        function up() {
            if (root.mode === "emoji") move(-cols);
            else if (home && selected < tiles) { if (count > tiles) selected = count - 1; }
            else if (home && selected === tiles) selected = 0;
            else move(-1);
        }
        function nextMode() {
            const order = ["apps", "clip", "emoji"];
            root.mode = order[(order.indexOf(root.mode) + 1) % order.length];
        }
        readonly property string nextName: root.mode === "apps" ? "Portapapeles" : root.mode === "clip" ? "Emojis" : "Apps"

        onVisibleChanged: if (visible) {
            input.text = ""; selected = 0; root.allApps = false; wipe.ask = false; powerSheet.visible = false; input.forceActiveFocus();
            if (root.mode === "clip") clipList.running = true;
            recentFind.running = true;
        }
        Connections {
            target: root
            function onModeChanged() {
                win.selected = 0; input.text = ""; root.allApps = false; wipe.ask = false; if (root.mode === "clip") clipList.running = true;
                if (A11y.reader) input.Accessible.announce(root.mode === "clip" ? "Portapapeles" : root.mode === "emoji" ? "Emojis" : "Apps");
            }
            function onAllAppsChanged() { win.selected = 0; }
        }

        MouseArea { anchors.fill: parent; onClicked: Ui.launcherOpen = false }

        RectangularShadow {
            visible: !Theme.glass
            anchors.fill: card
            offset.y: 24
            radius: card.radius; blur: 60; spread: 0
            color: Qt.rgba(0, 0, 0, Theme.light ? 0.22 : 0.5)
        }
        GlassLift { anchors.fill: card; radius: card.radius }
        Glass {
            id: card
            width: Math.min(660, parent.width - 32)
            height: column.implicitHeight
            x: (parent.width - width) / 2
            y: parent.height * 0.18
            radius: 18
            MouseArea { anchors.fill: parent }

            Column {
                id: column
                width: parent.width

                // búsqueda y modos
                Item {
                    width: parent.width
                    height: 60
                    Item {
                        id: lens
                        anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                        width: 20; height: 20
                        Image {
                            anchors.fill: parent
                            source: Qt.resolvedUrl("icons/search.svg")
                            sourceSize { width: 40; height: 40 }
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                        }
                    }
                    TextInput {
                        id: input
                        anchors { left: lens.right; leftMargin: 12; right: modes.left; rightMargin: 12; top: parent.top; bottom: parent.bottom }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.accent, 0.4)
                        font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.Medium }
                        clip: true
                        Accessible.name: root.mode === "clip" ? "Buscar en lo copiado" : root.mode === "emoji" ? "Buscar emojis" : "Buscar apps, archivos y ajustes, o hacer cuentas"
                        Accessible.description: "Flechas para elegir, Intro para abrir, Tab para cambiar entre Apps, Portapapeles y Emojis"
                        onTextChanged: { win.selected = 0; fileLater.restart(); }
                        Keys.onEscapePressed: { if (powerSheet.visible) powerSheet.close(); else Ui.launcherOpen = false; }
                        Keys.onReturnPressed: win.activate()
                        Keys.onEnterPressed: win.activate()
                        Keys.onTabPressed: win.nextMode()
                        Keys.onDownPressed: win.down()
                        Keys.onUpPressed: win.up()
                        Keys.onPressed: event => {
                            // en la fila de sugeridas y entre los emojis, también a izquierda y derecha
                            const grid = root.mode === "emoji" || win.home && win.selected < win.tiles;
                            if (grid && event.key === Qt.Key_Right && cursorPosition === text.length) {
                                if (root.mode === "emoji") win.move(1); else win.selected = (win.selected + 1) % win.tiles;
                                event.accepted = true;
                            } else if (grid && event.key === Qt.Key_Left && cursorPosition === 0) {
                                if (root.mode === "emoji") win.move(-1); else win.selected = (win.selected - 1 + win.tiles) % win.tiles;
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Backspace && text.length === 0 && root.allApps) {
                                root.allApps = false; event.accepted = true;
                            } else if (root.mode === "clip" && event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) {
                                const r = win.results[Math.min(win.selected, win.results.length - 1)];
                                if (r && r.togglePin) r.togglePin();
                                event.accepted = true;
                            }
                        }
                    }
                    Text {
                        anchors { fill: input }
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text.length === 0
                        elide: Text.ElideRight
                        text: root.mode === "clip" ? "Buscar en lo copiado…" : root.mode === "emoji" ? "Buscar emojis…" : "Buscar apps, archivos y ajustes…"
                        color: Theme.dim
                        font: input.font
                    }
                    Row {
                        id: modes
                        anchors { right: powerBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Repeater {
                            model: [{ key: "apps", name: "Apps" }, { key: "clip", name: "Portapapeles" }, { key: "emoji", name: "Emojis" }]
                            Rectangle {
                                required property var modelData
                                readonly property bool on: root.mode === modelData.key
                                width: tabText.implicitWidth + 20; height: 26; radius: 8
                                color: on ? Theme.alpha(Theme.accent, 0.14) : tabArea.containsMouse ? Theme.hover : "transparent"
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.name + (on ? ", elegido" : "")
                                Accessible.onPressAction: root.mode = modelData.key
                                Text { id: tabText; anchors.centerIn: parent; text: modelData.name; color: parent.on ? Theme.accent : Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium } }
                                MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.mode = modelData.key; input.forceActiveFocus(); } }
                            }
                        }
                    }
                    // bloquear, suspender, reiniciar, apagar…
                    Rectangle {
                        id: powerBtn
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        width: 34; height: 34; radius: 10
                        color: powerSheet.visible || powerArea.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: "Apagar, reiniciar o suspender"
                        Accessible.onPressAction: powerSheet.openAt(powerBtn)
                        Item {
                            anchors.centerIn: parent
                            width: 18; height: 18
                            Image {
                                anchors.fill: parent
                                source: Qt.resolvedUrl("icons/power.svg")
                                sourceSize { width: 36; height: 36 }
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: powerArea.containsMouse ? Theme.text : Theme.dim }
                            }
                        }
                        MouseArea { id: powerArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: powerSheet.openAt(powerBtn) }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.line }

                // al abrir: lo que más se usa y lo último
                Column {
                    visible: win.home
                    width: column.width
                    SectionLabel { text: "Sugeridas"; topPadding: 14; bottomPadding: 8 }
                    Row {
                        x: 14
                        Repeater {
                            model: win.home ? win.results.slice(0, win.tiles) : []
                            Rectangle {
                                id: tile
                                required property var modelData
                                required property int index
                                width: (column.width - 28) / 6; height: 102; radius: 12
                                color: index === win.selected ? Theme.alpha(Theme.accent, 0.12) : "transparent"
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Plate {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 52; height: 52; radius: 14
                                        item: tile.modelData; glyph: 26; picture: 36
                                    }
                                    Text {
                                        width: tile.width - 8
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: tile.modelData.name
                                        color: Theme.text
                                        font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPositionChanged: win.selected = tile.index
                                    onClicked: { win.selected = tile.index; win.activate(); }
                                }
                            }
                        }
                    }
                    SectionLabel { visible: win.count > win.tiles; text: "Reciente" }
                    Repeater {
                        model: win.home ? win.results.slice(win.tiles) : []
                        ResultRow {
                            required property var modelData
                            required property int index
                            item: modelData; at: win.tiles + index
                        }
                    }
                }

                // Apps (al escribir, o todas) y Portapapeles: la lista se desplaza y sigue a la selección del teclado
                Item {
                    width: column.width
                    height: resultList.height
                    visible: root.mode !== "emoji" && !win.home
                    ListView {
                        id: resultList
                        width: column.width
                        height: Math.min(contentHeight, 404)
                        clip: true
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.mode === "emoji" || win.home ? [] : win.results
                        Connections {
                            target: win
                            function onSelectedChanged() { resultList.positionViewAtIndex(win.selected, ListView.Contain) }
                        }
                        onModelChanged: positionViewAtBeginning()
                        delegate: Column {
                            id: entry
                            required property var modelData
                            required property int index
                            width: column.width
                            SectionLabel { visible: entry.modelData.label !== ""; text: entry.modelData.label; topPadding: entry.modelData.best ? 12 : entry.index === 0 ? 12 : 10 }
                            Item { visible: entry.index === 0 && entry.modelData.label === ""; width: 1; height: 8 }
                            ResultRow { item: entry.modelData; at: entry.index }
                        }
                    }

                    // barra de desplazamiento fina, solo si hay más de lo que cabe
                    Rectangle {
                        visible: resultList.interactive
                        x: parent.width - 6
                        width: 3; radius: 1.5
                        color: Theme.alpha(Theme.text, 0.25)
                        y: resultList.visibleArea.yPosition * resultList.height
                        height: resultList.visibleArea.heightRatio * resultList.height
                    }
                }
                // Emojis
                Item { visible: root.mode === "emoji"; width: 1; height: 8 }
                Grid {
                    visible: root.mode === "emoji"
                    x: 14
                    columns: win.cols
                    Repeater {
                        model: win.emojiResults
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: (column.width - 28) / win.cols; height: 52; radius: 10
                            color: index === win.selected ? Theme.alpha(Theme.accent, 0.14) : "transparent"
                            Text { anchors.centerIn: parent; text: parent.modelData[0]; font { family: "Noto Color Emoji"; pixelSize: Theme.px(28) } }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onPositionChanged: win.selected = parent.index
                                onClicked: { win.selected = parent.index; win.activate(); }
                            }
                        }
                    }
                }

                Text {
                    visible: win.count === 0
                    width: parent.width
                    height: 56
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: root.mode === "clip" && root.clips.length === 0 && root.pins.length === 0 ? "Aún no has copiado nada" : "Sin resultados"
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(15) }
                }

                Item { width: 1; height: 8 }
                Rectangle { width: parent.width; height: 1; color: Theme.line }

                // pie: las teclas y, a la derecha, lo propio de cada modo
                Item {
                    width: parent.width; height: 40
                    Row {
                        anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        KeyChip { text: "Intro" }
                        FootText { text: root.mode === "apps" ? "Abrir" : "Copiar (se pega con Ctrl + V)" }
                        Item { width: 2; height: 1 }
                        KeyChip { text: win.home ? "Tab" : "↑ ↓" }
                        FootText { text: win.home ? win.nextName : "Elegir" }
                        Item { visible: !win.home && win.q === ""; width: 2; height: 1 }
                        KeyChip { visible: !win.home && win.q === ""; text: "Tab" }
                        FootText { visible: !win.home && win.q === ""; text: win.nextName }
                        Item { visible: root.mode === "clip" && win.count > 0; width: 2; height: 1 }
                        KeyChip { visible: root.mode === "clip" && win.count > 0; text: "Ctrl + P" }
                        FootText { visible: root.mode === "clip" && win.count > 0; text: "Fijar" }
                        Item { width: 2; height: 1 }
                        KeyChip { text: "Esc" }
                        FootText { text: "Cerrar" }
                    }
                    // Apps: de las sugeridas a la lista entera, y vuelta
                    Item {
                        visible: root.mode === "apps" && win.q === ""
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        width: allRow.implicitWidth; height: 28
                        Accessible.role: Accessible.Button
                        Accessible.name: root.allApps ? "Volver a las sugeridas" : "Todas las apps"
                        Accessible.onPressAction: root.allApps = !root.allApps
                        Row {
                            id: allRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            layoutDirection: root.allApps ? Qt.RightToLeft : Qt.LeftToRight
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.allApps ? "Sugeridas" : "Todas las apps"
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium; underline: allArea.containsMouse }
                            }
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14
                                rotation: root.allApps ? 180 : 0
                                Image {
                                    anchors.fill: parent
                                    source: Qt.resolvedUrl("icons/chevron.svg")
                                    sourceSize { width: 28; height: 28 }
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                                }
                            }
                        }
                        MouseArea { id: allArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { root.allApps = !root.allApps; input.forceActiveFocus(); } }
                    }
                    // Emojis: el nombre del elegido
                    FootText {
                        visible: root.mode === "emoji" && !!win.emojiResults[win.selected]
                        anchors { right: parent.right; rightMargin: 16 }
                        text: win.emojiResults[win.selected] ? win.emojiResults[win.selected][1] : ""
                    }
                    // Portapapeles: borrar el historial, con un segundo clic para confirmar
                    Text {
                        id: wipe
                        property bool ask: false
                        visible: root.mode === "clip" && root.clips.length > 0
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        text: ask ? (root.pins.length ? "¿Borrar lo copiado (lo fijado se queda)? Pulsa otra vez" : "¿Borrar todo lo copiado? Pulsa otra vez") : "Borrar historial"
                        color: ask || wipeArea.containsMouse ? Theme.text : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12); weight: ask ? Font.DemiBold : Font.Normal; underline: wipeArea.containsMouse }
                        Accessible.role: Accessible.Button
                        Accessible.name: text
                        Timer { interval: 4000; running: wipe.ask; onTriggered: wipe.ask = false }
                        MouseArea { id: wipeArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                input.forceActiveFocus();
                                if (!wipe.ask) { wipe.ask = true; return; }
                                wipe.ask = false; root.wipeClips();
                            } }
                    }
                }
            }
        }
        PowerSheet { id: powerSheet; onClosed: input.forceActiveFocus() }
    }

    component FootText: Text {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12) }
    }

    // fila de resultado: placa con icono, nombre y detalle a la derecha; el mejor resultado, más alto y
    // con el detalle debajo. La elegida va con fondo teñido, sin contorno
    component ResultRow: Item {
        id: row
        property var item
        property int at: 0
        readonly property bool best: !!item && !!item.best
        readonly property bool chosen: at === win.selected
        width: column.width
        height: best ? 64 : 44
        Rectangle {
            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
            radius: row.best ? 12 : 10
            color: row.chosen ? Theme.alpha(Theme.accent, row.best ? 0.12 : 0.13) : "transparent"
            Plate {
                id: icon
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                width: row.best ? 40 : 28; height: width; radius: row.best ? 11 : 8
                item: row.item; glyph: row.best ? 22 : 16; picture: row.best ? 30 : 22
            }
            // el mejor: nombre y, debajo, de qué es
            Column {
                visible: row.best
                anchors { left: icon.right; leftMargin: 14; right: enter.visible ? enter.left : parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 1
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: row.item ? row.item.name : ""
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold }
                }
                Text {
                    width: parent.width; elide: Text.ElideMiddle
                    text: row.item ? root.bestNote(row.item) : ""
                    color: Theme.contrast ? Theme.dim : Theme.alpha(Theme.text, 0.74)
                    font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                }
            }
            KeyChip {
                id: enter
                visible: row.best && row.chosen
                anchors { right: parent.right; rightMargin: 14 }
                text: "Intro"
                ink: Theme.contrast ? Theme.dim : Theme.alpha(Theme.text, 0.74)
            }
            Text {
                id: rowName
                visible: !row.best
                anchors { left: icon.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, parent.width - 12 - 28 - 12 - 12 - Math.min(rowDetail.implicitWidth, parent.width * 0.45) - 12 - (pinBtn.visible ? 32 : 0))
                elide: Text.ElideRight
                text: row.item ? row.item.name : ""
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(14.5); weight: Font.Medium }
            }
            // portapapeles: chincheta para fijar o soltar (siempre a la vista en lo fijado; en lo demás,
            // en la fila elegida o con el ratón encima)
            Rectangle {
                id: pinBtn
                readonly property bool can: !!row.item && !!row.item.togglePin
                visible: can && (row.item.pinned || row.chosen || rowArea.containsMouse || pinArea.containsMouse)
                z: 3                      // encima del área de la fila, que copia al hacer clic
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                width: can ? 28 : 0; height: 28; radius: 8
                color: pinArea.containsMouse ? Theme.hover : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: row.item && row.item.pinned ? "Soltar" : "Fijar"
                Accessible.onPressAction: row.item.togglePin()
                Image {
                    anchors.centerIn: parent
                    source: Qt.resolvedUrl("icons/pin.svg")
                    sourceSize { width: 32; height: 32 }
                    width: 16; height: 16
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: row.item && row.item.pinned ? Theme.accent : Theme.dim }
                }
                MouseArea { id: pinArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { row.item.togglePin(); input.forceActiveFocus(); } }
            }
            Text {
                id: rowDetail
                visible: !row.best
                anchors { right: pinBtn.visible ? pinBtn.left : parent.right; rightMargin: pinBtn.visible ? 4 : 12; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, parent.width * 0.45)
                elide: Text.ElideLeft
                horizontalAlignment: Text.AlignRight
                text: row.item ? row.item.detail : ""
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12.5) }
            }
            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                // solo al mover el ratón: que el puntero esté encima al abrir no cambia la selección
                onPositionChanged: win.selected = row.at
                onClicked: { win.selected = row.at; win.activate(); }
            }
        }
    }
}
