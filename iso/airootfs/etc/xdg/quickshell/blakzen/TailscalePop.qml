import Quickshell
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects

// Menú del botón de Tailscale de la barra, como el de la bandeja en Windows: conectar o desconectar,
// este equipo y los demás de la red (un clic copia su dirección), el nodo de salida y la consola.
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
    function show(item) { pop.source = item; pop.copied = ""; pop.visible = true; }
    onVisibleChanged: { Tailscale.menuOpen = visible; if (visible) Tailscale.refresh(); }
    HyprlandFocusGrab { active: pop.visible; windows: [pop]; onCleared: pop.visible = false }
    Connections { target: Ui; function onDesktopClicked() { pop.visible = false } }
    // con el teclado (Super) no hay clic fuera: se cierra al abrir el lanzador o un panel
    Connections {
        target: Ui
        function onLauncherOpenChanged() { if (Ui.launcherOpen) pop.visible = false; }
        function onPanelOpenChanged() { if (Ui.panelOpen) pop.visible = false; }
        function onAgendaOpenChanged() { if (Ui.agendaOpen) pop.visible = false; }
    }

    // la dirección que se acaba de copiar (su fila dice «Copiada» un momento)
    property string copied: ""
    Timer { id: copiedOff; interval: 1600; onTriggered: pop.copied = "" }
    function copy(ip) { Tailscale.copy(ip); copied = ip; copiedOff.restart(); }

    readonly property real maxList: Math.round(46 * 6 * Theme.textScale)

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
    // botón de texto a lo ancho (las acciones del menú)
    component Act: Rectangle {
        id: act
        property string text: ""
        property string icon: ""
        property bool primary: false
        signal clicked()
        width: col.width; height: 38; radius: 8
        color: primary ? (actArea.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent) : actArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: act.clicked()
        Row {
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 10
            Glyph { anchors.verticalCenter: parent.verticalCenter; visible: !!act.icon; icon: act.icon; tint: act.primary ? Theme.onAccent : Theme.dim }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: act.text
                color: act.primary ? Theme.onAccent : Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(13); weight: act.primary ? Font.DemiBold : Font.Normal }
            }
        }
        MouseArea { id: actArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: act.clicked() }
    }
    // un equipo: punto de en línea, nombre y dirección; un clic copia la dirección
    component Device: Rectangle {
        id: dev
        property var peer: null
        property bool here: false
        readonly property bool isCopied: !!peer && pop.copied === peer.ip
        width: col.width; height: 44; radius: 8
        color: devArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: peer ? peer.name + (here ? ", este equipo" : peer.online ? ", en línea" : ", desconectado") + ", " + peer.ip + ". Copiar la dirección" : ""
        Accessible.onPressAction: if (peer) pop.copy(peer.ip)
        Rectangle {
            x: 12; anchors.verticalCenter: parent.verticalCenter
            width: 8; height: 8; radius: 4
            color: dev.here || dev.peer && dev.peer.online ? "#3fb950" : "transparent"
            border { width: 1.5; color: dev.here || dev.peer && dev.peer.online ? "#3fb950" : Theme.alpha(Theme.text, 0.3) }
        }
        Column {
            anchors { left: parent.left; leftMargin: 30; right: copyIcon.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 1
            Text {
                width: parent.width; elide: Text.ElideRight
                text: dev.peer ? dev.peer.name + (dev.here ? " (este equipo)" : "") : ""
                color: dev.here || dev.peer && dev.peer.online ? Theme.text : Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                text: dev.isCopied ? "Dirección copiada" : dev.peer ? dev.peer.ip + (dev.peer.os ? " · " + dev.peer.os : "") : ""
                color: dev.isCopied ? Theme.accent : Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(11.5); features: ({ "tnum": 1 }) }
            }
        }
        Glyph {
            id: copyIcon
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            visible: devArea.containsMouse || dev.isCopied
            icon: dev.isCopied ? "check" : "copy"; tint: Theme.dim; size: 15
        }
        MouseArea { id: devArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (dev.peer) pop.copy(dev.peer.ip) }
    }
    // opción del nodo de salida (con marca la que se usa)
    component ExitOpt: Rectangle {
        id: opt
        property string text: ""
        property string note: ""
        property bool checked: false
        property bool enabled: true
        signal picked()
        width: col.width; height: 36; radius: 8
        color: optArea.containsMouse && enabled ? Theme.hover : "transparent"
        opacity: enabled ? 1 : 0.45
        Accessible.role: Accessible.RadioButton
        Accessible.name: text + (note ? ", " + note : "")
        Accessible.checked: checked
        Accessible.onPressAction: if (enabled) opt.picked()
        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; visible: opt.checked; icon: "check"; tint: Theme.accent; size: 15 }
        Text {
            anchors { left: parent.left; leftMargin: 34; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: opt.text + (opt.note ? "  <font color=\"" + Theme.dim + "\">" + opt.note + "</font>" : "")
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(13) }
        }
        MouseArea { id: optArea; anchors.fill: parent; hoverEnabled: true; cursorShape: opt.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (opt.enabled && !opt.checked) opt.picked() }
    }

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: Theme.surfaceSolid
        border { width: 1; color: Theme.border }
        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }

            // cabecera: logo, nombre, estado y el interruptor
            Item {
                width: parent.width; height: 52
                TailscaleLogo { id: headLogo; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 22; on: Tailscale.connected; tint: Theme.text }
                Column {
                    anchors { left: headLogo.right; leftMargin: 12; right: sw.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { text: "Tailscale"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: Tailscale.working ? "Un momento…" : Tailscale.summary
                        color: Tailscale.connected ? Theme.accent : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                }
                Rectangle {
                    id: sw
                    readonly property bool usable: Tailscale.daemon && !Tailscale.needsLogin && Tailscale.backend !== "NeedsMachineAuth" && !Tailscale.working
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 42; height: 24; radius: 12
                    opacity: usable ? 1 : 0.45
                    color: Tailscale.connected ? Theme.accent : Theme.alpha(Theme.text, 0.18)
                    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: "Conectado a Tailscale"
                    Accessible.checkable: true
                    Accessible.checked: Tailscale.connected
                    Accessible.onToggleAction: if (sw.usable) Tailscale.setConnected(!Tailscale.connected)
                    Accessible.onPressAction: if (sw.usable) Tailscale.setConnected(!Tailscale.connected)
                    Rectangle {
                        y: 3; x: Tailscale.connected ? sw.width - width - 3 : 3
                        width: 18; height: 18; radius: 9
                        color: Tailscale.connected ? Theme.onAccent : "#ffffff"
                        Behavior on x { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
                    }
                    MouseArea { anchors.fill: parent; enabled: sw.usable; cursorShape: Qt.PointingHandCursor; onClicked: Tailscale.setConnected(!Tailscale.connected) }
                }
            }

            // lo que falta para poder usarlo
            Text {
                visible: text !== ""
                x: 10; width: parent.width - 20; bottomPadding: 6
                wrapMode: Text.Wrap
                text: !Tailscale.daemon ? "El servicio de Tailscale no está en marcha."
                    : Tailscale.needsOperator ? "Para conectar y desconectar desde aquí, tu usuario tiene que poder manejar Tailscale. Se pide la contraseña una vez."
                    : Tailscale.backend === "NeedsMachineAuth" ? "Un administrador de tu red de Tailscale tiene que aprobar este equipo."
                    : Tailscale.needsLogin ? "Inicia sesión para unir este equipo a tu red de Tailscale."
                    : Tailscale.error
                color: Tailscale.error && Tailscale.daemon && !Tailscale.needsOperator && !Tailscale.needsLogin ? (Theme.light ? "#b3261e" : "#ff8a8a") : Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12) }
            }
            Act { visible: !Tailscale.daemon; primary: true; text: "Ponerlo en marcha"; icon: "power"; onClicked: Tailscale.startService() }
            Act { visible: Tailscale.daemon && Tailscale.needsOperator; primary: true; text: "Permitir desde la barra"; icon: "lock"; onClicked: Tailscale.allowOperator() }
            Act { visible: Tailscale.daemon && !Tailscale.needsOperator && Tailscale.needsLogin; primary: true; text: "Iniciar sesión"; icon: "user"; onClicked: Tailscale.signIn() }

            // este equipo y los demás
            Sep { visible: !!Tailscale.self && !Tailscale.needsLogin }
            Heading { visible: !!Tailscale.self && !Tailscale.needsLogin; text: "Este equipo" }
            Device { visible: !!Tailscale.self && !Tailscale.needsLogin; peer: Tailscale.self; here: true }
            Heading { visible: Tailscale.peers.length > 0 && !Tailscale.needsLogin; text: "Dispositivos de tu red" }
            Flickable {
                visible: Tailscale.peers.length > 0 && !Tailscale.needsLogin
                width: parent.width
                height: Math.min(peerCol.implicitHeight, pop.maxList)
                contentHeight: peerCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: peerCol
                    width: parent.width
                    Repeater {
                        model: Tailscale.peers
                        Device { required property var modelData; peer: modelData }
                    }
                }
            }

            // nodo de salida: todo lo de internet sale por otro equipo de la red
            Sep { visible: Tailscale.exitOptions.length > 0 && Tailscale.connected }
            Heading { visible: Tailscale.exitOptions.length > 0 && Tailscale.connected; text: "Salida a internet" }
            ExitOpt {
                visible: Tailscale.exitOptions.length > 0 && Tailscale.connected
                text: "Directa, sin nodo de salida"
                checked: !Tailscale.exitNode
                enabled: !Tailscale.working
                onPicked: Tailscale.useExit(null)
            }
            Repeater {
                model: Tailscale.connected ? Tailscale.exitOptions : []
                ExitOpt {
                    required property var modelData
                    text: "Por " + modelData.name
                    note: modelData.online ? "" : "desconectado"
                    checked: modelData.exitActive
                    enabled: modelData.online && !Tailscale.working
                    onPicked: Tailscale.useExit(modelData)
                }
            }

            // cuenta y consola
            Sep { visible: Tailscale.daemon }
            Text {
                visible: Tailscale.user !== "" && !Tailscale.needsLogin
                x: 10; width: parent.width - 20; topPadding: 6; bottomPadding: 2
                elide: Text.ElideRight
                text: Tailscale.user + (Tailscale.tailnet && Tailscale.tailnet !== Tailscale.user ? " · " + Tailscale.tailnet : "")
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12) }
            }
            Act { visible: Tailscale.daemon; text: "Consola de administración"; icon: "globe"; onClicked: { Tailscale.admin(); pop.visible = false; } }
        }
    }
}
