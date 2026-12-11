import Quickshell
import Quickshell.Networking
import QtQuick
import QtQuick.Effects

// Lista de redes wifi con conexión, contraseña en línea y opciones (panel rápido y Ajustes).
Column {
    id: list
    property int limit: 6
    property bool active: true          // al desactivarse se pliega lo desplegado
    // pide a Net que busque redes mientras está a true (donde no lo cubren el panel ni Ajustes)
    property bool scan: false
    onScanChanged: Net.scanUsers += scan ? 1 : -1
    Component.onCompleted: if (scan) Net.scanUsers++
    Component.onDestruction: if (scan) Net.scanUsers--

    // red desplegada (contraseña u opciones) y la última que falló
    property string expanded: ""
    property string failed: ""
    onActiveChanged: if (!active) { expanded = ""; failed = ""; }
    // la lista no se reordena mientras hay una red desplegada (se perdería lo escrito)
    property var shown: []
    Binding { target: list; property: "shown"; value: Net.networks.slice(0, list.limit); when: list.expanded === ""; restoreMode: Binding.RestoreNone }

    spacing: 4

    component SmallButton: Rectangle {
        id: sb
        property string title
        signal clicked()
        width: Math.max(96, sbText.implicitWidth + 28)
        height: 34
        radius: 9
        color: sbArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.hover
        Text { id: sbText; anchors.centerIn: parent; text: sb.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
        MouseArea { id: sbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sb.clicked() }
    }

    component NetRow: Column {
        id: row
        required property var modelData
        readonly property var n: modelData
        readonly property bool open: list.expanded === n.name
        readonly property bool busy: n.stateChanging || n.state === ConnectionState.Connecting
        width: list.width
        spacing: 6

        Connections {
            target: row.n
            function onConnectionFailed(reason) {
                list.failed = row.n.name;
                if (Net.secured(row.n) && reason !== ConnectionFailReason.WifiNetworkLost) {
                    // NetworkManager guarda la conexión aunque falle: se olvida y se vuelve a pedir la contraseña
                    row.n.forget();
                    list.expanded = row.n.name; pass.text = ""; pass.forceActiveFocus();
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
                font { family: Theme.ui; pixelSize: Theme.px(14); weight: row.n.connected ? Font.DemiBold : Font.Normal }
            }
            Row {
                id: tail
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.busy ? "conectando…" : row.n.connected ? "conectada" : list.failed === row.n.name ? "falló" : row.n.known ? "guardada" : ""
                    color: list.failed === row.n.name && !row.busy ? "#ff8a8a" : Theme.dim
                    font { family: Theme.mono; pixelSize: Theme.px(11) }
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
                        list.expanded = row.open ? "" : row.n.name;           // opciones de la red
                    } else if (row.n.known || !Net.secured(row.n)) {
                        list.failed = ""; list.expanded = ""; row.n.connect();
                    } else {
                        list.expanded = row.n.name; pass.text = ""; pass.forceActiveFocus();
                    }
                }
            }
        }

        // contraseña de una red nueva (o que falló)
        Row {
            visible: row.open && !row.n.connected && Net.secured(row.n) && (!row.n.known || list.failed === row.n.name)
            spacing: 8
            leftPadding: 10
            Rectangle {
                width: list.width - 10 - 8 - 96; height: 36; radius: 9; color: Theme.hover
                border { width: 1; color: pass.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                TextInput {
                    id: pass
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14) }
                    onAccepted: join.go()
                    Keys.onEscapePressed: list.expanded = ""
                    Text {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: list.failed === row.n.name ? "Contraseña incorrecta" : "Contraseña"
                        color: list.failed === row.n.name ? "#ff8a8a" : Theme.alpha(Theme.dim, 0.7)
                        font: parent.font
                    }
                }
            }
            Rectangle {
                id: join
                function go() {
                    if (pass.text.length < 8) return;          // WPA pide al menos 8 caracteres
                    list.failed = ""; list.expanded = "";
                    row.n.connectWithPsk(pass.text);
                }
                width: 96; height: 36; radius: 9
                color: pass.text.length >= 8 ? Theme.accent : Theme.hover
                Text {
                    anchors.centerIn: parent; text: "Conectar"
                    color: pass.text.length >= 8 ? Theme.onAccent : Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: join.go() }
            }
        }

        // opciones de una red guardada o conectada
        Row {
            visible: row.open && (row.n.connected || row.n.known && list.failed !== row.n.name)
            spacing: 8
            leftPadding: 10
            SmallButton {
                visible: row.n.connected
                title: "Desconectar"
                onClicked: { list.expanded = ""; row.n.disconnect(); }
            }
            SmallButton {
                visible: !row.n.connected
                title: "Conectar"
                onClicked: { list.expanded = ""; list.failed = ""; row.n.connect(); }
            }
            SmallButton {
                title: "Olvidar"
                onClicked: { list.expanded = ""; row.n.forget(); }
            }
        }
    }

    Repeater {
        model: list.shown
        delegate: NetRow {}
    }
}
