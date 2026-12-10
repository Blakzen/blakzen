import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import QtQuick
import QtQuick.Effects

// Agente de polkit: cuando una app o Ajustes necesita permisos de administrador,
// pide aquí la contraseña (cambiar la zona horaria, la hora automática, etc.).
Scope {
    id: root

    PolkitAgent { id: agent }
    readonly property var flow: agent.flow
    property bool wrong: false

    Connections {
        target: root.flow
        function onAuthenticationFailed() { root.wrong = true; pass.text = ""; shake.restart(); }
        function onIsResponseRequiredChanged() { if (root.flow && root.flow.isResponseRequired) pass.forceActiveFocus(); }
    }
    onFlowChanged: { wrong = false; pass.text = ""; }

    // mensajes en español para las acciones habituales (polkit los da en inglés si no hay traducción)
    readonly property var messages: ({
        "org.freedesktop.timedate1.set-timezone": "Para cambiar la zona horaria del sistema.",
        "org.freedesktop.timedate1.set-ntp": "Para activar o desactivar la hora automática.",
        "org.freedesktop.timedate1.set-time": "Para cambiar la hora del sistema.",
        "org.freedesktop.timedate1.set-local-rtc": "Para cambiar cómo guarda la hora el reloj del equipo.",
        "org.freedesktop.hostname1.set-static-hostname": "Para cambiar el nombre del equipo.",
        "org.freedesktop.hostname1.set-hostname": "Para cambiar el nombre del equipo.",
        "org.freedesktop.locale1.set-locale": "Para cambiar el idioma del sistema.",
        "org.freedesktop.locale1.set-keyboard": "Para cambiar el teclado del sistema.",
        "org.freedesktop.NetworkManager.settings.modify.system": "Para cambiar una conexión de red de todo el sistema.",
        "org.freedesktop.NetworkManager.network-control": "Para controlar las conexiones de red.",
        "org.freedesktop.udisks2.filesystem-mount-system": "Para abrir un disco del sistema.",
        "org.freedesktop.login1.power-off-multiple-sessions": "Hay otras sesiones abiertas: para apagar el equipo igualmente.",
        "org.freedesktop.login1.reboot-multiple-sessions": "Hay otras sesiones abiertas: para reiniciar el equipo igualmente."
    })
    readonly property string message: !flow ? ""
        : flow.actionId === "org.freedesktop.policykit.exec" ? (Ui.authHint || "Para hacer un cambio en el sistema.")
        : (messages[flow.actionId] || flow.message)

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

        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.45) }
        MouseArea { anchors.fill: parent }      // lo de detrás no recibe clics

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: 420
            height: body.implicitHeight + 48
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
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                spacing: 14

                Row {
                    spacing: 12
                    Rectangle {
                        width: 40; height: 40; radius: 12
                        color: Theme.alpha(Theme.accent, 0.14)
                        Image {
                            anchors.centerIn: parent
                            source: Qt.resolvedUrl("icons/lock.svg")
                            sourceSize { width: 44; height: 44 }
                            width: 22; height: 22
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Hace falta tu contraseña"
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.Bold }
                    }
                }

                Text {
                    width: parent.width
                    text: root.message
                    wrapMode: Text.WordWrap
                    color: Theme.dim
                    lineHeight: 1.2
                    font { family: Theme.ui; pixelSize: Theme.px(14) }
                }

                Rectangle {
                    width: parent.width; height: 44; radius: 12
                    color: Theme.hover
                    border { width: 1; color: root.wrong ? Theme.alpha("#ff8a8a", 0.7) : pass.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                    TextInput {
                        id: pass
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        verticalAlignment: TextInput.AlignVCenter
                        echoMode: root.flow && root.flow.responseVisible ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(15) }
                        clip: true
                        enabled: root.flow !== null && root.flow.isResponseRequired
                        onTextEdited: root.wrong = false
                        onAccepted: root.submit()
                        Keys.onEscapePressed: root.cancel()
                        Text {
                            visible: !parent.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Contraseña"
                            color: Theme.alpha(Theme.dim, 0.7)
                            font: parent.font
                        }
                    }
                }

                Text {
                    visible: text !== ""
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.wrong ? "Contraseña incorrecta. Vuelve a probar."
                        : root.flow && root.flow.supplementaryMessage ? root.flow.supplementaryMessage : ""
                    color: root.wrong || (root.flow && root.flow.supplementaryIsError) ? "#ff8a8a" : Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                }

                Row {
                    anchors.right: parent.right
                    spacing: 8
                    topPadding: 4
                    Repeater {
                        model: [{ text: "Cancelar", primary: false }, { text: "Autorizar", primary: true }]
                        Rectangle {
                            required property var modelData
                            width: Math.max(104, bText.implicitWidth + 32); height: 40; radius: 12
                            color: modelData.primary ? Theme.accent : bArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
                            opacity: modelData.primary && !pass.text ? 0.5 : 1
                            Text {
                                id: bText; anchors.centerIn: parent; text: modelData.text
                                color: modelData.primary ? Theme.onAccent : Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                            }
                            MouseArea {
                                id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: modelData.primary ? root.submit() : root.cancel()
                            }
                        }
                    }
                }
            }
        }
    }
}
