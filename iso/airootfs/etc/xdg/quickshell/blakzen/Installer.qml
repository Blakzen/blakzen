import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects

// «Instalar Blakzen»: asistente sobre /usr/local/bin/bzn-install (que hace todo el trabajo como root).
// Pasos: idioma y teclado · disco · tu cuenta · resumen · instalación. El teclado va lo primero para que
// la contraseña se escriba ya con la distribución del usuario.
FloatingWindow {
    id: win
    title: "Instalar Blakzen"
    visible: Ui.installerOpen
    implicitWidth: 900
    implicitHeight: 620
    // por debajo de esto la barra lateral no deja sitio al contenido
    minimumSize: Qt.size(720, 520)
    color: Theme.window
    onVisibleChanged: if (!visible && !installing) Ui.installerOpen = false

    readonly property var steps: ["Idioma y teclado", "Disco", "Tu cuenta", "Resumen", "Instalación"]
    property int step: 0
    // en la cuenta, el cursor empieza en el nombre
    onStepChanged: if (step === 2) Qt.callLater(() => fName.input.forceActiveFocus())

    // ── datos del asistente ──────────────────────────────────
    property var disks: []
    property int diskIndex: -1
    readonly property var disk: diskIndex >= 0 && diskIndex < disks.length ? disks[diskIndex] : null
    property string fullName: ""
    property string userName: ""
    property bool userEdited: false
    property string password: ""
    property string password2: ""
    property string hostName: "blakzen"
    property var zones: []
    property string zone: "Europe/Madrid"
    property bool encrypt: false
    // idioma y teclado: los mismos que se hayan elegido en la bienvenida del USB (Ui.installLang y la
    // distribución de Prefs). El teclado se aplica al momento en el sistema en vivo (Prefs.setLayout):
    // así la contraseña se escribe igual que luego
    readonly property var languages: Ui.installLangs
    readonly property string lang: Ui.installLang
    readonly property int layoutIndex: Math.max(0, Prefs.layouts.findIndex(l => l.layout === Prefs.data.kbLayout && l.variant === Prefs.data.kbVariant))
    readonly property var layout: Prefs.layouts[layoutIndex]
    property bool confirmed: false

    // instalación
    property bool installing: progress.running
    property int percent: 0
    property string status: ""
    property string error: ""
    property bool done: false
    property var logLines: []

    readonly property var es: Qt.locale("es_ES")
    function gb(b) { return b >= 999.5e9 ? Number(b / 1e12).toLocaleString(es, 'f', b % 1e12 < 50e9 || b >= 10e12 ? 0 : 1) + " TB" : b < 1e9 ? Math.max(1, Math.round(b / 1e6)) + " MB" : Number(b / 1e9).toLocaleString(es, 'f', b >= 100e9 ? 0 : 1) + " GB" }

    // ── qué hay en un disco ──────────────────────────────────
    // A partir de sus particiones (bzn-install --list): qué sistemas tiene y cuánto hay ocupado, para
    // no borrar el que no es. Lo ocupado solo se sabe de lo que se puede leer sin montar; de lo demás
    // (NTFS, cifrados…) se dice lo que hay, sin inventar cifras.
    readonly property color amber: Theme.light ? "#935700" : "#ffc46b"
    readonly property color blue: Theme.light ? "#2f6fe0" : "#8ab4ff"
    readonly property color red: Theme.light ? "#c62f35" : "#ff8a8a"
    readonly property color danger: "#e5484d"
    function partKind(p) {
        const fs = (p.fs || "").toLowerCase(), type = (p.type || "").toLowerCase();
        const label = ((p.label || "") + " " + (p.partlabel || "")).toLowerCase();
        if (type.indexOf("microsoft reserved") >= 0 || type.indexOf("windows recovery") >= 0) return "winsys";
        if (fs === "swap" || type.indexOf("efi") >= 0 || type.indexOf("bios boot") >= 0) return "sys";
        if (fs === "ntfs") return "windows";
        if (fs === "bitlocker") return "bitlocker";
        if (fs === "crypto_luks") return "luks";
        if (["ext2", "ext3", "ext4", "btrfs", "xfs", "f2fs", "bcachefs", "lvm2_member", "zfs_member"].indexOf(fs) >= 0)
            return label.indexOf("blakzen") >= 0 || label.indexOf("bzn") >= 0 ? "blakzen" : "linux";
        if (fs === "apfs" || fs === "hfsplus" || fs === "hfs") return "mac";
        if (fs === "iso9660" || fs === "udf") return "iso";
        if (fs) return "data";
        return "raw";
    }
    function lista(a) { return a.length < 2 ? a.join("") : a.slice(0, -1).join(", ") + " y " + a[a.length - 1]; }
    function diskInfo(d) {
        const parts = d.parts || [];
        const names = { windows: "Windows", bitlocker: "Windows cifrado con BitLocker", luks: "un sistema cifrado", blakzen: "otro Blakzen",
                        linux: "otro Linux", mac: "macOS", iso: "una imagen de instalación", data: "archivos" };
        let what = [], used = 0, unknown = 0, segs = [];
        for (const p of parts) {
            const k = partKind(p), sys = k === "sys" || k === "winsys";
            if (names[k] && what.indexOf(names[k]) < 0) what.push(names[k]);
            if (k === "winsys" && what.indexOf("Windows") < 0 && what.indexOf(names.bitlocker) < 0) what.unshift("Windows");
            if (p.used !== null && p.used !== undefined) {
                used += p.used;
                segs.push({ w: p.used / d.size, kind: sys ? "sys" : "used" });
            } else if (!sys && k !== "raw") {
                // no se sabe cuánto hay dentro: se enseña la partición entera, más tenue
                unknown++;
                segs.push({ w: p.size / d.size, kind: "unknown" });
            }
        }
        if (what.length > 1 && what[0] === "Windows" && what.indexOf(names.bitlocker) >= 0) what.shift();
        const n = parts.length, np = n === 1 ? "1 partición" : n + " particiones";
        let note;
        if (n === 0) note = "Vacío: no hay nada que perder.";
        else if (what.length === 0) note = "Tiene " + np + " sin nada reconocible dentro: se borraría todo.";
        else if (unknown > 0) note = "Tiene " + lista(what) + " (" + np + "). No se puede saber cuánto hay ocupado sin abrirlo: se borraría todo.";
        else if (used < 64e6) note = "Tiene " + lista(what) + ", sin apenas nada dentro: se borraría todo.";
        else note = "Tiene " + lista(what) + ", con " + gb(used) + " ocupados: se borraría todo.";
        return { note: note, warn: n > 0, segs: segs.filter(s => s.w > 0) };
    }

    // nombre de usuario sugerido a partir del nombre: «José Pérez» → «jose»
    function suggest(name) {
        let s = (name || "").trim().split(/\s+/)[0] || "";
        s = s.normalize ? s.normalize("NFD").replace(/[̀-ͯ]/g, "") : s;
        return s.toLowerCase().replace(/ñ/g, "n").replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "").slice(0, 32);
    }
    onFullNameChanged: if (!userEdited) userName = suggest(fullName)

    readonly property string accountError: {
        if (!fullName.trim()) return "Escribe tu nombre";
        if (!/^[a-z_][a-z0-9_-]{0,31}$/.test(userName)) return "El usuario solo puede llevar minúsculas, números, - y _, y empezar por una letra";
        if (["root", "blakzen", "greeter"].indexOf(userName) >= 0) return "Ese nombre de usuario está reservado";
        if (password.length < 4) return "La contraseña debe tener al menos 4 caracteres";
        if (password !== password2) return "Las contraseñas no coinciden";
        if (!/^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$/.test(hostName)) return "El nombre del equipo solo puede llevar letras, números y guiones";
        return "";
    }
    readonly property bool canNext: {
        switch (step) {
        case 0: return zones.indexOf(zone) >= 0;
        case 1: return disk !== null;
        case 2: return accountError === "";
        case 3: return confirmed;
        default: return false;
        }
    }

    function reset() {
        step = 0; diskIndex = -1; confirmed = false; percent = 0; status = ""; error = ""; done = false; logLines = [];
        password = ""; password2 = "";
        diskList.running = true;
    }

    Process {
        id: diskList
        running: win.visible
        // en el USB, como root: así puede leer cuánto hay ocupado en cada partición sin montarla
        command: (Ui.live ? ["sudo", "-n", "/usr/local/bin/bzn-install"] : ["bzn-install"]).concat(["--list"])
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.disks = JSON.parse(text); } catch (e) { win.disks = []; }
                // un solo disco y vacío: ya va elegido. Si tiene algo dentro, que lo elija quien instala,
                // después de leer lo que contiene
                if (win.disks.length === 1 && !(win.disks[0].parts || []).length) win.diskIndex = 0;
            }
        }
    }
    Process {
        running: win.visible && win.zones.length === 0
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector { onStreamFinished: win.zones = text.trim().split("\n").filter(z => z.indexOf("/") > 0) }
    }

    Process {
        id: progress
        command: ["sudo", "-n", "/usr/local/bin/bzn-install", "--disk", win.disk ? win.disk.path : "",
                  "--user", win.userName, "--name", win.fullName.trim(), "--host", win.hostName, "--tz", win.zone,
                  "--lang", win.lang, "--keymap", win.layout.layout + (win.layout.variant ? "/" + win.layout.variant : "")]
                  .concat(win.encrypt ? ["--encrypt"] : [])
        stdinEnabled: true
        onStarted: { write(win.password + "\n"); stdinEnabled = false; win.password = ""; win.password2 = ""; }
        onExited: (code) => {
            if (!win.done && !win.error) win.error = "La instalación terminó de forma inesperada (código " + code + ")";
        }
        stdout: SplitParser {
            onRead: line => {
                const l = win.logLines.slice(-200); l.push(line); win.logLines = l;
                if (line.startsWith("PASO ")) {
                    const m = line.match(/^PASO (\d+) (.*)$/);
                    if (m) { win.percent = parseInt(m[1]); win.status = m[2]; }
                } else if (line.startsWith("ERROR ")) {
                    win.error = line.slice(6);
                } else if (line === "HECHO") {
                    win.percent = 100; win.done = true;
                }
            }
        }
        stderr: SplitParser {
            onRead: line => { const l = win.logLines.slice(-200); l.push(line); win.logLines = l; }
        }
    }

    function install() {
        step = 4; percent = 0; status = "Empezando"; error = ""; done = false; logLines = [];
        progress.stdinEnabled = true;
        progress.running = true;
    }

    // ── piezas ───────────────────────────────────────────────
    component Icon: Image {
        id: ic
        property string name
        property color tint: Theme.text
        property int size: 18
        source: Qt.resolvedUrl("icons/" + name + ".svg")
        sourceSize { width: size * 2; height: size * 2 }
        width: size; height: size
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1; colorizationColor: ic.tint }
    }
    component Pick: Rectangle {
        id: pick
        property string text
        property bool selected: false
        signal picked()
        width: ListView.view ? ListView.view.width : 300; height: 34; radius: 8
        color: selected ? Theme.alpha(Theme.accent, 0.13) : pArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.ListItem
        Accessible.name: text + (selected ? ", elegido" : "")
        Accessible.onPressAction: pick.picked()
        Text {
            anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 34; verticalCenter: parent.verticalCenter }
            text: pick.text; elide: Text.ElideRight
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(14); weight: pick.selected ? Font.DemiBold : Font.Normal }
        }
        Icon { visible: pick.selected; anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } name: "check-bold"; size: 14; tint: Theme.accent }
        MouseArea { id: pArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pick.picked() }
    }
    component Caption: Text {
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }

    component Button: Rectangle {
        id: btn
        property string text
        property bool primary: false
        property bool danger: false
        property bool enabled: true
        signal clicked()
        width: label.implicitWidth + (primary ? 40 : 36); height: 40; radius: 11
        opacity: enabled ? 1 : 0.4
        color: primary ? (danger ? "#e5484d" : Theme.accent)
                       : area.containsMouse && enabled ? Theme.alpha(Theme.text, 0.13) : Theme.alpha(Theme.text, 0.08)
        border { width: activeFocus ? 2 : 0; color: primary ? Theme.text : Theme.accent }
        activeFocusOnTab: enabled
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: if (enabled) clicked()
        Keys.onReturnPressed: if (enabled) clicked()
        Keys.onSpacePressed: if (enabled) clicked()
        Text {
            id: label; anchors.centerIn: parent; text: btn.text
            color: btn.primary ? (btn.danger ? "white" : Theme.onAccent) : Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(14); weight: btn.primary ? Font.DemiBold : Font.Medium }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; enabled: btn.enabled; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    component Field: Column {
        id: fld
        property string label
        property alias text: input.text
        property alias input: input
        property bool secret: false
        property string placeholder: ""
        signal edited()
        spacing: 7
        width: 380
        Text { text: fld.label; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
        Rectangle {
            width: parent.width; height: 42; radius: 11
            color: Theme.hover
            border { width: 1; color: input.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                verticalAlignment: TextInput.AlignVCenter
                echoMode: fld.secret ? TextInput.Password : TextInput.Normal
                passwordCharacter: "•"
                color: Theme.text; selectionColor: Theme.alpha(Theme.accent, 0.4)
                font { family: Theme.ui; pixelSize: Theme.px(15) }
                clip: true
                activeFocusOnTab: true
                Accessible.name: fld.label
                // Tab, Mayús + Tab e Intro saltan de campo y seleccionan lo que haya en el nuevo (el usuario
                // propuesto, por ejemplo), así escribir lo sustituye; con un clic, el cursor va donde se pincha
                function jump(fwd) {
                    const n = nextItemInFocusChain(fwd);
                    if (!n) return;
                    n.forceActiveFocus(fwd ? Qt.TabFocusReason : Qt.BacktabFocusReason);
                    if (n.selectAll) n.selectAll();
                }
                Keys.onTabPressed: jump(true)
                Keys.onBacktabPressed: jump(false)
                Keys.onReturnPressed: jump(true)
                Keys.onEnterPressed: jump(true)
                onTextEdited: fld.edited()
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: fld.placeholder; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
            }
        }
    }

    component Title: Column {
        property string title
        property string subtitle
        spacing: 6
        width: parent ? parent.width : 400
        Text { text: parent.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(24); weight: Font.DemiBold } }
        Text { text: parent.subtitle; visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; color: Theme.dim; lineHeight: 1.2; font { family: Theme.ui; pixelSize: Theme.px(14) } }
    }

    // ── ventana ──────────────────────────────────────────────
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: if (!win.installing) Ui.installerOpen = false

        // barra lateral con los pasos
        Rectangle {
            id: rail
            // panel redondeado dentro de la ventana, sin barra de título encima (WinChrome)
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 8 }
            // con el texto ampliado, la lista de pasos se ensancha para que quepan los nombres
            width: Math.round(222 + (Theme.textScale - 1) * 130)
            radius: 12
            color: Theme.sidebar
            border { width: 1; color: Theme.sidebarEdge }

            Row {
                id: brand
                x: 18; y: 10; height: 44
                spacing: 10
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("icons/logo.png")
                    width: 22; height: 22; sourceSize: Qt.size(44, 44)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; width: rail.width - 62; elide: Text.ElideRight; text: "Instalar Blakzen"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.Bold } }
            }

            Column {
                x: 10; y: 62
                width: parent.width - 20
                spacing: 2
                Repeater {
                    model: win.steps
                    // hecho: marca en acento tenue · actual: fila con fondo y número en placa clara · pendiente: tenue
                    Rectangle {
                        id: stepRow
                        required property string modelData
                        required property int index
                        readonly property bool now: index === win.step && !(index === 4 && win.done)
                        readonly property bool finished: index < win.step || (index === 4 && win.done)
                        // se puede volver a un paso ya hecho mientras no se haya empezado a instalar
                        readonly property bool back: finished && win.step < 4
                        width: parent.width; height: 38; radius: 9
                        color: index === win.step ? Theme.alpha(Theme.text, 0.08) : sArea.containsMouse && back ? Theme.hover : "transparent"
                        Accessible.role: Accessible.ListItem
                        Accessible.name: "Paso " + (index + 1) + ": " + modelData + (finished ? ", hecho" : now ? ", actual" : "")
                        Rectangle {
                            x: 9; anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            color: stepRow.finished ? Theme.alpha(Theme.accent, 0.16) : stepRow.now ? Theme.text : Theme.alpha(Theme.text, 0.08)
                            Icon { anchors.centerIn: parent; visible: stepRow.finished; name: "check-bold"; size: 12; tint: Theme.accent }
                            Text {
                                anchors.centerIn: parent
                                visible: !stepRow.finished
                                text: String(stepRow.index + 1)
                                color: stepRow.now ? Theme.window : Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(11.5); weight: Font.Bold }
                            }
                        }
                        Text {
                            x: 42; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 50; elide: Text.ElideRight
                            text: stepRow.modelData
                            color: stepRow.now || stepRow.finished ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: stepRow.now ? Font.DemiBold : Font.Normal }
                        }
                        MouseArea { id: sArea; anchors.fill: parent; hoverEnabled: true; enabled: stepRow.back; cursorShape: Qt.PointingHandCursor; onClicked: win.step = stepRow.index }
                    }
                }
            }
        }

        // contenido del paso
        Item {
            id: content
            // ancho limitado y centrado: en pantalla completa las líneas no se estiran
            readonly property real avail: parent.width - rail.width - 8
            width: Math.min(avail - 72, 680)
            anchors { left: rail.right; top: parent.top; bottom: nav.top; topMargin: 52
                      leftMargin: Math.max(36, (avail - width) / 2) }

            // 0 · idioma y teclado (y zona horaria): lo primero, antes de escribir nada
            Item {
                visible: win.step === 0
                anchors.fill: parent
                Title {
                    id: regionTitle
                    title: "Idioma y teclado"
                    subtitle: "Blakzen se copia a un disco de este equipo, sin conexión y en unos minutos. Elige primero el teclado: cambia al momento, para que la contraseña salga como esperas."
                }
                Row {
                    anchors { top: regionTitle.bottom; topMargin: 18; bottom: parent.bottom; left: parent.left; right: parent.right }
                    spacing: 24
                    // idioma y zona horaria
                    Item {
                        width: (parent.width - 24) / 2; height: parent.height
                        Caption { id: langCap; text: "Idioma del sistema" }
                        ListView {
                            id: langList
                            anchors { top: langCap.bottom; topMargin: 8; left: parent.left; right: parent.right }
                            height: Math.min(34 * 4, Math.max(68, parent.height * 0.34))
                            clip: true
                            model: win.languages
                            onVisibleChanged: if (visible) positionViewAtIndex(win.languages.findIndex(l => l.code === win.lang), ListView.Contain)
                            delegate: Pick {
                                required property var modelData
                                text: modelData.name
                                selected: modelData.code === win.lang
                                onPicked: Ui.installLang = modelData.code
                            }
                        }
                        Caption { id: zoneCap; anchors { top: langList.bottom; topMargin: 14 } text: "Zona horaria" }
                        Rectangle {
                            id: tzBox
                            anchors { top: zoneCap.bottom; topMargin: 8; left: parent.left; right: parent.right }
                            height: 38; radius: 10; color: Theme.hover
                            border { width: 1; color: tzSearch.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                            TextInput {
                                id: tzSearch
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text; selectionColor: Theme.alpha(Theme.accent, 0.4)
                                font { family: Theme.ui; pixelSize: Theme.px(14) }
                                clip: true
                                activeFocusOnTab: true
                                Accessible.name: "Buscar zona horaria. Elegida: " + win.zone.replace(/_/g, " ")
                                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar ciudad… (" + win.zone.replace(/_/g, " ") + ")"; color: Theme.alpha(Theme.dim, 0.7); font: parent.font; elide: Text.ElideRight; width: parent.width }
                            }
                        }
                        ListView {
                            id: zoneList
                            anchors { top: tzBox.bottom; topMargin: 6; bottom: parent.bottom; left: parent.left; right: parent.right }
                            clip: true
                            model: win.zones.filter(z => !tzSearch.text || z.toLowerCase().replace(/_/g, " ").indexOf(tzSearch.text.toLowerCase()) >= 0)
                            // la zona elegida siempre a la vista al entrar o al filtrar
                            function reveal() { positionViewAtIndex(Math.max(0, model.indexOf(win.zone)), ListView.Center) }
                            onModelChanged: Qt.callLater(reveal)
                            onVisibleChanged: if (visible) Qt.callLater(reveal)
                            delegate: Pick {
                                required property string modelData
                                text: modelData.replace(/_/g, " ").replace("/", " · ")
                                selected: modelData === win.zone
                                onPicked: win.zone = modelData
                            }
                        }
                    }
                    // teclado y dónde probarlo
                    Item {
                        width: (parent.width - 24) / 2; height: parent.height
                        Caption { id: kbCap; text: "Teclado" }
                        ListView {
                            id: kbList
                            anchors { top: kbCap.bottom; topMargin: 8; bottom: kbTest.top; bottomMargin: 10; left: parent.left; right: parent.right }
                            clip: true
                            model: Prefs.layouts
                            onVisibleChanged: if (visible) positionViewAtIndex(win.layoutIndex, ListView.Contain)
                            delegate: Pick {
                                required property var modelData
                                required property int index
                                text: modelData.name
                                selected: index === win.layoutIndex
                                onPicked: Prefs.setLayout(modelData)
                            }
                        }
                        Rectangle {
                            id: kbTest
                            anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                            height: 38; radius: 10; color: Theme.hover
                            border { width: 1; color: kbInput.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                            TextInput {
                                id: kbInput
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text; selectionColor: Theme.alpha(Theme.accent, 0.4)
                                font { family: Theme.ui; pixelSize: Theme.px(14) }
                                clip: true
                                activeFocusOnTab: true
                                Accessible.name: "Campo para probar el teclado"
                                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Prueba aquí el teclado: ñ ç @ €"; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
                            }
                        }
                    }
                }
            }

            // 1 · disco
            Item {
                visible: win.step === 1
                anchors.fill: parent
                Title { id: diskTitle; title: "Elige el disco"; subtitle: "Blakzen usará el disco entero y borrará lo que tenga. Mira qué hay en cada uno." }
                // la lista se desplaza si hay muchos discos; el cifrado queda siempre a la vista, debajo
                Flickable {
                    id: diskFlick
                    anchors { top: diskTitle.bottom; topMargin: 20; bottom: encCard.top; bottomMargin: 12; left: parent.left; right: parent.right }
                    contentHeight: diskCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: diskCol
                        width: parent.width
                        spacing: 10
                        Text {
                            visible: win.disks.length === 0
                            width: parent.width; wrapMode: Text.WordWrap
                            text: diskList.running ? "Buscando discos…" : "No hay ningún disco donde instalar (hacen falta al menos 12 GB)."
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                        }
                        Repeater {
                            model: win.disks
                            // cada disco enseña lo que contiene; el elegido va teñido y con la marca, sin contorno
                            Rectangle {
                                id: diskCard
                                required property var modelData
                                required property int index
                                readonly property bool sel: index === win.diskIndex
                                readonly property var info: win.diskInfo(modelData)
                                readonly property string kind: modelData.removable || modelData.tran === "usb" ? "USB" : modelData.tran === "nvme" ? "NVMe" : modelData.tran === "sata" ? "SATA" : ""
                                width: diskCol.width; height: dCol.implicitHeight + 28; radius: 14
                                color: sel ? Theme.alpha(Theme.accent, dArea.containsMouse ? 0.14 : 0.10) : dArea.containsMouse ? Theme.alpha(Theme.text, 0.07) : Theme.alpha(Theme.text, 0.04)
                                border { width: activeFocus ? 2 : 0; color: Theme.accent }
                                activeFocusOnTab: true
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: modelData.model + ", " + win.gb(modelData.size) + (sel ? ", elegido" : "")
                                Accessible.description: info.note
                                Accessible.onPressAction: win.diskIndex = index
                                Keys.onReturnPressed: win.diskIndex = index
                                Keys.onSpacePressed: win.diskIndex = index
                                Column {
                                    id: dCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: 16; rightMargin: 16 }
                                    spacing: 11
                                    Item {
                                        width: parent.width; height: 40
                                        Rectangle {
                                            id: dIcon
                                            width: 40; height: 40; radius: 10
                                            color: Theme.alpha(Theme.text, 0.07)
                                            Icon { anchors.centerIn: parent; name: diskCard.kind === "USB" ? "usb" : "disk"; size: 20 }
                                        }
                                        Column {
                                            anchors { left: dIcon.right; leftMargin: 14; right: dMark.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                            spacing: 2
                                            Text { width: parent.width; elide: Text.ElideRight; text: diskCard.modelData.model; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold } }
                                            Text {
                                                width: parent.width; elide: Text.ElideRight
                                                text: win.gb(diskCard.modelData.size) + (diskCard.kind ? " · " + diskCard.kind : "") + " · " + diskCard.modelData.path
                                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                                            }
                                        }
                                        // marca circular: rellena en el elegido, hueca en los demás
                                        Rectangle {
                                            id: dMark
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            width: 22; height: 22; radius: 11
                                            color: diskCard.sel ? Theme.accent : "transparent"
                                            border { width: diskCard.sel ? 0 : 1.5; color: Theme.alpha(Theme.text, 0.32) }
                                            Icon { anchors.centerIn: parent; visible: diskCard.sel; name: "check-bold"; size: 12; tint: Theme.onAccent }
                                        }
                                    }
                                    // ocupación: lo del sistema en gris, los archivos en azul y, más tenue, lo que no se puede medir
                                    Rectangle {
                                        id: dBar
                                        width: parent.width; height: 8; radius: 4
                                        color: Theme.alpha(Theme.text, 0.09)
                                        clip: true
                                        Row {
                                            height: parent.height
                                            spacing: 2
                                            Repeater {
                                                model: diskCard.info.segs
                                                Rectangle {
                                                    required property var modelData
                                                    width: Math.max(3, dBar.width * modelData.w - 2); height: 8
                                                    radius: 2
                                                    color: modelData.kind === "sys" ? Theme.dim : modelData.kind === "used" ? win.blue : Theme.alpha(Theme.text, 0.28)
                                                }
                                            }
                                        }
                                    }
                                    Text {
                                        width: parent.width; wrapMode: Text.WordWrap
                                        text: diskCard.info.note
                                        color: diskCard.info.warn ? win.amber : Theme.dim
                                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                                    }
                                }
                                MouseArea { id: dArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.diskIndex = diskCard.index }
                            }
                        }
                    }
                }
                // barra de desplazamiento, solo si la lista no cabe
                Rectangle {
                    visible: diskFlick.contentHeight > diskFlick.height
                    anchors { left: diskFlick.right; leftMargin: 6 }
                    y: diskFlick.y + diskFlick.visibleArea.yPosition * diskFlick.height
                    width: 4; height: diskFlick.visibleArea.heightRatio * diskFlick.height; radius: 2
                    color: Theme.alpha(Theme.text, 0.25)
                }
                // cifrado
                Rectangle {
                    id: encCard
                    visible: win.disks.length > 0
                    anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                    height: Math.max(encText.implicitHeight, 28) + 28; radius: 14
                    color: Theme.alpha(Theme.text, encArea.containsMouse ? 0.07 : 0.04)
                    Column {
                        id: encText
                        anchors { left: parent.left; leftMargin: 16; right: encSwitch.left; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        spacing: 3
                        Text { text: "Cifrar el disco"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold } }
                        Text {
                            width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.15
                            text: "Nadie podrá leer tus archivos si pierdes el equipo o te lo roban. Pedirá tu contraseña al encender; si la olvidas, no se pueden recuperar."
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                    }
                    MouseArea { id: encArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.encrypt = !win.encrypt }
                    Rectangle {
                        id: encSwitch
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        width: 46; height: 28; radius: 14
                        color: win.encrypt ? Theme.accent : Theme.alpha(Theme.text, 0.18)
                        border { width: activeFocus ? 2 : 0; color: Theme.text }
                        Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                        activeFocusOnTab: true
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: "Cifrar el disco"
                        Accessible.description: "Pedirá tu contraseña al encender; si la olvidas, los archivos no se pueden recuperar."
                        Accessible.checkable: true
                        Accessible.checked: win.encrypt
                        Accessible.onPressAction: win.encrypt = !win.encrypt
                        Accessible.onToggleAction: win.encrypt = !win.encrypt
                        Keys.onReturnPressed: win.encrypt = !win.encrypt
                        Keys.onSpacePressed: win.encrypt = !win.encrypt
                        Rectangle {
                            y: 3; x: win.encrypt ? parent.width - width - 3 : 3
                            width: 22; height: 22; radius: 11
                            color: win.encrypt ? Theme.onAccent : "#ffffff"
                            Behavior on x { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }

            // 2 · cuenta
            Column {
                visible: win.step === 2
                width: parent.width
                spacing: 14
                Title { title: "Tu cuenta"; subtitle: "Con esta contraseña entrarás en el equipo" + (win.encrypt ? " y se desbloqueará el disco al encender." : ".") }
                Item { width: 1; height: 2 }
                Field { id: fName; label: "Tu nombre"; placeholder: "Por ejemplo, Ana García"; onEdited: win.fullName = text }
                Field {
                    id: fUser; label: "Nombre de usuario"; text: win.userName
                    onEdited: { win.userEdited = true; win.userName = text }
                }
                Row {
                    spacing: 16
                    Field { id: fPass; width: 182; label: "Contraseña"; secret: true; onEdited: win.password = text }
                    Field { id: fPass2; width: 182; label: "Repítela"; secret: true; onEdited: win.password2 = text }
                }
                Field { id: fHost; label: "Nombre del equipo"; text: win.hostName; onEdited: win.hostName = text }
                Text {
                    width: parent.width; wrapMode: Text.WordWrap
                    text: (win.fullName || win.password) && win.accountError ? win.accountError
                        : "Teclado: " + win.layout.name + ". Si no es el tuyo, vuelve al primer paso antes de escribir la contraseña."
                    color: (win.fullName || win.password) && win.accountError ? win.red : Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                }
            }

            // 3 · resumen
            Column {
                visible: win.step === 3
                width: parent.width
                spacing: 20
                Title { title: "Resumen"; subtitle: "Revisa los datos antes de empezar." }
                Grid {
                    columns: 2
                    columnSpacing: 30; rowSpacing: 11
                    Repeater {
                        // celdas alternas etiqueta / valor
                        model: [
                            "Disco", win.disk ? win.disk.model + " · " + win.gb(win.disk.size) : "",
                            "Usuario", win.fullName.trim() + " (" + win.userName + ")",
                            "Equipo", win.hostName,
                            "Zona horaria", win.zone.replace(/_/g, " "),
                            "Idioma", (win.languages.find(l => l.code === win.lang) || { name: win.lang }).name,
                            "Teclado", win.layout.name,
                            "Cifrado", win.encrypt ? "Sí, pedirá la contraseña al encender" : "No"
                        ]
                        delegate: Text {
                            required property string modelData
                            required property int index
                            text: modelData
                            color: index % 2 ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(14.5); weight: index % 2 ? Font.Medium : Font.Normal }
                        }
                    }
                }
                Rectangle {
                    width: parent.width; height: warn.implicitHeight + 28; radius: 14
                    color: Theme.alpha(win.danger, confirmArea.containsMouse ? 0.19 : 0.14)
                    border { width: activeFocus ? 2 : 0; color: "#e5484d" }
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: warnText.text
                    Accessible.checkable: true
                    Accessible.checked: win.confirmed
                    Accessible.onPressAction: win.confirmed = !win.confirmed
                    Accessible.onToggleAction: win.confirmed = !win.confirmed
                    Keys.onReturnPressed: win.confirmed = !win.confirmed
                    Keys.onSpacePressed: win.confirmed = !win.confirmed
                    Column {
                        id: warn
                        anchors { left: box.right; leftMargin: 14; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 4
                        Text {
                            id: warnText
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "Entiendo que se borrará todo lo que hay en " + (win.disk ? win.disk.model + " (" + win.disk.path + ")" : "el disco") + " y no se podrá recuperar."
                            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                        }
                        // lo que se pierde, otra vez, justo donde se confirma
                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: win.disk ? win.diskInfo(win.disk).note : ""
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                    }
                    Rectangle {
                        id: box
                        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                        width: 22; height: 22; radius: 6
                        color: win.confirmed ? "#e5484d" : "transparent"
                        border { width: win.confirmed ? 0 : 1.5; color: "#e5484d" }
                        Icon { anchors.centerIn: parent; visible: win.confirmed; name: "check-bold"; size: 12; tint: "white" }
                    }
                    MouseArea { id: confirmArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.confirmed = !win.confirmed }
                }
            }

            // 4 · instalación
            Column {
                visible: win.step === 4
                width: parent.width
                spacing: 22
                Title {
                    title: win.done ? "Blakzen está instalado" : win.error ? "No se pudo instalar" : "Instalando Blakzen…"
                    subtitle: win.done ? "Reinicia el equipo y quita el USB cuando se apague la pantalla. Entrarás con tu usuario y contraseña."
                            : win.error ? win.error
                            : "No apagues el equipo. Puedes seguir usando el escritorio mientras tanto."
                }
                Column {
                    width: parent.width
                    spacing: 10
                    visible: !win.error
                    Rectangle {
                        width: parent.width; height: 8; radius: 4
                        color: Theme.alpha(Theme.text, 0.08)
                        Rectangle {
                            width: parent.width * win.percent / 100; height: parent.height; radius: 4
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: Theme.dur(400); easing.type: Easing.OutCubic } }
                        }
                    }
                    Row {
                        width: parent.width
                        Text { text: win.done ? "Terminado" : win.status; color: Theme.dim; width: parent.width - pct.width; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                        Text { id: pct; text: win.percent + " %"; color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(13) } }
                    }
                }
                // registro técnico, útil si algo falla
                Rectangle {
                    visible: win.error !== ""
                    width: parent.width; height: 220; radius: 12
                    color: Theme.alpha(Theme.text, 0.05)
                    ListView {
                        anchors { fill: parent; margins: 12 }
                        clip: true
                        model: win.logLines
                        onCountChanged: positionViewAtEnd()
                        delegate: Text {
                            required property string modelData
                            width: ListView.view.width; wrapMode: Text.WrapAnywhere
                            text: modelData; color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) }
                        }
                    }
                }
            }
        }

        // navegación: volver a la izquierda; a la derecha, lo que hace avanzar (un solo botón de acento)
        Item {
            id: nav
            anchors { left: content.left; right: content.right; bottom: parent.bottom }
            height: 76
            Button {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                text: win.step === 0 ? "Cancelar" : "Atrás"
                visible: win.step < 4
                onClicked: win.step === 0 ? Ui.installerOpen = false : win.step--
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 10
                Button {
                    visible: win.step < 3
                    text: "Siguiente"
                    primary: true
                    enabled: win.canNext
                    onClicked: win.step++
                }
                Button {
                    visible: win.step === 3
                    text: "Borrar e instalar"
                    primary: true; danger: true
                    enabled: win.canNext
                    onClicked: win.install()
                }
                Button {
                    visible: win.step === 4 && win.error !== ""
                    text: "Volver a empezar"
                    onClicked: win.reset()
                }
                Button {
                    visible: win.step === 4 && (win.done || win.error !== "")
                    text: "Cerrar"
                    onClicked: Ui.installerOpen = false
                }
                Button {
                    visible: win.step === 4 && win.done
                    text: "Reiniciar"
                    primary: true
                    onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                }
            }
        }

        WinChrome {
            id: chrome
            window: win
            strip: 52
            onCloseRequested: if (!win.installing) Ui.installerOpen = false
        }
    }
}
