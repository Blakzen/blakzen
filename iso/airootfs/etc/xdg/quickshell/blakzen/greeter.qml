//@ pragma IconTheme Blakzen

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd
import QtQuick
import QtQuick.Effects

// Pantalla de inicio de sesión de Blakzen. La lanza /usr/local/bin/bzn-greeter dentro de un Hyprland
// propio (usuario «greeter»); al entrar, greetd arranca bzn-session y este Hyprland se cierra.
// Reutiliza el fondo y el tema del escritorio para que el paso al escritorio no se note.
ShellRoot {
    id: root

    // usuarios con sesión: UID 1000–59999 y un intérprete real
    property var users: []
    property int current: 0
    readonly property var user: users.length ? users[Math.min(current, users.length - 1)] : null

    // estado del intento de entrada
    property string phase: "idle"      // idle | auth | launching
    property string message: ""         // aviso o error bajo el campo
    property bool isError: false
    property string pending: ""         // contraseña escrita, a la espera de que PAM la pida
    property bool responded: false
    property string prompt: "Contraseña"
    property var failures: ({})         // fallos seguidos por usuario (pam_faillock bloquea tras 3)
    // contraseña enviada y PAM comprobándola (tras un fallo tarda ~2 s): no se acepta otra mientras
    property bool checking: false
    // al fallar, Quickshell cancela por su cuenta la sesión que greetd ya ha cerrado y llega un
    // error («Connection refused») que no significa nada: se ignora durante un momento
    property bool quietErrors: false
    Timer { id: quiet; interval: 1500; onTriggered: root.quietErrors = false }

    CapsLock { id: caps }

    // cursor dibujado por Hyprland y no por la gráfica: en algunos portátiles el cursor por hardware no
    // aparece en esta pantalla (arranca justo cuando se retira la de carga). Va aquí y no en
    // greeter/hyprland.lua porque ese archivo lo edita el instalador y las actualizaciones no lo tocan.
    Component.onCompleted: Quickshell.execDetached(["hyprctl", "eval", "hl.config({ cursor = { no_hardware_cursors = 1 } })"])

    Process {
        running: true
        command: ["getent", "passwd"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                for (const line of text.split("\n")) {
                    const f = line.split(":");
                    if (f.length < 7) continue;
                    const uid = parseInt(f[2]);
                    if (uid < 1000 || uid >= 60000 || /(nologin|false)$/.test(f[6])) continue;
                    const gecos = (f[4] || "").split(",")[0].trim();
                    const name = gecos || (f[0].charAt(0).toUpperCase() + f[0].slice(1));
                    list.push({ login: f[0], name: name });
                }
                root.users = list;
            }
        }
    }

    // devuelve false si no se ha podido enviar (el texto se queda en el campo)
    function submit(text) {
        if (!user || phase === "launching" || checking) return false;
        if (!text.length && phase === "idle") return false;
        message = ""; isError = false;
        if (phase === "idle") {
            pending = text; responded = false; phase = "auth";
            Greetd.createSession(user.login);
        } else if (phase === "auth") {
            // segunda pregunta de PAM (p. ej. un código): se responde con lo escrito ahora
            checking = true;
            Greetd.respond(text);
        }
        return true;
    }

    // tras un fallo de autenticación greetd ya ha cerrado la sesión: cancelarla otra vez da error
    function fail(text, cancel) {
        message = text; isError = true; checking = false;
        phase = "idle"; pending = ""; prompt = "Contraseña";
        if (cancel && Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
        shake.restart();
    }

    Connections {
        target: Greetd
        function onAuthMessage(msg, error, responseRequired, echoResponse) {
            root.checking = false;
            if (responseRequired && !root.responded) {
                root.responded = true; root.checking = true;
                Greetd.respond(root.pending);
                root.pending = "";
            } else if (responseRequired) {
                root.prompt = msg.replace(/:\s*$/, "") || "Respuesta";
                root.message = ""; field.clear();
            } else {
                root.message = msg; root.isError = error;
                if (!error) Greetd.respond("");
            }
        }
        function onAuthFailure(msg) {
            const f = root.failures, n = (f[root.user.login] || 0) + 1;
            f[root.user.login] = n; root.failures = f;
            root.quietErrors = true; quiet.restart();
            root.fail(n >= 3 ? "Demasiados intentos: la cuenta se bloquea unos minutos" : "Contraseña incorrecta", false);
        }
        function onError(err) {
            console.warn("greetd:", err);
            if (root.quietErrors) return;
            if (root.phase !== "idle") root.fail("No se pudo iniciar sesión", true);
        }
        function onReadyToLaunch() {
            root.phase = "launching";
            leave.start();
        }
    }

    // fundido a fondo liso antes de pasar al escritorio (que entra con su propio fundido)
    SequentialAnimation {
        id: leave
        NumberAnimation { target: ui; property: "opacity"; to: 0; duration: Theme.dur(260); easing.type: Easing.InCubic }
        ScriptAction { script: Greetd.launch(["bzn-session"]) }
    }

    Variants {
        model: Quickshell.screens
        Wallpaper { required property var modelData; screen: modelData }
    }

    PanelWindow {
        id: win
        screen: Quickshell.screens[0]
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "bzn-greeter"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"

        Item {
            id: ui
            anchors.fill: parent
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.dur(420); easing.type: Easing.OutCubic } }

            // ── reloj ───────────────────────────────────────
            SystemClock { id: clock; precision: SystemClock.Minutes }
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

            // ── usuario y contraseña ────────────────────────
            Column {
                id: card
                anchors.horizontalCenter: parent.horizontalCenter
                // todo por encima del arco del horizonte del fondo
                y: parent.height * 0.35
                spacing: 18

                // avatar: inicial sobre un anillo del acento
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 84; height: 84; radius: 42
                    color: Theme.alpha(Theme.accent, 0.12)
                    border.color: Theme.alpha(Theme.accent, 0.7)
                    border.width: 2
                    Text {
                        anchors.centerIn: parent
                        text: root.user ? root.user.name.charAt(0).toUpperCase() : ""
                        color: Theme.accent
                        font { family: Theme.ui; pixelSize: Theme.px(36); weight: Font.Medium }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.user ? root.user.name : "Sin usuarios"
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Medium }
                }

                // campo de contraseña
                Item {
                    id: fieldBox
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 320; height: 48
                    transform: Translate { id: shakeX }
                    SequentialAnimation {
                        id: shake
                        loops: 1
                        NumberAnimation { target: shakeX; property: "x"; to: -10; duration: Theme.dur(45) }
                        NumberAnimation { target: shakeX; property: "x"; to: 10; duration: Theme.dur(70) }
                        NumberAnimation { target: shakeX; property: "x"; to: -6; duration: Theme.dur(60) }
                        NumberAnimation { target: shakeX; property: "x"; to: 0; duration: Theme.dur(50) }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 24
                        color: Theme.surfaceSolid
                        border.width: 1
                        border.color: field.activeFocus ? Theme.alpha(Theme.accent, root.isError ? 0 : 0.8)
                                                        : Theme.border
                        Behavior on border.color { ColorAnimation { duration: Theme.dur(120) } }
                        Rectangle {
                            anchors.fill: parent; radius: parent.radius; color: "transparent"
                            border.width: 1; border.color: "#ff8a8a"; visible: root.isError
                        }
                    }

                    TextInput {
                        id: field
                        anchors { left: parent.left; right: go.left; verticalCenter: parent.verticalCenter; leftMargin: 22; rightMargin: 10 }
                        focus: true
                        enabled: root.phase !== "launching"
                        echoMode: TextInput.Password
                        passwordCharacter: "•"
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.accent, 0.4)
                        font { family: Theme.ui; pixelSize: Theme.px(16); letterSpacing: 2 }
                        clip: true
                        onAccepted: if (root.submit(text)) clear()
                        onTextChanged: if (text.length) root.isError = false
                        Keys.onPressed: (e) => {
                            if (e.key === Qt.Key_CapsLock) caps.check();
                            if (e.key === Qt.Key_Escape) { clear(); e.accepted = true }
                            else if ((e.key === Qt.Key_Left || e.key === Qt.Key_Right) && text.length === 0 && root.users.length > 1) {
                                root.current = (root.current + (e.key === Qt.Key_Right ? 1 : root.users.length - 1)) % root.users.length;
                                e.accepted = true;
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !field.text.length
                            text: root.checking ? "Comprobando…" : root.phase === "launching" ? "Entrando…" : root.prompt
                            color: Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(15) }
                        }
                    }

                    // botón de entrar
                    Rectangle {
                        id: go
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 6 }
                        width: 36; height: 36; radius: 18
                        color: goArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                        opacity: root.phase === "launching" || root.checking ? 0.5 : 1
                        Text {
                            anchors.centerIn: parent
                            text: "→"
                            color: Theme.onAccent
                            font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.DemiBold }
                        }
                        MouseArea {
                            id: goArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (root.submit(field.text)) field.clear(); field.forceActiveFocus() }
                        }
                    }
                }

                // aviso bajo el campo; Bloq Mayús se añade a lo que haya (también a un error). Va sobre
                // una pastilla oscura: el fondo de pantalla puede ser claro justo ahí
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: notice.implicitWidth + 24; height: 26; radius: 13
                    color: Theme.alpha(Theme.surfaceSolid, 0.75)
                    opacity: notice.visibleChildren.length ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }
                Row {
                    id: notice
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        visible: root.message.length > 0
                        text: root.message
                        color: root.isError ? "#ff8a8a" : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Text {
                        visible: caps.on
                        text: (root.message.length ? "· " : "") + "⇪ Bloq Mayús activado"
                        color: "#ffc46b"
                        font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
                    }
                }
                }

                // otros usuarios (solo si hay más de uno)
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    visible: root.users.length > 1
                    Repeater {
                        model: root.users
                        Rectangle {
                            required property var modelData
                            required property int index
                            width: label.implicitWidth + 24; height: 30; radius: 15
                            color: index === root.current ? Theme.alpha(Theme.accent, 0.16) : Theme.alpha(Theme.text, 0.06)
                            Text {
                                id: label
                                anchors.centerIn: parent
                                text: modelData.name
                                color: index === root.current ? Theme.accent : Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { root.current = index; field.forceActiveFocus() }
                            }
                        }
                    }
                }
            }

            // ── marca y apagado ─────────────────────────────
            Row {
                anchors { left: parent.left; bottom: parent.bottom; margins: 28 }
                spacing: 10
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("icons/logo.png")
                    width: 22; height: 22
                    sourceSize: Qt.size(44, 44)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "blakzen"
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.DemiBold }
                }
            }

            Row {
                anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
                spacing: 8
                Repeater {
                    model: [["Reiniciar", "reboot"], ["Apagar", "poweroff"]]
                    Rectangle {
                        required property var modelData
                        width: t.implicitWidth + 30; height: 34; radius: 17
                        color: area.containsMouse ? Theme.hover : Theme.alpha(Theme.surfaceSolid, 0.7)
                        border.color: Theme.border
                        border.width: 1
                        Text {
                            id: t
                            anchors.centerIn: parent
                            text: modelData[0]
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["systemctl", modelData[1]])
                        }
                    }
                }
            }
        }
    }
}
