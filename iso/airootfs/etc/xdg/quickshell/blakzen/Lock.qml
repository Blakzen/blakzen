pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Effects

// Pantalla de bloqueo (ext-session-lock): reloj, usuario y contraseña, comprobada con PAM.
// El estado es uno solo para todas las pantallas: lo que se escribe en una se ve en las demás.
Singleton {
    id: root

    property bool locked: false
    property string password: ""
    property bool busy: false
    property string message: ""
    property bool isError: false
    signal failed()

    CapsLock { id: caps; active: root.locked }

    // logind sabe así si la sesión está bloqueada (loginctl show-session -p LockedHint)
    onLockedChanged: Quickshell.execDetached(["busctl", "--system", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                                              "org.freedesktop.login1.Session", "SetLockedHint", "b", locked ? "true" : "false"])

    function lock() {
        if (locked) return;
        password = ""; message = ""; isError = false; busy = false;
        Ui.panelOpen = false; Ui.launcherOpen = false;
        locked = true;
    }
    function submit() {
        if (busy || pam.active) return;
        busy = true; isError = false;
        message = "Comprobando…";
        pam.start();
    }

    // nombre visible del usuario (campo GECOS) o su login
    property string userName: Quickshell.env("USER") ?? ""
    Process {
        running: true
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        stdout: StdioCollector { onStreamFinished: if (text.trim()) root.userName = text.trim() }
    }

    PamContext {
        id: pam
        config: "blakzen-lock"
        onPamMessage: {
            if (responseRequired) respond(root.password);
            else if (messageIsError) root.message = message;
        }
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                root.locked = false;
                root.password = ""; root.message = "";
            } else {
                root.password = "";
                root.isError = true;
                root.message = result === PamResult.MaxTries ? "Demasiados intentos. Espera un poco." : "Contraseña incorrecta";
                root.failed();
            }
        }
        onError: err => {
            root.busy = false; root.isError = true;
            root.message = "No se pudo comprobar la contraseña";
            root.failed();
        }
    }

    WlSessionLock {
        id: session
        locked: root.locked

        WlSessionLockSurface {
            id: surface
            color: Theme.bg

            Backdrop { anchors.fill: parent }
            // velo para que el texto destaque sobre el fondo
            Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.bg, 0.35) }

            Item {
                id: ui
                anchors.fill: parent
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: Theme.dur(320); easing.type: Easing.OutCubic } }

                SystemClock { id: clock; precision: SystemClock.Minutes }

                // ── reloj ──
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.13
                    spacing: 6
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(clock.date, "HH:mm")
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(104); weight: Font.Light; letterSpacing: -2 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: { const s = Qt.locale("es_ES").toString(clock.date, "dddd, d 'de' MMMM"); return s.charAt(0).toUpperCase() + s.slice(1) }
                        color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(18) }
                    }
                }

                // ── usuario y contraseña ──
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.35
                    spacing: 18

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 84; height: 84; radius: 42
                        color: Theme.alpha(Theme.accent, 0.12)
                        border { width: 2; color: Theme.alpha(Theme.accent, 0.7) }
                        Text {
                            anchors.centerIn: parent
                            text: root.userName.charAt(0).toUpperCase()
                            color: Theme.accent
                            font { family: Theme.ui; pixelSize: Theme.px(36); weight: Font.Medium }
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.userName
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Medium }
                    }

                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 320; height: 48
                        transform: Translate { id: shakeX }
                        SequentialAnimation {
                            id: shake
                            NumberAnimation { target: shakeX; property: "x"; to: -10; duration: Theme.dur(45) }
                            NumberAnimation { target: shakeX; property: "x"; to: 10; duration: Theme.dur(70) }
                            NumberAnimation { target: shakeX; property: "x"; to: -6; duration: Theme.dur(60) }
                            NumberAnimation { target: shakeX; property: "x"; to: 0; duration: Theme.dur(50) }
                        }
                        Connections { target: root; function onFailed() { shake.restart() } }

                        Rectangle {
                            anchors.fill: parent
                            radius: 24
                            color: Theme.surfaceSolid
                            border { width: 1; color: root.isError ? "#ff8a8a" : field.activeFocus ? Theme.alpha(Theme.accent, 0.8) : Theme.border }
                            Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
                        }

                        TextInput {
                            id: field
                            anchors { left: parent.left; right: go.left; verticalCenter: parent.verticalCenter; leftMargin: 22; rightMargin: 10 }
                            focus: true
                            enabled: !root.busy
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            color: Theme.text
                            selectionColor: Theme.alpha(Theme.accent, 0.4)
                            font { family: Theme.ui; pixelSize: Theme.px(16); letterSpacing: 2 }
                            clip: true
                            // el texto vive en root: así es el mismo en todas las pantallas
                            text: root.password
                            onTextChanged: { if (text !== root.password) root.password = text; if (text.length) root.isError = false; }
                            onAccepted: root.submit()
                            Keys.onEscapePressed: root.password = ""
                            Keys.onPressed: (e) => { if (e.key === Qt.Key_CapsLock) caps.check() }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !field.text.length
                                text: root.busy ? "Comprobando…" : "Contraseña"
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(15) }
                            }
                        }
                        // el foco vuelve al campo al terminar de comprobar
                        Connections { target: root; function onBusyChanged() { if (!root.busy) field.forceActiveFocus() } }

                        Rectangle {
                            id: go
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 6 }
                            width: 36; height: 36; radius: 18
                            color: goArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                            opacity: root.busy ? 0.5 : 1
                            Text { anchors.centerIn: parent; text: "→"; color: Theme.onAccent; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.DemiBold } }
                            MouseArea { id: goArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.submit(); field.forceActiveFocus() } }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 18
                        spacing: 8
                        Text {
                            visible: text.length > 0
                            text: root.busy ? "" : root.message
                            color: root.isError ? "#ff8a8a" : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        Text {
                            visible: caps.on
                            text: (!root.busy && root.message.length ? "· " : "") + "⇪ Bloq Mayús activado"
                            color: "#ffc46b"
                            font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
                        }
                    }
                }

                // ── abajo: batería y apagar ──
                Row {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 28 }
                    spacing: 8
                    visible: Power.hasBattery
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        source: Power.icon ? Qt.resolvedUrl("icons/" + Power.icon + ".svg") : ""
                        sourceSize { width: 40; height: 40 }
                        width: 20; height: 20
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Power.percent + " %"; color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(13) } }
                }
                Row {
                    anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
                    spacing: 8
                    Repeater {
                        model: [
                            { icon: "moon", tip: "Suspender", run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
                            { icon: "power", tip: "Apagar", run: () => Power.poweroff() }
                        ]
                        Rectangle {
                            required property var modelData
                            width: 40; height: 40; radius: 20
                            color: btnArea.containsMouse ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.05)
                            Image {
                                anchors.centerIn: parent
                                source: Qt.resolvedUrl("icons/" + modelData.icon + ".svg")
                                sourceSize { width: 40; height: 40 }
                                width: 20; height: 20
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                            }
                            MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData.run() }
                        }
                    }
                }
            }
        }
    }
}
