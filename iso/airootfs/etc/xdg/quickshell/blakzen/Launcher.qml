import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick

// Lanzador: escribe para filtrar, Intro abre, Esc cierra, Tab cambia de modo.
//  · Apps: apps, cuentas («2*(3+4)», «15 % de 80» no; «80*15%» sí) y archivos de la carpeta personal.
//  · Portapapeles (Super + Mayús + V): lo último copiado (cliphist); Intro lo vuelve a copiar.
//  · Emojis (Super + .): búsqueda en español; Intro lo copia.
Scope {
    id: root

    property string mode: "apps"
    function show(m) { mode = m; Ui.launcherOpen = true; }

    IpcHandler {
        target: "launcher"
        function toggle(): void { if (Ui.launcherOpen) Ui.launcherOpen = false; else root.show("apps") }
        function clipboard(): void { root.show("clip") }
        function emoji(): void { root.show("emoji") }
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
        onTriggered: {
            const q = input.text.trim();
            if (root.mode !== "apps" || q.length < 2 || /[\/*?\[\]]/.test(q)) { root.files = []; root.filesFor = q; return; }
            fileFind.q = q;
            fileFind.running = true;
        }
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
        { key: "cuenta", name: "Cuenta", words: "cuenta usuario contraseña nombre foto" },
        { key: "red", name: "Red", words: "red wifi wi-fi internet cable ethernet vpn conexión" },
        { key: "bluetooth", name: "Bluetooth", words: "bluetooth auriculares altavoz ratón teclado mando" },
        { key: "impresoras", name: "Impresoras", words: "impresora impresoras imprimir impresión" },
        { key: "accesibilidad", name: "Accesibilidad", words: "accesibilidad texto letra grande tamaño contraste animaciones movimiento lupa zoom ampliar aumentar lector pantalla voz orca ciego visión" },
        { key: "copias", name: "Copias", words: "copias copia seguridad backup restaurar recuperar disco externo time machine" },
        { key: "pantalla", name: "Pantalla", words: "pantalla monitor resolución brillo escala tamaño luz nocturna" },
        { key: "sonido", name: "Sonido", words: "sonido volumen altavoces micrófono audio" },
        { key: "notificaciones", name: "Notificaciones", words: "notificaciones avisos no molestar" },
        { key: "energia", name: "Energía", words: "energía batería suspender hibernar ahorro rendimiento" },
        { key: "apariencia", name: "Apariencia", words: "apariencia fondo fondos tema oscuro claro color acento" },
        { key: "actualizaciones", name: "Actualizaciones", words: "actualizaciones actualizar update windows update parches versión firmware bios" },
        { key: "dispositivos", name: "Dispositivos", words: "dispositivos controladores drivers nvidia gráfica tarjeta broadcom wifi firmware hardware huella impresora hp" },
        { key: "panel", name: "Panel rápido", words: "panel rápido casillas barras brillo volumen micrófono ordenar personalizar quitar añadir" },
        { key: "ventanas", name: "Ventanas", words: "ventanas mosaico" },
        { key: "teclado", name: "Teclado y ratón", words: "teclado ratón touchpad distribución idioma del teclado atajos" },
        { key: "fecha", name: "Idioma y hora", words: "idioma hora fecha zona horaria reloj" },
        { key: "apps", name: "Apps por defecto", words: "apps aplicaciones predeterminadas por defecto navegador correo" },
        { key: "acerca", name: "Sistema", words: "sistema actualizar actualizaciones copias informe errores acerca versión" }
    ]
    // acciones del sistema que se encuentran escribiendo
    readonly property var actionsIndex: [
        { name: "Grabar la pantalla", words: "grabar grabación vídeo video captura pantalla", icon: "video-x-generic",
          detail: () => Recorder.recording ? "Parar la grabación" : "Un clic, la pantalla; arrastrar, un área",
          run: () => Recorder.recording ? Recorder.stop() : Recorder.toggle() },
        { name: "Luz nocturna", words: "luz nocturna noche cálida calidez ojos", icon: "blakzen-settings",
          detail: () => NightLight.enabled ? "Apagar" : "Encender",
          run: () => NightLight.setEnabled(!NightLight.enabled) }
    ]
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
        const ext = (path.split(".").pop() || "").toLowerCase();
        if (/^(png|jpe?g|gif|webp|svg|avif|heic)$/.test(ext)) return "image-x-generic";
        if (/^(mp4|mkv|webm|mov|avi)$/.test(ext)) return "video-x-generic";
        if (/^(mp3|flac|ogg|wav|m4a|opus)$/.test(ext)) return "audio-x-generic";
        if (ext === "pdf") return "application-pdf";
        if (/^(zip|tar|gz|xz|7z|rar|zst)$/.test(ext)) return "package-x-generic";
        return "text-x-generic";
    }
    function clipLabel(line) {
        const t = line.slice(line.indexOf("\t") + 1);
        const img = t.match(/^\[\[ binary data .*? (\w+) (\d+)x(\d+) \]\]$/);
        return img ? "Imagen " + img[1].toUpperCase() + " · " + img[2] + "×" + img[3] : t;
    }

    PanelWindow {
        id: win
        visible: Ui.launcherOpen
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "blakzen-launcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: Theme.veil

        property int selected: 0
        readonly property string q: input.text.trim()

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

        // lo que se ve en Apps y Portapapeles: { name, detail, icon, run }
        readonly property var results: {
            const q = win.q.toLowerCase();
            const out = [];
            if (root.mode === "apps") {
                const r = root.calc(win.q);
                if (r !== "") out.push({ name: "= " + r, detail: "Intro copia el resultado", icon: "accessories-calculator", run: () => root.copy(r) });
                const match = e => (e.name + " " + (e.genericName ?? "") + " " + (e.keywords ?? []).join(" ")).toLowerCase().includes(q);
                for (const e of DesktopEntries.applications.values.filter(e => !e.noDisplay && match(e))
                        .sort((a, b) => a.name.localeCompare(b.name)).slice(0, q ? 6 : 1000))
                    out.push({ name: e.name, detail: e.genericName ?? "", icon: e.icon, run: () => e.execute() });
                if (q.length >= 3) {
                    const pq = root.plain(q);
                    for (const st of root.settingsIndex.filter(st => {
                            const hay = root.plain(st.name + " " + st.words);
                            return pq.includes(" ") ? hay.includes(pq) : hay.split(/\s+/).some(w => w.startsWith(pq));
                        }).slice(0, 2))
                        out.push({ name: st.name, detail: "Ajustes", icon: "blakzen-settings",
                                   run: () => { Ui.settingsSection = st.key; Ui.settingsOpen = true; } });
                }
                if (q.length >= 3) {
                    const pq = root.plain(q);
                    for (const ac of root.actionsIndex.filter(ac => root.plain(ac.name + " " + ac.words).split(/\s+/).some(w => w.startsWith(pq))).slice(0, 2))
                        out.push({ name: ac.name, detail: ac.detail(), icon: ac.icon, run: ac.run });
                }
                if (root.filesFor === win.q)
                    for (const l of root.files) {
                        const [type, path] = [l.slice(0, 1), l.slice(2)];
                        const home = Quickshell.env("HOME");
                        out.push({ name: path.split("/").pop(), detail: path.slice(0, path.lastIndexOf("/")).replace(home, "~"),
                                   icon: root.fileIcon(type, path), run: () => Quickshell.execDetached(["xdg-open", path]) });
                    }
            } else if (root.mode === "clip") {
                for (const l of root.clips) {
                    const label = root.clipLabel(l);
                    if (q && !label.toLowerCase().includes(q)) continue;
                    out.push({ name: label.replace(/\s+/g, " ").slice(0, 160), detail: "", icon: label.startsWith("Imagen ") ? "image-x-generic" : "edit-paste",
                               run: () => Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "sh", l]) });
                    if (out.length >= 9) break;
                }
            }
            return out;
        }
        readonly property var emojiResults: {
            if (root.mode !== "emoji") return [];
            const q = win.q.toLowerCase();
            const all = root.emojis;
            return (q ? all.filter(e => e[1].toLowerCase().includes(q) || e[2].toLowerCase().includes(q)) : all).slice(0, 80);
        }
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
        function nextMode() {
            const order = ["apps", "clip", "emoji"];
            root.mode = order[(order.indexOf(root.mode) + 1) % order.length];
        }

        onVisibleChanged: if (visible) { input.text = ""; selected = 0; input.forceActiveFocus(); if (root.mode === "clip") clipList.running = true; }
        Connections {
            target: root
            function onModeChanged() {
                win.selected = 0; input.text = ""; if (root.mode === "clip") clipList.running = true;
                if (A11y.reader) input.Accessible.announce(root.mode === "clip" ? "Portapapeles" : root.mode === "emoji" ? "Emojis" : "Apps");
            }
        }

        MouseArea { anchors.fill: parent; onClicked: Ui.launcherOpen = false }

        Rectangle {
            width: Math.min(640, parent.width - 32)
            height: column.implicitHeight
            x: (parent.width - width) / 2
            y: parent.height * 0.18
            radius: 16
            color: Theme.surfaceSolid
            border { width: 1; color: Theme.border }
            MouseArea { anchors.fill: parent }

            Column {
                id: column
                width: parent.width

                Item {
                    width: parent.width
                    height: 60
                    TextInput {
                        id: input
                        anchors { fill: parent; leftMargin: 22; rightMargin: 22 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.accent, 0.4)
                        font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Medium }
                        clip: true
                        Accessible.name: root.mode === "clip" ? "Buscar en lo copiado" : root.mode === "emoji" ? "Buscar emojis" : "Buscar apps y archivos, o hacer cuentas"
                        Accessible.description: "Flechas para elegir, Intro para abrir, Tab para cambiar entre Apps, Portapapeles y Emojis"
                        onTextChanged: { win.selected = 0; fileLater.restart(); }
                        Keys.onEscapePressed: Ui.launcherOpen = false
                        Keys.onReturnPressed: win.activate()
                        Keys.onEnterPressed: win.activate()
                        Keys.onTabPressed: win.nextMode()
                        Keys.onDownPressed: win.move(root.mode === "emoji" ? win.cols : 1)
                        Keys.onUpPressed: win.move(root.mode === "emoji" ? -win.cols : -1)
                        Keys.onPressed: event => {
                            if (root.mode !== "emoji") return;
                            if (event.key === Qt.Key_Right && cursorPosition === text.length) { win.move(1); event.accepted = true; }
                            else if (event.key === Qt.Key_Left && cursorPosition === 0) { win.move(-1); event.accepted = true; }
                        }
                    }
                    Text {
                        anchors { fill: input }
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text.length === 0
                        text: root.mode === "clip" ? "Buscar en lo copiado…" : root.mode === "emoji" ? "Buscar emojis…" : "Buscar apps y archivos, o hacer cuentas…"
                        color: Theme.dim
                        font: input.font
                    }
                }

                // modos
                Row {
                    x: 16; spacing: 6; bottomPadding: 10
                    Repeater {
                        model: [{ key: "apps", name: "Apps" }, { key: "clip", name: "Portapapeles" }, { key: "emoji", name: "Emojis" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: root.mode === modelData.key
                            width: tabText.implicitWidth + 22; height: 28; radius: 8
                            color: on ? Theme.alpha(Theme.accent, 0.16) : tabArea.containsMouse ? Theme.hover : "transparent"
                            Text { id: tabText; anchors.centerIn: parent; text: modelData.name; color: parent.on ? Theme.accent : Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
                            MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { root.mode = modelData.key; input.forceActiveFocus(); } }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.line }

                Item { width: 1; height: 6 }

                // Apps y Portapapeles. Sin buscar salen todas las apps: la lista se desplaza y sigue a la
                // selección del teclado
                Item {
                    width: column.width
                    height: resultList.height
                    visible: root.mode !== "emoji"
                    ListView {
                        id: resultList
                        width: column.width
                        height: Math.min(contentHeight, 48 * 8)
                        visible: root.mode !== "emoji"
                        clip: true
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.mode === "emoji" ? [] : win.results
                        Connections {
                            target: win
                            function onSelectedChanged() { resultList.positionViewAtIndex(win.selected, ListView.Contain) }
                        }
                        onModelChanged: positionViewAtBeginning()
                        delegate: Item {
                            id: row
                            required property var modelData
                            required property int index
                            width: column.width
                            height: 48
                            Rectangle {
                                anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                radius: 10
                                color: row.index === win.selected ? Theme.alpha(Theme.accent, 0.14) : "transparent"
                                IconImage {
                                    id: icon
                                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                    implicitSize: 24
                                    source: Quickshell.iconPath(row.modelData.icon, "text-x-generic")
                                }
                                Text {
                                    id: rowName
                                    anchors { left: icon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                    width: Math.min(implicitWidth, parent.width - 14 - 24 - 14 - 16 - Math.min(rowDetail.implicitWidth, parent.width * 0.4) - 16)
                                    elide: Text.ElideRight
                                    text: row.modelData.name
                                    color: Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.Medium }
                                }
                                Text {
                                    id: rowDetail
                                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                    width: Math.min(implicitWidth, parent.width * 0.4)
                                    elide: Text.ElideLeft
                                    horizontalAlignment: Text.AlignRight
                                    text: row.modelData.detail
                                    color: Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    // solo al mover el ratón: que el puntero esté encima al abrir no cambia la selección
                                    onPositionChanged: win.selected = row.index
                                    onClicked: { win.selected = row.index; win.activate(); }
                                }
                            }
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
                Grid {
                    visible: root.mode === "emoji"
                    x: 10
                    columns: win.cols
                    Repeater {
                        model: win.emojiResults
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: (column.width - 20) / win.cols; height: 52; radius: 10
                            color: index === win.selected ? Theme.alpha(Theme.accent, 0.18) : "transparent"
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
                    text: root.mode === "clip" && root.clips.length === 0 ? "Aún no has copiado nada" : "Sin resultados"
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(15) }
                }

                // pie: qué hace Intro y, en el portapapeles, borrar
                Item {
                    visible: root.mode !== "apps"
                    width: parent.width; height: 38
                    Text {
                        anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                        text: root.mode === "emoji"
                            ? (win.emojiResults[win.selected] ? win.emojiResults[win.selected][1] + "  ·  " : "") + "Intro lo copia; pégalo con Ctrl + V"
                            : "Intro lo copia; pégalo con Ctrl + V"
                        color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                    Text {
                        visible: root.mode === "clip" && root.clips.length > 0
                        anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                        text: "Borrar historial"
                        color: wipeArea.containsMouse ? Theme.text : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12); underline: wipeArea.containsMouse }
                        MouseArea { id: wipeArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { Quickshell.execDetached(["cliphist", "wipe"]); root.clips = []; input.forceActiveFocus(); } }
                    }
                }

                Item { width: 1; height: 6 }
            }
        }
    }
}
