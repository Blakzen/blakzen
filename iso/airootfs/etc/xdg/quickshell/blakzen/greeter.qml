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

    // ── entrada desde la pantalla de carga ──────────────
    // Recién arrancado (bzn-greeter pone BZN_INTRO), Plymouth deja en el centro el anillo del logo
    // lleno. Aquí se recoge en ese mismo sitio: el punto se enciende y cae en el hueco, el anillo
    // sube hasta el avatar, adelgaza y toma el color del acento; el resto aparece alrededor.
    readonly property bool intro: Quickshell.env("BZN_INTRO") === "1"
    property real revClock: intro ? 0 : 1      // cuánto se ve cada parte (0–1)
    property real revAvatar: intro ? 0 : 1
    property real revName: intro ? 0 : 1
    property real revField: intro ? 0 : 1
    property real revRest: intro ? 0 : 1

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

        // el negro de la pantalla de carga, que se retira mientras llega el login
        Rectangle {
            id: introCover
            anchors.fill: parent
            color: "#07080b"
            visible: root.intro && opacity > 0
        }

        Item {
            id: ui
            anchors.fill: parent
            opacity: root.intro ? 1 : 0
            Component.onCompleted: if (root.intro) introAnim.start(); else opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.dur(420); easing.type: Easing.OutCubic } }

            // ── reloj ───────────────────────────────────────
            SystemClock { id: clock; precision: SystemClock.Minutes }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.13
                spacing: 6
                opacity: root.revClock
                transform: Translate { y: (1 - root.revClock) * -14 }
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
                    id: avatar
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 84; height: 84; radius: 42
                    opacity: root.revAvatar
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
                    opacity: root.revName
                    transform: Translate { y: (1 - root.revName) * 14 }
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Medium }
                }

                // campo de contraseña
                Item {
                    id: fieldBox
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 320; height: 48
                    opacity: root.revField
                    transform: [Translate { y: (1 - root.revField) * 14 }, Translate { id: shakeX }]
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
                    opacity: (notice.visibleChildren.length ? 1 : 0) * root.revRest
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
                    opacity: root.revRest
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
                opacity: root.revRest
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
                opacity: root.revRest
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

        // El anillo del logo, con la geometría de tools/gen_splash.py (caja de 100 unidades): anillo de
        // radio medio 41.5 y grosor 17, mordisco de radio 17.5 a -38° y el punto de radio 11 en él.
        // Mide 120 píxeles de pantalla, como en Plymouth.
        Canvas {
            id: orb
            readonly property real size0: 120 / Math.max(1, win.screen ? win.screen.devicePixelRatio : 1)
            property real m: 0            // 0 = logo en el centro, 1 = borde del avatar
            property real lit: 0          // el punto se enciende
            property real tx: 0; property real ty: 0   // centro del avatar
            property real sEnd: 1
            readonly property real k: Math.min(1, m / 0.8)   // el hueco se cierra algo antes
            visible: root.intro && opacity > 0
            opacity: 0
            width: size0; height: size0
            x: (win.width - width) / 2 + (tx - win.width / 2) * m
            y: (win.height - height) / 2 + (ty - win.height / 2) * m
            scale: 1 + (sEnd - 1) * m
            antialiasing: true
            onMChanged: requestPaint()
            onLitChanged: requestPaint()

            function mix(a, b, t) { return a + (b - a) * t }
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.scale(width / 100, height / 100);
                const ink = Qt.rgba(233 / 255, 235 / 255, 241 / 255, 1), acc = Theme.accent;
                const col = Qt.rgba(mix(ink.r, acc.r, m), mix(ink.g, acc.g, m), mix(ink.b, acc.b, m), mix(1, 0.7, m));
                const strokeEnd = 2 / (width / 100 * sEnd);
                const sw = mix(17, strokeEnd, m);
                const a = -38 * Math.PI / 180, bx = 50 + 41.5 * Math.cos(a), by = 50 + 41.5 * Math.sin(a);
                ctx.lineWidth = sw;
                ctx.strokeStyle = col;
                ctx.beginPath(); ctx.arc(50, 50, 41.5, 0, 2 * Math.PI); ctx.stroke();
                const bite = 17.5 * (1 - k);
                if (bite > 0.01) {
                    ctx.globalCompositeOperation = "destination-out";
                    ctx.beginPath(); ctx.arc(bx, by, bite, 0, 2 * Math.PI); ctx.fill();
                    ctx.globalCompositeOperation = "source-over";
                }
                // el punto: del gris tenue de la carga a encendido; luego encoge hasta el grosor
                // del anillo y se funde con él al cerrarse el hueco
                const pulse = Math.sin(Math.PI * Math.min(1, lit)) * 3.5 * (1 - m);
                const dr = mix(11, sw / 2, k) + pulse;
                ctx.fillStyle = Qt.rgba(col.r, col.g, col.b, col.a * mix(0.2, 1, lit));
                ctx.beginPath(); ctx.arc(bx, by, dr, 0, 2 * Math.PI); ctx.fill();
            }
        }

        SequentialAnimation {
            id: introAnim
            // Hyprland tarda un momento en sustituir a Plymouth: el anillo vuelve con un fundido corto
            NumberAnimation { target: orb; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
            // para entonces la columna del login ya está colocada: se mide dónde queda el avatar
            ScriptAction { script: {
                const c = avatar.mapToItem(win.contentItem, avatar.width / 2, avatar.height / 2);
                orb.tx = c.x; orb.ty = c.y;
                orb.sEnd = (avatar.width / 2 - 1) / (41.5 / 100 * orb.size0);
            } }
            ParallelAnimation {
                NumberAnimation { target: orb; property: "lit"; to: 1; duration: 260; easing.type: Easing.OutCubic }
                SequentialAnimation {
                    PauseAnimation { duration: 140 }
                    NumberAnimation { target: orb; property: "m"; to: 1; duration: 720; easing.type: Easing.InOutCubic }
                    // relevo: el avatar de verdad (relleno e inicial) sobre el anillo ya en su sitio
                    ParallelAnimation {
                        NumberAnimation { target: root; property: "revAvatar"; to: 1; duration: 220; easing.type: Easing.OutCubic }
                        NumberAnimation { target: orb; property: "opacity"; to: 0; duration: 220 }
                    }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 260 }
                    NumberAnimation { target: introCover; property: "opacity"; to: 0; duration: 700; easing.type: Easing.InOutCubic }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 600 }
                    NumberAnimation { target: root; property: "revClock"; to: 1; duration: 500; easing.type: Easing.OutCubic }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 740 }
                    NumberAnimation { target: root; property: "revName"; to: 1; duration: 420; easing.type: Easing.OutCubic }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 820 }
                    NumberAnimation { target: root; property: "revField"; to: 1; duration: 460; easing.type: Easing.OutCubic }
                }
                SequentialAnimation {
                    PauseAnimation { duration: 900 }
                    NumberAnimation { target: root; property: "revRest"; to: 1; duration: 500; easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
