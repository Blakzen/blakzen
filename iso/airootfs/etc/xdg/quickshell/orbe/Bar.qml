import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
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
    readonly property bool revealed: !Ui.barHidden || hovering || Ui.panelOpen || Ui.launcherOpen

    WlrLayershell.namespace: "orbe-bar"
    anchors { bottom: true; left: true; right: true }
    margins { left: Theme.gap; right: Theme.gap }
    implicitHeight: revealed ? Theme.barHeight + Theme.gap : 3
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: revealed ? Theme.barHeight + Theme.gap : 0
    color: "transparent"

    readonly property var apps: [
        { id: "foot", icon: "terminal", command: ["foot"] },
        { id: "org.gnome.Nautilus", icon: "folder", command: ["nautilus"] },
        { id: "firefox", icon: "browser", command: ["firefox"] },
    ]

    component BarButton: Rectangle {
        id: button
        signal clicked()
        property bool active: false
        default property alias content: holder.data
        height: 38
        radius: 11
        color: area.containsMouse || active ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 150 } }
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
        transform: Translate { y: bar.revealed ? 0 : 14; Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: 180 } }

        // izquierda: lanzador y espacios de trabajo
        Row {
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 12

            BarButton {
                width: label.implicitWidth + 24
                active: Ui.launcherOpen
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
                        text: "orbe"
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: 16; weight: Font.DemiBold }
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
                        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        MouseArea {
                            anchors { fill: parent; margins: -6 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ workspace = " + (parent.index + 1) + " })"])
                        }
                    }
                }
            }
        }

        // centro: apps
        Row {
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: bar.apps
                BarButton {
                    id: appButton
                    required property var modelData
                    readonly property bool running: ToplevelManager.toplevels.values.some(t => t.appId === modelData.id)
                    width: 46
                    onClicked: Quickshell.execDetached(modelData.command)
                    Image {
                        anchors.centerIn: parent
                        source: Qt.resolvedUrl("icons/" + appButton.modelData.icon + ".svg")
                        sourceSize { width: 44; height: 44 }
                        width: 22; height: 22
                        opacity: appButton.running ? 1 : 0.6
                        // los SVG son claros: se tiñen con el color de texto para que sirvan en ambos modos
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                    }
                    Rectangle {
                        visible: appButton.running
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
                        width: 5; height: 5; radius: 2.5
                        color: Theme.accent
                    }
                }
            }
        }

        // derecha: estado y hora; abre el panel rápido
        BarButton {
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: status.implicitWidth + 24
            active: Ui.panelOpen
            onClicked: Ui.panelOpen = !Ui.panelOpen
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
                        font { family: Theme.mono; pixelSize: 12 }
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
                    font { family: Theme.mono; pixelSize: 15; weight: Font.DemiBold }
                }
            }
        }
    }
}
