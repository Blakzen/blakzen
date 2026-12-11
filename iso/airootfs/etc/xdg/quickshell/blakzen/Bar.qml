import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import QtQuick
import QtQuick.Effects

// Barra única: lanzador y espacios · apps · estado y hora.
// Con "Ocultar barra" se reduce a una franja de 3 px en el borde y reaparece al acercar el ratón.
// Al reaparecer reserva su espacio (las ventanas se encogen, no quedan tapadas) y no se vuelve a
// ocultar hasta que el ratón se aleja dos alturas de barra por encima de ella.
PanelWindow {
    id: bar

    // «Mantener despierto»: pide al compositor que no cuente la inactividad mientras esté activo
    IdleInhibitor { window: bar; enabled: Ui.keepAwake }

    property bool hovering: false
    readonly property bool revealed: !Ui.barHidden || hovering || Ui.panelOpen && Ui.panelScreen === bar.screen.name || Ui.launcherOpen || menu.visible || trayPop.visible

    // apps en segundo plano (bandeja del sistema): las que piden atención, primero
    readonly property var trayItems: SystemTray.items.values
        .filter(i => i.status !== Status.Passive && !Prefs.trayIsHidden(i))
        .slice().sort((a, b) => (b.status === Status.NeedsAttention) - (a.status === Status.NeedsAttention))
    readonly property bool trayAttention: trayItems.some(i => i.status === Status.NeedsAttention)
    function trayName(i) { return i.title || i.tooltipTitle || i.id || "App"; }
    function trayNote(i) {
        const t = (i.tooltipDescription || "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();
        if (t && t !== trayName(i)) return t;
        return i.status === Status.NeedsAttention ? "Pide atención" : "";
    }
    // icono del tema que no existe: "" (se pone la inicial en su lugar, no el cuadro magenta)
    function trayIcon(i) {
        const u = i.icon || "";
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
        // con el damero magenta de «falta textura»: se detecta leyendo cuatro píxeles
        property bool missing: false
        onSrcChanged: missing = false
        Canvas {
            width: 2; height: 2; visible: false
            readonly property string probe: ti.src.startsWith("image://qspixmap/") ? ti.src : ""
            onProbeChanged: if (probe) loadImage(probe)
            onImageLoaded: requestPaint()
            onPaint: {
                if (!probe || !isImageLoaded(probe)) return;
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, 2, 2);
                ctx.drawImage(probe, 0, 0, 2, 2);
                const d = ctx.getImageData(0, 0, 2, 2).data;
                for (let k = 0; k < 16; k += 4)
                    if (d[k] > 170 && d[k + 1] < 40 && d[k + 2] > 170) { ti.missing = true; return; }
            }
        }
        Image {
            id: tiImg
            anchors.fill: parent
            visible: ti.src !== "" && status === Image.Ready && !ti.missing
            source: ti.src
            sourceSize.width: ti.size * 2; sourceSize.height: ti.size * 2
            smooth: true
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

    // lista de las apps en segundo plano; con «›» se ve el menú propio de cada una
    PopupWindow {
        id: trayPop
        property Item source: null
        property var item: null           // app cuyo menú se está viendo (null: la lista)
        property var path: []             // submenús abiertos dentro de ese menú
        visible: false
        anchor.item: source
        anchor.rect.x: source ? source.width - width : 0
        anchor.rect.y: -height - 10
        implicitWidth: Math.round(280 * Theme.textScale)
        implicitHeight: trayCol.implicitHeight + 12
        color: "transparent"
        function show(item) { trayPop.source = item; trayPop.item = null; trayPop.path = []; trayPop.visible = true; }
        function openMenu(i) { trayPop.item = i; trayPop.path = []; }
        function back() { if (path.length) path = path.slice(0, -1); else item = null; }
        onVisibleChanged: if (!visible) { item = null; path = []; }
        readonly property bool hasChecks: trayMenu.children.values.some(e => e.buttonType !== QsMenuButtonType.None)
        // si la app se cierra mientras se ve su menú, se vuelve a la lista
        Connections {
            target: bar
            function onTrayItemsChanged() {
                if (trayPop.item && bar.trayItems.indexOf(trayPop.item) < 0) trayPop.item = null;
                if (bar.trayItems.length === 0) trayPop.visible = false;
            }
        }
        HyprlandFocusGrab { active: trayPop.visible; windows: [trayPop]; onCleared: trayPop.visible = false }
        // el menú raíz sigue abierto mientras se ve un submenú: si se cierra, se sueltan sus entradas
        QsMenuOpener { menu: trayPop.item ? trayPop.item.menu : null }
        QsMenuOpener {
            id: trayMenu
            menu: trayPop.item ? (trayPop.path.length ? trayPop.path[trayPop.path.length - 1] : trayPop.item.menu) : null
        }
        Rectangle {
            anchors.fill: parent
            radius: 12
            color: Theme.surfaceSolid
            border { width: 1; color: Theme.border }
            Column {
                id: trayCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }

                // cabecera: «En segundo plano» o «‹ Nombre de la app»
                Item {
                    width: parent.width; height: 30
                    Text {
                        visible: !trayPop.item
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: "En segundo plano"
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                    }
                    Rectangle {
                        visible: !!trayPop.item
                        anchors.fill: parent; radius: 8
                        color: backArea.containsMouse ? Theme.hover : "transparent"
                        Row {
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                source: Qt.resolvedUrl("icons/chevron.svg")
                                sourceSize { width: 32; height: 32 }
                                width: 14; height: 14; rotation: 180
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: trayPop.item ? (trayPop.path.length ? trayPop.path[trayPop.path.length - 1].text.replace(/_/g, "") : bar.trayName(trayPop.item)) : ""
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                            }
                        }
                        MouseArea { id: backArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: trayPop.back() }
                    }
                }

                // la lista de apps
                Repeater {
                    model: trayPop.item ? [] : bar.trayItems
                    Rectangle {
                        id: trayRow
                        required property var modelData
                        readonly property bool attention: modelData.status === Status.NeedsAttention
                        width: trayCol.width; height: 46; radius: 8
                        color: rowArea.containsMouse ? Theme.hover : "transparent"
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                const it = trayRow.modelData;
                                if (mouse.button === Qt.MiddleButton) { it.secondaryActivate(); trayPop.visible = false; }
                                else if ((mouse.button === Qt.RightButton || it.onlyMenu) && it.hasMenu) trayPop.openMenu(it);
                                else { it.activate(); trayPop.visible = false; }
                            }
                        }
                        Item {
                            id: rowIcon
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            width: 24; height: 24
                            TrayIcon { anchors.fill: parent; item: trayRow.modelData; size: 24 }
                            Rectangle {
                                visible: trayRow.attention
                                anchors { right: parent.right; top: parent.top; rightMargin: -2; topMargin: -2 }
                                width: 9; height: 9; radius: 4.5
                                color: Theme.accent; border { width: 1.5; color: Theme.surfaceSolid }
                            }
                        }
                        Column {
                            anchors { left: rowIcon.right; leftMargin: 12; right: more.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: bar.trayName(trayRow.modelData)
                                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
                            }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                visible: text !== ""
                                text: bar.trayNote(trayRow.modelData)
                                color: trayRow.attention ? Theme.accent : Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(12) }
                            }
                        }
                        // «›»: el menú de la app
                        Rectangle {
                            id: more
                            visible: trayRow.modelData.hasMenu
                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            width: visible ? 30 : 0; height: 30; radius: 8
                            color: moreArea.containsMouse ? Theme.hover : "transparent"
                            Image {
                                anchors.centerIn: parent
                                source: Qt.resolvedUrl("icons/chevron.svg")
                                sourceSize { width: 32; height: 32 }
                                width: 14; height: 14
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                            }
                            MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: trayPop.openMenu(trayRow.modelData) }
                        }
                    }
                }

                // el menú de una app (o un submenú)
                Repeater {
                    model: trayPop.item ? trayMenu.children.values : []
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
            }
        }
    }

    WlrLayershell.namespace: "blakzen-bar"
    anchors { bottom: true; left: true; right: true }
    margins { left: Theme.gap; right: Theme.gap }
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
        function show(app, item) { menu.app = app; menu.source = item; menu.atX = -1; menu.visible = true; }
        function showBar(item, x) { menu.app = ""; menu.source = item; menu.atX = x; menu.visible = true; }
        readonly property int count: (Dock.windows[app] || []).length
        // se cierra al pinchar fuera
        HyprlandFocusGrab { active: menu.visible; windows: [menu]; onCleared: menu.visible = false }
        Rectangle {
            anchors.fill: parent
            radius: 12
            color: Theme.surfaceSolid
            border { width: 1; color: Theme.border }
            Column {
                id: menuCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                Text {
                    width: parent.width; leftPadding: 10; topPadding: 6; bottomPadding: 6
                    text: menu.app ? Dock.name(menu.app) : "Barra"; elide: Text.ElideRight
                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                }
                Repeater {
                    model: !menu.app ? [
                        { text: "Monitor del sistema", run: () => Ui.monitorOpen = true },
                        { text: "Ajustes de la barra", run: () => { Ui.settingsSection = "apariencia"; Ui.settingsOpen = true; } }
                    ] : [
                        { text: "Nueva ventana", show: menu.count > 0 && !(Dock.known[menu.app] && Dock.known[menu.app].open), run: () => Dock.launch(menu.app) },
                        { text: Dock.isPinned(menu.app) ? "Quitar de la barra" : "Anclar a la barra", show: true, run: () => Dock.setPinned(menu.app, !Dock.isPinned(menu.app)) },
                        { text: menu.count > 1 ? "Cerrar " + menu.count + " ventanas" : "Cerrar", show: menu.count > 0, run: () => Dock.closeAll(menu.app) }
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
        Rectangle {
            anchors.fill: parent; radius: 8
            color: Theme.surfaceSolid
            border { width: 1; color: Theme.border }
            Text { id: tipText; anchors.centerIn: parent; text: tip.text; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium } }
        }
    }

    component BarButton: Rectangle {
        id: button
        signal clicked()
        property bool active: false
        property string label: ""          // para el lector de pantalla
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: button.clicked()
        readonly property bool hovered: area.containsMouse
        default property alias content: holder.data
        height: 38
        radius: 11
        color: area.containsMouse || active ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
        Item { id: holder; anchors.fill: parent }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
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

    Rectangle {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: Theme.barHeight
        radius: 16
        color: Theme.surface
        border { width: 1; color: Theme.line }
        visible: bar.revealed
        opacity: bar.revealed ? 1 : 0
        transform: Translate { y: bar.revealed ? 0 : 14; Behavior on y { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: Theme.dur(180) } }

        // clic derecho en un hueco de la barra: su menú (los botones con menú propio lo atienden ellos)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: mouse => menu.showBar(body, mouse.x)
        }

        // izquierda: lanzador y espacios de trabajo
        Row {
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 12

            BarButton {
                width: label.implicitWidth + 24
                active: Ui.launcherOpen
                label: "Lanzador de apps"
                onClicked: Ui.launcherOpen = !Ui.launcherOpen
                Row {
                    id: label
                    anchors.centerIn: parent
                    spacing: 8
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
                        anchors.verticalCenter: parent.verticalCenter
                        text: "blakzen"
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.DemiBold }
                    }
                }
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        readonly property bool active: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === index + 1
                        width: active ? 26 : 8
                        height: 8
                        radius: 4
                        color: active ? Theme.accent : Theme.alpha(Theme.dim, 0.45)
                        Behavior on width { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutCubic } }
                        MouseArea {
                            anchors { fill: parent; margins: -6 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + (parent.index + 1) + " })"])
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
                Row {
                    id: instRow
                    anchors.centerIn: parent
                    spacing: 8
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Qt.resolvedUrl("icons/install.svg")
                        sourceSize { width: 36; height: 36 }
                        width: 18; height: 18
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.onAccent }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Instalar Blakzen"
                        color: Theme.onAccent
                        font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold }
                    }
                }
                MouseArea { id: instArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.installerOpen = true }
            }
            Item { visible: Ui.live; width: 10; height: 1 }

            Repeater {
                model: Dock.items.filter(id => !(Ui.live && id === "blakzen-installer"))
                BarButton {
                    id: appButton
                    required property string modelData
                    readonly property var wins: Dock.windows[modelData] || []
                    readonly property bool running: wins.length > 0
                    readonly property bool focused: wins.some(t => t.activated)
                    readonly property string own: Dock.ownIcon(modelData)
                    width: 46
                    active: focused
                    label: Dock.name(modelData) + (running ? (wins.length > 1 ? ", " + wins.length + " ventanas" : ", abierta") : "")
                    onClicked: Dock.activate(modelData)
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => mouse.button === Qt.MiddleButton ? Dock.launch(appButton.modelData) : menu.show(appButton.modelData, appButton)
                    }
                    Image {
                        anchors.centerIn: parent
                        source: appButton.own || Dock.themeIcon(appButton.modelData)
                        sourceSize { width: 44; height: 44 }
                        width: 22; height: 22
                        opacity: appButton.running ? 1 : 0.6
                        // los SVG propios son claros: se tiñen con el color de texto para que sirvan en ambos modos
                        layer.enabled: appButton.own !== ""
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                    }
                    // un punto por ventana (hasta tres); más ancho el de la app activa
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
                        spacing: 3
                        Repeater {
                            model: Math.min(3, appButton.wins.length)
                            Rectangle {
                                width: appButton.focused ? 10 : 5; height: 5; radius: 2.5
                                color: appButton.focused ? Theme.accent : Theme.alpha(Theme.text, 0.55)
                                Behavior on width { NumberAnimation { duration: Theme.dur(150) } }
                            }
                        }
                    }
                    ToolTipText { target: appButton; text: Dock.name(appButton.modelData); shown: appButton.hovered }
                }
            }
        }

        // grabando la pantalla: punto rojo y tiempo; un clic la para
        BarButton {
            id: recButton
            visible: Recorder.recording
            anchors { right: statusButton.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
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

        // apps en segundo plano: sus iconos apilados (tres como mucho y «+N»); un clic abre la lista
        BarButton {
            id: trayButton
            visible: bar.trayItems.length > 0
            anchors { right: recButton.visible ? recButton.left : statusButton.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: trayRowBar.implicitWidth + 20
            active: trayPop.visible
            label: "En segundo plano: " + bar.trayItems.map(i => bar.trayName(i)).join(", ")
            onClicked: trayPop.visible ? trayPop.visible = false : trayPop.show(trayButton)
            Row {
                id: trayRowBar
                anchors.centerIn: parent
                spacing: 6
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: -7
                    Repeater {
                        model: bar.trayItems.slice(0, 3)
                        Rectangle {
                            id: chip
                            required property var modelData
                            required property int index
                            z: 3 - index
                            width: 26; height: 26; radius: 13
                            color: Theme.light ? "#e7e9ee" : "#1c1f28"
                            border { width: 2; color: Theme.light ? "#f6f7f9" : "#0d0f14" }
                            TrayIcon { anchors.centerIn: parent; item: chip.modelData; size: 16 }
                        }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: bar.trayItems.length > 3
                    text: "+" + (bar.trayItems.length - 3)
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                }
            }
            // alguna pide atención: punto de color (su icono ya está el primero)
            Rectangle {
                visible: bar.trayAttention
                x: 8; y: 5
                width: 9; height: 9; radius: 4.5
                color: Theme.accent
                border { width: 1.5; color: Theme.surfaceSolid }
                SequentialAnimation on scale {
                    running: bar.trayAttention; loops: 3
                    NumberAnimation { to: 1.4; duration: Theme.dur(300); easing.type: Easing.OutQuad }
                    NumberAnimation { to: 1; duration: Theme.dur(300); easing.type: Easing.InQuad }
                }
            }
        }

        // derecha: estado y hora; abre el panel rápido
        BarButton {
            id: statusButton
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: status.implicitWidth + 24
            active: Ui.panelOpen && Ui.panelScreen === bar.screen.name
            label: "Panel rápido. Son las " + Qt.formatDateTime(clock.date, "HH:mm")
                   + (Power.hasBattery ? ", batería al " + Power.percent + " %" : "")
                   + (Notifs.unread > 0 ? ", " + Notifs.unread + (Notifs.unread === 1 ? " aviso sin ver" : " avisos sin ver") : "")
            onClicked: Ui.togglePanel(bar.screen.name)
            Row {
                id: status
                anchors.centerIn: parent
                spacing: 10
                // campana: tachada con «No molestar»; con punto si hay notificaciones sin ver
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Notifs.dnd || Notifs.unread > 0
                    width: 20; height: 20
                    Image {
                        anchors.fill: parent
                        source: Qt.resolvedUrl(Notifs.dnd ? "icons/bell-off.svg" : "icons/bell.svg")
                        sourceSize { width: 40; height: 40 }
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                    }
                    Rectangle {
                        visible: Notifs.unread > 0
                        anchors { right: parent.right; top: parent.top; rightMargin: -1; topMargin: -1 }
                        width: 8; height: 8; radius: 4
                        color: Theme.accent
                        border { width: 1.5; color: Theme.surfaceSolid }
                    }
                }
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Bt.icon !== ""
                    source: Bt.icon ? Qt.resolvedUrl("icons/" + Bt.icon + ".svg") : ""
                    sourceSize { width: 40; height: 40 }
                    width: 20; height: 20
                    opacity: Bt.connected.length ? 1 : 0.55
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }
                // VPN conectada
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Net.vpnActive !== null
                    source: Qt.resolvedUrl("icons/vpn.svg")
                    sourceSize { width: 40; height: 40 }
                    width: 18; height: 18
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                }
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Net.devices.length > 0
                    source: Qt.resolvedUrl("icons/" + Net.icon + ".svg")
                    sourceSize { width: 40; height: 40 }
                    width: 20; height: 20
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }
                // batería (solo en portátiles): icono y porcentaje
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Power.hasBattery
                    spacing: 4
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Power.icon ? Qt.resolvedUrl("icons/" + Power.icon + ".svg") : ""
                        sourceSize { width: 40; height: 40 }
                        width: 20; height: 20
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Power.unplugged && Power.percent <= 15 ? "#ff8a8a" : Theme.text }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Power.percent + "%"
                        color: Theme.text
                        font { family: Theme.mono; pixelSize: Theme.px(12) }
                    }
                }
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool muted: Pipewire.defaultAudioSink?.audio?.muted ?? false
                    source: Qt.resolvedUrl(muted ? "icons/muted.svg" : "icons/volume.svg")
                    sourceSize { width: 40; height: 40 }
                    width: 20; height: 20
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    color: Theme.text
                    font { family: Theme.mono; pixelSize: Theme.px(15); weight: Font.DemiBold }
                }
            }
        }
    }
}
