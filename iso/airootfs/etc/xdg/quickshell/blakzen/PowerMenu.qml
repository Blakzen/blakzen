import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Menú de apagado, con dos formas:
//  · con la tecla de encendido (si en Ajustes → Energía está en «Preguntar») o el atajo: centrado, a
//    toda pantalla. ← → o Tab para moverse, Intro para elegir, Esc o un clic fuera para cancelar.
//  · con el ratón, desde el botón del pie del panel rápido (Ui.powerMenuFromPanel): una lista junto a
//    ese botón; el panel se queda abierto detrás.
PanelWindow {
    id: menu
    readonly property bool list: Ui.powerMenuFromPanel
    screen: (list ? Quickshell.screens.find(s => s.name === Ui.panelScreen) : null)
            ?? Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Ui.powerMenuOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-power"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    // closes: cierra las ventanas abiertas (se avisa de cuántas); sep: raya encima, en la lista
    readonly property var actions: [
        { icon: "lock", title: "Bloquear", key: "Super L", run: () => Lock.lock() },
        { icon: "moon", title: "Suspender", run: () => Power.suspend() },
        ...(Power.canHibernate ? [{ icon: "snow", title: "Hibernar", run: () => Power.hibernate() }] : []),
        { icon: "logout", title: "Cerrar sesión", closes: true, run: () => Power.logout() },
        { icon: "restart", title: "Reiniciar", closes: true, sep: true, run: () => Power.reboot() },
        { icon: "power", title: "Apagar", closes: true, run: () => Power.poweroff() }
    ]
    readonly property int count: actions.length
    readonly property int windows: ToplevelManager.toplevels.values.length
    // Al abrirse no queda elegido «Apagar»: tecla de encendido e Intro por reflejo (o un Intro que ya
    // iba de camino mientras se escribía) cerraría todo sin preguntar. Centrado empieza en «Suspender»,
    // que no pierde nada; la lista, abierta con el ratón, sin nada elegido.
    property int current: 1
    property bool armed: false          // Intro no cuenta hasta un instante después de abrirse
    Timer { id: arm; interval: 350; onTriggered: menu.armed = true }
    onVisibleChanged: {
        if (visible) { current = list ? -1 : 1; armed = false; arm.restart(); keys.forceActiveFocus(); }
        else Ui.powerMenuFromPanel = false;
    }
    function close() { Ui.powerMenuOpen = false; }
    function pick(i) {
        if (i < 0 || i >= count) return;
        const a = actions[i];
        // lo que se elige aquí sustituye a lo que hubiera abierto: el panel también se cierra
        Ui.powerMenuOpen = false; Ui.panelOpen = false;
        a.run();
    }
    function move(d) { current = current < 0 ? (d > 0 ? 0 : count - 1) : (current + d + count) % count; }

    // fondo: oscurecido en la forma centrada; en la lista solo recoge el clic de fuera
    Rectangle {
        anchors.fill: parent
        color: menu.list ? "transparent" : Theme.alpha(Theme.bg, Theme.contrast ? 0.9 : 0.72)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: menu.close() }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            const back = e.key === Qt.Key_Backtab || e.key === (menu.list ? Qt.Key_Up : Qt.Key_Left);
            const fwd = e.key === Qt.Key_Tab || e.key === (menu.list ? Qt.Key_Down : Qt.Key_Right);
            if (e.key === Qt.Key_Escape) menu.close();
            else if (back) menu.move(-1);
            else if (fwd) menu.move(1);
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (menu.armed && !e.isAutoRepeat) menu.pick(menu.current); }
            else return;
            e.accepted = true;
        }

        // ── centrado ────────────────────────────────────
        Column {
            anchors.centerIn: parent
            visible: !menu.list
            spacing: 26
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "¿Qué quieres hacer?"
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(24); weight: Font.DemiBold }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                Repeater {
                    model: menu.list ? [] : menu.actions
                    Column {
                        id: act
                        required property var modelData
                        required property int index
                        readonly property bool on: menu.current === index
                        width: Math.round(100 * Theme.textScale)
                        spacing: 10
                        // lo elegido va relleno de acento, sin contorno
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 84; height: 84; radius: 42
                            color: act.on ? Theme.accent : Theme.alpha(Theme.text, actArea.containsMouse ? 0.14 : 0.09)
                            border { width: Theme.contrast && !act.on ? 1 : 0; color: Theme.border }
                            Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                            AccessIcon { anchors.centerIn: parent; name: act.modelData.icon; size: 28; color: act.on ? Theme.onAccent : Theme.text }
                            MouseArea {
                                id: actArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.Button
                                Accessible.name: act.modelData.title
                                onClicked: menu.pick(act.index)
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: act.modelData.title
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(14); weight: act.on ? Font.DemiBold : Font.Normal }
                        }
                    }
                }
            }
            // lo que se pierde con lo elegido; su sitio está siempre, para que nada salte
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                readonly property bool shown: menu.windows > 0 && menu.current >= 0 && menu.actions[menu.current].closes === true
                opacity: shown ? 1 : 0
                text: menu.windows === 1 ? "Se cerrará la ventana abierta." : "Se cerrarán las " + menu.windows + " ventanas abiertas."
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(14) }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 20
                opacity: 0.85
                Repeater {
                    model: [[["←", "→"], "elegir"], [["Intro"], "confirmar"], [["Esc"], "cancelar"]]
                    Row {
                        id: hint
                        required property var modelData
                        spacing: 6
                        Repeater {
                            model: hint.modelData[0]
                            KeyCap { required property string modelData; anchors.verticalCenter: parent.verticalCenter; text: modelData }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: hint.modelData[1]
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                        }
                    }
                }
            }
        }

        // ── lista junto al botón del pie del panel rápido ──
        // El panel (QuickPanel.qml) va a Theme.gap del borde derecho y encima de la barra, con 14 de
        // margen interior y el pie de 34 de alto: la lista se alinea con su borde derecho, 8 por encima.
        Rectangle {
            id: sheet
            visible: menu.list
            anchors {
                right: parent.right; rightMargin: Theme.gap + 14
                bottom: parent.bottom; bottomMargin: Theme.barHeight + Theme.gap * 2 + 14 + 34 + 8
            }
            width: Math.round(248 * Theme.textScale)
            height: items.implicitHeight + 12
            radius: 14
            color: Theme.contrast ? Theme.window : Qt.tint(Theme.window, Theme.alpha(Theme.text, 0.04))
            border { width: 1; color: Theme.border }
            // sombra corta: la lista queda sobre el panel, que es del mismo color
            Rectangle {
                z: -1
                anchors { fill: parent; margins: -1; topMargin: 6; bottomMargin: -8 }
                radius: parent.radius + 2
                color: Qt.rgba(0, 0, 0, Theme.light ? 0.12 : 0.35)
            }
            MouseArea { anchors.fill: parent }      // un clic entre las filas no lo cierra
            Column {
                id: items
                x: 6; y: 6
                width: parent.width - 12
                Repeater {
                    model: menu.list ? menu.actions : []
                    Column {
                        id: entry
                        required property var modelData
                        required property int index
                        width: items.width
                        Item {
                            visible: entry.modelData.sep === true
                            width: parent.width; height: 9
                            Rectangle { anchors { left: parent.left; right: parent.right; margins: 8; verticalCenter: parent.verticalCenter } height: 1; color: Theme.line }
                        }
                        Rectangle {
                            width: parent.width; height: Math.round(36 * Theme.textScale); radius: 9
                            color: menu.current === entry.index ? Theme.alpha(Theme.text, Theme.contrast ? 0.2 : 0.08) : "transparent"
                            AccessIcon { id: entryIcon; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: entry.modelData.icon; size: 18 }
                            Text {
                                anchors { left: entryIcon.right; leftMargin: 11; right: entryKey.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideRight
                                text: entry.modelData.title
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                            }
                            Text {
                                id: entryKey
                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                text: entry.modelData.key ?? ""
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(12) }
                            }
                            MouseArea {
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: entry.modelData.title
                                onEntered: menu.current = entry.index
                                onClicked: menu.pick(entry.index)
                            }
                        }
                    }
                }
            }
        }
    }
}
