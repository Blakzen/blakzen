import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Menú de inicio junto al botón de la barra, con el estilo elegido en Ajustes › Barra y menú:
//  · clasico: todas las apps de la A a la Z a la izquierda (una letra salta a esa parte), ancladas y
//    recientes a la derecha.
//  · columna: ancladas, recientes y, debajo, la lista entera, en cuadrícula, lista o por tipo.
//  · tipo: ancladas y la lista entera en carpetas por tipo, que se abren en el sitio.
//  · completo: todas a pantalla completa, con filtros por tipo.
// Escribir busca con el mismo motor que el buscador (Launcher.searchApps), y como en él, Tab o las pestañas
// pasan al portapapeles y a los emojis. Clic derecho en una app:
// anclarla al inicio o a la barra. Va en el proceso del menú (menu.qml), junto al buscador.
Scope {
    id: sm
    required property var launcher

    readonly property string style: launcher.startStyle
    readonly property bool full: style === "completo"
    readonly property bool shown: Ui.launcherOpen && launcher.view === "inicio" && style !== "buscador"

    // ── apps ──
    // tipos de la lista entera, por las categorías de cada app (freedesktop); la primera que encaja
    readonly property var catDefs: [
        { key: "internet", name: "Internet", fd: ["Network", "WebBrowser", "Email", "Chat", "InstantMessaging"] },
        { key: "oficina", name: "Oficina", fd: ["Office", "WordProcessor", "Spreadsheet", "Presentation", "Calendar"] },
        { key: "graficos", name: "Gráficos", fd: ["Graphics", "Photography", "2DGraphics", "3DGraphics"] },
        { key: "multimedia", name: "Multimedia", fd: ["AudioVideo", "Audio", "Video", "Player", "Recorder"] },
        { key: "juegos", name: "Juegos", fd: ["Game"] },
        { key: "desarrollo", name: "Desarrollo", fd: ["Development", "IDE"] },
        { key: "educacion", name: "Educación", fd: ["Education", "Science"] },
        { key: "sistema", name: "Sistema", fd: ["System", "Settings", "TerminalEmulator", "Monitor", "FileManager", "PackageManager"] },
        { key: "utilidades", name: "Utilidades", fd: ["Utility", "Accessories", "TextEditor", "Archiving", "Calculator"] }
    ]
    function catOf(cats) {
        for (const c of catDefs) if (c.fd.some(f => cats.indexOf(f) >= 0)) return c.key;
        return "otras";
    }
    function letterOf(name) {
        const l = launcher.plain(name.charAt(0)).toUpperCase();
        return /[A-Z]/.test(l) ? l : "#";
    }
    readonly property var apps: {
        const seen = {}, out = [];
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay || seen[e.id]) continue;
            seen[e.id] = true;
            out.push({ id: e.id, name: e.name, src: Dock.appIcon(e.icon), cat: catOf(e.categories || []), letter: letterOf(e.name) });
        }
        return out.sort((a, b) => a.name.localeCompare(b.name, "es", { sensitivity: "base" }));
    }
    readonly property var groups: {
        const out = catDefs.concat([{ key: "otras", name: "Otras" }]).map(c => ({ key: c.key, name: c.name, apps: apps.filter(a => a.cat === c.key) }));
        return out.filter(g => g.apps.length > 0);
    }
    readonly property var pinnedIds: Prefs.data.menuPinned || []
    readonly property var pinned: pinnedIds.filter(id => Dock.known[id] || Dock.entry(id))
                                           .map(id => ({ id: id, name: Dock.name(id), src: Dock.themeIcon(id) }))
    function isPinned(id) { return pinnedIds.indexOf(id) >= 0; }
    function setPinned(id, on) {
        const p = pinnedIds.filter(x => x !== id);
        if (on) p.push(id);
        Prefs.data.menuPinned = p;
    }
    function movePinned(id, d) {
        const p = pinnedIds.slice(), i = p.indexOf(id), j = i + d;
        if (i < 0 || j < 0 || j >= p.length) return;
        p.splice(i, 1); p.splice(j, 0, id);
        Prefs.data.menuPinned = p;
    }
    readonly property var recent: Prefs.data.menuRecent === false ? [] : launcher.recent.map(p => launcher.fileItem("f", p, ""))

    function launch(id) { Dock.launch(id); Ui.launcherOpen = false; }

    // ── búsqueda ──
    property string q: ""
    // apps (el estilo elegido y la búsqueda), clip (lo copiado) o emoji
    property string mode: "apps"
    readonly property bool listing: q !== "" || mode !== "apps"     // se ve una lista en vez del estilo
    readonly property int emojiCols: 10
    readonly property var results: mode === "clip" ? launcher.clipItems(q) : mode === "emoji" || q === "" ? [] : launcher.searchApps(q)
    readonly property var emojis: mode === "emoji" ? launcher.emojiItems(q) : []
    Timer { id: fileLater; interval: 220; onTriggered: if (sm.mode === "apps") sm.launcher.wantFiles(sm.q) }
    function setMode(m) {
        mode = m; input.text = ""; byKeys = m !== "apps"; sel = m === "apps" ? -1 : 0; wipeAsk = false;
        if (m === "clip") launcher.refreshClips();
        input.forceActiveFocus();
    }
    function nextMode() { const o = ["apps", "clip", "emoji"]; setMode(o[(o.indexOf(mode) + 1) % 3]); }
    property bool wipeAsk: false          // «Borrar historial» pide un segundo clic
    Timer { interval: 4000; running: sm.wipeAsk; onTriggered: sm.wipeAsk = false }

    // ── teclado ──
    // sin escribir: las flechas recorren lo que se ve (ancladas y después la lista entera); escribiendo,
    // los resultados. Lo elegido va teñido; con el ratón encima, también
    property int sel: -1
    property bool byKeys: false
    property string allView: Prefs.data.menuAllView || "cuadricula"     // en «columna»
    property string openCat: ""                                          // en «tipo»: la carpeta abierta
    property bool az: false                                              // en «tipo»: de la A a la Z
    property string filter: ""                                           // en «completo»: el tipo elegido
    readonly property var shownApps: full && filter ? apps.filter(a => a.cat === filter) : apps
    readonly property int pinCols: style === "clasico" ? 4 : style === "tipo" ? 7 : full ? 8 : 6
    readonly property int allCols: style === "clasico" ? 1 : full ? 8 : style === "columna" && allView !== "cuadricula" ? (allView === "lista" ? 1 : 6) : 6
    readonly property var navKeys: {
        if (mode === "emoji") return emojis.map((e, i) => "e:" + i);
        if (listing) return results.map((r, i) => "r:" + i);
        const out = (full && filter ? [] : pinned.map(p => "p:" + p.id));
        if (style === "tipo" && !az) {
            const g = groups.find(g => g.key === openCat);
            return out.concat(groups.map(g => "c:" + g.key)).concat(g ? g.apps.map(a => "o:" + a.id) : []);
        }
        if (style === "columna" && allView === "tipo") {
            for (const g of groups) for (const a of g.apps) out.push("a:" + a.id);
            return out;
        }
        return out.concat(shownApps.map(a => "a:" + a.id));
    }
    function stepOf(key) {
        const k = key ? key.slice(0, 2) : "";
        return k === "p:" ? pinCols : k === "c:" ? 4 : k === "r:" ? 1 : k === "e:" ? emojiCols : allCols;
    }
    function move(d) {
        if (navKeys.length === 0) return;
        byKeys = true;
        if (sel < 0) { sel = 0; return; }
        sel = Math.max(0, Math.min(navKeys.length - 1, sel + d));
    }
    function hover(key) { if (!byKeys) sel = navKeys.indexOf(key); }
    function activate() {
        const key = navKeys[Math.max(0, sel)];
        if (!key) return;
        const v = key.slice(2);
        if (key.startsWith("e:")) { const e = emojis[+v]; if (e) launcher.copy(e[0]); Ui.launcherOpen = false; }
        else if (key.startsWith("r:")) { const r = results[+v]; if (r) { r.run(); Ui.launcherOpen = false; } }
        else if (key.startsWith("c:")) openCat = openCat === v ? "" : v;
        else launch(v);
    }
    // lo elegido con el teclado se queda a la vista dentro de lo que se desplaza (el Flickable que lo lleva)
    property Flickable flick: null        // el del estilo, para «Al abrir, empezar en»
    function reveal(item) {
        let f = item ? item.parent : null;
        while (f && (f.contentItem === undefined || f.contentY === undefined)) f = f.parent;
        if (!f) return;
        const p = item.mapToItem(f.contentItem, 0, 0);
        if (p.y < f.contentY) f.contentY = Math.max(0, p.y - 8);
        else if (p.y + item.height > f.contentY + f.height) f.contentY = Math.min(f.contentHeight - f.height, p.y + item.height - f.height + 8);
    }

    onShownChanged: if (shown) {
        mode = "apps"; powerSheet.visible = false; input.text = ""; sel = -1; byKeys = false; openCat = ""; az = false; filter = ""; ctx.visible = false;
        input.forceActiveFocus();
        startLater.restart();
    }
    // «Al abrir, empezar en: Todas las apps»
    Timer {
        id: startLater; interval: 40
        onTriggered: if (sm.flick) sm.flick.contentY = Prefs.data.menuStart === "todas" && sm.allAnchor ? Math.max(0, Math.min(sm.flick.contentHeight - sm.flick.height, sm.allAnchor.mapToItem(sm.flick.contentItem, 0, 0).y - 4)) : 0
    }
    property Item allAnchor: null

    // ── piezas ──
    component Glyph: Item {
        id: glyph
        property string name
        property color tint: Theme.text
        property int size: 16
        width: size; height: size
        Image {
            anchors.fill: parent
            source: parent.name ? Qt.resolvedUrl("icons/" + parent.name + ".svg") : ""
            sourceSize { width: parent.size * 2; height: parent.size * 2 }
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: glyph.tint }
        }
    }
    component Heading: Item {
        property alias text: headText.text
        default property alias extra: rightSide.data
        width: parent ? parent.width : 100
        height: 32
        Text {
            id: headText
            anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
            color: Theme.dim
            font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
        }
        Row { id: rightSide; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 4 }
    }
    // enlace pequeño de la derecha de un rótulo («Ver de la A a la Z»)
    component SmallLink: Rectangle {
        property alias text: linkText.text
        signal clicked()
        width: linkText.implicitWidth + 16; height: 26; radius: 8
        color: linkArea.containsMouse ? Theme.hover : Theme.alpha(Theme.text, 0.05)
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Text { id: linkText; anchors.centerIn: parent; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium } }
        MouseArea { id: linkArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { parent.clicked(); input.forceActiveFocus(); } }
    }
    // una app en cuadrícula: icono y nombre debajo
    component Tile: Rectangle {
        id: tile
        property var app
        property string key
        property int icon: 40
        readonly property bool chosen: sm.navKeys[sm.sel] === key
        height: icon + 46
        radius: 12
        color: chosen ? Theme.alpha(Theme.accent, 0.13) : tileArea.containsMouse ? Theme.hover : "transparent"
        onChosenChanged: if (chosen && sm.byKeys) sm.reveal(tile)
        Accessible.role: Accessible.Button
        Accessible.name: app ? app.name : ""
        Accessible.onPressAction: sm.launch(app.id)
        Column {
            anchors.centerIn: parent
            spacing: 7
            IconImage { anchors.horizontalCenter: parent.horizontalCenter; implicitSize: tile.icon; source: tile.app ? tile.app.src : "" }
            Text {
                width: tile.width - 8
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.app ? tile.app.name : ""
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(12.5) }
            }
        }
        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: { sm.byKeys = false; sm.hover(tile.key); }
            onClicked: mouse => { if (mouse.button === Qt.RightButton) ctx.openFor(tile.app.id, tile, mouse.x, mouse.y); else sm.launch(tile.app.id); }
        }
    }
    // una app en lista: icono pequeño y nombre
    component AppRow: Rectangle {
        id: arow
        property var app
        property string key
        readonly property bool chosen: sm.navKeys[sm.sel] === key
        height: 40
        radius: 9
        color: chosen ? Theme.alpha(Theme.accent, 0.13) : rowArea.containsMouse ? Theme.hover : "transparent"
        onChosenChanged: if (chosen && sm.byKeys) sm.reveal(arow)
        Accessible.role: Accessible.Button
        Accessible.name: app ? app.name : ""
        Accessible.onPressAction: sm.launch(app.id)
        IconImage { id: rowIcon; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } implicitSize: 26; source: arow.app ? arow.app.src : "" }
        Text {
            anchors { left: rowIcon.right; leftMargin: 12; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            text: arow.app ? arow.app.name : ""
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(14) }
        }
        MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: { sm.byKeys = false; sm.hover(arow.key); }
            onClicked: mouse => { if (mouse.button === Qt.RightButton) ctx.openFor(arow.app.id, arow, mouse.x, mouse.y); else sm.launch(arow.app.id); }
        }
    }
    // cuadrícula de apps
    component AppGrid: Grid {
        id: grid
        property var list: []
        property string prefix: "a:"
        property int cols: 6
        property int icon: 40
        width: parent ? parent.width : 400
        columns: cols
        Repeater {
            model: grid.list
            Tile { required property var modelData; width: grid.width / grid.cols; app: modelData; key: grid.prefix + modelData.id; icon: grid.icon }
        }
    }
    // un archivo reciente
    component RecentRow: Rectangle {
        id: rr
        property var item
        height: 46; radius: 10
        color: rrArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: item ? item.name : ""
        Rectangle {
            id: rrPlate
            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
            width: 30; height: 30; radius: 8
            color: Theme.alpha(Theme.text, Theme.light ? 0.06 : 0.07)
            Glyph { anchors.centerIn: parent; name: rr.item ? rr.item.svg : ""; size: 16 }
        }
        Column {
            anchors { left: rrPlate.right; leftMargin: 12; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Text { width: parent.width; elide: Text.ElideRight; text: rr.item ? rr.item.name : ""; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
            Text { width: parent.width; elide: Text.ElideMiddle; text: rr.item ? rr.item.detail : ""; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
        }
        MouseArea { id: rrArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { rr.item.run(); Ui.launcherOpen = false; } }
    }
    component Divider: Rectangle { width: parent ? parent.width : 100; height: 1; color: Theme.line }
    // barra de desplazamiento fina de un Flickable
    component ScrollThumb: Rectangle {
        property Flickable target
        visible: target && target.contentHeight > target.height + 1
        x: target ? target.x + target.width - 5 : 0
        width: 3; radius: 1.5
        color: Theme.alpha(Theme.text, 0.25)
        y: target ? target.y + target.visibleArea.yPosition * target.height : 0
        height: target ? target.visibleArea.heightRatio * target.height : 0
    }

    // ── la ventana ──
    PanelWindow {
        id: win
        visible: sm.shown
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "blakzen-launcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        // pantalla completa: velo que desenfoca el escritorio (regla de capa blakzen-launcher)
        color: sm.full ? Theme.alpha(Theme.bg, Theme.light ? 0.82 : 0.72) : "transparent"

        MouseArea { anchors.fill: parent; onClicked: { if (ctx.visible) ctx.visible = false; else Ui.launcherOpen = false; } }

        RectangularShadow {
            visible: !sm.full && !Theme.glass      // con cristal la sombra contaría como superficie
            anchors.fill: card
            offset.y: 24
            radius: card.radius; blur: 60; spread: 0
            color: Qt.rgba(0, 0, 0, Theme.light ? 0.22 : 0.5)
        }
        GlassLift {
            anchors.fill: card
            visible: !sm.full && Theme.glass
            radius: card.radius
            transform: Translate { y: lift.y }      // sube con la tarjeta al abrirse
        }
        // junto al botón de la barra (abajo a la izquierda); a pantalla completa, todo menos la barra
        readonly property int barSpace: Theme.barHeight + Theme.gap * 2
        readonly property int wantW: sm.style === "clasico" ? 780 : sm.style === "tipo" ? 720 : 680
        readonly property int wantH: sm.style === "clasico" ? 720 : sm.style === "tipo" ? 760 : 860
        Glass {
            id: card
            active: !sm.full
            x: sm.full ? 0 : Theme.gap
            width: sm.full ? win.width : Math.min(win.wantW, win.width - Theme.gap * 2)
            // el clásico, siempre igual; los otros, a la medida de lo que llevan (sin pasarse de wantH)
            readonly property real fits: 14 + 44 + 8 + 56 + Math.max(sm.listing ? 420 : 0, styleView.item && styleView.item.wants ? styleView.item.wants : 600)
            height: sm.full ? win.height - win.barSpace : Math.min(sm.style === "clasico" ? win.wantH : Math.min(win.wantH, fits), win.height - win.barSpace - Theme.gap * 2)
            y: sm.full ? 0 : win.height - win.barSpace - height
            radius: sm.full ? 0 : 18
            solid: sm.full ? "transparent" : Theme.window
            edge: sm.full ? 0 : 1
            clip: true
            MouseArea { anchors.fill: parent; onClicked: ctx.visible = false }
            // entra subiendo un poco
            opacity: win.visible ? 1 : 0
            transform: Translate { id: lift; y: 0 }
            Connections {
                target: win
                function onVisibleChanged() { if (win.visible && !sm.full) rise.restart(); }
            }
            NumberAnimation { id: rise; target: lift; property: "y"; from: 16; to: 0; duration: Theme.dur(160); easing.type: Easing.OutCubic }

            // búsqueda
            Rectangle {
                id: field
                x: sm.full ? (parent.width - width) / 2 : 14
                y: sm.full ? 56 : 14
                width: sm.full ? Math.min(600, parent.width - 32) : parent.width - 28
                height: sm.full ? 50 : 44
                radius: sm.full ? 25 : sm.style === "columna" ? 22 : 12
                color: Theme.alpha(Theme.text, Theme.light ? 0.05 : 0.06)
                border { width: 1; color: input.activeFocus ? Theme.alpha(Theme.accent, 0.5) : Theme.line }
                Glyph { id: lens; anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter } name: "search"; tint: Theme.dim; size: 18 }
                TextInput {
                    id: input
                    anchors { left: lens.right; leftMargin: 10; right: tabs.left; rightMargin: 10; top: parent.top; bottom: parent.bottom }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    selectionColor: Theme.alpha(Theme.accent, 0.4)
                    font { family: Theme.ui; pixelSize: Theme.px(15) }
                    clip: true
                    Accessible.name: sm.mode === "clip" ? "Buscar en lo copiado" : sm.mode === "emoji" ? "Buscar emojis" : "Buscar apps, archivos y ajustes"
                    Accessible.description: "Flechas para elegir, Intro para abrir, Tab para pasar a Portapapeles y Emojis, Esc para cerrar"
                    onTextChanged: { sm.q = text.trim(); sm.sel = sm.listing ? 0 : -1; sm.byKeys = sm.listing; fileLater.restart(); }
                    Keys.onTabPressed: sm.nextMode()
                    Keys.onEscapePressed: { if (powerSheet.visible) powerSheet.close(); else if (ctx.visible) ctx.visible = false; else if (text) text = ""; else if (sm.mode !== "apps") sm.setMode("apps"); else Ui.launcherOpen = false; }
                    Keys.onReturnPressed: sm.activate()
                    Keys.onEnterPressed: sm.activate()
                    Keys.onDownPressed: sm.move(sm.sel < 0 ? 0 : sm.stepOf(sm.navKeys[sm.sel]))
                    Keys.onUpPressed: sm.move(-sm.stepOf(sm.navKeys[Math.max(0, sm.sel)]))
                    Keys.onPressed: event => {
                        if (sm.mode === "clip" && event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) {
                            const r = sm.results[Math.max(0, sm.sel)];
                            if (r && r.togglePin) r.togglePin();
                            event.accepted = true; return;
                        }
                        if (sm.q !== "" && sm.mode !== "emoji" || sm.mode === "clip") return;
                        if (event.key === Qt.Key_Right && cursorPosition === text.length) { sm.move(1); event.accepted = true; }
                        else if (event.key === Qt.Key_Left && cursorPosition === 0) { sm.move(-1); event.accepted = true; }
                    }
                }
                Text {
                    anchors.fill: input
                    verticalAlignment: Text.AlignVCenter
                    visible: input.text.length === 0
                    elide: Text.ElideRight
                    text: sm.mode === "clip" ? "Buscar en lo copiado…" : sm.mode === "emoji" ? "Buscar emojis…" : "Escribe para buscar apps, archivos y ajustes…"
                    color: Theme.dim
                    font: input.font
                }
                // apps, lo copiado y emojis, como en el buscador
                Row {
                    id: tabs
                    anchors { right: parent.right; rightMargin: field.radius > 14 ? 12 : 8; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Repeater {
                        model: [{ key: "apps", name: "Apps" }, { key: "clip", name: "Portapapeles" }, { key: "emoji", name: "Emojis" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: sm.mode === modelData.key
                            width: tabText.implicitWidth + 18; height: 28; radius: field.radius > 14 ? 14 : 8
                            color: on ? Theme.alpha(Theme.accent, 0.16) : tabArea.containsMouse ? Theme.hover : "transparent"
                            Accessible.role: Accessible.PageTab
                            Accessible.name: modelData.name
                            Accessible.selected: on
                            Accessible.onPressAction: sm.setMode(modelData.key)
                            Text { id: tabText; anchors.centerIn: parent; text: parent.modelData.name; color: parent.on ? Theme.accent : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium } }
                            MouseArea { id: tabArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sm.setMode(parent.modelData.key) }
                        }
                    }
                }
            }

            // lo de debajo de la búsqueda, hasta el pie
            Item {
                id: body
                anchors { left: parent.left; right: parent.right; top: field.bottom; topMargin: sm.full ? 0 : 8; bottom: foot.visible ? foot.top : parent.bottom }

                // escribiendo: los resultados (los mismos que en el buscador)
                Flickable {
                    id: resultFlick
                    visible: sm.listing
                    x: sm.full ? (parent.width - width) / 2 : 0
                    y: sm.full ? 24 : 0
                    width: sm.full ? Math.min(720, parent.width - 32) : parent.width
                    height: sm.full ? Math.min(contentHeight, parent.height - 48) : parent.height
                    contentHeight: resultCol.implicitHeight + 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: resultCol
                        width: parent.width
                        // lo copiado: borrar el historial (lo fijado se queda)
                        Heading {
                            visible: sm.mode === "clip" && sm.launcher.clips.length > 0
                            x: 16; width: parent.width - 32
                            text: "Lo último que has copiado"
                            SmallLink {
                                text: sm.wipeAsk ? "¿Borrar todo? Pulsa otra vez" : "Borrar historial"
                                onClicked: { if (!sm.wipeAsk) { sm.wipeAsk = true; return; } sm.wipeAsk = false; sm.launcher.wipeClips(); }
                            }
                        }
                        Grid {
                            visible: sm.mode === "emoji"
                            x: 12; topPadding: 6
                            columns: sm.emojiCols
                            Repeater {
                                model: sm.emojis
                                Rectangle {
                                    id: emo
                                    required property var modelData
                                    required property int index
                                    readonly property bool chosen: sm.navKeys[sm.sel] === "e:" + index
                                    onChosenChanged: if (chosen && sm.byKeys) sm.reveal(emo)
                                    width: (resultCol.width - 24) / sm.emojiCols; height: 54; radius: 10
                                    color: chosen ? Theme.alpha(Theme.accent, 0.14) : "transparent"
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData[1]
                                    Text { anchors.centerIn: parent; text: emo.modelData[0]; font { family: "Noto Color Emoji"; pixelSize: Theme.px(28) } }
                                    MouseArea {
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onPositionChanged: { sm.byKeys = false; sm.sel = emo.index; }
                                        onClicked: { sm.sel = emo.index; sm.activate(); }
                                    }
                                }
                            }
                        }
                        Repeater {
                            model: sm.results
                            Column {
                                id: res
                                required property var modelData
                                required property int index
                                width: resultCol.width
                                readonly property bool lead: index === 0 || sm.results[index - 1].best || sm.results[index - 1].group !== modelData.group
                                Text {
                                    visible: res.lead && text !== ""
                                    leftPadding: 20; topPadding: 10; bottomPadding: 6
                                    text: res.modelData.best ? "Mejor resultado" : res.modelData.group
                                    color: Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                                }
                                Rectangle {
                                    id: resRow
                                    readonly property bool chosen: sm.navKeys[sm.sel] === "r:" + res.index
                                    onChosenChanged: if (chosen && sm.byKeys) sm.reveal(resRow)
                                    x: 8; width: parent.width - 16
                                    height: res.modelData.best ? 60 : 44
                                    radius: 10
                                    color: chosen ? Theme.alpha(Theme.accent, 0.13) : "transparent"
                                    Accessible.role: Accessible.Button
                                    Accessible.name: res.modelData.name + (res.modelData.detail ? ", " + res.modelData.detail : "")
                                    Rectangle {
                                        id: resPlate
                                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                        width: res.modelData.best ? 40 : 28; height: width; radius: res.modelData.best ? 11 : 8
                                        color: Theme.alpha(Theme.text, Theme.light ? 0.06 : 0.07)
                                        Glyph { visible: !!res.modelData.svg; anchors.centerIn: parent; name: res.modelData.svg || ""; size: res.modelData.best ? 22 : 16 }
                                        IconImage { visible: !res.modelData.svg; anchors.centerIn: parent; implicitSize: res.modelData.best ? 30 : 22; source: res.modelData.svg ? "" : (res.modelData.src || "") }
                                    }
                                    Column {
                                        anchors { left: resPlate.right; leftMargin: 12; right: parent.right; rightMargin: resPin.visible ? 44 : 12; verticalCenter: parent.verticalCenter }
                                        Text { width: parent.width; elide: Text.ElideRight; text: res.modelData.name; color: Theme.text
                                               font { family: Theme.ui; pixelSize: Theme.px(res.modelData.best ? 15 : 14); weight: res.modelData.best ? Font.DemiBold : Font.Medium } }
                                        Text { visible: text !== ""; width: parent.width; elide: Text.ElideMiddle
                                               text: res.modelData.best ? sm.launcher.bestNote(res.modelData) : (res.modelData.detail || "")
                                               color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPositionChanged: { sm.byKeys = false; sm.sel = res.index; }
                                        onClicked: { sm.sel = res.index; sm.activate(); }
                                    }
                                    // portapapeles: fijar o soltar
                                    Rectangle {
                                        id: resPin
                                        visible: !!res.modelData.togglePin && (res.modelData.pinned || resRow.chosen)
                                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                        width: 28; height: 28; radius: 8
                                        color: resPinArea.containsMouse ? Theme.hover : "transparent"
                                        Accessible.role: Accessible.Button
                                        Accessible.name: res.modelData.pinned ? "Soltar" : "Fijar"
                                        Accessible.onPressAction: res.modelData.togglePin()
                                        Glyph { anchors.centerIn: parent; name: "pin"; size: 16; tint: res.modelData.pinned ? Theme.accent : Theme.dim }
                                        MouseArea { id: resPinArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: { res.modelData.togglePin(); input.forceActiveFocus(); } }
                                    }
                                }
                            }
                        }
                        Text {
                            visible: sm.results.length === 0 && sm.emojis.length === 0
                            width: parent.width; height: 64
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            text: sm.mode === "clip" && sm.q === "" ? "Aún no has copiado nada" : "Sin resultados"
                            color: Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(15) }
                        }
                    }
                }
                ScrollThumb { target: resultFlick; visible: resultFlick.visible && resultFlick.contentHeight > resultFlick.height + 1 }

                // sin escribir: el estilo elegido
                Loader {
                    id: styleView
                    anchors.fill: parent
                    visible: !sm.listing
                    active: sm.shown
                    sourceComponent: sm.style === "clasico" ? classic : sm.style === "tipo" ? byType : sm.full ? fullScreen : column
                }
            }

            // pie: cuenta, bloquear y apagar (a pantalla completa, arriba a la derecha)
            Rectangle {
                id: foot
                visible: !sm.full
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                height: 56
                bottomLeftRadius: 17; bottomRightRadius: 17
                color: Theme.alpha(Theme.text, 0.025)
                Divider { anchors.top: parent.top }
                Row {
                    anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    Rectangle {
                        width: 30; height: 30; radius: 15
                        color: Theme.alpha(Theme.accent, 0.16)
                        Text { anchors.centerIn: parent; text: Lock.userName.charAt(0).toUpperCase(); color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Bold } }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Lock.userName; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
                }
                Row {
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    FootButton { icon: "lock"; label: "Bloquear"; onClicked: { Ui.launcherOpen = false; Lock.lock(); } }
                    FootButton { id: powerFoot; icon: "power"; label: "Apagar, reiniciar o suspender"; onClicked: powerSheet.openAt(powerFoot) }
                }
            }
            Row {
                visible: sm.full
                anchors { right: parent.right; rightMargin: 24; top: parent.top; topMargin: 62 }
                spacing: 4
                FootButton { icon: "lock"; label: "Bloquear"; onClicked: { Ui.launcherOpen = false; Lock.lock(); } }
                FootButton { id: powerTop; icon: "power"; label: "Apagar, reiniciar o suspender"; onClicked: powerSheet.openAt(powerTop) }
            }
        }
        PowerSheet { id: powerSheet; onClosed: input.forceActiveFocus() }

        // clic derecho en una app: anclar o quitar, en el inicio y en la barra
        Rectangle {
            id: ctx
            property string appId: ""
            function openFor(id, item, mx, my) {
                appId = id;
                const p = item.mapToItem(null, mx, my);
                x = Math.min(p.x, win.width - width - 8);
                y = Math.min(p.y, win.height - height - 8);
                visible = true;
            }
            visible: false
            z: 10
            width: 230
            height: ctxCol.implicitHeight + 12
            radius: 12
            color: Theme.surfaceSolid
            border { width: 1; color: Theme.border }
            MouseArea { anchors.fill: parent }
            readonly property bool inStart: sm.isPinned(appId)
            readonly property bool inBar: Dock.isPinned(appId)
            readonly property var entries: [
                { text: ctx.inStart ? "Quitar del inicio" : "Anclar al inicio", run: () => sm.setPinned(ctx.appId, !ctx.inStart) },
                { text: ctx.inBar ? "Quitar de la barra" : "Anclar a la barra", run: () => Dock.setPinned(ctx.appId, !ctx.inBar) }
            ].concat(ctx.inStart ? [
                { text: "Mover antes", run: () => sm.movePinned(ctx.appId, -1) },
                { text: "Mover después", run: () => sm.movePinned(ctx.appId, 1) }
            ] : [])
            Column {
                id: ctxCol
                x: 6; y: 6; width: parent.width - 12
                Repeater {
                    model: ctx.entries
                    Rectangle {
                        required property var modelData
                        width: ctxCol.width; height: 34; radius: 8
                        color: ctxArea.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: modelData.text
                        Text { anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter } text: parent.modelData.text; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) } }
                        MouseArea { id: ctxArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { parent.modelData.run(); ctx.visible = false; input.forceActiveFocus(); } }
                    }
                }
            }
        }
    }

    component FootButton: Rectangle {
        property string icon
        property string label
        signal clicked()
        width: 36; height: 36; radius: 10
        color: fbArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: clicked()
        Glyph { anchors.centerIn: parent; name: parent.icon; size: 18; tint: Theme.dim }
        MouseArea { id: fbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }

    // ── B · clásico ──
    Component {
        id: classic
        Item {
            Divider { anchors.top: parent.top }
            // izquierda: todas, de la A a la Z, con la letra delante de cada grupo
            Item {
                id: left
                anchors { left: parent.left; top: parent.top; topMargin: 1; bottom: parent.bottom }
                width: 290
                Heading { id: leftHead; x: 12; width: parent.width - 28; text: "Todas las apps · " + sm.apps.length }
                Flickable {
                    id: azFlick
                    anchors { left: parent.left; right: parent.right; top: leftHead.bottom; bottom: parent.bottom; leftMargin: 8; rightMargin: 8 }
                    contentHeight: azCol.implicitHeight + 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Component.onCompleted: sm.flick = azFlick
                    Column {
                        id: azCol
                        width: parent.width
                        Repeater {
                            id: azRep
                            model: sm.apps
                            Column {
                                id: azItem
                                required property var modelData
                                required property int index
                                width: azCol.width
                                readonly property bool lead: index === 0 || sm.apps[index - 1].letter !== modelData.letter
                                // la letra: un clic enseña todas las letras para saltar
                                Item {
                                    visible: azItem.lead
                                    width: parent.width; height: 30
                                    Rectangle {
                                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                        width: 24; height: 24; radius: 7
                                        color: letterArea.containsMouse ? Theme.alpha(Theme.accent, 0.22) : Theme.alpha(Theme.accent, 0.12)
                                        Accessible.role: Accessible.Button
                                        Accessible.name: "Letra " + azItem.modelData.letter + ", saltar a otra letra"
                                        Text { anchors.centerIn: parent; text: azItem.modelData.letter; color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Bold } }
                                        MouseArea { id: letterArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: letters.visible = true }
                                    }
                                }
                                AppRow { width: parent.width; app: azItem.modelData; key: "a:" + azItem.modelData.id }
                            }
                        }
                    }
                }
                ScrollThumb { target: azFlick }
                // todas las letras: la que tiene apps salta a ellas
                Rectangle {
                    id: letters
                    visible: false
                    anchors.fill: parent
                    color: Theme.window
                    Grid {
                        anchors.centerIn: parent
                        columns: 4; spacing: 8
                        Repeater {
                            model: "#ABCDEFGHIJKLMNOPQRSTUVWXYZ".split("")
                            Rectangle {
                                required property string modelData
                                readonly property int at: sm.apps.findIndex(a => a.letter === modelData)
                                width: 52; height: 44; radius: 10
                                color: at >= 0 && lArea.containsMouse ? Theme.alpha(Theme.accent, 0.2) : at >= 0 ? Theme.alpha(Theme.accent, 0.1) : "transparent"
                                Accessible.role: Accessible.Button
                                Accessible.name: "Saltar a la " + modelData
                                Text { anchors.centerIn: parent; text: parent.modelData; color: parent.at >= 0 ? Theme.accent : Theme.alpha(Theme.text, 0.3); font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.Bold } }
                                MouseArea {
                                    id: lArea; anchors.fill: parent; hoverEnabled: true; enabled: parent.at >= 0; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        letters.visible = false;
                                        const item = azRep.itemAt(parent.at);
                                        if (item) azFlick.contentY = Math.max(0, Math.min(azFlick.contentHeight - azFlick.height, item.y));
                                        input.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle { x: left.width; anchors { top: parent.top; bottom: parent.bottom } width: 1; color: Theme.line }
            // derecha: ancladas y recientes
            Flickable {
                id: rightFlick
                anchors { left: left.right; leftMargin: 15; right: parent.right; rightMargin: 14; top: parent.top; topMargin: 1; bottom: parent.bottom }
                contentHeight: rightCol.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: rightCol
                    width: parent.width
                    Heading { text: "Ancladas" }
                    AppGrid { list: sm.pinned; prefix: "p:"; cols: 4; icon: 44 }
                    Text { visible: sm.pinned.length === 0; width: parent.width; wrapMode: Text.WordWrap; leftPadding: 4; text: "Clic derecho en una app de la lista para anclarla aquí."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                    Heading { visible: sm.recent.length > 0; text: "Recientes" }
                    Repeater { model: sm.recent.slice(0, 4); RecentRow { required property var modelData; width: rightCol.width; item: modelData } }
                }
            }
        }
    }

    // ── C · ancladas y, debajo, todas ──
    Component {
        id: column
        Item {
            readonly property real wants: colFlick.contentHeight
            Flickable {
                id: colFlick
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                contentHeight: colCol.implicitHeight + 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Component.onCompleted: { sm.flick = colFlick; sm.allAnchor = allHead; }
                Column {
                    id: colCol
                    width: parent.width
                    Heading { text: "Ancladas" }
                    AppGrid { list: sm.pinned; prefix: "p:"; cols: 6 }
                    Text { visible: sm.pinned.length === 0; width: parent.width; wrapMode: Text.WordWrap; leftPadding: 4; text: "Clic derecho en una app de la lista para anclarla aquí."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                    Heading { visible: sm.recent.length > 0; text: "Recientes" }
                    Grid {
                        visible: sm.recent.length > 0
                        width: parent.width; columns: 2; columnSpacing: 8
                        Repeater { model: sm.recent.slice(0, 4); RecentRow { required property var modelData; width: (colCol.width - 8) / 2; item: modelData } }
                    }
                    Item { width: 1; height: 10 }
                    Divider {}
                    Item { width: 1; height: 4 }
                    Heading {
                        id: allHead
                        text: "Todas las apps · " + sm.apps.length
                        // cuadrícula, lista o por tipo (se recuerda)
                        Rectangle {
                            width: viewRow.implicitWidth + 4; height: 30; radius: 9
                            color: Theme.alpha(Theme.text, 0.05)
                            Row {
                                id: viewRow
                                anchors.centerIn: parent
                                spacing: 2
                                Repeater {
                                    model: [{ key: "cuadricula", icon: "apps", name: "Cuadrícula" }, { key: "lista", icon: "list", name: "Lista" }, { key: "tipo", icon: "folder", name: "Por tipo" }]
                                    Rectangle {
                                        required property var modelData
                                        readonly property bool on: sm.allView === modelData.key
                                        width: 32; height: 26; radius: 7
                                        color: on ? Theme.alpha(Theme.accent, 0.16) : vArea.containsMouse ? Theme.hover : "transparent"
                                        Accessible.role: Accessible.RadioButton
                                        Accessible.name: modelData.name
                                        Accessible.checked: on
                                        Glyph { anchors.centerIn: parent; name: parent.modelData.icon; size: 15; tint: parent.on ? Theme.accent : Theme.dim }
                                        MouseArea { id: vArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: { sm.allView = parent.modelData.key; Prefs.data.menuAllView = parent.modelData.key; input.forceActiveFocus(); } }
                                    }
                                }
                            }
                        }
                    }
                    AppGrid { visible: sm.allView === "cuadricula"; list: sm.allView === "cuadricula" ? sm.apps : []; cols: 6 }
                    Repeater {
                        model: sm.allView === "lista" ? sm.apps : []
                        AppRow { required property var modelData; width: colCol.width; app: modelData; key: "a:" + modelData.id }
                    }
                    Repeater {
                        model: sm.allView === "tipo" ? sm.groups : []
                        Column {
                            required property var modelData
                            width: colCol.width
                            Text { leftPadding: 4; topPadding: 10; bottomPadding: 2; text: parent.modelData.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
                            AppGrid { list: parent.modelData.apps; cols: 6 }
                        }
                    }
                }
            }
            ScrollThumb { target: colFlick }
            Rectangle {     // la lista sigue más abajo
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 40
                visible: !Theme.glass && colFlick.contentY + colFlick.height < colFlick.contentHeight - 4
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.alpha(Theme.window, 0) }
                    GradientStop { position: 1; color: Theme.window }
                }
            }
        }
    }

    // ── D · por tipo ──
    Component {
        id: byType
        Item {
            readonly property real wants: typeFlick.contentHeight
            Flickable {
                id: typeFlick
                anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                contentHeight: typeCol.implicitHeight + 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Component.onCompleted: { sm.flick = typeFlick; sm.allAnchor = typeHead; }
                Column {
                    id: typeCol
                    width: parent.width
                    spacing: 0
                    Heading { text: "Ancladas" }
                    AppGrid { list: sm.pinned; prefix: "p:"; cols: 7; icon: 36 }
                    Heading {
                        id: typeHead
                        text: sm.az ? "Todas las apps · " + sm.apps.length : "Todas las apps, por tipo"
                        SmallLink { text: sm.az ? "Ver por tipo" : "Ver de la A a la Z"; onClicked: { sm.az = !sm.az; sm.openCat = ""; sm.sel = -1; } }
                    }
                    AppGrid { visible: sm.az; list: sm.az ? sm.apps : []; cols: 6 }
                    // carpetas de cuatro en cuatro; la abierta se despliega debajo de su fila
                    Repeater {
                        model: sm.az ? [] : Math.ceil(sm.groups.length / 4)
                        Column {
                            id: catRow
                            required property int index
                            readonly property var cats: sm.groups.slice(index * 4, index * 4 + 4)
                            readonly property var opened: cats.find(g => g.key === sm.openCat) || null
                            width: typeCol.width
                            topPadding: 4; bottomPadding: 4; spacing: 8
                            Row {
                                spacing: 8
                                Repeater {
                                    model: catRow.cats
                                    Rectangle {
                                        id: folder
                                        required property var modelData
                                        readonly property bool open: sm.openCat === modelData.key
                                        readonly property bool chosen: sm.navKeys[sm.sel] === "c:" + modelData.key
                                        onChosenChanged: if (chosen && sm.byKeys) sm.reveal(folder)
                                        width: (typeCol.width - 24) / 4; height: 116
                                        radius: 14
                                        color: open ? Theme.alpha(Theme.accent, 0.12) : chosen ? Theme.alpha(Theme.accent, 0.1) : fArea.containsMouse ? Theme.hover : Theme.alpha(Theme.text, 0.04)
                                        border { width: 1; color: open ? Theme.alpha(Theme.accent, 0.35) : "transparent" }
                                        Accessible.role: Accessible.Button
                                        Accessible.name: modelData.name + ", " + modelData.apps.length + " apps" + (open ? ", abierta" : "")
                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 9
                                            Grid {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                columns: 2; spacing: 6
                                                Repeater {
                                                    model: folder.modelData.apps.slice(0, 4)
                                                    IconImage { required property var modelData; implicitSize: 30; source: modelData.src }
                                                }
                                                Repeater { model: Math.max(0, 4 - folder.modelData.apps.length); Item { width: 30; height: 30 } }
                                            }
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: folder.modelData.name + "  <font color=\"" + Theme.dim + "\">" + folder.modelData.apps.length + "</font>"
                                                textFormat: Text.StyledText
                                                color: Theme.text
                                                font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold }
                                            }
                                        }
                                        MouseArea {
                                            id: fArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onPositionChanged: { sm.byKeys = false; sm.hover("c:" + folder.modelData.key); }
                                            onClicked: { sm.openCat = folder.open ? "" : folder.modelData.key; input.forceActiveFocus(); }
                                        }
                                    }
                                }
                            }
                            Rectangle {
                                visible: !!catRow.opened
                                width: parent.width
                                height: openCol.implicitHeight + 8
                                radius: 14
                                color: Theme.alpha(Theme.text, 0.05)
                                border { width: 1; color: Theme.line }
                                Column {
                                    id: openCol
                                    x: 8; y: 2; width: parent.width - 16
                                    Heading {
                                        text: catRow.opened ? catRow.opened.name : ""
                                        SmallLink { text: "Cerrar"; onClicked: sm.openCat = "" }
                                    }
                                    AppGrid { list: catRow.opened ? catRow.opened.apps : []; prefix: "o:"; cols: 6 }
                                }
                            }
                        }
                    }
                }
            }
            ScrollThumb { target: typeFlick }
        }
    }

    // ── E · pantalla completa ──
    Component {
        id: fullScreen
        Item {
            // filtros por tipo
            Row {
                id: chips
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 18 }
                spacing: 4
                Repeater {
                    model: [{ key: "", name: "Todas" }].concat(sm.groups.map(g => ({ key: g.key, name: g.name })))
                    Rectangle {
                        required property var modelData
                        readonly property bool on: sm.filter === modelData.key
                        width: chipText.implicitWidth + 28; height: 32; radius: 16
                        color: on ? Theme.alpha(Theme.accent, 0.18) : chipArea.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: modelData.name
                        Accessible.checked: on
                        Text { id: chipText; anchors.centerIn: parent; text: parent.modelData.name; color: parent.on ? Theme.accent : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
                        MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { sm.filter = parent.modelData.key; sm.sel = -1; fullFlick.contentY = 0; input.forceActiveFocus(); } }
                    }
                }
            }
            Flickable {
                id: fullFlick
                anchors { top: chips.bottom; topMargin: 24; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                width: Math.min(1120, parent.width - 64)
                contentHeight: fullCol.implicitHeight + 24
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Component.onCompleted: { sm.flick = fullFlick; sm.allAnchor = fullHead; }
                Column {
                    id: fullCol
                    width: parent.width
                    Heading { visible: !sm.filter; text: "Ancladas" }
                    AppGrid { visible: !sm.filter; list: sm.filter ? [] : sm.pinned; prefix: "p:"; cols: 8; icon: 60 }
                    Item { visible: !sm.filter; width: 1; height: 12 }
                    Divider { visible: !sm.filter }
                    Item { visible: !sm.filter; width: 1; height: 6 }
                    Heading { id: fullHead; text: (sm.filter ? sm.groups.find(g => g.key === sm.filter)?.name ?? "" : "Todas las apps") + " · " + sm.shownApps.length }
                    AppGrid { list: sm.shownApps; cols: 8; icon: 60 }
                }
            }
            ScrollThumb { target: fullFlick }
            Text {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 }
                text: "Escribe para buscar · Flechas para elegir · Esc cierra"
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12.5) }
            }
        }
    }
}
