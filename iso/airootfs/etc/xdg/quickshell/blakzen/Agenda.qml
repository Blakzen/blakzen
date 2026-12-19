import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects

// Avisos y calendario: el panel que abre el botón de fecha y hora de la barra. Arriba, los avisos
// guardados (Notifs), agrupados por app, con «Borrar todo» y No molestar; debajo, el calendario del mes.
PanelWindow {
    id: agenda
    required property var bar

    // solo en una pantalla (Ui.agendaScreen); si esa ya no está, en la primera
    visible: Ui.agendaOpen && (screen?.name === Ui.agendaScreen
                               || !Quickshell.screens.some(s => s.name === Ui.agendaScreen) && screen === Quickshell.screens[0])
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-agenda"
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true; right: true }
    margins { bottom: Theme.barHeight + Theme.gap * 2; right: Theme.gap }
    implicitWidth: Math.round(380 * Theme.textScale)      // crece con el texto (Accesibilidad)
    implicitHeight: column.implicitHeight + 28
    color: "transparent"

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property var es: Qt.locale("es_ES")
    property var openGroups: []         // apps con su grupo de avisos desplegado
    // mes que enseña el calendario, contado desde el actual (0 = este mes)
    property int monthOffset: 0
    // al abrirlo, los avisos pasan a estar vistos y los emergentes se retiran (ya están en la lista)
    function seen() { Notifs.unread = 0; if (Notifs.popups.length) Notifs.popups = []; }
    onVisibleChanged: if (visible) seen(); else { openGroups = []; monthOffset = 0; }
    Connections {
        target: agenda.visible ? Notifs : null
        function onUnreadChanged() { if (Notifs.unread > 0) agenda.seen() }
    }

    // un clic fuera del panel o de la barra lo cierra
    HyprlandFocusGrab {
        active: agenda.visible
        windows: [agenda, agenda.bar]
        onCleared: Ui.agendaOpen = false
    }
    Connections { target: Ui; function onDesktopClicked() { Ui.agendaOpen = false } }

    // ── calendario: seis semanas fijas (el panel no cambia de alto al pasar de mes), de lunes a domingo ──
    readonly property date today: clock.date
    readonly property date month: new Date(today.getFullYear(), today.getMonth() + monthOffset, 1)
    readonly property var days: {
        const y = month.getFullYear(), m = month.getMonth();
        const lead = (new Date(y, m, 1).getDay() + 6) % 7;        // días del mes anterior hasta el lunes
        const out = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(y, m, 1 - lead + i);
            out.push({ n: d.getDate(), other: d.getMonth() !== m, date: d,
                       today: d.getDate() === today.getDate() && d.getMonth() === today.getMonth() && d.getFullYear() === today.getFullYear() });
        }
        return out;
    }

    component Label: Text {
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }
    component Icon: Image {
        id: icon
        property string name
        property color tint: Theme.text
        property int size: 18
        source: name ? Qt.resolvedUrl("icons/" + name + ".svg") : ""
        sourceSize { width: size * 2; height: size * 2 }
        width: size; height: size
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1; colorizationColor: icon.tint }
    }
    // texto que se pulsa («Borrar todo», «Hoy»)
    component TextButton: Text {
        id: tb
        signal clicked()
        color: tbArea.containsMouse ? Theme.text : Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium }
        MouseArea { id: tbArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tb.clicked() }
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: tb.clicked()
    }
    component ArrowButton: Rectangle {
        id: ab
        property string label
        property bool back: false
        signal clicked()
        width: 28; height: 28; radius: 9
        color: abArea.containsMouse ? Theme.hover : "transparent"
        Icon { anchors.centerIn: parent; name: "chevron"; size: 15; tint: abArea.containsMouse ? Theme.text : Theme.dim; rotation: ab.back ? 180 : 0 }
        MouseArea { id: abArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ab.clicked() }
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: ab.clicked()
    }

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Theme.window
        border { width: 1; color: Theme.border }

        Column {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 12

            // fecha de hoy y No molestar
            Item {
                width: parent.width; height: 32
                Text {
                    anchors { left: parent.left; leftMargin: 4; right: dnd.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: agenda.es.toString(clock.date, "dddd, d 'de' MMMM")
                    elide: Text.ElideRight
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold }
                }
                Rectangle {
                    id: dnd
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 32; height: 32; radius: 16
                    color: Notifs.dnd ? Theme.alpha(Theme.accent, dndArea.containsMouse ? 0.26 : 0.16)
                                      : dndArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.hover
                    Icon { anchors.centerIn: parent; name: Notifs.dnd ? "bell-off" : "bell"; tint: Notifs.dnd ? Theme.accent : Theme.dim }
                    MouseArea { id: dndArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notifs.setDnd(!Notifs.dnd) }
                    Accessible.role: Accessible.Button
                    Accessible.name: "No molestar: " + (Notifs.dnd ? "encendido" : "apagado")
                    Accessible.onPressAction: Notifs.setDnd(!Notifs.dnd)
                }
            }

            Item {
                width: parent.width; height: Theme.px(18)
                Label { anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter } text: "Avisos" }
                TextButton {
                    visible: Notifs.list.length > 0
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    text: "Borrar todo"
                    onClicked: Notifs.clear()
                }
            }

            Text {
                visible: Notifs.list.length === 0
                width: parent.width
                leftPadding: 4; bottomPadding: 4
                text: Notifs.dnd ? "No molestar está encendido: los avisos se guardan aquí sin salir en pantalla" : "Nada nuevo"
                wrapMode: Text.WordWrap
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(13) }
            }

            Flickable {
                visible: Notifs.list.length > 0
                width: parent.width
                // en pantallas bajas la lista cede el sitio al calendario
                height: Math.min(notifCol.implicitHeight, Math.max(120, Math.min(360, (agenda.screen?.height ?? 1080) - 520)))
                contentHeight: notifCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: notifCol
                    width: parent.width
                    spacing: 8
                    // una app con un aviso: su ficha. Con varios: una fila «App · N avisos» que los despliega
                    Repeater {
                        model: Notifs.groups
                        Column {
                            id: grp
                            required property var modelData
                            readonly property bool many: modelData.items.length > 1
                            readonly property bool open: agenda.openGroups.indexOf(modelData.app) >= 0
                            function toggle() {
                                agenda.openGroups = open ? agenda.openGroups.filter(a => a !== modelData.app)
                                                         : agenda.openGroups.concat([modelData.app]);
                            }
                            width: notifCol.width
                            spacing: 6
                            Rectangle {
                                visible: grp.many
                                width: parent.width; height: 36; radius: 10
                                color: Theme.alpha(Theme.text, grpArea.containsMouse ? 0.07 : 0.03)
                                MouseArea { id: grpArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: grp.toggle() }
                                Text {
                                    anchors { left: parent.left; leftMargin: 12; right: grpClear.visible ? grpClear.left : grpChevron.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: grp.modelData.app + " · " + grp.modelData.items.length + " avisos"
                                    elide: Text.ElideRight
                                    color: grpArea.containsMouse ? Theme.text : Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                                }
                                TextButton {
                                    id: grpClear
                                    visible: grp.open
                                    anchors { right: grpChevron.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    text: "Borrar los " + grp.modelData.items.length
                                    onClicked: Notifs.clearGroup(grp.modelData)
                                }
                                Icon {
                                    id: grpChevron
                                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    name: "chevron"; size: 15; tint: Theme.dim
                                    rotation: grp.open ? 270 : 90
                                    Behavior on rotation { NumberAnimation { duration: Theme.dur(150) } }
                                }
                                Accessible.role: Accessible.Button
                                Accessible.name: grp.modelData.app + ": " + grp.modelData.items.length + " avisos, " + (grp.open ? "desplegados" : "plegados")
                                Accessible.onPressAction: grp.toggle()
                            }
                            Repeater {
                                model: ScriptModel { values: !grp.many || grp.open ? grp.modelData.items : [] }
                                NotifCard { required property var modelData; n: modelData; now: clock.date.getTime() }
                            }
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.line }

            // calendario
            Column {
                width: parent.width
                spacing: 6
                Item {
                    width: parent.width; height: 28
                    Text {
                        anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                        text: agenda.es.toString(agenda.month, "MMMM 'de' yyyy")
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                    }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        TextButton {
                            visible: agenda.monthOffset !== 0
                            anchors.verticalCenter: parent.verticalCenter
                            rightPadding: 8
                            text: "Hoy"
                            onClicked: agenda.monthOffset = 0
                        }
                        ArrowButton { back: true; label: "Mes anterior"; onClicked: agenda.monthOffset-- }
                        ArrowButton { label: "Mes siguiente"; onClicked: agenda.monthOffset++ }
                    }
                }
                Grid {
                    id: grid
                    width: parent.width
                    columns: 7
                    rowSpacing: 2
                    readonly property real cell: width / 7
                    Repeater {
                        model: ["L", "M", "X", "J", "V", "S", "D"]
                        Text {
                            required property string modelData
                            width: grid.cell; height: 22
                            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                            text: modelData
                            color: Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(11.5); weight: Font.DemiBold }
                        }
                    }
                    Repeater {
                        model: agenda.days
                        Item {
                            required property var modelData
                            width: grid.cell; height: 30
                            Rectangle {
                                anchors.centerIn: parent
                                width: 28; height: 28; radius: 14
                                color: modelData.today ? Theme.accent : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.n
                                    color: modelData.today ? Theme.onAccent : modelData.other ? Theme.alpha(Theme.dim, 0.7) : Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(13); weight: modelData.today ? Font.Bold : Font.Normal; features: { "tnum": 1 } }
                                }
                            }
                            Accessible.role: Accessible.StaticText
                            Accessible.name: agenda.es.toString(modelData.date, "dddd d 'de' MMMM") + (modelData.today ? ", hoy" : "")
                        }
                    }
                }
            }
        }
    }
}
