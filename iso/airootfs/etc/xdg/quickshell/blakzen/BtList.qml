import Quickshell
import Quickshell.Bluetooth
import QtQuick
import QtQuick.Effects

// Lista de dispositivos Bluetooth (panel rápido y Ajustes).
// Un clic conecta un dispositivo emparejado o empareja uno nuevo; en uno conectado, despliega las opciones.
Column {
    id: list
    required property var devices
    property int limit: 8
    property bool active: true
    property string expanded: ""          // dirección del dispositivo con las opciones abiertas
    property string failed: ""
    onActiveChanged: if (!active) { expanded = ""; failed = ""; }
    spacing: 4

    component SmallButton: Rectangle {
        id: sb
        property string title
        signal clicked()
        width: Math.max(96, sbText.implicitWidth + 28)
        height: 34; radius: 9
        color: sbArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.hover
        Text { id: sbText; anchors.centerIn: parent; text: sb.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
        MouseArea { id: sbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sb.clicked() }
    }

    Repeater {
        model: list.devices.slice(0, list.limit)
        delegate: Column {
            id: row
            required property var modelData
            readonly property var d: modelData
            readonly property bool open: list.expanded === d.address
            readonly property bool busy: d.pairing || d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting
            width: list.width
            spacing: 6

            // si empareja pero no llega a conectar, o no empareja, se marca como fallido
            Timer {
                id: watch
                interval: 25000
                onTriggered: if (!row.d.connected) list.failed = row.d.address
            }
            Connections {
                target: row.d
                function onPairedChanged() { if (row.d.paired && !row.d.connected) row.d.connect(); }
                function onConnectedChanged() { if (row.d.connected) { watch.stop(); if (list.failed === row.d.address) list.failed = ""; } }
            }

            Rectangle {
                width: parent.width; height: 40; radius: 10
                color: row.d.connected ? Theme.alpha(Theme.accent, 0.12) : rowArea.containsMouse || row.open ? Theme.hover : "transparent"
                Image {
                    id: kindIcon
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    source: Qt.resolvedUrl("icons/" + Bt.kind(row.d) + ".svg")
                    sourceSize { width: 36; height: 36 }
                    width: 18; height: 18
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: row.d.connected ? Theme.accent : Theme.text }
                }
                Text {
                    anchors { left: kindIcon.right; leftMargin: 10; right: tail.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: Bt.label(row.d)
                    elide: Text.ElideRight
                    color: row.d.connected ? Theme.accent : Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(14); weight: row.d.connected ? Font.DemiBold : Font.Normal }
                }
                // a la derecha: lo que está pasando o, conectado, la batería (en rojo si queda poca)
                Row {
                    id: tail
                    readonly property int pct: Bt.battery(row.d)
                    readonly property bool low: Bt.isLow(pct)
                    readonly property color warn: Theme.light ? "#c62828" : "#ff8a8a"
                    readonly property bool showBattery: pct >= 0 && !row.busy && list.failed !== row.d.address
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 5
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tail.showBattery
                        source: visible ? Qt.resolvedUrl("icons/" + Bt.batteryIcon(tail.pct) + ".svg") : ""
                        sourceSize { width: 32; height: 32 }
                        width: 16; height: 16
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: tail.low ? tail.warn : Theme.dim }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.d.pairing ? "emparejando…"
                            : row.d.state === BluetoothDeviceState.Connecting ? "conectando…"
                            : row.d.state === BluetoothDeviceState.Disconnecting ? "desconectando…"
                            : list.failed === row.d.address ? "falló"
                            : tail.showBattery ? tail.pct + " %"
                            : row.d.connected ? "conectado"
                            : row.d.paired ? "emparejado" : ""
                        color: list.failed === row.d.address && !row.busy || tail.showBattery && tail.low ? tail.warn : Theme.dim
                        font { family: Theme.mono; pixelSize: Theme.px(11) }
                    }
                    Accessible.role: Accessible.StaticText
                    Accessible.name: tail.showBattery ? "Batería al " + tail.pct + " %" : ""
                }
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (row.busy) return;
                        if (row.d.connected || row.open || row.d.paired && list.failed === row.d.address) {
                            list.expanded = row.open ? "" : row.d.address;
                        } else {
                            list.failed = ""; list.expanded = "";
                            watch.restart();
                            Bt.pair(row.d);
                        }
                    }
                }
            }

            Row {
                visible: row.open
                spacing: 8
                leftPadding: 10
                SmallButton {
                    title: row.d.connected ? "Desconectar" : "Conectar"
                    onClicked: {
                        list.expanded = "";
                        if (row.d.connected) row.d.disconnect();
                        else { list.failed = ""; watch.restart(); row.d.connect(); }
                    }
                }
                SmallButton {
                    visible: row.d.paired
                    title: "Olvidar"
                    onClicked: { list.expanded = ""; list.failed = ""; row.d.forget(); }
                }
            }
        }
    }
}
