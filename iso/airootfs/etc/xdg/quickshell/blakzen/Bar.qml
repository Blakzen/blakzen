import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import QtQuick
import QtQuick.Effects

// Barra única: buscar y escritorios · apps · segundo plano, controles y fecha y hora.
// Con "Ocultar barra" se reduce a una franja de 3 px en el borde y reaparece al acercar el ratón.
// Al reaparecer reserva su espacio (las ventanas se encogen, no quedan tapadas) y no se vuelve a
// ocultar hasta que el ratón se aleja dos alturas de barra por encima de ella.
PanelWindow {
    id: bar

    // «Mantener despierto»: pide al compositor que no cuente la inactividad mientras esté activo
    IdleInhibitor { window: bar; enabled: Ui.keepAwake }

    property bool hovering: false
    readonly property bool revealed: !Ui.barHidden || hovering || Ui.panelOpen && Ui.panelScreen === bar.screen.name || Ui.launcherOpen || popOpen

    // menús de la barra: uno abierto a la vez; un clic fuera (ClickAway) o en otra parte de la barra lo cierra
    readonly property bool popOpen: menu.visible || trayPop.visible || tsPop.visible || trPop.visible
    onPopOpenChanged: {
        if (popOpen) Ui.barMenuScreen = bar.screen.name;
        else if (Ui.barMenuScreen === bar.screen.name) Ui.barMenuScreen = "";
    }
    // cierra los que no son del botón «item» (sin él, todos)
    function closePops(item) {
        for (const p of [menu, trayPop, tsPop, trPop]) if (p.visible && (!item || p.source !== item)) p.visible = false;
    }
    Connections {
        target: Ui
        function onBarMenuScreenChanged() { if (Ui.barMenuScreen !== "" && Ui.barMenuScreen !== bar.screen.name) bar.closePops(null); }
        function onLauncherOpenChanged() { if (Ui.launcherOpen) bar.closePops(null); }
        function onPanelOpenChanged() { if (Ui.panelOpen) bar.closePops(null); }
    }

    // iconos de segundo plano: las apps de la bandeja, Tailscale y TailRemote. Cada uno va en la barra, con su
    // icono, o dentro de ^ (Ajustes › Apariencia › Iconos de la barra); los que piden atención, primero
    readonly property bool tsShown: Tailscale.installed && Prefs.data.barTailscale
    // TailRemote (de la Tienda) no trae icono de bandeja: Blakzen pone el suyo, que se oculta o se
    // mueve a ^ como el de cualquier app (clave «tailremote»)
    readonly property bool trShown: TailRemote.installed && Prefs.trayPlaceOf("tailremote") !== "off"
    function trayKeyOf(i) { return Prefs.trayKey(i) || "app"; }
    readonly property var trayEntries: {
        const out = SystemTray.items.values
            .filter(i => i.status !== Status.Passive && Prefs.trayPlaceOf(bar.trayKeyOf(i)) !== "off")
            .map(i => ({ key: bar.trayKeyOf(i), item: i, ts: false, tr: false, attention: i.status === Status.NeedsAttention }));
        if (tsShown) out.push({ key: "tailscale", item: null, ts: true, tr: false, attention: false });
        if (trShown) out.push({ key: "tailremote", item: null, ts: false, tr: true, attention: false });
        return out;
    }
    readonly property var barEntries: trayEntries.map((e, n) => ({ e: e, n: n }))
        .filter(o => Prefs.trayPlaceOf(o.e.key) === "bar")
        .sort((a, b) => Prefs.trayRank(a.e.key) - Prefs.trayRank(b.e.key) || a.n - b.n)
        .map(o => o.e)
    readonly property var menuEntries: trayEntries.map((e, n) => ({ e: e, n: n }))
        .filter(o => Prefs.trayPlaceOf(o.e.key) === "menu")
        .sort((a, b) => b.e.attention - a.e.attention || a.n - b.n)
        .map(o => o.e)
    readonly property bool menuAttention: menuEntries.some(e => e.attention)
    function entryName(e) { return e.ts ? "Tailscale" : e.tr ? "TailRemote" : trayName(e.item); }
    function entryNote(e) { return e.ts ? Tailscale.summary : e.tr ? TailRemote.summary : trayNote(e.item); }
    // clic en un icono (de la barra o de la rejilla de ^): el izquierdo abre su menú si la app solo
    // tiene menú (Claude) o su ventana si no; el derecho, su menú con «Ocultar en ^ / Fijar en la
    // barra»; el central, la acción secundaria de la app
    function trayClick(e, source, button, fromGrid) {
        if (!fromGrid) closePops(source);
        if (button === Qt.RightButton) { trayPop.showMenu(e, source, fromGrid, true); return; }
        if (e.ts || e.tr) {
            const pop = e.ts ? tsPop : trPop, was = pop.visible;
            trayPop.visible = false;
            if (was) pop.visible = false; else pop.show(fromGrid ? moreButton : source);
            return;
        }
        if (button === Qt.MiddleButton) { e.item.secondaryActivate(); trayPop.visible = false; return; }
        if (e.item.onlyMenu && e.item.hasMenu) { trayPop.showMenu(e, source, fromGrid, false); return; }
        e.item.activate();
        trayPop.visible = false;
    }
    // escritorios con alguna ventana
    // el escritorio que se ve en la pantalla de esta barra
    readonly property int desktop: Hyprland.monitorFor(bar.screen)?.activeWorkspace?.id ?? 0
    function wsBusy(n) {
        const w = Hyprland.workspaces.values.find(w => w.id === n);
        return !!w && w.toplevels.values.length > 0;
    }
    function trayName(i) { if (!i) return ""; return i.title || i.tooltipTitle || i.id || "App"; }
    function trayNote(i) {
        if (!i) return "";
        const t = (i.tooltipDescription || "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();
        if (t && t !== trayName(i)) return t;
        return i.status === Status.NeedsAttention ? "Pide atención" : "";
    }
    // icono del tema que no existe: "" (se pone la inicial en su lugar, no el cuadro magenta)
    function trayIcon(i) {
        const u = i ? i.icon || "" : "";   // Tailscale y TailRemote no son de la bandeja
        if (u.startsWith("image://icon/") && u.indexOf("?path=") < 0) return Quickshell.iconPath(u.slice(13).split("?")[0], true);
        return u;
    }

    component TrayIcon: Item {
        id: ti
        property var item
        property int size: 16
        readonly property string src: bar.trayIcon(item)
        width: size; height: size
        // un nombre de icono que no está en el tema llega como imagen vacía, que Quickshell pinta
        // con el damero magenta de «falta textura»: se detecta leyendo unos píxeles. De paso se mira
        // si el icono es de un solo tono (casi todos los de bandeja, y blancos): en la barra esos se
        // tiñen con el color del texto, para que también se vean en claro
        property bool missing: false
        property bool mono: themed && src.indexOf("-symbolic") >= 0
        property bool tinted: false
        property color tint: Theme.dim
        // los iconos del tema (image://icon/…) no se leen: Canvas los carga en otro hilo y un PNG del
        // tema (AdwaitaLegacy) cargado ahí con QPixmap tumba el shell. Esos ya se sabe que existen
        // (iconPath con check) y los «-symbolic» son de un solo tono por definición
        readonly property bool themed: src.startsWith("image://icon/")
        onSrcChanged: { missing = false; mono = themed && src.indexOf("-symbolic") >= 0; }
        Canvas {
            width: 8; height: 8; visible: false
            readonly property string probe: ti.themed ? "" : ti.src
            onProbeChanged: if (probe) loadImage(probe)
            onImageLoaded: requestPaint()
            onPaint: {
                if (!probe || !isImageLoaded(probe)) return;
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, 8, 8);
                ctx.drawImage(probe, 0, 0, 8, 8);
                const d = ctx.getImageData(0, 0, 8, 8).data;
                let seen = 0, colored = false;
                for (let k = 0; k < d.length; k += 4) {
                    if (d[k] > 170 && d[k + 1] < 40 && d[k + 2] > 170 && probe.startsWith("image://qspixmap/")) { ti.missing = true; return; }
                    if (d[k + 3] < 60) continue;
                    seen++;
                    if (Math.max(d[k], d[k + 1], d[k + 2]) - Math.min(d[k], d[k + 1], d[k + 2]) > 36) colored = true;
                }
                ti.mono = seen > 0 && !colored;
            }
        }
        Image {
            id: tiImg
            anchors.fill: parent
            visible: ti.src !== "" && status === Image.Ready && !ti.missing
            source: ti.src
            sourceSize.width: ti.size * 2; sourceSize.height: ti.size * 2
            smooth: true
            layer.enabled: ti.tinted && ti.mono
            // a blanco primero: los «-symbolic» del tema son gris oscuro y el teñido conserva la luminosidad
            layer.effect: MultiEffect { brightness: 1; colorization: 1; colorizationColor: ti.tint }
        }
        Rectangle {
            visible: !tiImg.visible
            anchors.fill: parent; radius: width / 2
            color: Theme.alpha(Theme.accent, 0.22)
            Text {
                anchors.centerIn: parent
                text: bar.trayName(ti.item).charAt(0).toUpperCase()
                color: Theme.accent
                font { family: Theme.ui; pixelSize: ti.size * 0.6; weight: Font.Bold }
            }
        }
    }

    // menú de los iconos de segundo plano: la rejilla de ^ (las ocultas) o el menú de una app,
    // abierto desde su icono o desde la rejilla (entonces «‹» vuelve a ella)
    PopupWindow {
        id: trayPop
        property Item source: null
        property string entryKey: ""      // app cuyo menú se ve ("": la rejilla)
        property bool fromGrid: false     // abierto desde ^
        property bool extras: false       // con «Ocultar en ^ / Fijar en la barra» (clic derecho)
        property var path: []             // submenús abiertos dentro de ese menú
        readonly property var entry: entryKey ? (bar.trayEntries.find(e => e.key === entryKey) ?? null) : null
        readonly property bool grid: fromGrid && !entry
        readonly property int cols: Math.max(1, Math.min(4, bar.menuEntries.length))
        visible: false
        anchor.item: source
        anchor.rect.x: source ? source.width - width : 0
        anchor.rect.y: -height - 10
        implicitWidth: grid ? Math.max(cols * 48 + 12, Math.round(190 * Theme.textScale)) : Math.round(260 * Theme.textScale)
        implicitHeight: trayCol.implicitHeight + 12
        color: "transparent"
        function showGrid(item) {
            if (visible && grid) { visible = false; return; }
            source = item; entryKey = ""; fromGrid = true; extras = false; path = []; visible = true;
        }
        function showMenu(e, item, inGrid, withExtras) {
            if (visible && !inGrid && entryKey === e.key && source === item && extras === withExtras) { visible = false; return; }
            if (!inGrid) { source = item; fromGrid = false; }
            entryKey = e.key; extras = withExtras; path = []; visible = true;
        }
        function back() {
            if (path.length) path = path.slice(0, -1);
            else if (fromGrid) { entryKey = ""; extras = false; }
            else visible = false;
        }
        onVisibleChanged: if (!visible) { entryKey = ""; path = []; extras = false; }
        readonly property bool hasChecks: trayMenu.children.values.some(e => e.buttonType !== QsMenuButtonType.None)
        // si la app se cierra mientras se ve su menú: a la rejilla, o se cierra; sin ocultas, fuera la rejilla
        onEntryChanged: if (visible && entryKey && !entry) { if (fromGrid) entryKey = ""; else visible = false; }
        Connections {
            target: bar
            function onMenuEntriesChanged() { if (trayPop.grid && bar.menuEntries.length === 0) trayPop.visible = false; }
        }
        Connections { target: Ui; function onDesktopClicked() { trayPop.visible = false } }
        // el menú raíz sigue abierto mientras se ve un submenú: si se cierra, se sueltan sus entradas
        QsMenuOpener { menu: trayPop.entry && trayPop.entry.item ? trayPop.entry.item.menu : null }
        QsMenuOpener {
            id: trayMenu
            menu: !trayPop.entry || !trayPop.entry.item ? null : trayPop.path.length ? trayPop.path[trayPop.path.length - 1] : trayPop.entry.item.menu
        }
        Glass {
            anchors.fill: parent
            radius: 12
            solid: Theme.surfaceSolid
            Column {
                id: trayCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }

                // cabecera del menú: el nombre de la app, o «‹ Nombre» para volver
                Item {
                    visible: !trayPop.grid
                    width: parent.width; height: visible ? 30 : 0
                    readonly property bool canBack: trayPop.path.length > 0 || trayPop.fromGrid
                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: parent.canBack && backArea.containsMouse ? Theme.hover : "transparent"
                        Row {
                            anchors { left: parent.left; leftMargin: parent.parent.canBack ? 8 : 10; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Image {
                                visible: parent.parent.parent.canBack
                                anchors.verticalCenter: parent.verticalCenter
                                source: Qt.resolvedUrl("icons/chevron.svg")
                                sourceSize { width: 32; height: 32 }
                                width: 14; height: 14; rotation: 180
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: !trayPop.entry ? "" : trayPop.path.length ? trayPop.path[trayPop.path.length - 1].text.replace(/_/g, "") : bar.entryName(trayPop.entry)
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                            }
                        }
                        MouseArea { id: backArea; anchors.fill: parent; enabled: parent.parent.canBack; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: trayPop.back() }
                    }
                }

                // la rejilla de ^: un icono por app oculta; se usan igual que en la barra
                Grid {
                    visible: trayPop.grid
                    columns: trayPop.cols
                    spacing: 4
                    Repeater {
                        model: trayPop.grid ? bar.menuEntries : []
                        Rectangle {
                            id: cell
                            required property var modelData
                            width: 44; height: 44; radius: 10
                            color: cellArea.containsMouse ? Theme.hover : "transparent"
                            Accessible.role: Accessible.Button
                            Accessible.name: bar.entryName(modelData) + (bar.entryNote(modelData) ? ", " + bar.entryNote(modelData) : "")
                            Accessible.onPressAction: bar.trayClick(modelData, cell, Qt.LeftButton, true)
                            Item {
                                anchors.centerIn: parent
                                width: 20; height: 20
                                TrayIcon { visible: !cell.modelData.ts && !cell.modelData.tr; anchors.fill: parent; item: cell.modelData.item; size: 20; tinted: true; tint: Theme.text }
                                TailscaleLogo { visible: cell.modelData.ts; anchors.centerIn: parent; size: 17; on: Tailscale.connected; tint: Theme.text }
                                TailRemoteLogo { visible: cell.modelData.tr; anchors.centerIn: parent; size: 19; on: TailRemote.running; tint: Theme.text }
                            }
                            Rectangle {
                                visible: cell.modelData.attention
                                anchors { right: parent.right; top: parent.top; margins: 7 }
                                width: 8; height: 8; radius: 4
                                color: Theme.accent; border { width: 1.5; color: Theme.surfaceSolid }
                            }
                            MouseArea {
                                id: cellArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                onClicked: mouse => bar.trayClick(cell.modelData, cell, mouse.button, true)
                            }
                            ToolTipText {
                                target: cell; shown: cellArea.containsMouse
                                text: bar.entryName(cell.modelData) + (bar.entryNote(cell.modelData) ? " · " + bar.entryNote(cell.modelData) : "")
                            }
                        }
                    }
                }

                // el menú de una app (o un submenú)
                Repeater {
                    model: trayPop.entry ? trayMenu.children.values : []
                    Item {
                        id: entry
                        required property var modelData
                        width: trayCol.width
                        height: modelData.isSeparator ? 9 : 34
                        Rectangle {
                            visible: entry.modelData.isSeparator
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 10; rightMargin: 10 }
                            height: 1; color: Theme.line
                        }
                        Rectangle {
                            visible: !entry.modelData.isSeparator
                            anchors.fill: parent; radius: 8
                            color: entryArea.containsMouse && entry.modelData.enabled ? Theme.hover : "transparent"
                            // marca de casilla o de opción
                            Rectangle {
                                id: check
                                visible: entry.modelData.buttonType !== QsMenuButtonType.None
                                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                width: visible ? 14 : 0; height: 14
                                radius: entry.modelData.buttonType === QsMenuButtonType.RadioButton ? 7 : 4
                                color: entry.modelData.checkState === Qt.Checked ? Theme.accent : "transparent"
                                border { width: 1.5; color: entry.modelData.checkState === Qt.Checked ? Theme.accent : Theme.dim }
                            }
                            Text {
                                // si alguna opción del menú lleva marca, todas se alinean con ella
                                anchors { left: parent.left; leftMargin: trayPop.hasChecks ? 34 : 10; right: sub.left; verticalCenter: parent.verticalCenter }
                                text: entry.modelData.text.replace(/_(?=.)/g, "")
                                elide: Text.ElideRight
                                color: entry.modelData.enabled ? Theme.text : Theme.alpha(Theme.dim, 0.6)
                                font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                            Image {
                                id: sub
                                visible: entry.modelData.hasChildren
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                source: Qt.resolvedUrl("icons/chevron.svg")
                                sourceSize { width: 32; height: 32 }
                                width: visible ? 14 : 0; height: 14
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                            }
                            MouseArea {
                                id: entryArea
                                anchors.fill: parent; hoverEnabled: true
                                cursorShape: entry.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!entry.modelData.enabled) return;
                                    if (entry.modelData.hasChildren) { trayPop.path = trayPop.path.concat([entry.modelData]); return; }
                                    entry.modelData.triggered();
                                    trayPop.visible = false;
                                }
                            }
                        }
                    }
                }

                // las entradas de Blakzen: con el clic derecho, y al pie de la rejilla
                Rectangle {
                    visible: trayPop.entry && trayPop.extras && trayPop.path.length === 0 && trayMenu.children.values.length > 0
                    width: parent.width - 20; x: 10; height: visible ? 1 : 0; color: Theme.line
                }
                Item { visible: trayPop.entry && trayPop.extras && trayPop.path.length === 0 && trayMenu.children.values.length > 0; width: 1; height: visible ? 8 : 0 }
                Rectangle {
                    visible: trayPop.grid
                    width: parent.width - 8; x: 4; height: visible ? 1 : 0; color: Theme.line
                }
                Item { visible: trayPop.grid; width: 1; height: visible ? 4 : 0 }
                Repeater {
                    // la app se guarda aquí: al cerrarse el menú (antes de la acción) trayPop.entry ya es null
                    model: {
                        if (trayPop.grid) return [{ text: "Iconos de la barra…", run: () => bar.trayPrefs() }];
                        const e = trayPop.entry;
                        if (!e || !trayPop.extras || trayPop.path.length > 0) return [];
                        const key = e.key, name = bar.entryName(e), onBar = Prefs.trayPlaceOf(key) === "bar";
                        return [
                            { text: onBar ? "Ocultar en ^" : "Fijar en la barra", run: () => Prefs.setTrayPlace(key, name, onBar ? "menu" : "bar") },
                            { text: "Iconos de la barra…", run: () => bar.trayPrefs() }
                        ];
                    }
                    Rectangle {
                        required property var modelData
                        width: trayCol.width; height: 34; radius: 8
                        color: extraArea.containsMouse ? Theme.hover : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: modelData.text; color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        MouseArea {
                            id: extraArea
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { const run = modelData.run; trayPop.visible = false; run(); }
                        }
                    }
                }
            }
        }
    }
    function trayPrefs() { Ui.settingsSection = "barra"; Ui.settingsOpen = true; }

    WlrLayershell.namespace: "blakzen-bar"
    anchors { bottom: true; left: true; right: true }
    // menú del botón de Tailscale
    TailscalePop { id: tsPop }
    // menú del botón de TailRemote
    TailRemotePop { id: trPop }
    // desde la Tienda: se abre en su icono de la barra o, si está dentro de ^, en el botón ^
    function tsWanted() {
        if (Ui.tailscaleWanted === "" || Ui.tailscaleWanted !== bar.screen.name || !bar.tsShown) return;
        const i = bar.barEntries.findIndex(e => e.ts);
        const src = i >= 0 ? trayRep.itemAt(i) : moreButton;
        if (!src || !src.visible) return;
        Ui.tailscaleWanted = "";
        tsPop.show(src);
    }
    Connections { target: Ui; function onTailscaleWantedChanged() { bar.tsWanted(); } }
    onTsShownChanged: Qt.callLater(bar.tsWanted)

    // sin márgenes: la superficie llega a los bordes de la pantalla para que los botones se puedan
    // pulsar desde ellos; el hueco de alrededor lo deja el cuerpo
    implicitHeight: revealed ? Theme.barHeight + Theme.gap : 3
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: revealed ? Theme.barHeight + Theme.gap : 0
    color: "transparent"

    // menú del clic derecho: el de una app («app») o el de la propia barra (app vacía), donde se pinchó
    PopupWindow {
        id: menu
        property string app: ""
        property Item source: null
        property real atX: -1
        visible: false
        anchor.item: source
        anchor.rect.x: !source ? 0 : atX >= 0 ? atX - width / 2 : source.width / 2 - width / 2
        anchor.rect.y: -height - 10
        implicitWidth: Math.round(220 * Theme.textScale)
        implicitHeight: menuCol.implicitHeight + 12
        color: "transparent"
        function show(app, item) { bar.closePops(item); menu.app = app; menu.source = item; menu.atX = -1; menu.visible = true; }
        function showBar(item, x) { bar.closePops(item); menu.app = ""; menu.source = item; menu.atX = x; menu.visible = true; }
        readonly property int count: Dock.windowsAt(app, bar.desktop).length
        // se cierra al pinchar fuera (ClickAway)
        Connections { target: Ui; function onDesktopClicked() { menu.visible = false } }
        Glass {
            anchors.fill: parent
            radius: 12
            solid: Theme.surfaceSolid
            Column {
                id: menuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                Text {
                    visible: menu.app !== ""
                    width: parent.width; leftPadding: 10; topPadding: 6; bottomPadding: 6
                    text: menu.app ? Dock.name(menu.app) : ""; elide: Text.ElideRight
                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                }
                Repeater {
                    model: !menu.app ? [
                        { text: "Monitor del sistema", run: () => Ui.monitorOpen = true },
                        { text: "Ajustes de la barra", run: () => { Ui.settingsSection = "barra"; Ui.settingsOpen = true; } }
                    ] : [
                        { text: "Nueva ventana", show: menu.count > 0 && !(Dock.known[menu.app] && Dock.known[menu.app].open), run: () => Dock.launch(menu.app) },
                        { text: Dock.isPinned(menu.app) ? "Quitar de la barra" : "Anclar a la barra", show: true, run: () => Dock.setPinned(menu.app, !Dock.isPinned(menu.app)) },
                        { text: menu.count > 1 ? "Cerrar " + menu.count + " ventanas" : "Cerrar", show: menu.count > 0, run: () => Dock.closeAll(menu.app, bar.desktop) }
                    ].filter(o => o.show)
                    Rectangle {
                        required property var modelData
                        width: menuCol.width; height: 34; radius: 8
                        color: itemArea.containsMouse ? Theme.hover : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: modelData.text; color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        MouseArea {
                            id: itemArea
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { menu.visible = false; modelData.run(); }
                        }
                    }
                }
                // llevar la ventana a otro escritorio (la activa de esa app, si tiene varias)
                Column {
                    id: deskPick
                    visible: menu.app !== "" && menu.count > 0 && Prefs.desktops > 1
                    width: menuCol.width
                    readonly property int at: visible && menu.visible ? Dock.desktopOf(menu.app, bar.desktop) : 0
                    topPadding: 4; bottomPadding: 6; spacing: 4
                    Rectangle { x: 10; width: parent.width - 20; height: 1; color: Theme.line }
                    Text {
                        leftPadding: 10; topPadding: 6; bottomPadding: 2
                        text: "Llevar al escritorio"
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                    Flow {
                        x: 8; width: parent.width - 16; spacing: 4
                        Repeater {
                            model: Prefs.desktops
                            Rectangle {
                                id: chip
                                required property int index
                                readonly property bool here: deskPick.at === index + 1
                                width: 36; height: 30; radius: 8
                                color: here ? Theme.alpha(Theme.accent, 0.18) : chipArea.containsMouse ? Theme.alpha(Theme.text, 0.16) : Theme.alpha(Theme.text, 0.06)
                                Accessible.role: Accessible.Button
                                Accessible.name: "Llevar al escritorio " + (index + 1) + (here ? ", está aquí" : "")
                                Accessible.onPressAction: pick()
                                function pick() { const app = menu.app; menu.visible = false; if (!here) Dock.moveToDesktop(app, index + 1, bar.desktop); }
                                Text { anchors.centerIn: parent; text: chip.index + 1; color: chip.here ? Theme.accent : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
                                MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.pick() }
                            }
                        }
                    }
                }
            }
        }
    }

    // nombre de la app encima del botón, al pasar el ratón
    component ToolTipText: PopupWindow {
        id: tip
        property string text
        property bool shown: false
        property Item target
        visible: shown && !menu.visible
        anchor.item: target
        anchor.rect.x: target ? target.width / 2 - width / 2 : 0
        anchor.rect.y: -height - 8
        implicitWidth: tipText.implicitWidth + 20
        implicitHeight: 28
        color: "transparent"
        Glass {
            anchors.fill: parent; radius: 8
            solid: Theme.surfaceSolid
            Text { id: tipText; anchors.centerIn: parent; text: tip.text; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium } }
        }
    }

    // tecla dibujada («Super»)
    component KeyChip: Rectangle {
        property alias text: chipText.text
        width: chipText.implicitWidth + 12; height: chipText.implicitHeight + 2
        radius: 6; color: "transparent"
        border { width: 1; color: Theme.alpha(Theme.text, Theme.contrast ? 0.6 : Theme.light ? 0.2 : 0.14) }
        Text { id: chipText; anchors.centerIn: parent; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(11); weight: Font.Medium } }
    }

    // icono de trazo de icons/, teñido
    component BarIcon: Item {
        id: barIcon
        property string icon: ""
        property int size: 20
        property color tint: Theme.text
        width: size; height: size
        Image {
            anchors.fill: parent
            source: barIcon.icon ? Qt.resolvedUrl("icons/" + barIcon.icon + ".svg") : ""
            sourceSize { width: barIcon.size * 2; height: barIcon.size * 2 }
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: barIcon.tint }
        }
    }

    component BarButton: Rectangle {
        id: button
        signal clicked()
        property bool active: false
        property string label: ""          // para el lector de pantalla
        property color rest: "transparent"
        property color lit: Theme.hover
        // la zona de clic llega al borde de la pantalla (y a la esquina, en el primero y el último):
        // la barra flota, pero basta con llevar el ratón hasta abajo
        property real reachLeft: 1
        property real reachRight: 1
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: button.clicked()
        readonly property bool hovered: area.containsMouse
        default property alias content: holder.data
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        height: 38
        radius: 11
        color: area.containsMouse || active ? lit : rest
        Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
        Item { id: holder; anchors.fill: parent }
        MouseArea {
            id: area
            anchors {
                fill: parent
                topMargin: -(Theme.barHeight - button.height) / 2
                bottomMargin: -((Theme.barHeight - button.height) / 2 + Theme.gap)
                leftMargin: -button.reachLeft; rightMargin: -button.reachRight
            }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { bar.closePops(button); button.clicked(); }
        }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    // Entrar: basta tocar la franja del borde. Salir: se sigue la posición del cursor, porque la
    // zona de tolerancia queda fuera de la superficie de la barra y ahí no llegan eventos de ratón.
    HoverHandler { onHoveredChanged: if (hovered) bar.hovering = true }

    readonly property int tolerance: Theme.barHeight * 2
    Timer {
        interval: 120
        repeat: true
        running: Ui.barHidden && bar.hovering
        onTriggered: cursor.running = true
    }
    Process {
        id: cursor
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pos = text.split(",").map(n => parseInt(n));
                if (pos.length < 2 || isNaN(pos[1])) return;
                const s = bar.screen;
                const limit = s.y + s.height - Theme.barHeight - Theme.gap - bar.tolerance;
                if (pos[1] < limit || pos[0] < s.x || pos[0] >= s.x + s.width) bar.hovering = false;
            }
        }
    }
    // al desactivar el modo oculto no debe quedar el estado de "asomada"
    Connections {
        target: Ui
        function onBarHiddenChanged() { bar.hovering = false }
    }

    // clic derecho en un hueco de la barra (también en el margen hasta el borde de la pantalla): su menú
    MouseArea {
        anchors.fill: parent
        enabled: bar.revealed
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? menu.showBar(body, mouse.x - body.x) : bar.closePops(null)
    }

    Glass {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: Theme.gap; rightMargin: Theme.gap }
        height: Theme.barHeight
        radius: 16
        // sin cristal, oscura de verdad (o clara casi opaca): el fondo de pantalla no la tiñe
        solid: Theme.alpha(Theme.window, Theme.contrast ? 1 : Theme.light ? 0.88 : 0.9)
        solidBorder: Theme.contrast ? Theme.line : Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.1)
        visible: bar.revealed
        opacity: bar.revealed ? 1 : 0
        transform: Translate { y: bar.revealed ? 0 : 14; Behavior on y { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: Theme.dur(180) } }

        // izquierda: buscar o abrir (el lanzador) y los escritorios
        Row {
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 8

            BarButton {
                id: startButton
                // con «Solo el logo» (Ajustes › Barra y menú) queda un botón cuadrado
                readonly property bool withText: Prefs.data.barButtonText !== false
                width: withText ? label.implicitWidth + 18 : height
                rest: Theme.glass ? Theme.tile : Theme.alpha(Theme.text, Theme.light ? 0.05 : 0.06)
                lit: Theme.alpha(Theme.text, 0.12)
                active: Ui.launcherOpen
                reachLeft: 6 + Theme.gap
                // abre el menú elegido en Ajustes › Barra y menú (de serie, el buscador)
                label: (Prefs.data.menuStyle || "buscador") === "buscador" ? "Buscar o abrir, Super + Espacio" : "Menú de inicio, Super"
                onClicked: Ui.toggleStart()
                Row {
                    id: label
                    anchors.centerIn: parent
                    spacing: 10
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Qt.resolvedUrl("icons/logo.png")
                        smooth: true
                        mipmap: true
                        width: 22; height: 22
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                    }
                    Text {
                        visible: startButton.withText
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.round(132 * Theme.textScale)
                        text: "Buscar o abrir…"
                        color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(14) }
                    }
                    KeyChip { visible: startButton.withText; anchors.verticalCenter: parent.verticalCenter; text: "Super" }
                }
            }

            // escritorios: píldora de acento el activo, punto relleno los que tienen ventanas, anillo los vacíos.
            // Cuántos hay y si se ven, en Ajustes › Barra y menú. La rueda del ratón pasa de uno a otro
            Row {
                id: desks
                visible: Prefs.data.barDesktops !== false
                // los elegidos y, si queda alguna ventana en uno de más allá, también ese
                readonly property int current: Hyprland.focusedWorkspace?.id ?? 1
                readonly property var list: {
                    const out = [];
                    for (let i = 1; i <= 9; i++) if (i <= Prefs.desktops || i === current || bar.wsBusy(i)) out.push(i);
                    return out;
                }
                function go(n) { Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + n + " })"]); }
                function step(d) { const n = list[list.indexOf(current) + d]; if (n) go(n); }
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 4; rightPadding: 4
                spacing: 2
                Repeater {
                    model: ScriptModel { values: desks.list }
                    Item {
                        id: ws
                        required property int modelData
                        readonly property bool active: desks.current === modelData
                        readonly property bool busy: bar.wsBusy(modelData)
                        width: mark.width + 8; height: 30
                        Accessible.role: Accessible.Button
                        Accessible.name: "Escritorio " + modelData + (active ? ", activo" : busy ? ", con ventanas" : ", vacío")
                        Accessible.onPressAction: go()
                        function go() { bar.closePops(null); desks.go(modelData); }
                        Rectangle {
                            id: mark
                            anchors.centerIn: parent
                            width: ws.active ? 28 : 8
                            height: 8
                            radius: 4
                            color: ws.active ? Theme.accent : ws.busy ? Theme.alpha(Theme.text, wsArea.containsMouse ? 1 : Theme.light ? 0.74 : 0.82) : "transparent"
                            border { width: ws.active || ws.busy ? 0 : 1.5; color: wsArea.containsMouse ? Theme.text : Theme.alpha(Theme.dim, Theme.contrast ? 1 : Theme.light ? 0.75 : 0.6) }
                            Behavior on width { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutCubic } }
                        }
                        MouseArea {
                            id: wsArea
                            // hasta el borde de la pantalla
                            anchors { fill: parent; topMargin: -10; bottomMargin: -(10 + Theme.gap); leftMargin: -1; rightMargin: -1 }
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ws.go()
                            onWheel: wheel => desks.step(wheel.angleDelta.y > 0 ? -1 : 1)
                        }
                    }
                }
            }
        }

        // centro: en vivo, «Instalar Blakzen»; luego las apps ancladas y las abiertas
        Row {
            anchors.centerIn: parent
            spacing: 2

            Rectangle {
                visible: Ui.live
                anchors.verticalCenter: parent.verticalCenter
                width: instRow.implicitWidth + 26; height: 34; radius: 10
                color: instArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                Accessible.role: Accessible.Button
                Accessible.name: "Instalar Blakzen"
                Accessible.onPressAction: Ui.installerOpen = true
                Row {
                    id: instRow
                    anchors.centerIn: parent
                    spacing: 8
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; icon: "install"; size: 18; tint: Theme.onAccent }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Instalar Blakzen"
                        color: Theme.onAccent
                        font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold }
                    }
                }
                MouseArea {
                    id: instArea
                    anchors { fill: parent; topMargin: -8; bottomMargin: -(8 + Theme.gap) }
                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.installerOpen = true
                }
            }
            Item { visible: Ui.live; width: 10; height: 1 }

            Repeater {
                model: ScriptModel { values: Dock.itemsAt(bar.desktop).filter(id => !(Ui.live && id === "blakzen-installer")) }
                BarButton {
                    id: appButton
                    required property string modelData
                    readonly property var wins: Dock.windowsAt(modelData, bar.desktop)
                    readonly property bool running: wins.length > 0
                    readonly property bool focused: wins.some(t => t.activated)
                    width: 46; height: 46
                    lit: "transparent"
                    label: Dock.name(modelData) + (running ? (wins.length > 1 ? ", " + wins.length + " ventanas" : ", abierta") + (focused ? ", en primer plano" : "") : "")
                    onClicked: { menu.visible = false; Dock.activate(modelData, bar.desktop); }
                    MouseArea {
                        anchors { fill: parent; topMargin: -2; bottomMargin: -(2 + Theme.gap); leftMargin: -1; rightMargin: -1 }
                        acceptedButtons: Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => mouse.button === Qt.MiddleButton ? Dock.launch(appButton.modelData) : menu.show(appButton.modelData, appButton)
                    }
                    // la misma placa neutra para todas, con el icono de cada app
                    Rectangle {
                        anchors.centerIn: parent
                        width: 34; height: 34; radius: 10
                        color: Theme.glass ? (appButton.focused || appButton.hovered ? Theme.tileOn : Theme.tile) : Theme.alpha(Theme.text, appButton.focused ? (Theme.light ? 0.12 : 0.15) : appButton.hovered ? 0.11 : Theme.light ? 0.06 : 0.07)
                        Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
                        // el icono de la app, a color, igual para todas (los de Blakzen y los de marca)
                        Image {
                            anchors.centerIn: parent
                            source: Dock.themeIcon(appButton.modelData)
                            sourceSize { width: 56; height: 56 }
                            width: 28; height: width
                        }
                    }
                    // marca de app abierta; más ancha y en acento la que tiene el foco
                    Rectangle {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
                        visible: appButton.running
                        width: appButton.focused ? 14 : 4; height: 3; radius: 2
                        color: appButton.focused ? Theme.accent : Theme.alpha(Theme.text, Theme.contrast ? 1 : Theme.light ? 0.6 : 0.75)
                        Behavior on width { NumberAnimation { duration: Theme.dur(150) } }
                    }
                    ToolTipText {
                        target: appButton; shown: appButton.hovered
                        text: Dock.name(appButton.modelData) + (appButton.wins.length > 1 ? " · " + appButton.wins.length + " ventanas" : "")
                    }
                }
            }
        }

        // derecha: grabación · segundo plano | controles · fecha y hora
        Row {
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 2

            // grabando la pantalla: punto rojo y tiempo; un clic la para
            BarButton {
                id: recButton
                visible: Recorder.recording
                width: recRow.implicitWidth + 24
                label: "Grabando la pantalla, " + Recorder.elapsed + ". Parar"
                onClicked: Recorder.stop()
                Row {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 8
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10; height: 10; radius: 5
                        color: "#ff5f5f"
                        SequentialAnimation on opacity {
                            running: Recorder.recording && !Theme.reduceMotion; loops: Animation.Infinite
                            NumberAnimation { to: 0.35; duration: Theme.dur(700); easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: Theme.dur(700); easing.type: Easing.InOutSine }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Recorder.elapsed
                        color: Theme.text
                        font { family: Theme.mono; pixelSize: Theme.px(13); weight: Font.Medium }
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10; height: 10; radius: 2
                        color: Theme.dim
                    }
                }
            }

            // ^: los iconos de segundo plano que no van en la barra; punto si alguno pide atención
            BarButton {
                id: moreButton
                visible: bar.menuEntries.length > 0
                width: 34
                active: trayPop.visible && trayPop.fromGrid
                label: "Iconos ocultos: " + bar.menuEntries.map(e => bar.entryName(e)).join(", ")
                onClicked: trayPop.showGrid(moreButton)
                BarIcon {
                    anchors.centerIn: parent
                    icon: "chevron"; size: 14; tint: Theme.dim
                    rotation: moreButton.active ? 90 : -90
                    Behavior on rotation { NumberAnimation { duration: Theme.dur(150) } }
                }
                Rectangle {
                    visible: bar.menuAttention
                    x: 22; y: 6
                    width: 8; height: 8; radius: 4
                    color: Theme.accent
                    border { width: 1.5; color: Theme.window }
                }
            }

            // los de la barra, cada uno con su icono (como el de Tailscale): un clic, su menú o su ventana
            Repeater {
                id: trayRep
                model: bar.barEntries
                BarButton {
                    id: trayButton
                    required property var modelData
                    width: 40
                    active: trayPop.visible && !trayPop.fromGrid && trayPop.source === trayButton || modelData.ts && tsPop.visible && tsPop.source === trayButton
                            || modelData.tr && trPop.visible && trPop.source === trayButton
                    label: bar.entryName(modelData) + (bar.entryNote(modelData) ? ": " + bar.entryNote(modelData) : "")
                    onClicked: bar.trayClick(modelData, trayButton, Qt.LeftButton, false)
                    Component.onCompleted: if (modelData.ts) Qt.callLater(bar.tsWanted)
                    MouseArea {
                        anchors { fill: parent; topMargin: -6; bottomMargin: -(6 + Theme.gap); leftMargin: -1; rightMargin: -1 }
                        acceptedButtons: Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => bar.trayClick(trayButton.modelData, trayButton, mouse.button, false)
                    }
                    TrayIcon {
                        visible: !trayButton.modelData.ts && !trayButton.modelData.tr
                        anchors.centerIn: parent
                        item: trayButton.modelData.item; size: 18; tinted: true; tint: Theme.text
                    }
                    TailscaleLogo {
                        visible: trayButton.modelData.ts
                        anchors.centerIn: parent; size: 17
                        on: Tailscale.connected; tint: Tailscale.connected ? Theme.text : Theme.dim
                    }
                    TailRemoteLogo {
                        visible: trayButton.modelData.tr
                        anchors.centerIn: parent; size: 18
                        on: TailRemote.running; tint: TailRemote.running ? Theme.text : Theme.dim
                    }
                    // TailRemote: alguien está viendo este escritorio (el número de conectados)
                    Rectangle {
                        visible: trayButton.modelData.tr && TailRemote.connections > 0
                        x: parent.width - width - 4; y: 4
                        width: Math.max(14, trCount.implicitWidth + 6); height: 14; radius: 7
                        color: Theme.accent
                        border { width: 1.5; color: Theme.window }
                        Text {
                            id: trCount
                            anchors.centerIn: parent
                            text: TailRemote.connections
                            color: Theme.onAccent
                            font { family: Theme.ui; pixelSize: 9; weight: Font.Bold }
                        }
                    }
                    // pide atención (o Tailscale necesita que hagas algo): punto de acento
                    Rectangle {
                        visible: trayButton.modelData.attention
                                 || trayButton.modelData.ts && (!Tailscale.daemon || Tailscale.needsLogin || Tailscale.needsOperator || Tailscale.backend === "NeedsMachineAuth")
                        x: 4; y: 5
                        width: 8; height: 8; radius: 4
                        color: Theme.accent
                        border { width: 1.5; color: Theme.window }
                    }
                    ToolTipText {
                        target: trayButton; shown: trayButton.hovered && !trayPop.visible && !tsPop.visible && !trPop.visible
                        text: bar.entryName(trayButton.modelData) + (bar.entryNote(trayButton.modelData) ? " · " + bar.entryNote(trayButton.modelData) : "")
                    }
                }
            }
            Item {
                visible: moreButton.visible || bar.barEntries.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 9; height: 20
                Rectangle { anchors.centerIn: parent; width: 1; height: 20; color: Theme.contrast ? Theme.line : Theme.alpha(Theme.text, 0.1) }
            }

            // red, sonido, batería, fecha y hora: un solo botón, que abre el panel (controles, avisos y calendario);
            // punto si hay avisos sin ver
            BarButton {
                id: statusButton
                readonly property var es: Qt.locale("es_ES")
                readonly property var sink: Pipewire.defaultAudioSink?.audio ?? null
                readonly property bool muted: sink?.muted ?? false
                width: status.implicitWidth + 28
                reachRight: 6 + Theme.gap
                active: Ui.panelOpen && Ui.panelScreen === bar.screen.name
                label: "Panel: " + clock.date.toLocaleDateString(es, "dddd d 'de' MMMM") + ", " + Qt.formatDateTime(clock.date, "HH:mm")
                       + (Notifs.unread > 0 ? ", " + Notifs.unread + (Notifs.unread === 1 ? " aviso sin ver" : " avisos sin ver") : "")
                       + (Notifs.dnd ? ", No molestar activado" : "")
                       + ", red, " + Net.summary
                       + (Net.vpnActive !== null ? ", VPN conectada" : "")
                       + (Bt.connected.length ? ", Bluetooth conectado" : "")
                       + (Bt.isLow(Bt.lowestPercent) ? ", " + Bt.label(Bt.lowest) + " con poca batería, " + Bt.lowestPercent + " %" : "")
                       + (!sink ? "" : muted ? ", sonido silenciado" : ", volumen al " + Math.round(sink.volume * 100) + " %")
                       + (Power.hasBattery ? ", batería al " + Power.percent + " %" : "")
                onClicked: Ui.togglePanel(bar.screen.name)
                Row {
                    id: status
                    anchors.centerIn: parent
                    spacing: 12
                    // Bluetooth, solo con algo conectado; si a un dispositivo le queda poca batería, su % en rojo
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Bt.connected.length > 0
                        spacing: 4
                        BarIcon { anchors.verticalCenter: parent.verticalCenter; icon: "bluetooth-connected" }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Bt.isLow(Bt.lowestPercent)
                            text: Bt.lowestPercent + "%"
                            color: Theme.light ? "#c62828" : "#ff8a8a"
                            font { family: Theme.mono; pixelSize: Theme.px(12) }
                        }
                    }
                    // VPN conectada
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; visible: Net.vpnActive !== null; icon: "vpn"; size: 18; tint: Theme.accent }
                    // red (o el avión del modo avión)
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; visible: Net.devices.length > 0 || Net.airplane; icon: Net.icon }
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; icon: statusButton.muted ? "muted" : "volume" }
                    // batería (solo en portátiles): icono y porcentaje
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Power.hasBattery
                        spacing: 4
                        BarIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: Power.icon
                            tint: Power.unplugged && Power.percent <= 15 ? (Theme.light ? "#c62828" : "#ff8a8a") : Theme.text
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Power.percent + "%"
                            color: Theme.text
                            font { family: Theme.mono; pixelSize: Theme.px(12) }
                        }
                    }
                    Item { width: 1; height: 1 }
                    // «No molestar»: campana tachada en lugar del punto
                    BarIcon { anchors.verticalCenter: parent.verticalCenter; visible: Notifs.dnd; icon: "bell-off"; size: 16; tint: Theme.dim }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Notifs.unread > 0 && !Notifs.dnd
                        width: 7; height: 7; radius: 3.5
                        color: Theme.accent
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: clock.date.toLocaleDateString(statusButton.es, "ddd d MMM").replace(/\./g, "")
                        color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13.5); features: ({ "tnum": 1 }) }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDateTime(clock.date, "HH:mm")
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                    }
                }
            }
        }
    }
}
