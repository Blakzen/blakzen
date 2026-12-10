import Quickshell
import Quickshell.Wayland
import QtQuick

// Cortina del color de la pantalla de arranque que se desvanece al iniciar:
// el escritorio aparece con un fundido en vez de de golpe.
PanelWindow {
    id: curtain
    property real level: 1

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-fade"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.alpha(Theme.bg, level)
    visible: level > 0

    SequentialAnimation {
        running: true
        PauseAnimation { duration: Theme.dur(250) }
        NumberAnimation { target: curtain; property: "level"; to: 0; duration: Theme.dur(700); easing.type: Easing.InOutCubic }
    }
}
