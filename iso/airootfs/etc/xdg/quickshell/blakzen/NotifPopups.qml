import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Avisos emergentes arriba a la derecha, en la pantalla activa. El más nuevo, arriba.
PanelWindow {
    id: win
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Notifs.shown.length > 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-notifs"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; right: true }
    margins { top: Theme.gap; right: Theme.gap }
    implicitWidth: 380
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Column {
        id: stack
        width: parent.width
        spacing: 8
        Repeater {
            model: ScriptModel { values: Notifs.shown.slice().reverse() }
            NotifCard {
                id: card
                required property var modelData
                n: modelData
                popup: true
                now: clock.date.getTime()
                onTimedOut: Notifs.hide(modelData)
                // entra deslizándose desde la derecha
                opacity: 0
                transform: Translate { id: slide; x: 40 }
                Component.onCompleted: {
                    enter.start();
                    // lector de pantalla: el aviso se lee al llegar (sin etiquetas HTML del cuerpo)
                    if (A11y.reader && modelData) {
                        const body = (modelData.body || "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();
                        const msg = "Aviso de " + (modelData.appName || "una app") + ": " + (modelData.summary || "") + (body ? ". " + body : "");
                        Qt.callLater(() => card.Accessible.announce(msg));
                    }
                }
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: card; property: "opacity"; to: 1; duration: Theme.dur(180); easing.type: Easing.OutCubic }
                    NumberAnimation { target: slide; property: "x"; to: 0; duration: Theme.dur(260); easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
