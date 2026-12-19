import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import QtQuick

// Agente de polkit: cuando una app o Ajustes necesita permisos de administrador, pide aquí la
// contraseña. Dice quién lo pide y para qué, y de quién es la contraseña que hay que escribir.
Scope {
    id: root

    PolkitAgent { id: agent }
    readonly property var flow: agent.flow
    property bool wrong: false
    property bool details: false
    property bool reveal: false

    Connections {
        target: root.flow
        function onAuthenticationFailed() { root.wrong = true; pass.text = ""; shake.restart(); }
        function onIsResponseRequiredChanged() { if (root.flow && root.flow.isResponseRequired) pass.forceActiveFocus(); }
    }
    onFlowChanged: { wrong = false; details = false; reveal = false; pass.text = ""; }

    CapsLock { id: caps; active: win.visible }

    // qué se quiere hacer, en español, para las acciones habituales (polkit lo da en inglés si no hay
    // traducción): completa «… quiere …»
    readonly property var purposes: ({
        "org.freedesktop.timedate1.set-timezone": "cambiar la zona horaria",
        "org.freedesktop.timedate1.set-ntp": "activar o desactivar la hora automática",
        "org.freedesktop.timedate1.set-time": "cambiar la hora del sistema",
        "org.freedesktop.timedate1.set-local-rtc": "cambiar cómo guarda la hora el reloj del equipo",
        "org.freedesktop.hostname1.set-static-hostname": "cambiar el nombre del equipo",
        "org.freedesktop.hostname1.set-hostname": "cambiar el nombre del equipo",
        "org.freedesktop.locale1.set-locale": "cambiar el idioma del sistema",
        "org.freedesktop.locale1.set-keyboard": "cambiar el teclado del sistema",
        "org.freedesktop.NetworkManager.settings.modify.system": "cambiar una conexión de red de todo el sistema",
        "org.freedesktop.NetworkManager.network-control": "controlar las conexiones de red",
        "org.freedesktop.udisks2.filesystem-mount-system": "abrir un disco del sistema",
        "org.freedesktop.login1.power-off-multiple-sessions": "apagar el equipo con otras sesiones abiertas",
        "org.freedesktop.login1.reboot-multiple-sessions": "reiniciar el equipo con otras sesiones abiertas",
        "net.reactivated.fprint.device.enroll": "registrar o borrar tus huellas"
    })
    // lo que añade PAM: si es del lector de huellas, dicho a nuestra manera y con la salida de la contraseña
    readonly property string supplementary: {
        const m = flow ? flow.supplementaryMessage : "";
        if (!Huellas.isFinger(m)) return m;
        const s = Huellas.say(m);
        return s === Huellas.placeText ? s + ", o espera unos segundos para escribir la contraseña." : s;
    }
    // PAM está esperando el dedo (pam_fprintd): la contraseña llega después
    readonly property bool fingerWait: flow !== null && !flow.isResponseRequired && Huellas.isFinger(flow.supplementaryMessage)
    readonly property bool exec: flow !== null && flow.actionId === "org.freedesktop.policykit.exec"
    // con pkexec polkit solo dice «ejecutar un programa»: quien lo lanza desde el shell deja el motivo
    // en Ui.authHint («Para instalar X.»)
    readonly property string purpose: {
        if (!flow) return "";
        if (exec) return Ui.authHint ? Ui.authHint.replace(/^Para\s+/, "").replace(/\.\s*$/, "") : "hacer un cambio en el sistema";
        return purposes[flow.actionId] || "";
    }
    // quién lo pide: polkit no lo dice; si es cosa de una ventana de Blakzen abierta, es esa
    // (las apps de Blakzen en otro proceso lo dicen en Ui.authWho junto con el motivo)
    readonly property string who: exec && Ui.authWho ? Ui.authWho
                                : Ui.appShown("ajustes") ? "Ajustes" : Ui.appShown("tienda") ? "La Tienda" : Ui.appShown("instalador") ? "El instalador"
                                : exec && Ui.authHint ? "Blakzen" : "Una app"
    readonly property string title: purpose ? who + " quiere " + purpose : who + " pide permiso de administrador"
    // de quién es la contraseña: polkit elige a un administrador, que puede no ser quien está sentado
    readonly property string me: Quickshell.env("USER") ?? ""
    readonly property string ownerLogin: { const i = flow ? flow.selectedIdentity : null; return i ? (i.string || i.name || "") : ""; }
    readonly property bool other: ownerLogin !== "" && ownerLogin !== me
    readonly property string owner: {
        const i = flow ? flow.selectedIdentity : null;
        return other ? ((i && i.displayName) || ownerLogin) : Lock.userName;
    }

    function submit() { if (flow && flow.isResponseRequired && pass.text.length) flow.submit(pass.text); }
    function cancel() { if (flow) flow.cancelAuthenticationRequest(); }

    PanelWindow {
        id: win
        visible: agent.isActive && root.flow !== null
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "blakzen-auth"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        onVisibleChanged: if (visible) pass.forceActiveFocus()

        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, Theme.light ? 0.3 : 0.45) }
        MouseArea { anchors.fill: parent }      // lo de detrás no recibe clics

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.round(440 * Theme.textScale)
            height: body.implicitHeight + 44
            radius: 18
            color: Theme.window
            border { width: 1; color: Theme.border }
            SequentialAnimation on anchors.horizontalCenterOffset {
                id: shake; running: false
                NumberAnimation { to: -10; duration: Theme.dur(50) }
                NumberAnimation { to: 10; duration: Theme.dur(70) }
                NumberAnimation { to: -6; duration: Theme.dur(60) }
                NumberAnimation { to: 0; duration: Theme.dur(50) }
            }

            Column {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
                spacing: 16

                // quién y para qué
                Item {
                    width: parent.width
                    height: Math.max(44, heading.implicitHeight)
                    Rectangle {
                        id: badge
                        width: 44; height: 44; radius: 12
                        color: Theme.alpha(Theme.text, 0.07)
                        AccessIcon { anchors.centerIn: parent; name: "lock"; size: 22 }
                    }
                    Column {
                        id: heading
                        anchors { left: badge.right; leftMargin: 14; right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 3
                        Text {
                            width: parent.width
                            text: root.title
                            wrapMode: Text.WordWrap
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.DemiBold }
                        }
                        // una acción sin traducir: lo que dice polkit, tal cual
                        Text {
                            width: parent.width
                            visible: !root.purpose && text.length > 0
                            text: root.flow ? root.flow.message : ""
                            wrapMode: Text.WordWrap
                            color: Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        }
                        Text {
                            width: parent.width
                            text: root.other ? "Escribe la contraseña de " + root.owner + " para permitirlo."
                                : root.fingerWait ? "Usa tu huella o tu contraseña para permitirlo." : "Escribe tu contraseña para permitirlo."
                            wrapMode: Text.WordWrap
                            color: Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        }
                    }
                }

                // la contraseña y de quién es. Sin contorno de acento: el foco se ve en el fondo, algo
                // más claro, y en el cursor
                Rectangle {
                    width: parent.width; height: Math.round(48 * Math.max(1, Theme.textScale * 0.9)); radius: 12
                    color: Theme.alpha(Theme.text, pass.activeFocus ? 0.09 : 0.05)
                    border { width: 1; color: root.wrong ? Theme.alpha("#ff8a8a", 0.8) : Theme.line }
                    Rectangle {
                        id: face
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 28; height: 28; radius: 14
                        color: Theme.alpha(Theme.accent, 0.16)
                        Text {
                            anchors.centerIn: parent
                            text: root.owner.charAt(0).toUpperCase()
                            color: Theme.accent
                            font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Bold }
                        }
                    }
                    TextInput {
                        id: pass
                        anchors { left: face.right; leftMargin: 10; right: eye.left; rightMargin: 6; top: parent.top; bottom: parent.bottom }
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: root.reveal || root.flow && root.flow.responseVisible ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.accent, 0.4)
                        selectedTextColor: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(15) }
                        clip: true
                        enabled: root.flow !== null && root.flow.isResponseRequired
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Contraseña de " + root.owner
                        Accessible.description: root.title
                        Accessible.passwordEdit: echoMode === TextInput.Password
                        onTextEdited: root.wrong = false
                        onAccepted: root.submit()
                        Keys.onEscapePressed: root.cancel()
                        Keys.onPressed: e => { if (e.key === Qt.Key_CapsLock) caps.check() }
                        Text {
                            visible: !parent.text
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; elide: Text.ElideRight
                            text: "Contraseña de " + root.owner
                            color: Theme.dim
                            font: parent.font
                        }
                    }
                    Rectangle {
                        id: eye
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        width: 36; height: 36; radius: 10
                        color: root.reveal ? Theme.alpha(Theme.text, 0.1) : eyeArea.containsMouse ? Theme.alpha(Theme.text, 0.06) : "transparent"
                        AccessIcon { anchors.centerIn: parent; name: "eye"; size: 20; color: root.reveal ? Theme.text : Theme.dim }
                        MouseArea {
                            id: eyeArea
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: "Ver la contraseña"
                            Accessible.checked: root.reveal
                            onClicked: { root.reveal = !root.reveal; pass.forceActiveFocus() }
                        }
                    }
                }

                // error, lo que añada polkit y Bloq Mayús
                Column {
                    width: parent.width
                    spacing: 6
                    visible: note.text !== "" || caps.on
                    Text {
                        id: note
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: root.wrong ? "Contraseña incorrecta. Vuelve a probar."
                            : root.flow && root.flow.supplementaryMessage ? root.supplementary : ""
                        color: root.wrong || (root.flow && root.flow.supplementaryIsError) ? (Theme.light ? "#c62f2f" : "#ff8a8a") : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Row {
                        visible: caps.on
                        spacing: 7
                        AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: "caps"; size: 16; color: Theme.light ? "#8a5a00" : "#ffc46b" }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Bloq Mayús activado"
                            color: Theme.light ? "#8a5a00" : "#ffc46b"
                            font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
                        }
                    }
                }

                // lo que polkit sabe de la petición, para quien quiera comprobarlo
                Rectangle {
                    visible: root.details
                    width: parent.width
                    height: detailCol.implicitHeight + 20
                    radius: 10
                    color: Theme.alpha(Theme.text, 0.05)
                    Column {
                        id: detailCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                        spacing: 6
                        Repeater {
                            model: [["Acción", root.flow ? root.flow.actionId : ""], ["Mensaje de polkit", root.flow ? root.flow.message : ""],
                                    ["Cuenta", root.ownerLogin || root.me]].filter(r => r[1])
                            Column {
                                id: detail
                                required property var modelData
                                width: detailCol.width
                                spacing: 1
                                Text { text: detail.modelData[0]; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(11.5) } }
                                Text {
                                    width: parent.width
                                    text: detail.modelData[1]
                                    wrapMode: Text.WrapAnywhere
                                    color: Theme.text
                                    font { family: detail.modelData[0] === "Acción" ? Theme.mono : Theme.ui; pixelSize: Theme.px(12.5) }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width; height: 40
                    Row {
                        id: detailRow
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Detalles"
                            color: detailArea.containsMouse ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: "chevron"; size: 14; color: Theme.dim; rotation: root.details ? -90 : 90 }
                    }
                    MouseArea {
                        id: detailArea
                        anchors { fill: detailRow; margins: -8 }
                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.Button
                        Accessible.name: root.details ? "Ocultar los detalles" : "Ver los detalles"
                        onClicked: { root.details = !root.details; pass.forceActiveFocus() }
                    }
                    Row {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Repeater {
                            model: [{ text: "Cancelar", key: "Esc", primary: false }, { text: "Autorizar", key: "Intro", primary: true }]
                            Rectangle {
                                id: button
                                required property var modelData
                                width: bRow.implicitWidth + 28; height: 40; radius: 11
                                color: modelData.primary ? (bArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
                                     : Theme.alpha(Theme.text, bArea.containsMouse ? 0.14 : 0.08)
                                opacity: modelData.primary && !pass.text ? 0.5 : 1
                                Row {
                                    id: bRow
                                    anchors.centerIn: parent
                                    spacing: 9
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: button.modelData.text
                                        color: button.modelData.primary ? Theme.onAccent : Theme.text
                                        font { family: Theme.ui; pixelSize: Theme.px(14); weight: button.modelData.primary ? Font.DemiBold : Font.Medium }
                                    }
                                    KeyCap { anchors.verticalCenter: parent.verticalCenter; text: button.modelData.key; ink: button.modelData.primary ? Theme.onAccent : Theme.text }
                                }
                                MouseArea {
                                    id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    Accessible.role: Accessible.Button
                                    Accessible.name: button.modelData.text
                                    onClicked: button.modelData.primary ? root.submit() : root.cancel()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
