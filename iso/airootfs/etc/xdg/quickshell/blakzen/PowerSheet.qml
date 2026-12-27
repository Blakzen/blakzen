import Quickshell.Wayland
import QtQuick

// Bloquear, suspender, cerrar sesión, reiniciar y apagar: la lista que sale junto al botón de encendido de
// los menús de inicio (Launcher y StartMenu). Ocupa toda la ventana del menú: un clic fuera la cierra.
Item {
    id: sheet
    anchors.fill: parent
    visible: false
    z: 20
    signal closed()
    readonly property var actions: [
        { icon: "lock", title: "Bloquear", run: () => Lock.lock() },
        { icon: "moon", title: "Suspender", run: () => Power.suspend() },
        ...(Power.canHibernate ? [{ icon: "snow", title: "Hibernar", run: () => Power.hibernate() }] : []),
        { icon: "logout", title: "Cerrar sesión", run: () => Power.logout() },
        { icon: "restart", title: "Reiniciar", sep: true, run: () => Power.reboot() },
        { icon: "power", title: "Apagar", run: () => Power.poweroff() }
    ]
    readonly property int windows: ToplevelManager.toplevels.values.length
    // alineada con el borde derecho del botón; encima si está en la mitad de abajo de la pantalla, y si no, debajo
    function openAt(item) {
        const p = item.mapToItem(sheet, 0, 0);
        box.x = Math.max(8, Math.min(sheet.width - box.width - 8, p.x + item.width - box.width));
        box.y = p.y > sheet.height / 2 ? p.y - box.height - 8 : p.y + item.height + 8;
        visible = true;
    }
    function close() { if (!visible) return; visible = false; closed(); }

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: sheet.close() }
    Rectangle {
        id: box
        width: Math.round(236 * Theme.textScale)
        height: rows.implicitHeight + 12
        radius: 14
        color: Theme.contrast ? Theme.window : Qt.tint(Theme.window, Theme.alpha(Theme.text, 0.05))
        border { width: 1; color: Theme.border }
        MouseArea { anchors.fill: parent }
        Column {
            id: rows
            x: 6; y: 6; width: parent.width - 12
            Repeater {
                model: sheet.actions
                Column {
                    id: entry
                    required property var modelData
                    width: rows.width
                    Item {
                        visible: entry.modelData.sep === true
                        width: parent.width; height: 9
                        Rectangle { anchors { left: parent.left; right: parent.right; margins: 8; verticalCenter: parent.verticalCenter } height: 1; color: Theme.line }
                    }
                    Rectangle {
                        width: parent.width; height: Math.round(36 * Theme.textScale); radius: 9
                        color: area.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: entry.modelData.title
                        Accessible.onPressAction: pick()
                        function pick() { const run = entry.modelData.run; sheet.visible = false; Ui.launcherOpen = false; run(); }
                        AccessIcon { id: glyph; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: entry.modelData.icon; size: 18 }
                        Text {
                            anchors { left: glyph.right; leftMargin: 11; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            elide: Text.ElideRight
                            text: entry.modelData.title
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        }
                        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.pick() }
                    }
                }
            }
            // lo que se pierde al cerrar sesión, reiniciar o apagar
            Text {
                visible: sheet.windows > 0
                width: parent.width
                leftPadding: 10; rightPadding: 8; topPadding: 4; bottomPadding: 6
                wrapMode: Text.WordWrap
                text: "Cerrar sesión, reiniciar o apagar cierra " + (sheet.windows === 1 ? "la ventana abierta." : "las " + sheet.windows + " ventanas abiertas.")
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(11.5) }
            }
        }
    }
}
