import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects

// Menú de apagado: sale al pulsar el botón de encendido (si en Ajustes → Energía está en «Preguntar»).
// Flechas o Tab para moverse, Intro para elegir, Esc o un clic fuera para cancelar.
PanelWindow {
    id: menu
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Ui.powerMenuOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-power"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    readonly property var actions: [
        { icon: "lock", title: "Bloquear", run: () => Lock.lock() },
        { icon: "moon", title: "Suspender", run: () => Power.suspend() },
        ...(Power.canHibernate ? [{ icon: "snow", title: "Hibernar", run: () => Power.hibernate() }] : []),
        { icon: "logout", title: "Salir", run: () => Power.logout() },
        { icon: "restart", title: "Reiniciar", run: () => Power.reboot() },
        { icon: "power", title: "Apagar", run: () => Power.poweroff() }
    ]
    readonly property int count: actions.length
    property int current: count - 1
    onVisibleChanged: if (visible) { current = count - 1; keys.forceActiveFocus(); }
    function pick(i) { Ui.powerMenuOpen = false; actions[i].run(); }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.bg, 0.72)
        opacity: menu.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur(160) } }
        MouseArea { anchors.fill: parent; onClicked: Ui.powerMenuOpen = false }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) Ui.powerMenuOpen = false;
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) menu.current = (menu.current + menu.count - 1) % menu.count;
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) menu.current = (menu.current + 1) % menu.count;
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) menu.pick(menu.current);
            else return;
            e.accepted = true;
        }

        Column {
            anchors.centerIn: parent
            spacing: 28
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "¿Qué quieres hacer?"
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(24); weight: Font.DemiBold }
            }
            Row {
                spacing: 18
                Repeater {
                    model: menu.actions
                    Column {
                        id: act
                        required property var modelData
                        required property int index
                        readonly property bool on: menu.current === index
                        spacing: 10
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 84; height: 84; radius: 42
                            color: act.on ? Theme.alpha(Theme.accent, 0.18) : actArea.containsMouse ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.06)
                            border { width: act.on ? 1.5 : 1; color: act.on ? Theme.alpha(Theme.accent, 0.7) : Theme.border }
                            Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                            Image {
                                anchors.centerIn: parent
                                source: Qt.resolvedUrl("icons/" + act.modelData.icon + ".svg")
                                sourceSize { width: 56; height: 56 }
                                width: 28; height: 28
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: act.on ? Theme.accent : Theme.text }
                            }
                            MouseArea {
                                id: actArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onEntered: menu.current = act.index
                                onClicked: menu.pick(act.index)
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: act.modelData.title
                            color: act.on ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(14); weight: act.on ? Font.DemiBold : Font.Normal }
                        }
                    }
                }
            }
        }
    }
}
