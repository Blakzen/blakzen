import Quickshell
import Quickshell.Wayland
import QtQuick

// Con un menú de la barra abierto (iconos de segundo plano, Tailscale, clic derecho en una app…), una capa
// invisible sobre toda la pantalla menos la barra: un clic en cualquier sitio lo cierra. HyprlandFocusGrab
// no sirve aquí: con ventanas emergentes (PopupWindow) no avisa de los clics de fuera.
PanelWindow {
    id: away
    visible: Ui.barMenuScreen !== ""
    WlrLayershell.layer: WlrLayer.Top        // encima de las ventanas y debajo de los menús de la barra
    WlrLayershell.namespace: "blakzen-clickaway"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    mask: Region { width: away.width; height: Math.max(0, away.height - Theme.barHeight - Theme.gap) }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: Ui.desktopClicked()
    }
}
