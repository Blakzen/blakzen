import Quickshell
import Quickshell.Networking
import Quickshell.Io
import QtQuick
import QtQuick.Effects

// Asistente del primer inicio de sesión en el sistema instalado: aspecto (modo, acento y fondo),
// conexión (solo si no hay), navegador (se instala de Flathub con bzn-navegador), actualizaciones y
// controladores, lo básico para moverse y la Tienda. Sale una sola vez por cuenta (marca en ~/.config/blakzen).
// Es una ventana, con los pasos por su nombre a la izquierda, y no oscurece el escritorio: el modo, el
// acento y el fondo se ven cambiar detrás mientras se eligen.
FloatingWindow {
    id: first
    title: "Primeros pasos"
    visible: open
    implicitWidth: 760
    implicitHeight: 520
    minimumSize: Qt.size(760, 520)
    color: Theme.window
    // cerrada desde el compositor (Super + Q): como «Saltar por ahora»
    onVisibleChanged: if (!visible && open) later()

    property bool open: false
    property int page: 0
    // pasos; «red» solo si al abrirse no hay conexión (y se queda aunque se conecte a mitad)
    property var steps: ["aspecto", "navegador", "sistema", "basico", "listo"]
    readonly property int pages: steps.length
    readonly property string step: steps[page] || ""
    // nombres de la lista de pasos («listo» es el cierre y no sale en ella)
    readonly property var stepNames: ({ aspecto: "Aspecto", red: "Internet", navegador: "Navegador", sistema: "Actualizaciones", basico: "Atajos" })
    readonly property var listed: steps.filter(s => s !== "listo")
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
    // «Saltar por ahora», el botón de cerrar o Esc: se cierra sin marcarlo, así que vuelve a salir en el próximo inicio de sesión
    function later() {
        open = false;
        Quickshell.execDetached(["notify-send", "-a", "Blakzen", "-i", "blakzen-welcome", "Primeros pasos",
            "Volverá a salir al iniciar sesión. También lo tienes en el lanzador: «Primeros pasos»."]);
    }

    // cuatro de los de Blakzen (y el que ya esté puesto, si es otro); el resto, en Ajustes → Apariencia
    readonly property var wallpapers: {
        const all = Fondos.blakzen.filter(w => w.key !== "lienzo");
        const cur = Fondos.resolve(Prefs.data.wallpaper);
        const four = ["pliegues", "seda", "brisa", "marea"].map(k => all.find(w => w.key === k)).filter(w => w);
        if (!four.some(w => w.key === cur)) {
            const mine = Fondos.sections.reduce((a, s) => a.concat(s.items), []).find(w => w.key === cur && w.key !== "lienzo");
            if (mine) four[3] = mine;
        }
        return four;
    }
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
    // marca de lo elegido: círculo relleno con el visto dentro
    component Chosen: Rectangle {
        width: 20; height: 20; radius: 10
        color: Theme.accent
        Icon { anchors.centerIn: parent; name: "check-bold"; size: 12; tint: Theme.onAccent }
    }
    component Btn: Rectangle {
        id: b
        property string text
        property bool primary: false
        signal clicked()
        width: t.implicitWidth + (primary ? 40 : 36); height: 40; radius: 11
        color: primary ? (a.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent) : a.containsMouse ? Theme.alpha(Theme.text, 0.13) : Theme.alpha(Theme.text, 0.08)
        border { width: activeFocus ? 2 : 0; color: primary ? Theme.text : Theme.accent }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Text { id: t; anchors.centerIn: parent; text: b.text; color: b.primary ? Theme.onAccent : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: b.primary ? Font.DemiBold : Font.Medium } }
        MouseArea { id: a; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }
    // acción de texto del pie («Saltar por ahora»)
    component Link: Text {
        id: lk
        signal clicked()
        color: lkArea.containsMouse || activeFocus ? Theme.text : Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(13.5); underline: activeFocus }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        MouseArea { id: lkArea; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lk.clicked() }
    }
    component Heading: Column {
        property string title
        property string subtitle
        spacing: 4
        width: parent ? parent.width : 400
        Text { width: parent.width; wrapMode: Text.WordWrap; text: parent.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(22); weight: Font.DemiBold } }
        Text { width: parent.width; wrapMode: Text.WordWrap; text: parent.subtitle; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5) } }
    }
    component Caption: Text {
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }
    // miniatura de un modo: dos líneas de texto y un botón, en claro u oscuro
    component Preview: Rectangle {
        property bool lightSide
        property bool half: false
        color: lightSide ? "#eef0f4" : "#14161c"
        Column {
            x: 14; y: 16; spacing: 6
            Rectangle { width: half ? 40 : 56; height: 6; radius: 3; color: lightSide ? "#14161d" : "#e9ebf1" }
            Rectangle { width: half ? 48 : 84; height: 6; radius: 3; color: lightSide ? "#a8aebb" : "#5f6676" }
            Item { width: 1; height: 1 }
            Rectangle { width: 26; height: 8; radius: 4; color: (lightSide ? Theme.accentsLight : Theme.accentsDark)[Theme.accentIndex] }
        }
    }

    Item {
        anchors.fill: parent
        focus: first.open
        Keys.onEscapePressed: first.later()
        Keys.onRightPressed: if (first.page < first.pages - 1 && first.browserProgress < 0) first.next()
        Keys.onLeftPressed: if (first.page > 0 && first.browserProgress < 0) first.page--

        // barra lateral con los pasos
        Rectangle {
            id: rail
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 8 }
            // con el texto ampliado, la lista de pasos se ensancha para que quepan los nombres
            width: Math.round(196 + (Theme.textScale - 1) * 110)
            radius: 12
            color: Theme.sidebar
            border { width: 1; color: Theme.sidebarEdge }

            Row {
                x: 18; y: 10; height: 40
                spacing: 10
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: Qt.resolvedUrl("icons/logo.png")
                    width: 22; height: 22; sourceSize: Qt.size(44, 44)
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; width: rail.width - 62; elide: Text.ElideRight; text: "Primeros pasos"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.Bold } }
            }
            Column {
                x: 10; y: 56
                width: parent.width - 20
                spacing: 2
                Repeater {
                    model: first.listed
                    // hecho: marca en acento tenue · actual: fila con fondo y número en placa clara · pendiente: tenue.
                    // Se puede saltar a cualquiera: todos son opcionales
                    Rectangle {
                        id: stepRow
                        required property string modelData
                        required property int index
                        readonly property bool now: index === first.page
                        readonly property bool finished: index < first.page
                        readonly property bool free: first.browserProgress < 0
                        width: parent.width; height: 38; radius: 9
                        color: now ? Theme.alpha(Theme.text, 0.08) : sArea.containsMouse && free ? Theme.hover : "transparent"
                        border { width: activeFocus ? 2 : 0; color: Theme.accent }
                        activeFocusOnTab: true
                        Accessible.role: Accessible.PageTab
                        Accessible.name: "Paso " + (index + 1) + ": " + first.stepNames[modelData] + (finished ? ", visto" : now ? ", actual" : "")
                        Accessible.onPressAction: if (free) first.page = index
                        Keys.onReturnPressed: if (free) first.page = index
                        Keys.onSpacePressed: if (free) first.page = index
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
                            text: first.stepNames[stepRow.modelData]
                            color: stepRow.now || stepRow.finished ? Theme.text : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: stepRow.now ? Font.DemiBold : Font.Normal }
                        }
                        MouseArea { id: sArea; anchors.fill: parent; hoverEnabled: true; enabled: stepRow.free; cursorShape: Qt.PointingHandCursor; onClicked: first.page = stepRow.index }
                    }
                }
            }
        }

        // contenido del paso; si no cabe (texto ampliado), se desplaza
        Flickable {
            id: body
            anchors { left: rail.right; right: parent.right; top: parent.top; bottom: nav.top; leftMargin: 28; rightMargin: 28; topMargin: 46 }
            contentHeight: pages.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: pages
                width: body.width

                // bienvenida y aspecto
                Column {
                    visible: first.step === "aspecto"
                    width: parent.width
                    Heading { title: "Te damos la bienvenida a Blakzen"; subtitle: "Elige cómo quieres verlo: cambia al momento en el escritorio de detrás." }
                    Item { width: 1; height: 18 }
                    Caption { text: "Modo" }
                    Item { width: 1; height: 8 }
                    Row {
                        spacing: 12
                        Repeater {
                            model: [{ key: "auto", name: "Automático" }, { key: "light", name: "Claro" }, { key: "dark", name: "Oscuro" }]
                            Column {
                                id: modeCard
                                required property var modelData
                                readonly property bool chosen: modelData.key === "auto" ? Theme.auto : !Theme.auto && Theme.mode === modelData.key
                                function choose() { modelData.key === "auto" ? Theme.setAuto() : Theme.setMode(modelData.key) }
                                width: 150; spacing: 6
                                activeFocusOnTab: true
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: "Modo " + modelData.name + (chosen ? ", elegido" : "")
                                Accessible.onPressAction: choose()
                                Keys.onReturnPressed: choose()
                                Keys.onSpacePressed: choose()
                                Rectangle {
                                    width: parent.width; height: 84; radius: 12
                                    color: "transparent"; clip: true
                                    // las esquinas redondeadas las recorta la capa
                                    layer.enabled: true
                                    layer.effect: MultiEffect { maskEnabled: true; maskSource: modeMask }
                                    Preview { visible: modeCard.modelData.key !== "auto"; anchors.fill: parent; lightSide: modeCard.modelData.key === "light" }
                                    Preview { visible: modeCard.modelData.key === "auto"; width: parent.width / 2; height: parent.height; lightSide: true; half: true }
                                    Preview { visible: modeCard.modelData.key === "auto"; x: parent.width / 2; width: parent.width / 2; height: parent.height; lightSide: false; half: true }
                                    Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border { width: modeCard.activeFocus ? 2 : 1; color: modeCard.activeFocus ? Theme.accent : Theme.alpha(Theme.text, 0.14) } }
                                    Chosen { visible: modeCard.chosen; anchors { right: parent.right; top: parent.top; margins: 8 } }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: modeCard.choose() }
                                }
                                Text {
                                    text: modeCard.modelData.name
                                    color: modeCard.chosen ? Theme.text : Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(13); weight: modeCard.chosen ? Font.DemiBold : Font.Medium }
                                }
                            }
                        }
                    }
                    Rectangle { id: modeMask; width: 150; height: 84; radius: 12; visible: false; layer.enabled: true }
                    Item { width: 1; height: 16 }
                    Item {
                        width: parent.width; height: 26
                        Caption { anchors.verticalCenter: parent.verticalCenter; text: "Color de acento" }
                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 12
                            Repeater {
                                model: Theme.accents
                                Rectangle {
                                    id: sw
                                    required property color modelData
                                    required property int index
                                    readonly property bool chosen: Theme.accentIndex === index
                                    readonly property string name: ["Menta", "Azul", "Lila", "Naranja", Theme.light ? "Grafito" : "Blanco"][index] || ""
                                    width: 26; height: 26; radius: 13
                                    color: modelData
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: "Acento " + name + (chosen ? ", elegido" : "")
                                    Accessible.onPressAction: Theme.accentIndex = index
                                    Keys.onReturnPressed: Theme.accentIndex = index
                                    Keys.onSpacePressed: Theme.accentIndex = index
                                    // foco del teclado: anillo separado, para no confundirlo con lo elegido
                                    Rectangle { visible: sw.activeFocus; anchors { fill: parent; margins: -4 } radius: width / 2; color: "transparent"; border { width: 2; color: Theme.text } }
                                    Icon { anchors.centerIn: parent; visible: sw.chosen; name: "check-bold"; size: 13; tint: Theme.onAccent }
                                    MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: Theme.accentIndex = sw.index }
                                }
                            }
                        }
                    }
                    Item { width: 1; height: 16 }
                    Caption { text: "Fondo de pantalla" }
                    Item { width: 1; height: 8 }
                    Row {
                        id: wallRow
                        width: parent.width
                        spacing: 10
                        Repeater {
                            model: first.wallpapers
                            Rectangle {
                                id: wp
                                required property var modelData
                                readonly property bool chosen: Fondos.resolve(Prefs.data.wallpaper) === modelData.key
                                width: (wallRow.width - 30) / 4; height: Math.round(width * 0.625); radius: 10
                                color: Theme.alpha(Theme.text, 0.08)
                                activeFocusOnTab: true
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: "Fondo " + (modelData.name || "") + (chosen ? ", elegido" : "")
                                Accessible.onPressAction: Prefs.data.wallpaper = modelData.key
                                Keys.onReturnPressed: Prefs.data.wallpaper = modelData.key
                                Keys.onSpacePressed: Prefs.data.wallpaper = modelData.key
                                Image {
                                    id: wpImg
                                    anchors.fill: parent
                                    source: Fondos.thumb(wp.modelData.key, Theme.light)
                                    sourceSize { width: 400; height: 250 }
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    visible: false
                                }
                                Rectangle { id: wpMask; anchors.fill: parent; radius: 10; visible: false; layer.enabled: true }
                                MultiEffect { anchors.fill: parent; source: wpImg; maskEnabled: true; maskSource: wpMask }
                                Rectangle { visible: wp.activeFocus; anchors.fill: parent; radius: 10; color: "transparent"; border { width: 2; color: Theme.accent } }
                                Chosen { visible: wp.chosen; anchors { right: parent.right; top: parent.top; margins: 7 } }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Prefs.data.wallpaper = wp.modelData.key }
                            }
                        }
                    }
                }

                // conexión (solo si no había)
                Column {
                    visible: first.step === "red"
                    width: parent.width; spacing: 18
                    Heading { title: "Conéctate a internet"; subtitle: Net.online ? "Ya estás conectado." : "Para instalar un navegador, actualizaciones y controladores. Puedes saltarlo y hacerlo luego." }
                    Rectangle {
                        width: parent.width; height: Math.min(body.height - 96, Math.max(wl.implicitHeight, noNets.visible ? noNets.implicitHeight : 0) + 24); radius: 14
                        color: Theme.alpha(Theme.text, 0.04)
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
                            Btn {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: Net.wifi !== null && Networking.wifiHardwareEnabled && !Net.wifiOn
                                text: "Encender la wifi"
                                onClicked: Net.setWifi(true)
                            }
                        }
                    }
                }

                // navegador
                Column {
                    visible: first.step === "navegador"
                    width: parent.width; spacing: 16
                    Heading { title: "Elige tu navegador"; subtitle: "Firefox ya está instalado. Los demás se instalan ahora desde Flathub y quedan por defecto." }
                    Grid {
                        id: bGrid
                        width: parent.width
                        columns: 2; spacing: 10
                        Repeater {
                            model: first.browserList
                            // el elegido va teñido y con la marca, sin contorno
                            Rectangle {
                                id: bCard
                                required property var modelData
                                readonly property bool chosen: first.browser === modelData.id
                                function choose() { if (first.browserProgress < 0) { first.browser = modelData.id; first.browserError = ""; } }
                                width: (bGrid.width - 10) / 2; height: Math.max(78, bText.implicitHeight + 24); radius: 14
                                color: chosen ? Theme.alpha(Theme.accent, 0.13) : bArea.containsMouse ? Theme.alpha(Theme.text, 0.07) : Theme.alpha(Theme.text, 0.04)
                                border { width: activeFocus ? 2 : 0; color: Theme.accent }
                                opacity: first.browserProgress >= 0 && !chosen ? 0.5 : 1
                                activeFocusOnTab: true
                                Accessible.role: Accessible.RadioButton
                                Accessible.name: modelData.name + (modelData.installed ? ", instalado" : "") + (chosen ? ", elegido" : "")
                                Accessible.description: first.browserInfo[modelData.id] || ""
                                Accessible.onPressAction: choose()
                                Keys.onReturnPressed: choose()
                                Keys.onSpacePressed: choose()
                                Rectangle {
                                    id: bIcon
                                    x: 12; y: 12
                                    width: 36; height: 36; radius: 10
                                    color: Theme.alpha(Theme.text, 0.07)
                                    Image {
                                        id: bImg
                                        anchors.centerIn: parent
                                        source: Quickshell.iconPath(bCard.modelData.id === "firefox" ? "firefox" : bCard.modelData.id, true)
                                        visible: status === Image.Ready
                                        width: 26; height: 26; sourceSize { width: 52; height: 52 }
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: !bImg.visible
                                        text: bCard.modelData.name.charAt(0)
                                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.Bold }
                                    }
                                }
                                Column {
                                    id: bText
                                    anchors { left: bIcon.right; leftMargin: 12; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
                                    spacing: 2
                                    Text {
                                        width: parent.width - 24; elide: Text.ElideRight
                                        text: bCard.modelData.name + (bCard.modelData.installed ? "  ·  instalado" : "")
                                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                                    }
                                    Text {
                                        width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                                        text: first.browserInfo[bCard.modelData.id] || ""
                                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                                    }
                                }
                                Chosen { visible: bCard.chosen; anchors { right: parent.right; top: parent.top; margins: 10 } }
                                MouseArea {
                                    id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    enabled: first.browserProgress < 0
                                    onClicked: bCard.choose()
                                }
                            }
                        }
                    }
                    // progreso o error de la instalación
                    Column {
                        width: parent.width; spacing: 8
                        visible: first.browserProgress >= 0 || first.browserError !== ""
                        Text {
                            width: parent.width; wrapMode: Text.WordWrap
                            text: first.browserError ? first.browserError + (Net.online ? "" : " Conéctate a internet o sigue con Firefox.")
                                                     : "Instalando " + (first.browserList.find(b => b.id === first.browser)?.name ?? "") + "…  " + first.browserProgress + " %"
                            color: first.browserError ? (Theme.light ? "#c62f35" : "#ff8a8a") : Theme.dim
                            font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        Rectangle {
                            visible: first.browserProgress >= 0
                            width: parent.width; height: 6; radius: 3; color: Theme.alpha(Theme.text, 0.09)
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
                    width: parent.width; spacing: 16
                    Heading { title: "Atajos para moverte rápido"; subtitle: "Están todos en Ajustes → Ventanas." }
                    Rectangle {
                        width: parent.width; height: keyCol.height + 8; radius: 14
                        color: Theme.alpha(Theme.text, 0.04)
                        Column {
                            id: keyCol
                            y: 4; width: parent.width
                            Repeater {
                                model: first.keys
                                Item {
                                    id: keyRow
                                    required property var modelData
                                    required property int index
                                    width: keyCol.width; height: Math.max(32, keyWhat.implicitHeight + 12)
                                    Rectangle { visible: keyRow.index > 0; anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 } height: 1; color: Theme.alpha(Theme.text, 0.07) }
                                    Rectangle {
                                        x: 12; anchors.verticalCenter: parent.verticalCenter
                                        width: kt.implicitWidth + 16; height: 24; radius: 7
                                        color: Theme.alpha(Theme.text, 0.08)
                                        Text { id: kt; anchors.centerIn: parent; text: keyRow.modelData[0]; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium } }
                                    }
                                    Text {
                                        id: keyWhat
                                        anchors { left: parent.left; leftMargin: 24 + Math.round(176 * Theme.textScale); right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                        wrapMode: Text.WordWrap
                                        text: keyRow.modelData[1]; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                                    }
                                }
                            }
                        }
                    }
                }

                // listo
                Column {
                    visible: first.step === "listo"
                    width: parent.width
                    Item { width: 1; height: Math.max(0, (body.height - 230) / 2) }
                    Image {
                        source: Quickshell.iconPath("blakzen-store")
                        width: 64; height: 64; sourceSize { width: 128; height: 128 }
                    }
                    Item { width: 1; height: 18 }
                    Heading { title: "Todo listo"; subtitle: "En la Tienda tienes miles de apps de Flathub: se instalan con un clic. Estos pasos siguen en el lanzador: «Primeros pasos»." }
                }
            }
        }

        // pie: lo que aplaza, a la izquierda y en texto; a la derecha, lo que avanza (un solo botón de acento)
        Item {
            id: nav
            anchors { left: rail.right; right: parent.right; bottom: parent.bottom; leftMargin: 28; rightMargin: 28 }
            height: 68
            // (Flow: con el texto ampliado, la segunda acción baja de línea en vez de pisar los botones)
            Flow {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: parent.width - navButtons.width - 16
                visible: first.browserProgress < 0 && first.step !== "listo"
                spacing: 10
                Link { text: "Saltar por ahora"; onClicked: first.later() }
                Text { text: "·"; color: Theme.second; font { family: Theme.ui; pixelSize: Theme.px(13.5) } }
                Link { text: "No volver a mostrar"; onClicked: first.done() }
            }
            Row {
                id: navButtons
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
                Btn { visible: first.step === "listo"; text: "Abrir la Tienda"; onClicked: { first.done(); Ui.storeOpen = true; } }
                Btn { visible: first.step === "listo"; text: "Empezar"; primary: true; onClicked: first.done() }
            }
        }

        WinChrome {
            window: first
            strip: 46
            maximizable: false
            minimizable: false
            onCloseRequested: first.later()
        }
    }
}
