import Quickshell
import Quickshell.Wayland
import QtQuick

// Oscurece la pantalla poco antes de apagarla por inactividad. No recoge clics: al mover el ratón
// el compositor ya no está inactivo y desaparece.
PanelWindow {
    id: dim
    visible: shade.opacity > 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-dim"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    mask: Region {}

    Rectangle {
        id: shade
        anchors.fill: parent
        color: "black"
        opacity: Ui.dimmed && !Lock.locked ? 0.55 : 0
        Behavior on opacity { NumberAnimation { duration: Ui.dimmed ? 1500 : 150; easing.type: Easing.InOutQuad } }
    }
}
