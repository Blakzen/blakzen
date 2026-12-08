import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Networking
import QtQuick
import QtQuick.Effects

// Panel rápido: fecha, ajustes, wifi, volumen, color de acento y apagado.
PanelWindow {
    id: panel
    required property var bar

    visible: Ui.panelOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "orbe-panel"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand      // para escribir la contraseña de la wifi
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true; right: true }
    margins { bottom: Theme.barHeight + Theme.gap * 2; right: Theme.gap }
    implicitWidth: 340
    implicitHeight: column.implicitHeight + 32
    color: "transparent"

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [panel.sink] }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    // un clic fuera del panel o de la barra lo cierra
    HyprlandFocusGrab {
        active: panel.visible
        windows: [panel, panel.bar]
        onCleared: Ui.panelOpen = false
    }
    onVisibleChanged: if (!visible) { expanded = ""; failed = ""; }

    // red wifi desplegada (contraseña u opciones) y la última que falló
    property string expanded: ""
    property string failed: ""
    // la lista no se reordena mientras hay una red desplegada (se perdería lo escrito)
    property var shown: []
    Binding { target: panel; property: "shown"; value: Net.networks.slice(0, 6); when: panel.expanded === ""; restoreMode: Binding.RestoreNone }

    component Label: Text {
        color: Theme.dim
        font { family: Theme.mono; pixelSize: 11; weight: Font.Medium; letterSpacing: 1.2; capitalization: Font.AllUppercase }
    }

    component Tile: Rectangle {
        id: tile
        property string title
        property string subtitle: on ? "activado" : "apagado"
        property bool on: false
        signal toggled()
        width: (column.width - 8) / 2
        height: 58
        radius: 12
        color: on ? Theme.alpha(Theme.accent, 0.16) : Theme.hover
        border { width: 1; color: on ? Theme.alpha(Theme.accent, 0.4) : "transparent" }
        Column {
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text { text: tile.title; color: Theme.text; font { family: Theme.ui; pixelSize: 14; weight: Font.DemiBold } }
            Text { text: tile.subtitle; color: Theme.dim; font { family: Theme.mono; pixelSize: 11 } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tile.toggled() }
    }

    component TextButton: Rectangle {
        id: tb
        property string title
        signal clicked()
        width: (column.width - 16) / 3
        height: 38
        radius: 10
        color: tbArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.hover
        Text { anchors.centerIn: parent; text: tb.title; color: Theme.text; font { family: Theme.ui; pixelSize: 13; weight: Font.Medium } }
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
    }

    component NetRow: Column {
        id: row
        required property var modelData
        readonly property var n: modelData
        readonly property bool open: panel.expanded === n.name
        readonly property bool busy: n.stateChanging || n.state === ConnectionState.Connecting
        width: column.width
        spacing: 6

        Connections {
            target: row.n
            function onConnectionFailed(reason) {
                panel.failed = row.n.name;
                if (Net.secured(row.n) && reason !== ConnectionFailReason.WifiNetworkLost) {
                    // NetworkManager guarda la conexión aunque falle: se olvida y se vuelve a pedir la contraseña
                    row.n.forget();
                    panel.expanded = row.n.name; pass.text = ""; pass.forceActiveFocus();
                }
            }
        }

        Rectangle {
            width: parent.width; height: 40; radius: 10
            color: row.n.connected ? Theme.alpha(Theme.accent, 0.12) : rowArea.containsMouse || row.open ? Theme.hover : "transparent"
            Image {
                id: bars
                anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                source: Qt.resolvedUrl("icons/wifi-" + Net.bars(row.n.signalStrength) + ".svg")
                sourceSize { width: 36; height: 36 }
                width: 18; height: 18
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: row.n.connected ? Theme.accent : Theme.text }
            }
            Text {
                anchors { left: bars.right; leftMargin: 10; right: tail.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: row.n.name
                elide: Text.ElideRight
                color: row.n.connected ? Theme.accent : Theme.text
                font { family: Theme.ui; pixelSize: 14; weight: row.n.connected ? Font.DemiBold : Font.Normal }
            }
            Row {
                id: tail
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.busy ? "conectando…" : row.n.connected ? "conectada" : panel.failed === row.n.name ? "falló" : row.n.known ? "guardada" : ""
                    color: panel.failed === row.n.name && !row.busy ? "#ff8a8a" : Theme.dim
                    font { family: Theme.mono; pixelSize: 11 }
                }
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Net.secured(row.n)
                    source: Qt.resolvedUrl("icons/lock.svg")
                    sourceSize { width: 28; height: 28 }
                    width: 14; height: 14
                    opacity: 0.6
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }
            }
            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (row.n.connected || row.n.known && !Net.secured(row.n) || row.open) {
                        panel.expanded = row.open ? "" : row.n.name;           // opciones de la red
                    } else if (row.n.known || !Net.secured(row.n)) {
                        panel.failed = ""; panel.expanded = ""; row.n.connect();
                    } else {
                        panel.expanded = row.n.name; pass.text = ""; pass.forceActiveFocus();
                    }
                }
            }
        }

        // contraseña de una red nueva (o que falló)
        Row {
            visible: row.open && !row.n.connected && Net.secured(row.n) && (!row.n.known || panel.failed === row.n.name)
            spacing: 8
            leftPadding: 10
            Rectangle {
                width: column.width - 10 - 8 - 96; height: 36; radius: 9; color: Theme.hover
                border { width: 1; color: pass.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                TextInput {
                    id: pass
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    color: Theme.text; font { family: Theme.ui; pixelSize: 14 }
                    onAccepted: join.go()
                    Keys.onEscapePressed: panel.expanded = ""
                    Text {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: panel.failed === row.n.name ? "Contraseña incorrecta" : "Contraseña"
                        color: panel.failed === row.n.name ? "#ff8a8a" : Theme.alpha(Theme.dim, 0.7)
                        font: parent.font
                    }
                }
            }
            Rectangle {
                id: join
                function go() {
                    if (pass.text.length < 8) return;          // WPA pide al menos 8 caracteres
                    panel.failed = ""; panel.expanded = "";
                    row.n.connectWithPsk(pass.text);
                }
                width: 96; height: 36; radius: 9
                color: pass.text.length >= 8 ? Theme.accent : Theme.hover
                Text {
                    anchors.centerIn: parent; text: "Conectar"
                    color: pass.text.length >= 8 ? Theme.onAccent : Theme.dim
                    font { family: Theme.ui; pixelSize: 13; weight: Font.DemiBold }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: join.go() }
            }
        }

        // opciones de una red guardada o conectada
        Row {
            visible: row.open && (row.n.connected || row.n.known && panel.failed !== row.n.name)
            spacing: 8
            leftPadding: 10
            TextButton {
                visible: row.n.connected
                title: "Desconectar"
                onClicked: { panel.expanded = ""; row.n.disconnect(); }
            }
            TextButton {
                visible: !row.n.connected
                title: "Conectar"
                onClicked: { panel.expanded = ""; panel.failed = ""; row.n.connect(); }
            }
            TextButton {
                title: "Olvidar"
                onClicked: { panel.expanded = ""; row.n.forget(); }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Theme.surfaceSolid
        border { width: 1; color: Theme.border }

        Column {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 16

            Text {
                text: Qt.locale("es_ES").toString(clock.date, "dddd, d 'de' MMMM")
                color: Theme.text
                font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold }
            }

            Grid {
                columns: 2
                spacing: 8
                Tile {
                    title: Net.wifi ? "Wi-Fi" : "Red"
                    subtitle: !Net.wifi ? Net.summary : Net.active ? Net.active.name : Net.wifiOn ? "sin conectar" : "apagada"
                    on: Net.wifi ? Net.wifiOn : Net.online
                    onToggled: if (Net.wifi) Net.setWifi(!Net.wifiOn)
                }
                Tile { title: "Ocultar barra"; on: Ui.barHidden; onToggled: Ui.barHidden = !Ui.barHidden }
                Tile {
                    title: "Silencio"
                    on: panel.sink?.audio?.muted ?? false
                    onToggled: if (panel.sink?.audio) panel.sink.audio.muted = !panel.sink.audio.muted
                }
                Tile { title: "Modo claro"; on: Theme.light; onToggled: Theme.mode = Theme.light ? "dark" : "light" }
                Tile {
                    title: "Ordenar ventanas"
                    subtitle: Ui.tiling ? "mosaico" : "libres"
                    on: Ui.tiling
                    onToggled: Ui.setTiling(!Ui.tiling)
                }
                Tile {
                    title: "Monitor"
                    subtitle: "rendimiento"
                    on: Ui.monitorOpen
                    onToggled: { Ui.monitorOpen = !Ui.monitorOpen; Ui.panelOpen = false }
                }
            }

            // redes wifi
            Column {
                visible: Net.wifi !== null && Net.wifiOn
                width: parent.width
                spacing: 4
                Label { text: Net.networks.length ? "Redes wifi" : "Buscando redes…"; bottomPadding: 4 }
                Repeater {
                    model: panel.shown
                    delegate: NetRow {}
                }
            }

            // volumen
            Row {
                width: parent.width
                spacing: 14
                Label { text: "Volumen"; width: 70; anchors.verticalCenter: parent.verticalCenter }
                Item {
                    id: slider
                    readonly property real value: panel.sink?.audio?.volume ?? 0
                    width: parent.width - 84
                    height: 22
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 3; color: Theme.line }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * Math.min(1, slider.value); height: 5; radius: 3
                        color: Theme.accent
                    }
                    Rectangle {
                        x: (parent.width - width) * Math.min(1, slider.value)
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16; radius: 8
                        color: Theme.accent
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        function set(mx) { if (panel.sink?.audio) panel.sink.audio.volume = Math.max(0, Math.min(1, mx / width)); }
                        onPressed: mouse => set(mouse.x)
                        onPositionChanged: mouse => { if (pressed) set(mouse.x); }
                    }
                }
            }

            // acento
            Row {
                width: parent.width
                spacing: 14
                Label { text: "Acento"; width: 70; anchors.verticalCenter: parent.verticalCenter }
                Row {
                    spacing: 12
                    Repeater {
                        model: Theme.accents
                        Rectangle {
                            required property color modelData
                            required property int index
                            width: 22; height: 22; radius: 11
                            color: modelData
                            Rectangle {
                                visible: Theme.accentIndex === parent.index
                                anchors { fill: parent; margins: -4 }
                                radius: width / 2
                                color: "transparent"
                                border { width: 1.5; color: parent.modelData }
                            }
                            MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: Theme.accentIndex = parent.index }
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.line }

            Row {
                spacing: 8
                TextButton { title: "Apagar"; onClicked: Quickshell.execDetached(["systemctl", "poweroff"]) }
                TextButton { title: "Reiniciar"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
                TextButton { title: "Salir"; onClicked: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.exit()"]) }
            }
        }
    }
}
