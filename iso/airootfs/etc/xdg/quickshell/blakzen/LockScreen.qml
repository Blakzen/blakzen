pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects

// Pantalla de bloqueo (ext-session-lock): el mismo esqueleto que el inicio de sesión (greeter.qml) sobre
// el fondo desenfocado: reloj, usuario y contraseña, comprobada con PAM; cuántos avisos hay sin ver
// (nunca su contenido) y, en la barra, lo que suena.
// El estado es uno solo para todas las pantallas: lo que se escribe en una se ve en las demás.
//
// Va en su propio proceso (bloqueo.qml), siempre abierto: si el escritorio falla, la sesión sigue
// bloqueada y con su pantalla. Los demás procesos lo manejan con Lock (bloquear, si está bloqueada).
Singleton {
    id: root

    property bool locked: false
    property string password: ""
    property bool busy: false
    property string message: ""
    property bool isError: false
    signal failed()

    CapsLock { id: caps; active: root.locked }
    // fallos seguidos y, al tercero, cuánto dura el bloqueo de la cuenta (pam_faillock)
    Faillock { id: fl }
    readonly property string login: Quickshell.env("USER") ?? ""
    readonly property bool blocked: fl.locked(login)
    onBlockedChanged: if (!blocked) { isError = false; message = ""; }
    // lo que suena, para pausarlo o pasar de canción sin desbloquear
    readonly property var player: { const ps = Mpris.players.values; return ps.find(x => x.isPlaying) ?? ps[0] ?? null; }

    // logind sabe así si la sesión está bloqueada (loginctl show-session -p LockedHint), y los demás
    // procesos (Lock) por el archivo de estado
    onLockedChanged: {
        Quickshell.execDetached(["busctl", "--system", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                                 "org.freedesktop.login1.Session", "SetLockedHint", "b", locked ? "true" : "false"]);
        stateFile.setText(locked ? "1\n" : "0\n");
    }
    // al arrancar: si el proceso anterior se cayó con la sesión bloqueada (su archivo dice «1»), se vuelve
    // a bloquear; Hyprland la ha mantenido bloqueada mientras tanto (allow_session_lock_restore)
    FileView {
        id: stateFile
        path: Lock.statePath
        printErrors: false
        blockWrites: true
        blockLoading: true
    }
    Component.onCompleted: {
        if (stateFile.text().trim() === "1") lock();
        else stateFile.setText("0\n");
    }
    // cuántos avisos hay sin ver: los lleva el escritorio (Notifs), que los deja en un archivo
    FileView {
        id: unreadFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-avisos-sin-ver"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.unread = parseInt(text()) || 0
        onLoadFailed: root.unread = 0
    }
    property int unread: 0
    // Si el shell se vuelve a abrir (bzn-escritorio) con la sesión bloqueada, se bloquea otra vez: logind
    // lo recuerda (el shell anterior no llegó a quitar el LockedHint) y Hyprland mantiene la sesión
    // cerrada hasta que alguien la vuelva a bloquear (allow_session_lock_restore)
    Process {
        running: true
        command: ["busctl", "--system", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                  "org.freedesktop.login1.Session", "LockedHint"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "b true") root.lock() }
    }

    // ── bloquear antes de dormir ──
    // Un bloqueo de logind de tipo «delay» retrasa la suspensión hasta que la pantalla de bloqueo está
    // puesta. Dura lo que dure este proceso (tail --pid): si se cae, no deja la suspensión colgada.
    Process {
        id: inhibitor
        running: true
        command: ["sh", "-c", "exec systemd-inhibit --what=sleep --mode=delay --who=Blakzen --why='Bloquear la pantalla' tail --pid=$PPID -f /dev/null"]
    }
    // también escucha «loginctl lock-session» (señal Lock de nuestra sesión)
    property string session: ""
    Process {
        running: true
        command: ["sh", "-c", "busctl --system call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager GetSessionByPID u $$ | cut -d'\"' -f2; exec gdbus monitor --system --dest org.freedesktop.login1"]
        stdout: SplitParser {
            onRead: line => {
                if (!root.session) { root.session = line.trim(); return; }
                if (line.indexOf("Manager.PrepareForSleep (true") >= 0) {
                    root.lock();
                    // la pantalla tarda un instante en salir: entonces se suelta el retraso
                    release.start();
                } else if (line.indexOf("Manager.PrepareForSleep (false") >= 0) {
                    inhibitor.running = true;
                } else if (line.startsWith(root.session + ": org.freedesktop.login1.Session.Lock ")) {
                    root.lock();
                }
            }
        }
    }
    Timer { id: release; interval: 600; onTriggered: inhibitor.running = false }

    function lock() {
        if (locked) return;
        password = ""; message = ""; isError = false; busy = false;
        locked = true;
    }
    function unlocked() {
        locked = false; busy = false;
        password = ""; message = ""; isError = false;
        fl.clear(login);
    }
    function submit() {
        if (busy || pam.active || blocked || !password.length) return;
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
            // el aviso de cuenta bloqueada lo da esta pantalla, con el tiempo que falta
            else if (messageIsError && !fl.pamMessage(root.login, message)) root.message = message;
        }
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                root.unlocked();
            } else {
                root.password = "";
                root.isError = true;
                const locked = fl.failed(root.login), left = fl.remaining(root.login);
                root.message = locked ? "" : result === PamResult.MaxTries ? "Demasiados intentos. Espera un poco."
                    : "Contraseña incorrecta · " + (left === 1 ? "te queda 1 intento" : "te quedan " + left + " intentos");
                root.failed();
            }
        }
        onError: err => {
            root.busy = false; root.isError = true;
            root.message = "No se pudo comprobar la contraseña";
            root.failed();
        }
    }

    // La huella, a la vez que la contraseña: otra conversación de PAM (blakzen-huella, solo pam_fprintd)
    // que espera el dedo mientras la pantalla está bloqueada y se vuelve a abrir al acabar o fallar.
    readonly property bool fingerOn: locked && Huellas.unlockReady && !blocked
    onFingerOnChanged: if (fingerOn) fingerTimer.restart(); else if (finger.active) finger.abort()
    PamContext {
        id: finger
        config: "blakzen-huella"
        onPamMessage: {
            if (responseRequired) respond("");
            else if (messageIsError && /match|coincide/i.test(message)) {
                root.isError = true; root.message = "La huella no coincide. Prueba otra vez."; root.failed();
            }
        }
        onCompleted: result => {
            if (result === PamResult.Success && root.locked) root.unlocked();
            else if (root.fingerOn) fingerTimer.restart();
        }
        onError: if (root.fingerOn) { fingerTimer.interval = 5000; fingerTimer.restart(); }
    }
    Timer {
        id: fingerTimer
        interval: 800
        onTriggered: { interval = 800; if (root.fingerOn && !finger.active) finger.start(); }
    }

    WlSessionLock {
        id: session
        locked: root.locked

        WlSessionLockSurface {
            id: surface
            color: Theme.bg
            readonly property bool compact: height < 900

            // el fondo, desenfocado (algo más grande que la pantalla: el desenfoque aclara los bordes)
            Item {
                anchors.fill: parent
                clip: true
                Backdrop {
                    anchors { fill: parent; margins: -80 }
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: false }
                }
            }
            // velo para que el texto destaque sobre el fondo
            Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.bg, Theme.contrast ? 0.75 : 0.46) }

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
                    spacing: 12
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(clock.date, "HH:mm")
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(surface.compact ? 96 : 128); weight: Font.Light; letterSpacing: -3; features: { "tnum": 1 } }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: { const s = Qt.locale("es_ES").toString(clock.date, "dddd, d 'de' MMMM"); return s.charAt(0).toUpperCase() + s.slice(1) }
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(surface.compact ? 20 : 24) }
                    }
                }

                // ── usuario y contraseña ──
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height * 0.35
                    spacing: 0

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: surface.compact ? 104 : 128; height: width; radius: width / 2
                        color: Theme.alpha(Theme.window, 0.62)
                        border { width: 3; color: Theme.accent }
                        Text {
                            anchors.centerIn: parent
                            text: root.userName.charAt(0).toUpperCase()
                            color: Theme.accent
                            font { family: Theme.ui; pixelSize: Theme.px(surface.compact ? 42 : 52); weight: Font.Medium }
                        }
                    }
                    Item { width: 1; height: 22 }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.userName
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(28); weight: Font.DemiBold }
                    }
                    Item { width: 1; height: 10 }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: stateRow.implicitWidth + 22; height: Math.round(28 * Theme.textScale); radius: height / 2
                        color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.6)
                        Row {
                            id: stateRow
                            anchors.centerIn: parent
                            spacing: 7
                            AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: "lock"; size: 15 }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Sesión bloqueada"
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium }
                            }
                        }
                    }
                    Item { width: 1; height: 18 }

                    AccessField {
                        id: field
                        anchors.horizontalCenter: parent.horizontalCenter
                        label: "Contraseña de " + root.userName + " para desbloquear"
                        goLabel: "Desbloquear"
                        placeholder: root.busy ? "Comprobando…" : "Contraseña"
                        busy: root.busy
                        error: root.isError && !root.blocked
                        lockedText: !root.blocked ? "" : fl.until[root.login] ? "Cuenta bloqueada un momento" : "Cuenta bloqueada"
                        // el texto vive en root: así es el mismo en todas las pantallas
                        Component.onCompleted: text = root.password
                        onTextChanged: { if (text !== root.password) root.password = text; if (text.length) root.isError = false; }
                        onAccepted: root.submit()
                        onEscaped: root.password = ""
                        onCapsPressed: caps.check()
                        Connections {
                            target: root
                            function onPasswordChanged() { if (field.text !== root.password) field.text = root.password }
                            function onFailed() { field.shake() }
                            // el foco vuelve al campo al terminar de comprobar
                            function onBusyChanged() { if (!root.busy) field.grab() }
                            function onBlockedChanged() { if (!root.blocked) field.grab() }
                        }
                    }
                    Item { width: 1; height: 14 }

                    // fila del aviso, siempre con su sitio: bloqueo o error y, a su lado, Bloq Mayús
                    Item {
                        id: noticeBox
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: pill.width; height: 30
                        readonly property string msg: root.blocked ? fl.text(root.login) : root.busy ? ""
                            : root.message || (root.fingerOn && !root.password.length ? (Huellas.swipe ? "También puedes deslizar el dedo por el lector" : "También puedes apoyar el dedo en el lector") : "")
                        Rectangle {
                            id: pill
                            width: notice.implicitWidth + 28; height: 30; radius: 15
                            color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.8)
                            opacity: noticeBox.msg.length || caps.on ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }
                            Row {
                                id: notice
                                anchors.centerIn: parent
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: noticeBox.msg.length > 0
                                    text: noticeBox.msg
                                    color: root.isError || root.blocked ? (Theme.light ? "#c62f2f" : "#ff8a8a") : Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(14); features: { "tnum": 1 } }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: noticeBox.msg.length > 0 && caps.on
                                    text: "·"; color: Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(14) }
                                }
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: caps.on
                                    spacing: 7
                                    AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: "caps"; size: 16; color: Theme.light ? "#8a5a00" : "#ffc46b" }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Bloq Mayús activado"
                                        color: Theme.light ? "#8a5a00" : "#ffc46b"
                                        font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                                    }
                                }
                            }
                        }
                    }
                    Item { width: 1; height: 8 }

                    // avisos sin ver: solo cuántos; lo que dicen no se enseña con la sesión bloqueada
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: root.unread > 0
                        width: newsRow.implicitWidth + 32; height: Math.round(40 * Theme.textScale); radius: height / 2
                        color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.6)
                        Row {
                            id: newsRow
                            anchors.centerIn: parent
                            spacing: 10
                            AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: "bell"; size: 18 }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.unread === 1 ? "1 aviso nuevo" : root.unread + " avisos nuevos"
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(14) }
                            }
                        }
                    }
                }

                // ── barra: la del escritorio, con lo que suena y el apagado ──
                AccessBar {
                    middle: [
                        Row {
                            visible: root.player !== null
                            spacing: 4
                            Repeater {
                                model: [
                                    { icon: "media-previous", name: "Anterior", can: root.player?.canGoPrevious ?? false, run: () => root.player.previous() },
                                    { icon: root.player?.isPlaying ? "media-pause" : "media-play", name: root.player?.isPlaying ? "Pausa" : "Reproducir",
                                      can: root.player?.canTogglePlaying ?? false, run: () => root.player.togglePlaying(), main: true },
                                    { icon: "media-next", name: "Siguiente", can: root.player?.canGoNext ?? false, run: () => root.player.next() }
                                ]
                                Rectangle {
                                    required property var modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 34; height: 34; radius: modelData.main ? 17 : 10
                                    opacity: modelData.can ? 1 : 0.35
                                    color: modelData.main ? Theme.alpha(Theme.text, mediaArea.containsMouse ? 0.18 : 0.1) : mediaArea.containsMouse ? Theme.hover : "transparent"
                                    AccessIcon { anchors.centerIn: parent; name: parent.modelData.icon; size: 16 }
                                    MouseArea {
                                        id: mediaArea
                                        anchors.fill: parent; hoverEnabled: true; enabled: parent.modelData.can
                                        cursorShape: Qt.PointingHandCursor
                                        Accessible.role: Accessible.Button
                                        Accessible.name: parent.modelData.name
                                        onClicked: parent.modelData.run()
                                    }
                                }
                            }
                            Item { width: 6; height: 1 }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 320); elide: Text.ElideRight
                                text: root.player?.trackTitle || root.player?.identity || ""
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 220); elide: Text.ElideRight
                                visible: text.length > 2
                                text: "· " + (root.player?.trackArtist || "")
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                            }
                        }
                    ]

                    // batería
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Power.hasBattery
                        spacing: 8
                        rightPadding: 12
                        AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: Power.icon; size: 19 }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Power.percent + " %"
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13.5); features: { "tnum": 1 } }
                        }
                    }
                    // teclado: con qué distribución se va a escribir la contraseña (se cambia en Ajustes)
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: caps.layoutName !== ""
                        spacing: 9
                        leftPadding: 12; rightPadding: 12
                        Accessible.role: Accessible.StaticText
                        Accessible.name: "Teclado: " + caps.layoutName
                        AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: "keyboard"; size: 19 }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: caps.layoutName
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        }
                    }
                    Item {
                        width: 13; height: 38
                        Rectangle { anchors.centerIn: parent; width: 1; height: 20; color: Theme.line }
                    }
                    AccessBarButton { icon: "moon"; text: "Suspender"; onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
                    // apagar cierra todo lo abierto sin guardar: el primer clic pregunta
                    AccessBarButton { icon: "power"; text: "Apagar"; confirm: true; onClicked: Power.poweroff() }
                }
            }
        }
    }
}
