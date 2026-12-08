import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects

// «Instalar Orbe»: asistente sobre /usr/local/bin/orbe-install (que hace todo el trabajo como root).
// Pasos: bienvenida · disco · tu cuenta · región · resumen · instalación.
FloatingWindow {
    id: win
    title: "Instalar Orbe"
    visible: Ui.installerOpen
    implicitWidth: 900
    implicitHeight: 620
    color: Theme.window
    onVisibleChanged: if (!visible && !installing) Ui.installerOpen = false

    readonly property var steps: ["Bienvenida", "Disco", "Tu cuenta", "Región", "Resumen", "Instalación"]
    property int step: 0

    // ── datos del asistente ──────────────────────────────────
    property var disks: []
    property int diskIndex: -1
    readonly property var disk: diskIndex >= 0 && diskIndex < disks.length ? disks[diskIndex] : null
    property string fullName: ""
    property string userName: ""
    property bool userEdited: false
    property string password: ""
    property string password2: ""
    property string hostName: "orbe"
    property var zones: []
    property string zone: "Europe/Madrid"
    property bool confirmed: false

    // instalación
    property bool installing: progress.running
    property int percent: 0
    property string status: ""
    property string error: ""
    property bool done: false
    property var logLines: []

    readonly property var es: Qt.locale("es_ES")
    function gb(b) { return Number(b / 1e9).toLocaleString(es, 'f', b >= 100e9 ? 0 : 1) + " GB" }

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
        if (["root", "orbe", "greeter"].indexOf(userName) >= 0) return "Ese nombre de usuario está reservado";
        if (password.length < 4) return "La contraseña debe tener al menos 4 caracteres";
        if (password !== password2) return "Las contraseñas no coinciden";
        if (!/^[a-zA-Z0-9][a-zA-Z0-9-]{0,62}$/.test(hostName)) return "El nombre del equipo solo puede llevar letras, números y guiones";
        return "";
    }
    readonly property bool canNext: {
        switch (step) {
        case 0: return true;
        case 1: return disk !== null;
        case 2: return accountError === "";
        case 3: return zones.indexOf(zone) >= 0;
        case 4: return confirmed;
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
        command: ["orbe-install", "--list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.disks = JSON.parse(text); } catch (e) { win.disks = []; }
                if (win.disks.length === 1) win.diskIndex = 0;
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
        command: ["sudo", "-n", "/usr/local/bin/orbe-install", "--disk", win.disk ? win.disk.path : "",
                  "--user", win.userName, "--name", win.fullName.trim(), "--host", win.hostName, "--tz", win.zone]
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
        step = 5; percent = 0; status = "Empezando"; error = ""; done = false; logLines = [];
        progress.stdinEnabled = true;
        progress.running = true;
    }

    // ── piezas ───────────────────────────────────────────────
    component Button: Rectangle {
        id: btn
        property string text
        property bool primary: false
        property bool danger: false
        property bool enabled: true
        signal clicked()
        width: Math.max(110, label.implicitWidth + 36); height: 40; radius: 12
        opacity: enabled ? 1 : 0.4
        color: primary ? (danger ? "#e5484d" : Theme.accent)
                       : area.containsMouse && enabled ? Theme.hover : Theme.alpha(Theme.text, Theme.light ? 0.06 : 0.07)
        Text {
            id: label; anchors.centerIn: parent; text: btn.text
            color: btn.primary ? (btn.danger ? "white" : Theme.onAccent) : Theme.text
            font { family: Theme.ui; pixelSize: 14; weight: Font.DemiBold }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; enabled: btn.enabled; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    component Field: Column {
        id: fld
        property string label
        property alias text: input.text
        property bool secret: false
        property string placeholder: ""
        signal edited()
        spacing: 7
        width: 380
        Text { text: fld.label; color: Theme.dim; font { family: Theme.ui; pixelSize: 13; weight: Font.Medium } }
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
                font { family: Theme.ui; pixelSize: 15 }
                clip: true
                onTextEdited: fld.edited()
                Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: fld.placeholder; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
            }
        }
    }

    component Title: Column {
        property string title
        property string subtitle
        spacing: 8
        width: parent ? parent.width : 400
        Text { text: parent.title; color: Theme.text; font { family: Theme.ui; pixelSize: 26; weight: Font.Bold } }
        Text { text: parent.subtitle; visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; color: Theme.dim; lineHeight: 1.25; font { family: Theme.ui; pixelSize: 14 } }
    }

    // ── ventana ──────────────────────────────────────────────
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: if (!win.installing) Ui.installerOpen = false

        // barra lateral con los pasos
        Rectangle {
            id: rail
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: 240
            color: Theme.alpha(Theme.text, Theme.light ? 0.03 : 0.025)
            Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.line }

            Row {
                id: brand
                x: 24; y: 26
                spacing: 10
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("icons/logo.png")
                    width: 24; height: 24; sourceSize: Qt.size(48, 48)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Instalar Orbe"; color: Theme.text; font { family: Theme.ui; pixelSize: 17; weight: Font.Bold } }
            }

            Column {
                x: 16; y: 92
                width: parent.width - 32
                spacing: 4
                Repeater {
                    model: win.steps
                    Rectangle {
                        required property string modelData
                        required property int index
                        width: parent.width; height: 40; radius: 10
                        color: index === win.step ? Theme.alpha(Theme.text, Theme.light ? 0.07 : 0.08) : "transparent"
                        Row {
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 12
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22; height: 22; radius: 11
                                color: index < win.step || (index === 5 && win.done) ? Theme.accent : "transparent"
                                border { width: 1.5; color: index <= win.step ? Theme.accent : Theme.alpha(Theme.text, 0.25) }
                                Text {
                                    anchors.centerIn: parent
                                    text: index < win.step || (index === 5 && win.done) ? "✓" : String(index + 1)
                                    color: index < win.step || (index === 5 && win.done) ? Theme.onAccent : index === win.step ? Theme.accent : Theme.dim
                                    font { family: Theme.ui; pixelSize: 11; weight: Font.Bold }
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData
                                color: index === win.step ? Theme.text : Theme.dim
                                font { family: Theme.ui; pixelSize: 14; weight: index === win.step ? Font.DemiBold : Font.Normal }
                            }
                        }
                    }
                }
            }
        }

        // contenido del paso
        Item {
            id: content
            // ancho limitado y centrado: en pantalla completa las líneas no se estiran
            readonly property real avail: parent.width - rail.width
            width: Math.min(avail - 80, 680)
            anchors { left: rail.right; top: parent.top; bottom: nav.top; margins: 40; bottomMargin: 10
                      leftMargin: Math.max(40, (avail - width) / 2) }

            // 0 · bienvenida
            Column {
                visible: win.step === 0
                width: parent.width
                spacing: 26
                Title {
                    title: "Instala Orbe en este equipo"
                    subtitle: "Se copiará al disco el mismo sistema que estás usando ahora, con tu propia cuenta y contraseña. No hace falta conexión a internet y tarda unos minutos."
                }
                Column {
                    spacing: 12
                    Repeater {
                        model: [
                            ["Disco completo", "Orbe ocupará un disco entero: todo lo que haya en él se borrará."],
                            ["Tu cuenta", "Elegirás tu nombre, usuario y contraseña, y el nombre del equipo."],
                            ["Al terminar", "Reinicia, quita el USB y entrarás con tu contraseña."]
                        ]
                        Row {
                            required property var modelData
                            spacing: 14
                            Rectangle { width: 8; height: 8; radius: 4; color: Theme.accent; anchors.top: parent.top; anchors.topMargin: 7 }
                            Column {
                                spacing: 3
                                Text { text: modelData[0]; color: Theme.text; font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold } }
                                Text { text: modelData[1]; color: Theme.dim; width: 520; wrapMode: Text.WordWrap; font { family: Theme.ui; pixelSize: 14 } }
                            }
                        }
                    }
                }
            }

            // 1 · disco
            Column {
                visible: win.step === 1
                width: parent.width
                spacing: 22
                Title { title: "Elige el disco"; subtitle: "Orbe usará el disco entero. Todo lo que contenga se borrará." }
                Text {
                    visible: win.disks.length === 0
                    text: diskList.running ? "Buscando discos…" : "No hay ningún disco donde instalar (hacen falta al menos 12 GB)."
                    color: Theme.dim; font { family: Theme.ui; pixelSize: 14 }
                }
                Column {
                    width: parent.width
                    spacing: 10
                    Repeater {
                        model: win.disks
                        Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool sel: index === win.diskIndex
                            width: parent.width; height: 72; radius: 14
                            color: sel ? Theme.alpha(Theme.accent, 0.10) : dArea.containsMouse ? Theme.hover : Theme.alpha(Theme.text, 0.04)
                            border { width: 1.5; color: sel ? Theme.accent : "transparent" }
                            Row {
                                anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                                spacing: 16
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 40; height: 40; radius: 10
                                    color: Theme.alpha(Theme.text, 0.07)
                                    Text { anchors.centerIn: parent; text: modelData.removable || modelData.tran === "usb" ? "USB" : modelData.tran === "nvme" ? "NVMe" : "HD"; color: Theme.dim; font { family: Theme.mono; pixelSize: 11; weight: Font.Bold } }
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 3
                                    Text { text: modelData.model; color: Theme.text; font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold } }
                                    Text { text: win.gb(modelData.size) + " · " + modelData.path; color: Theme.dim; font { family: Theme.ui; pixelSize: 13 } }
                                }
                            }
                            MouseArea { id: dArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.diskIndex = index }
                        }
                    }
                }
            }

            // 2 · cuenta
            Column {
                visible: win.step === 2
                width: parent.width
                spacing: 16
                Title { title: "Tu cuenta" }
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
                    height: 18
                    text: (win.fullName || win.password) ? win.accountError : ""
                    color: "#ff8a8a"; font { family: Theme.ui; pixelSize: 13 }
                }
            }

            // 3 · región
            Column {
                visible: win.step === 3
                width: parent.width
                spacing: 16
                Title { title: "Región"; subtitle: "La zona horaria ajusta el reloj. El teclado es español." }
                Rectangle {
                    width: 380; height: 42; radius: 11; color: Theme.hover
                    border { width: 1; color: tzSearch.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                    TextInput {
                        id: tzSearch
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text; font { family: Theme.ui; pixelSize: 15 }
                        Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar ciudad… (" + win.zone.replace("_", " ") + ")"; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
                    }
                }
                ListView {
                    id: zoneList
                    width: 380; height: 340
                    clip: true
                    model: win.zones.filter(z => !tzSearch.text || z.toLowerCase().replace(/_/g, " ").indexOf(tzSearch.text.toLowerCase()) >= 0)
                    // la zona elegida siempre a la vista al entrar o al filtrar
                    function reveal() { positionViewAtIndex(Math.max(0, model.indexOf(win.zone)), ListView.Center) }
                    onModelChanged: Qt.callLater(reveal)
                    onVisibleChanged: if (visible) Qt.callLater(reveal)
                    delegate: Rectangle {
                        required property string modelData
                        width: ListView.view.width; height: 34; radius: 8
                        color: modelData === win.zone ? Theme.alpha(Theme.accent, 0.12) : zArea.containsMouse ? Theme.hover : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            text: modelData.replace(/_/g, " ").replace("/", " · ")
                            color: modelData === win.zone ? Theme.accent : Theme.text
                            font { family: Theme.ui; pixelSize: 14 }
                        }
                        MouseArea { id: zArea; anchors.fill: parent; hoverEnabled: true; onClicked: win.zone = modelData }
                    }
                }
            }

            // 4 · resumen
            Column {
                visible: win.step === 4
                width: parent.width
                spacing: 20
                Title { title: "Todo listo"; subtitle: "Revisa los datos antes de empezar." }
                Grid {
                    columns: 2
                    columnSpacing: 30; rowSpacing: 12
                    Repeater {
                        // celdas alternas etiqueta / valor
                        model: [
                            "Disco", win.disk ? win.disk.model + " · " + win.gb(win.disk.size) : "",
                            "Usuario", win.fullName.trim() + " (" + win.userName + ")",
                            "Equipo", win.hostName,
                            "Zona horaria", win.zone.replace(/_/g, " ")
                        ]
                        delegate: Text {
                            required property string modelData
                            required property int index
                            text: modelData
                            color: index % 2 ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: 15; weight: index % 2 ? Font.Medium : Font.Normal }
                        }
                    }
                }
                Rectangle {
                    width: parent.width; height: warn.implicitHeight + 32; radius: 14
                    color: Theme.alpha("#e5484d", 0.10)
                    border { width: 1; color: Theme.alpha("#e5484d", 0.45) }
                    Row {
                        id: warn
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 }
                        spacing: 14
                        Rectangle {
                            id: box
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 6
                            color: win.confirmed ? "#e5484d" : "transparent"
                            border { width: 1.5; color: "#e5484d" }
                            Text { anchors.centerIn: parent; visible: win.confirmed; text: "✓"; color: "white"; font { pixelSize: 13; weight: Font.Bold } }
                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: win.confirmed = !win.confirmed }
                        }
                        Text {
                            width: parent.width - box.width - 14
                            anchors.verticalCenter: parent.verticalCenter
                            wrapMode: Text.WordWrap
                            text: "Entiendo que se borrará todo lo que hay en " + (win.disk ? win.disk.model + " (" + win.disk.path + ")" : "el disco") + " y no se podrá recuperar."
                            color: Theme.text; font { family: Theme.ui; pixelSize: 14 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.confirmed = !win.confirmed }
                        }
                    }
                }
            }

            // 5 · instalación
            Column {
                visible: win.step === 5
                width: parent.width
                spacing: 22
                Title {
                    title: win.done ? "Orbe está instalado" : win.error ? "No se pudo instalar" : "Instalando Orbe…"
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
                            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                        }
                    }
                    Row {
                        width: parent.width
                        Text { text: win.done ? "Terminado" : win.status; color: Theme.dim; width: parent.width - pct.width; font { family: Theme.ui; pixelSize: 13 } }
                        Text { id: pct; text: win.percent + " %"; color: Theme.dim; font { family: Theme.mono; pixelSize: 13 } }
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
                            text: modelData; color: Theme.dim; font { family: Theme.mono; pixelSize: 11 }
                        }
                    }
                }
            }
        }

        // navegación
        Item {
            id: nav
            anchors { left: rail.right; right: parent.right; bottom: parent.bottom }
            height: 84
            Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.line }
            Row {
                anchors { right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter }
                spacing: 10
                Button {
                    text: win.step === 0 ? "Cancelar" : "Atrás"
                    visible: win.step < 5
                    onClicked: win.step === 0 ? Ui.installerOpen = false : win.step--
                }
                Button {
                    visible: win.step < 4
                    text: "Siguiente"
                    primary: true
                    enabled: win.canNext
                    onClicked: win.step++
                }
                Button {
                    visible: win.step === 4
                    text: "Borrar e instalar"
                    primary: true; danger: true
                    enabled: win.canNext
                    onClicked: win.install()
                }
                Button {
                    visible: win.step === 5 && win.error !== ""
                    text: "Volver a empezar"
                    onClicked: win.reset()
                }
                Button {
                    visible: win.step === 5 && (win.done || win.error !== "")
                    text: "Cerrar"
                    onClicked: Ui.installerOpen = false
                }
                Button {
                    visible: win.step === 5 && win.done
                    text: "Reiniciar"
                    primary: true
                    onClicked: Quickshell.execDetached(["systemctl", "reboot"])
                }
            }
        }
    }
}
