import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects

// Menú del icono de TailRemote en la barra (como el de Tailscale): compartir el escritorio o dejar
// de hacerlo, la dirección para conectarse (un clic la copia), quién está conectado, su panel y
// cerrarlo todo.
PopupWindow {
    id: pop
    property Item source: null
    visible: false
    anchor.item: source
    anchor.rect.x: source ? source.width - width : 0
    anchor.rect.y: -height - 10
    implicitWidth: Math.round(320 * Theme.textScale)
    implicitHeight: col.implicitHeight + 12
    color: "transparent"
    function show(item) { pop.source = item; pop.copied = false; pop.visible = true; }
    onVisibleChanged: { TailRemote.menuOpen = visible; if (visible) TailRemote.refresh(); }
    HyprlandFocusGrab { active: pop.visible; windows: [pop]; onCleared: pop.visible = false }
    Connections { target: Ui; function onDesktopClicked() { pop.visible = false } }
    Connections {
        target: Ui
        function onLauncherOpenChanged() { if (Ui.launcherOpen) pop.visible = false; }
        function onPanelOpenChanged() { if (Ui.panelOpen) pop.visible = false; }
        function onAgendaOpenChanged() { if (Ui.agendaOpen) pop.visible = false; }
    }

    property bool copied: false
    Timer { id: copiedOff; interval: 1600; onTriggered: pop.copied = false }
    function copyUrl() { TailRemote.copy(TailRemote.url); copied = true; copiedOff.restart(); }

    component Glyph: Image {
        id: glyph
        property string icon: ""
        property color tint: Theme.text
        property int size: 16
        width: size; height: size
        source: icon ? Qt.resolvedUrl("icons/" + icon + ".svg") : ""
        sourceSize { width: size * 2; height: size * 2 }
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1; colorizationColor: glyph.tint }
    }
    component Heading: Text {
        x: 10; height: 28; verticalAlignment: Text.AlignVCenter
        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }
    component Sep: Rectangle { width: col.width - 12; x: 6; height: 1; color: Theme.alpha(Theme.text, 0.08) }
    component Act: Rectangle {
        id: act
        property string text: ""
        property string icon: ""
        signal clicked()
        width: col.width; height: 38; radius: 8
        color: actArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: act.clicked()
        Row {
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 10
            Glyph { anchors.verticalCenter: parent.verticalCenter; visible: !!act.icon; icon: act.icon; tint: Theme.dim }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: act.text
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(13) }
            }
        }
        MouseArea { id: actArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: act.clicked() }
    }

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: Theme.surfaceSolid
        border { width: 1; color: Theme.border }
        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }

            // cabecera: logo, nombre, estado y el interruptor de compartir
            Item {
                width: parent.width; height: 52
                TailRemoteLogo { id: headLogo; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 22; on: TailRemote.running; tint: Theme.text }
                Column {
                    anchors { left: headLogo.right; leftMargin: 12; right: sw.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { text: "TailRemote" + (TailRemote.name ? " · " + TailRemote.name : ""); width: parent.width; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: TailRemote.summary
                        color: TailRemote.running && !TailRemote.networkError ? Theme.accent : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                }
                Rectangle {
                    id: sw
                    readonly property bool usable: !TailRemote.working
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 42; height: 24; radius: 12
                    opacity: usable ? 1 : 0.45
                    color: TailRemote.running ? Theme.accent : Theme.alpha(Theme.text, 0.18)
                    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Compartir el escritorio con TailRemote"
                    Accessible.checkable: true
                    Accessible.checked: TailRemote.running
                    Accessible.onToggleAction: if (sw.usable) TailRemote.setOn(!TailRemote.running)
                    Accessible.onPressAction: if (sw.usable) TailRemote.setOn(!TailRemote.running)
                    Rectangle {
                        y: 3; x: TailRemote.running ? sw.width - width - 3 : 3
                        width: 18; height: 18; radius: 9
                        color: TailRemote.running ? Theme.onAccent : "#ffffff"
                        Behavior on x { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
                    }
                    MouseArea { anchors.fill: parent; enabled: sw.usable; cursorShape: Qt.PointingHandCursor; onClicked: TailRemote.setOn(!TailRemote.running) }
                }
            }

            Text {
                visible: !TailRemote.running && !TailRemote.working
                x: 10; width: parent.width - 20; bottomPadding: 6
                wrapMode: Text.Wrap
                text: "Enciéndelo para ver y manejar este equipo desde el navegador de otro dispositivo de tu red."
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12) }
            }

            // la dirección: un clic la copia
            Sep { visible: TailRemote.running && TailRemote.url !== "" }
            Heading { visible: TailRemote.running && TailRemote.url !== ""; text: "Dirección para conectarse" }
            Rectangle {
                id: urlRow
                visible: TailRemote.running && TailRemote.url !== ""
                width: col.width; height: 40; radius: 8
                color: urlArea.containsMouse ? Theme.hover : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: TailRemote.url + ". Copiar la dirección"
                Accessible.onPressAction: pop.copyUrl()
                Text {
                    anchors { left: parent.left; leftMargin: 12; right: urlIcon.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    elide: Text.ElideMiddle
                    text: pop.copied ? "Dirección copiada" : TailRemote.url
                    color: pop.copied ? Theme.accent : Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                }
                Glyph {
                    id: urlIcon
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    icon: pop.copied ? "check" : "copy"; tint: Theme.dim; size: 15
                }
                MouseArea { id: urlArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pop.copyUrl() }
            }

            // quién está mirando
            Heading { visible: TailRemote.viewers.length > 0; text: "Conectados ahora" }
            Repeater {
                model: TailRemote.viewers
                Item {
                    required property string modelData
                    width: col.width; height: 30
                    Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: "#3fb950" }
                    Text {
                        anchors { left: parent.left; leftMargin: 30; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: modelData
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(12.5); features: ({ "tnum": 1 }) }
                    }
                }
            }

            // su ventana y cerrar
            Sep {}
            Act { text: TailRemote.panelOpen ? "Ir al panel" : "Abrir el panel"; icon: "window"; onClicked: { TailRemote.openPanel(); pop.visible = false; } }
            Act { visible: TailRemote.panelOpen; text: "Cerrar el panel"; icon: "win-close"; onClicked: TailRemote.closePanel() }
            Act {
                visible: TailRemote.running || TailRemote.panelOpen
                text: "Cerrar TailRemote"; icon: "power"
                onClicked: { TailRemote.quit(); pop.visible = false; }
            }
        }
    }
}
