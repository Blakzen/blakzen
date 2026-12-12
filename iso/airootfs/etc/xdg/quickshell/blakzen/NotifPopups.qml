import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Avisos emergentes abajo a la derecha, encima del reloj de la barra (que es donde luego se guardan),
// en la pantalla activa. El más nuevo, abajo: el más cercano al reloj.
PanelWindow {
    id: win
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    // con el panel de avisos abierto ya se ven en su lista
    visible: Notifs.shown.length > 0 && !Ui.agendaOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-notifs"
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true; right: true }
    // con el panel rápido abierto en esta pantalla salen a su izquierda, para no taparlo
    readonly property bool besidePanel: Ui.panelOpen && Ui.panelScreen === screen?.name
    margins {
        bottom: Theme.barHeight + Theme.gap * 2
        right: Theme.gap + (win.besidePanel ? Math.round(380 * Theme.textScale) + Theme.gap : 0)
    }
    implicitWidth: Math.round(380 * Theme.textScale)
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Column {
        id: stack
        width: parent.width
        spacing: 8
        Repeater {
            model: ScriptModel { values: Notifs.shown.slice() }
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
