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
    // contraseña enviada y PAM comprobándola (tras un fallo tarda ~2 s): no se acepta otra mientras
    property bool checking: false
    // al fallar, Quickshell cancela por su cuenta la sesión que greetd ya ha cerrado y llega un
    // error («Connection refused») que no significa nada: se ignora durante un momento
    property bool quietErrors: false
    Timer { id: quiet; interval: 1500; onTriggered: root.quietErrors = false }

    CapsLock { id: caps }
    // fallos seguidos por usuario y, al tercero, cuánto dura el bloqueo (pam_faillock)
    Faillock { id: fl }
    readonly property bool blocked: user !== null && fl.locked(user.login)

    // ── el aspecto de cada usuario ──────────────────────
    // Su sesión deja en /var/lib/blakzen/aspecto/USUARIO (bzn-aspecto) el fondo, el modo, el acento, el
    // tamaño del texto, el contraste y el teclado; aquí se leen y se ponen al elegir a ese usuario, para
    // que el inicio se vea como su escritorio y al entrar no cambie nada de golpe. Cualquiera puede
    // escribir ahí, así que nada se usa sin comprobar: carpeta del propio usuario, valores conocidos.
    readonly property string aspectDir: Quickshell.env("BZN_ASPECTO") || "/var/lib/blakzen/aspecto"
    property var aspects: ({})          // usuario → { wallpaper, mode, accentIndex, … , at }
    property bool aspectsRead: false
    property bool picked: false         // ya se ha elegido usuario a mano: no se salta al último
    // Accesibilidad de esta pantalla (barra): se suma a lo que tenga el usuario
    property bool bigText: false
    property bool highContrast: false
    property var kbChosen: null         // teclado elegido aquí a mano: manda sobre el del usuario
    property string menu: ""            // menú abierto de la barra: "" | kb | a11y

    function clean(login, raw) {
        let o = {};
        try { o = JSON.parse(raw) || {}; } catch (e) { return null; }
        const photo = aspectDir + "/" + login + "/fondo.jpg";
        const scale = Number(o.textScale);
        const kb = Prefs.layouts.find(l => l.layout === o.kbLayout && l.variant === (o.kbVariant || ""));
        return {
            wallpaper: o.wallpaper === photo || Fondos.known.indexOf(o.wallpaper) >= 0 ? o.wallpaper : Fondos.fallback,
            mode: o.mode === "light" ? "light" : "dark",
            accentIndex: Math.max(0, Math.min(Theme.accentsDark.length - 1, parseInt(o.accentIndex) || 0)),
            themeAuto: o.themeAuto === true,
            textScale: scale >= 1 && scale <= 1.5 ? scale : 1,
            highContrast: o.highContrast === true, reduceMotion: o.reduceMotion === true,
            kb: kb ?? null
        };
    }
    Process {
        running: true
        command: ["sh", "-c", "for u in \"$1\"/*; do f=\"$u/ajustes.json\"; [ -d \"$u\" ] && [ ! -L \"$u\" ] && [ -f \"$f\" ] && [ ! -L \"$f\" ] || continue; "
            + "n=${u##*/}; [ \"$(stat -c %U \"$u\")\" = \"$n\" ] || continue; "
            + "printf '%s\\t%s\\t' \"$n\" \"$(stat -c %Y \"$f\")\"; head -c 2048 \"$f\" | tr -d '\\n\\t'; echo; done", "sh", root.aspectDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {};
                for (const line of text.split("\n")) {
                    const f = line.split("\t");
                    if (f.length < 3) continue;
                    const a = root.clean(f[0], f[2]);
                    if (a) { a.at = parseInt(f[1]) || 0; m[f[0]] = a; }
                }
                root.aspects = m; root.aspectsRead = true;
                root.pickLast();
            }
        }
    }
    // se empieza por quien usó el equipo la última vez
    function pickLast() {
        if (!aspectsRead || !users.length || picked) return;
        let best = -1, at = 0;
        users.forEach((u, i) => { const a = aspects[u.login]; if (a && a.at > at) { at = a.at; best = i; } });
        if (best >= 0) current = best;
        applyAspect();
    }
    function setKeyboard(l) {
        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ input = { kb_layout = " + JSON.stringify(l.layout) + ", kb_variant = " + JSON.stringify(l.variant) + " } })"]);
        kbCheck.restart();
    }
    Timer { id: kbCheck; interval: 250; onTriggered: caps.check() }
    function applyAspect() {
        // no «user»: al cambiar «current» su enlace puede no haberse actualizado todavía
        const who = users[Math.min(current, users.length - 1)];
        const a = (who && aspects[who.login]) || { wallpaper: Fondos.fallback, mode: "dark", accentIndex: 0, themeAuto: false,
                                                     textScale: 1, highContrast: false, reduceMotion: false, kb: null };
        // con el modo automático, el de esta hora (el guardado puede ser de ayer)
        Theme.mode = a.themeAuto && Sun.ready ? (Sun.day ? "light" : "dark") : a.mode;
        Theme.accentIndex = a.accentIndex;
        const d = Prefs.data;
        if (d.wallpaper !== a.wallpaper) d.wallpaper = a.wallpaper;
        const scale = Math.max(a.textScale, bigText ? 1.3 : 1);
        if (d.textScale !== scale) d.textScale = scale;
        const hc = a.highContrast || highContrast;
        if (d.highContrast !== hc) d.highContrast = hc;
        if (d.reduceMotion !== a.reduceMotion) d.reduceMotion = a.reduceMotion;
        // y su teclado: la contraseña se escribe con la distribución con la que se eligió
        if (!kbChosen && a.kb && (a.kb.layout !== caps.layout || a.kb.variant !== caps.variant)) setKeyboard(a.kb);
    }
    onCurrentChanged: applyAspect()
    onBigTextChanged: applyAspect()
    onHighContrastChanged: applyAspect()
    Connections {
        target: Sun
        function onReadyChanged() { root.applyAspect() }
        function onDayChanged() { root.applyAspect() }
    }
    // Theme y Prefs cargan lo suyo al arrancar (lo que dejó bzn-greeter): después manda lo de aquí
    Connections { target: Theme; function onLoadedChanged() { if (root.aspectsRead) root.applyAspect() } }
    Timer { interval: 400; running: root.aspectsRead; onTriggered: root.applyAspect() }

    function pick(i) {
        if (phase !== "idle" || i === current) return;
        picked = true; current = i;
        message = ""; isError = false;
    }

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
                root.pickLast();
            }
        }
    }

    // devuelve false si no se ha podido enviar (el texto se queda en el campo)
    function submit(text) {
        if (!user || phase === "launching" || checking || blocked) return false;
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
        field.shake();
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
                // el aviso de cuenta bloqueada lo da esta pantalla, con el tiempo que falta
                if (error && root.user && fl.pamMessage(root.user.login, msg)) root.message = "";
                else { root.message = msg; root.isError = error; }
                if (!error) Greetd.respond("");
            }
        }
        function onAuthFailure(msg) {
            const u = root.user.login, locked = fl.failed(u), left = fl.remaining(u);
            root.quietErrors = true; quiet.restart();
            // bloqueada: el aviso (con la cuenta atrás) sale de fl
            root.fail(locked ? "" : "Contraseña incorrecta · " + (left === 1 ? "te queda 1 intento" : "te quedan " + left + " intentos"), false);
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
        // pantallas bajas (portátiles de 768): reloj y avatar más pequeños para que nada se pise
        readonly property bool compact: height < 900

        // velo: reloj, fecha y nombre se leen con cualquier fondo
        Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.bg, Theme.contrast ? 0.7 : 0.4) }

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
                spacing: 12
                opacity: root.revClock
                transform: Translate { y: (1 - root.revClock) * -14 }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(clock.date, "HH:mm")
                    color: Theme.text
                    lineHeight: 1; lineHeightMode: Text.ProportionalHeight
                    font { family: Theme.ui; pixelSize: Theme.px(win.compact ? 96 : 128); weight: Font.Light; letterSpacing: -3; features: { "tnum": 1 } }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: { const s = Qt.locale("es_ES").toString(clock.date, "dddd, d 'de' MMMM"); return s.charAt(0).toUpperCase() + s.slice(1) }
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(win.compact ? 20 : 24) }
                }
            }

            // ── usuario y contraseña ────────────────────────
            Column {
                id: card
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.35
                spacing: 0

                // el elegido en el centro, con el anillo del logo; los demás, a los lados
                Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: people.width; height: avatar.height
                Row {
                    id: people
                    spacing: 44
                    // con dos usuarios el otro va solo a la derecha: a la izquierda, su hueco
                    Repeater {
                        model: root.users.length > 1 ? [-1, 0, 1] : [0]
                        Item {
                            id: slot
                            required property int modelData
                            readonly property bool main: modelData === 0
                            readonly property int idx: (root.current + modelData + root.users.length) % Math.max(1, root.users.length)
                            readonly property var who: root.users[idx] ?? null
                            readonly property bool empty: !main && (root.users.length === 2 && modelData === -1)
                            width: main ? avatar.width : 64
                            height: avatar.height
                            Item {
                                // otro usuario: avatar pequeño y su nombre; un clic lo elige
                                anchors.centerIn: parent
                                width: 64; height: 64 + 8 + otherName.implicitHeight
                                visible: !slot.main && !slot.empty
                                opacity: root.revRest * (root.phase === "idle" ? 1 : 0.4)
                                Rectangle {
                                    width: 64; height: 64; radius: 32
                                    color: Theme.alpha(Theme.window, 0.62)
                                    border { width: 2; color: Theme.alpha(Theme.text, otherArea.containsMouse ? 0.8 : 0.4) }
                                    Text {
                                        anchors.centerIn: parent
                                        text: slot.who ? slot.who.name.charAt(0).toUpperCase() : ""
                                        color: Theme.text
                                        font { family: Theme.ui; pixelSize: Theme.px(26); weight: Font.Medium }
                                    }
                                }
                                Text {
                                    id: otherName
                                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                                    width: 120; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                    text: slot.who ? slot.who.name : ""
                                    color: Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                                }
                                MouseArea {
                                    id: otherArea
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    Accessible.role: Accessible.Button
                                    Accessible.name: slot.who ? "Entrar como " + slot.who.name : ""
                                    onClicked: { root.pick(slot.idx); field.clear(); field.grab() }
                                }
                            }
                        }
                    }
                }
                // el avatar elegido va aparte, sobre el hueco central: es uno solo aunque cambie la fila
                Rectangle {
                    id: avatar
                    anchors.centerIn: parent
                    width: win.compact ? 104 : 128; height: width; radius: width / 2
                    opacity: root.revAvatar
                    color: Theme.alpha(Theme.window, 0.62)
                    border { width: 3; color: Theme.accent }
                    Text {
                        anchors.centerIn: parent
                        text: root.user ? root.user.name.charAt(0).toUpperCase() : ""
                        color: Theme.accent
                        font { family: Theme.ui; pixelSize: Theme.px(win.compact ? 42 : 52); weight: Font.Medium }
                    }
                }
                }
                Item { width: 1; height: 22 }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.user ? root.user.name : "Sin usuarios"
                    opacity: root.revName
                    transform: Translate { y: (1 - root.revName) * 14 }
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(28); weight: Font.DemiBold }
                }
                Item { width: 1; height: 24 }

                AccessField {
                    id: field
                    anchors.horizontalCenter: parent.horizontalCenter
                    opacity: root.revField
                    label: root.user ? "Contraseña de " + root.user.name : "Contraseña"
                    placeholder: root.checking ? "Comprobando…" : root.phase === "launching" ? "Entrando…" : root.prompt
                    busy: root.checking || root.phase === "launching"
                    error: root.isError && !root.blocked
                    lockedText: !root.blocked ? "" : fl.until[root.user.login] ? "Cuenta bloqueada un momento" : "Cuenta bloqueada"
                    onAccepted: if (root.submit(text)) clear()
                    onTextChanged: if (text.length) root.isError = false
                    onEscaped: { if (root.menu) root.menu = ""; else clear() }
                    onCapsPressed: caps.check()
                    onArrow: dir => { if (root.users.length > 1) root.pick((root.current + dir + root.users.length) % root.users.length) }
                    // al acabar el bloqueo el campo vuelve a estar listo
                    onBlockedChanged: if (!blocked) { root.isError = false; grab() }
                }
                Item { width: 1; height: 14 }

                // fila del aviso, siempre con su sitio (nada salta al aparecer): bloqueo o error, y a su
                // lado Bloq Mayús; si no hay nada que decir y hay más usuarios, cómo cambiar
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: pill.width; height: 30
                    opacity: root.revRest
                    readonly property string msg: root.blocked ? fl.text(root.user.login) : root.message
                    readonly property bool hint: !msg.length && !caps.on && root.users.length > 1 && root.phase === "idle"
                    Rectangle {
                        id: pill
                        width: notice.implicitWidth + 28; height: 30; radius: 15
                        color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.8)
                        opacity: parent.msg.length || caps.on || parent.hint ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }
                        Row {
                            id: notice
                            anchors.centerIn: parent
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: pill.parent.msg.length > 0
                                text: pill.parent.msg
                                color: root.isError || root.blocked ? (Theme.light ? "#c62f2f" : "#ff8a8a") : Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(14); features: { "tnum": 1 } }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: pill.parent.msg.length > 0 && caps.on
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
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: pill.parent.hint
                                spacing: 8
                                KeyCap { anchors.verticalCenter: parent.verticalCenter; text: "←" }
                                KeyCap { anchors.verticalCenter: parent.verticalCenter; text: "→" }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "para cambiar de usuario"
                                    color: Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(14) }
                                }
                            }
                        }
                    }
                }
            }

            // ── barra: la del escritorio, todavía vacía ─────
            AccessBar {
                id: bar
                opacity: root.revRest
                AccessBarButton {
                    id: kbButton
                    icon: "keyboard"; text: caps.layoutName || "Teclado"
                    description: "Teclado: " + caps.layoutName + ". Cambiar la distribución"
                    open: root.menu === "kb"
                    onClicked: { root.menu = root.menu === "kb" ? "" : "kb"; field.grab() }
                }
                AccessBarButton {
                    id: a11yButton
                    icon: "accessibility"; text: "Accesibilidad"
                    description: "Accesibilidad: texto grande y alto contraste"
                    open: root.menu === "a11y"
                    onClicked: { root.menu = root.menu === "a11y" ? "" : "a11y"; field.grab() }
                }
                Item {
                    width: 13; height: 38
                    Rectangle { anchors.centerIn: parent; width: 1; height: 20; color: Theme.line }
                }
                AccessBarButton { icon: "moon"; text: "Suspender"; onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
                AccessBarButton { icon: "restart"; text: "Reiniciar"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
                AccessBarButton { icon: "power"; text: "Apagar"; onClicked: Quickshell.execDetached(["systemctl", "poweroff"]) }
            }

            // ── menús de la barra (teclado y accesibilidad) ──
            MouseArea { anchors.fill: parent; visible: root.menu !== ""; onClicked: { root.menu = ""; field.grab() } }
            Rectangle {
                id: pop
                readonly property Item from: root.menu === "kb" ? kbButton : a11yButton
                visible: root.menu !== ""
                width: Math.round(248 * Theme.textScale)
                height: popCol.implicitHeight + 12
                x: Math.min(ui.width - width - Theme.gap, Math.max(Theme.gap, pop.from.mapToItem(ui, pop.from.width, 0).x - width))
                y: bar.y - height - 8
                radius: 14
                color: Theme.window
                border { width: 1; color: Theme.border }
                MouseArea { anchors.fill: parent }      // un clic dentro no lo cierra

                component Entry: Rectangle {
                    id: entry
                    property string text: ""
                    property bool on: false
                    signal clicked()
                    width: popCol.width; height: Math.round(36 * Theme.textScale); radius: 9
                    color: on ? Theme.alpha(Theme.accent, 0.13) : entryArea.containsMouse ? Theme.hover : "transparent"
                    Text {
                        anchors { left: parent.left; leftMargin: 10; right: tick.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        text: entry.text
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                    }
                    AccessIcon { id: tick; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "check"; size: 16; color: Theme.accent; visible: entry.on }
                    MouseArea {
                        id: entryArea
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: entry.text + (entry.on ? ", elegido" : "")
                        onClicked: { entry.clicked(); field.grab() }
                    }
                }

                Column {
                    id: popCol
                    x: 6; y: 6
                    width: parent.width - 12
                    Repeater {
                        model: root.menu === "kb" ? Prefs.layouts : []
                        Entry {
                            required property var modelData
                            text: modelData.name
                            on: caps.layout === modelData.layout && caps.variant === modelData.variant
                            onClicked: { root.kbChosen = modelData; root.setKeyboard(modelData); root.menu = "" }
                        }
                    }
                    Entry { visible: root.menu === "a11y"; text: "Texto grande"; on: root.bigText; onClicked: root.bigText = !root.bigText }
                    Entry { visible: root.menu === "a11y"; text: "Alto contraste"; on: root.highContrast; onClicked: root.highContrast = !root.highContrast }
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
                const col = Qt.rgba(mix(ink.r, acc.r, m), mix(ink.g, acc.g, m), mix(ink.b, acc.b, m), 1);
                const strokeEnd = 3 / (width / 100 * sEnd);      // el contorno del avatar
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
                orb.sEnd = (avatar.width / 2 - 1.5) / (41.5 / 100 * orb.size0);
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
