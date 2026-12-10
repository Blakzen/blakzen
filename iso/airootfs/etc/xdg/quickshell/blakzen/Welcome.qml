import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects

// Bienvenida del sistema en vivo: «Probar Blakzen» o «Instalar Blakzen». Sale una vez por arranque;
// después el instalador queda en la barra («Instalar Blakzen»).
PanelWindow {
    id: welcome
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Ui.welcomeOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-welcome"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    // una vez por arranque: marca en /run/user/…
    readonly property string mark: Quickshell.env("XDG_RUNTIME_DIR") + "/blakzen-bienvenida"
    Connections {
        target: Ui
        function onLiveChanged() { if (Ui.live) seen.running = true; }
    }
    Process {
        id: seen
        command: ["test", "-e", welcome.mark]
        onExited: code => { if (code !== 0) { Ui.welcomeOpen = true; Quickshell.execDetached(["touch", welcome.mark]); } }
    }

    function pick(install) { Ui.welcomeOpen = false; if (install) Ui.installerOpen = true; }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.bg, 0.82)
    }
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: welcome.pick(false)

        Column {
            anchors.centerIn: parent
            spacing: 34
            opacity: welcome.visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(300) } }

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: Qt.resolvedUrl("icons/logo.png")
                width: 72; height: 72
                sourceSize { width: 144; height: 144 }
            }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Te damos la bienvenida a Blakzen"
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(30); weight: Font.DemiBold }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Estás usando Blakzen desde el USB. Puedes probarlo sin tocar nada de tu equipo, o instalarlo."
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(15) }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18
                Repeater {
                    model: [
                        { install: false, icon: "browser", title: "Probar Blakzen", text: "Úsalo tal cual. No se guarda nada en el disco y puedes instalarlo cuando quieras desde la barra." },
                        { install: true, icon: "install", title: "Instalar Blakzen", text: "Cópialo al disco de este equipo, con tu cuenta y contraseña. Tarda unos minutos." }
                    ]
                    Rectangle {
                        id: card
                        required property var modelData
                        width: 300; height: 200; radius: 20
                        color: cArea.containsMouse ? Theme.alpha(Theme.text, 0.09) : Theme.alpha(Theme.text, 0.05)
                        border { width: modelData.install ? 1.5 : 1; color: modelData.install ? Theme.alpha(Theme.accent, 0.7) : Theme.border }
                        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                        Column {
                            anchors { fill: parent; margins: 24 }
                            spacing: 12
                            Rectangle {
                                width: 44; height: 44; radius: 13
                                color: card.modelData.install ? Theme.accent : Theme.alpha(Theme.text, 0.08)
                                Image {
                                    anchors.centerIn: parent
                                    source: Qt.resolvedUrl("icons/" + card.modelData.icon + ".svg")
                                    sourceSize { width: 44; height: 44 }
                                    width: 22; height: 22
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1; colorizationColor: card.modelData.install ? Theme.onAccent : Theme.text }
                                }
                            }
                            Text { text: card.modelData.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.DemiBold } }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap
                                text: card.modelData.text; color: Theme.dim; lineHeight: 1.15
                                font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                        }
                        MouseArea { id: cArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: welcome.pick(card.modelData.install) }
                    }
                }
            }
        }
    }
}
