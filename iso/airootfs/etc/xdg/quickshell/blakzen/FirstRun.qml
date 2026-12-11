import Quickshell
import Quickshell.Networking
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Asistente del primer inicio de sesión en el sistema instalado: aspecto (modo, acento y fondo),
// conexión (solo si no hay), navegador (se instala de Flathub con bzn-navegador), actualizaciones y
// controladores, lo básico para moverse y la Tienda. Sale una sola vez por cuenta (marca en ~/.config/blakzen).
PanelWindow {
    id: first
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: open
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-welcome"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    property bool open: false
    property int page: 0
    // pasos; «red» solo si al abrirse no hay conexión (y se queda aunque se conecte a mitad)
    property var steps: ["aspecto", "navegador", "sistema", "basico", "listo"]
    readonly property int pages: steps.length
    readonly property string step: steps[page] || ""
    onOpenChanged: if (open) {
        steps = ["aspecto"].concat(Net.online ? [] : ["red"], ["navegador", "sistema", "basico", "listo"]);
        browsers.running = true;
    }
    function next() {
        if (step === "navegador" && !browserReady()) { installBrowser(); return; }
        if (page < pages - 1) page++;
    }

    // ── navegador ──
    readonly property var browserInfo: ({
        "firefox": "Ya viene en Blakzen. Libre y con la privacidad por delante.",
        "com.google.Chrome": "De Google. Se sincroniza con tu cuenta de Google.",
        "org.chromium.Chromium": "La base libre de Chrome, sin los servicios de Google.",
        "com.brave.Browser": "Basado en Chromium. Bloquea anuncios y rastreadores de serie.",
        "com.microsoft.Edge": "De Microsoft. Se sincroniza con tu cuenta Microsoft.",
        "com.vivaldi.Vivaldi": "Basado en Chromium. Paneles, pestañas en grupo y muy configurable."
    })
    property var browserList: []        // [{ id, name, app, installed }]
    property string browser: "firefox"  // el elegido
    property int browserProgress: -1    // instalando: 0…100; -1, nada
    property string browserError: ""
    property string browserDone: ""     // el que ya quedó por defecto
    function browserReady() { return browserDone === browser; }
    Process {
        id: browsers
        command: ["bzn-navegador", "lista"]
        stdout: StdioCollector {
            onStreamFinished: first.browserList = text.trim().split("\n").filter(l => l).map(l => {
                const p = l.split("|");
                return { id: p[0], name: p[1], app: p[2], installed: p[3] === "1" };
            })
        }
    }
    Process {
        id: current
        running: first.open
        command: ["bzn-navegador", "actual"]
        stdout: StdioCollector { onStreamFinished: { const id = text.trim(); if (id) { first.browser = id; first.browserDone = id; } } }
    }
    function installBrowser() {
        if (browserProgress >= 0) return;
        browserError = "";
        browserProgress = 0;
        browserJob.command = ["bzn-navegador", "instalar", browser];
        browserJob.running = true;
    }
    Process {
        id: browserJob
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("PROGRESO ")) first.browserProgress = Math.min(100, parseInt(line.slice(9)) || 0);
                else if (line.startsWith("ERROR ")) first.browserError = line.slice(6);
            }
        }
        onExited: code => {
            first.browserProgress = -1;
            if (code !== 0) { if (!first.browserError) first.browserError = "No se pudo instalar."; return; }
            first.browserDone = first.browser;
            // en la barra, el navegador nuevo en el sitio de Firefox
            const b = first.browserList.find(x => x.id === first.browser);
            const pins = (Prefs.data.pinned || []).slice();
            const i = pins.indexOf("firefox");
            if (b && b.app !== "firefox" && pins.indexOf(b.app) < 0) {
                if (i >= 0) pins[i] = b.app; else pins.push(b.app);
                Prefs.data.pinned = pins;
            } else if (b && b.app === "firefox" && i < 0) {
                Prefs.data.pinned = pins.concat(["firefox"]);
            }
            browsers.running = true;
            if (first.step === "navegador") first.page++;
        }
    }
    readonly property string mark: Prefs.dir + "/bienvenida-hecha"

    // en el sistema en vivo hay otra bienvenida (Welcome.qml); en la pantalla de inicio, ninguna
    Timer {
        running: true; interval: 1500
        onTriggered: if (!Ui.live && Quickshell.env("BLAKZEN_GREETER") !== "1") seen.running = true
    }
    Process {
        id: seen
        command: ["test", "-e", first.mark]
        onExited: code => { if (code !== 0) first.open = true; }
    }
    // terminado o «No volver a mostrar»: no sale más al iniciar sesión (sigue en el lanzador,
    // «Primeros pasos»)
    function done() {
        open = false;
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && touch \"$1\"", "sh", mark]);
    }
    // «Más tarde» o Esc: se cierra sin marcarlo, así que vuelve a salir en el próximo inicio de sesión
    function later() {
        open = false;
        Quickshell.execDetached(["notify-send", "-a", "Blakzen", "-i", "blakzen-welcome", "Primeros pasos",
            "Volverá a salir al iniciar sesión. También lo tienes en el lanzador: «Primeros pasos»."]);
    }

    // los de Blakzen y una foto de cada sección; el resto, en Ajustes → Apariencia
    readonly property var wallpapers: Fondos.blakzen.filter(w => w.key !== "lienzo").slice(0, 4)
        .concat(Fondos.sections.slice(1, 5).map(s => s.items[0]))
    readonly property var keys: [
        ["Super + Espacio", "Abre apps, busca archivos y hace cuentas"],
        ["Arrastrar la barra de título", "Coloca la ventana: suéltala en un borde o en una zona"],
        ["Super + flechas", "Maximiza, devuelve al mosaico o mueve la ventana"],
        ["Impr Pant", "Captura un área (Mayús: la pantalla; Alt: la ventana)"],
        ["Super + Mayús + R", "Graba la pantalla; otra vez, para"],
        ["Super + Mayús + V", "Lo último que has copiado"],
        ["Super + .", "Emojis"],
        ["Super + I", "Ajustes"],
        ["Super + L", "Bloquea la pantalla"]
    ]

    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        width: Math.max(120, t.implicitWidth + 36); height: 40; radius: 12
        color: primary ? Theme.accent : a.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
        Text { id: t; anchors.centerIn: parent; text: b.text; color: b.primary ? Theme.onAccent : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
        MouseArea { id: a; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    component Heading: Column {
        property string title
        property string subtitle
        spacing: 8
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(28); weight: Font.DemiBold } }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: parent.subtitle; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(15) } }
    }

    Rectangle { anchors.fill: parent; color: Theme.alpha(Theme.bg, 0.86) }

    Item {
        anchors.fill: parent
        focus: first.open
        Keys.onEscapePressed: first.later()
        Keys.onRightPressed: if (first.page < first.pages - 1 && first.browserProgress < 0) first.next()
        Keys.onLeftPressed: if (first.page > 0 && first.browserProgress < 0) first.page--

        Column {
            anchors.centerIn: parent
            spacing: 34
            width: 760

            // bienvenida y aspecto
            Column {
                visible: first.step === "aspecto"
                width: parent.width; spacing: 26
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    source: Qt.resolvedUrl("icons/logo.png")
                    width: 64; height: 64; sourceSize { width: 128; height: 128 }
                }
                Heading { title: "Te damos la bienvenida a Blakzen"; subtitle: "Primero, elige cómo quieres verlo. Puedes cambiarlo cuando quieras en Ajustes → Apariencia." }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Repeater {
                        model: [{ key: "dark", name: "Oscuro" }, { key: "light", name: "Claro" }, { key: "auto", name: "Automático" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: modelData.key === "auto" ? Theme.auto : !Theme.auto && Theme.mode === modelData.key
                            width: 130; height: 40; radius: 12
                            color: on ? Theme.alpha(Theme.accent, 0.16) : Theme.alpha(Theme.text, 0.06)
                            border { width: 1; color: on ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
                            Text { anchors.centerIn: parent; text: parent.modelData.name; color: parent.on ? Theme.accent : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.modelData.key === "auto" ? Theme.setAuto() : Theme.setMode(parent.modelData.key) }
                        }
                    }
                    Item { width: 18; height: 1 }
                    Repeater {
                        model: Theme.accents
                        Rectangle {
                            required property color modelData
                            required property int index
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28; height: 28; radius: 14
                            color: modelData
                            Rectangle {
                                visible: Theme.accentIndex === parent.index
                                anchors { fill: parent; margins: -4 }
                                radius: width / 2; color: "transparent"
                                border { width: 2; color: parent.modelData }
                            }
                            MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: Theme.accentIndex = parent.index }
                        }
                    }
                }
                Grid {
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: first.wallpapers.length > 6 ? 4 : 3; spacing: 12
                    Repeater {
                        model: first.wallpapers
                        Rectangle {
                            required property var modelData
                            readonly property bool on: Fondos.resolve(Prefs.data.wallpaper) === modelData.key
                            width: first.wallpapers.length > 6 ? 160 : 200; height: width * 0.625; radius: 14
                            color: Theme.bg; clip: true
                            border { width: on ? 2 : 1; color: on ? Theme.accent : Theme.alpha(Theme.text, 0.12) }
                            Image {
                                anchors { fill: parent; margins: parent.border.width }
                                source: Fondos.thumb(parent.modelData.key, Theme.light)
                                sourceSize { width: 400; height: 250 }
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Prefs.data.wallpaper = parent.modelData.key }
                        }
                    }
                }
            }

            // conexión (solo si no había)
            Column {
                visible: first.step === "red"
                width: parent.width; spacing: 26
                Heading { title: "Conéctate a internet"; subtitle: Net.online ? "Ya estás conectado." : "Para instalar un navegador, actualizaciones y controladores. Puedes saltarlo y hacerlo luego." }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 460; height: Math.min(360, Math.max(wl.implicitHeight, noNets.visible ? noNets.implicitHeight : 0) + 24); radius: 18
                    color: Theme.alpha(Theme.text, 0.05)
                    border { width: 1; color: Theme.border }
                    clip: true
                    WifiList { id: wl; x: 12; y: 12; width: parent.width - 24; active: first.step === "red"; scan: first.step === "red" && first.visible }
                    // sin redes en la lista: se dice por qué (sin tarjeta, wifi apagada o aún buscando)
                    Column {
                        id: noNets
                        x: 12; y: 12; width: parent.width - 24
                        visible: wl.shown.length === 0
                        spacing: 10
                        topPadding: 8; bottomPadding: 8
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: !Net.wifi ? "No hay tarjeta wifi. Conecta un cable de red, o sigue sin conexión."
                                : !Networking.wifiHardwareEnabled ? "La wifi está apagada con el interruptor o la tecla del equipo."
                                : !Net.wifiOn ? "La wifi está apagada."
                                : "Buscando redes…"
                            color: Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(14) }
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: Net.wifi !== null && Networking.wifiHardwareEnabled && !Net.wifiOn
                            width: onText.implicitWidth + 32; height: 34; radius: 17
                            color: onArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
                            Text { id: onText; anchors.centerIn: parent; text: "Encender la wifi"; color: Theme.onAccent; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
                            MouseArea { id: onArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Net.setWifi(true) }
                        }
                    }
                }
            }

            // navegador
            Column {
                visible: first.step === "navegador"
                width: parent.width; spacing: 26
                Heading { title: "Elige tu navegador"; subtitle: "Firefox ya está instalado. Los demás se instalan ahora desde Flathub y quedan por defecto." }
                Grid {
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 2; spacing: 12
                    Repeater {
                        model: first.browserList
                        Rectangle {
                            required property var modelData
                            readonly property bool on: first.browser === modelData.id
                            width: 330; height: 76; radius: 14
                            color: on ? Theme.alpha(Theme.accent, 0.12) : bArea.containsMouse ? Theme.alpha(Theme.text, 0.08) : Theme.alpha(Theme.text, 0.05)
                            border { width: on ? 2 : 1; color: on ? Theme.accent : Theme.alpha(Theme.text, 0.1) }
                            opacity: first.browserProgress >= 0 && !on ? 0.5 : 1
                            Rectangle {
                                id: bIcon
                                x: 16; anchors.verticalCenter: parent.verticalCenter
                                width: 40; height: 40; radius: 12
                                color: Theme.alpha(Theme.accent, parent.on ? 0.25 : 0.12)
                                Image {
                                    anchors.centerIn: parent
                                    source: Quickshell.iconPath(parent.parent.modelData.id === "firefox" ? "firefox" : parent.parent.modelData.id, true)
                                    visible: status === Image.Ready
                                    width: 28; height: 28; sourceSize { width: 56; height: 56 }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: !parent.children[0].visible
                                    text: parent.parent.modelData.name.charAt(0)
                                    color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.Bold }
                                }
                            }
                            Column {
                                anchors { left: bIcon.right; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                spacing: 3
                                Text {
                                    text: parent.parent.modelData.name + (parent.parent.modelData.installed ? "  ·  instalado" : "")
                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                                }
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                                    text: first.browserInfo[parent.parent.modelData.id] || ""
                                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                                }
                            }
                            MouseArea {
                                id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                enabled: first.browserProgress < 0
                                onClicked: { first.browser = parent.modelData.id; first.browserError = ""; }
                            }
                        }
                    }
                }
                // progreso o error de la instalación
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 460; spacing: 8
                    visible: first.browserProgress >= 0 || first.browserError !== ""
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                        text: first.browserError ? first.browserError + (Net.online ? "" : " Conéctate a internet o sigue con Firefox.")
                                                 : "Instalando " + (first.browserList.find(b => b.id === first.browser)?.name ?? "") + "…  " + first.browserProgress + " %"
                        color: first.browserError ? "#e5484d" : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Rectangle {
                        visible: first.browserProgress >= 0
                        width: parent.width; height: 6; radius: 3; color: Theme.line
                        Rectangle { width: parent.width * first.browserProgress / 100; height: parent.height; radius: 3; color: Theme.accent
                                    Behavior on width { NumberAnimation { duration: Theme.dur(200) } } }
                    }
                }
            }

            // actualizaciones y controladores
            SystemStep {
                visible: first.step === "sistema"
                width: parent.width
                active: first.open && first.step === "sistema"
            }

            // lo básico
            Column {
                visible: first.step === "basico"
                width: parent.width; spacing: 26
                Heading { title: "Lo básico"; subtitle: "Unos atajos para moverte rápido. Están todos en Ajustes → Ventanas." }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 640; height: keyCol.height + 16; radius: 18
                    color: Theme.alpha(Theme.text, 0.05)
                    border { width: 1; color: Theme.border }
                    Column {
                        id: keyCol
                        y: 8; width: parent.width
                        Repeater {
                            model: first.keys
                            Item {
                                required property var modelData
                                required property int index
                                width: keyCol.width; height: 48
                                Rectangle { visible: parent.index > 0; anchors { left: parent.left; right: parent.right; leftMargin: 20; rightMargin: 20 } height: 1; color: Theme.line }
                                Rectangle {
                                    x: 20; anchors.verticalCenter: parent.verticalCenter
                                    width: kt.implicitWidth + 18; height: 28; radius: 8
                                    color: Theme.alpha(Theme.text, 0.08)
                                    Text { id: kt; anchors.centerIn: parent; text: parent.parent.modelData[0]; color: Theme.text; font { family: Theme.mono; pixelSize: Theme.px(12); weight: Font.Medium } }
                                }
                                Text {
                                    anchors { left: parent.left; leftMargin: 250; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight
                                    text: parent.modelData[1]; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                                }
                            }
                        }
                    }
                }
            }

            // listo
            Column {
                visible: first.step === "listo"
                width: parent.width; spacing: 26
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    source: Quickshell.iconPath("blakzen-store")
                    width: 72; height: 72; sourceSize { width: 144; height: 144 }
                }
                Heading { title: "Todo listo"; subtitle: "En la Tienda tienes miles de apps de Flathub: se instalan con un clic." }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Btn { text: "Abrir la Tienda"; onClicked: { first.done(); Ui.storeOpen = true; } }
                    Btn { text: "Empezar"; primary: true; onClicked: first.done() }
                }
            }

            // navegación
            Item {
                width: parent.width; height: 40
                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    visible: first.browserProgress < 0
                    spacing: 10
                    Text {
                        text: "Más tarde"; color: laterArea.containsMouse ? Theme.text : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(14) }
                        MouseArea { id: laterArea; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: first.later() }
                    }
                    Text { visible: first.step !== "listo"; text: "·"; color: Theme.second; font { family: Theme.ui; pixelSize: Theme.px(14) } }
                    Text {
                        visible: first.step !== "listo"
                        text: "No volver a mostrar"; color: neverArea.containsMouse ? Theme.text : Theme.second
                        font { family: Theme.ui; pixelSize: Theme.px(14) }
                        MouseArea { id: neverArea; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: first.done() }
                    }
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    Repeater {
                        model: first.pages
                        Rectangle {
                            required property int index
                            width: index === first.page ? 22 : 8; height: 8; radius: 4
                            color: index === first.page ? Theme.accent : Theme.alpha(Theme.text, 0.2)
                            Behavior on width { NumberAnimation { duration: Theme.dur(160) } }
                        }
                    }
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 10
                    Btn { visible: first.page > 0 && first.browserProgress < 0; text: "Atrás"; onClicked: first.page-- }
                    Btn {
                        visible: first.page < first.pages - 1
                        opacity: first.browserProgress >= 0 ? 0.5 : 1
                        text: first.step === "navegador" && !first.browserReady()
                              ? (first.browserList.find(b => b.id === first.browser)?.installed ? "Usar " : "Instalar ")
                                + (first.browserList.find(b => b.id === first.browser)?.name ?? "")
                              : first.step === "red" && !Net.online ? "Ahora no" : "Siguiente"
                        primary: true
                        onClicked: if (first.browserProgress < 0) first.next()
                    }
                }
            }
        }
    }
}
