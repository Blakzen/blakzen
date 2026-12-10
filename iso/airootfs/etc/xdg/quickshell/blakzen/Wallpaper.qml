import Quickshell
import Quickshell.Wayland
import QtQuick

// Fondo del escritorio (el dibujo está en Backdrop.qml).
PanelWindow {
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "blakzen-wallpaper"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.bg

    Backdrop { anchors.fill: parent }
}
