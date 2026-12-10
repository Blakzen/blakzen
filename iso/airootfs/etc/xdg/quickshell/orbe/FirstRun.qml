import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Bienvenida del primer inicio de sesión en el sistema instalado: aspecto (modo, acento y fondo),
// lo básico para moverse y la Tienda. Sale una sola vez por cuenta (marca en ~/.config/orbe).
PanelWindow {
    id: first
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: open
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "orbe-welcome"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    property bool open: false
    property int page: 0
    readonly property int pages: 3
    readonly property string mark: Prefs.dir + "/bienvenida-hecha"

    // en el sistema en vivo hay otra bienvenida (Welcome.qml); en la pantalla de inicio, ninguna
    Timer {
        running: true; interval: 1500
        onTriggered: if (!Ui.live && Quickshell.env("ORBE_GREETER") !== "1") seen.running = true
    }
    Process {
        id: seen
        command: ["test", "-e", first.mark]
        onExited: code => { if (code !== 0) first.open = true; }
    }
    function done() {
        open = false;
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && touch \"$1\"", "sh", mark]);
    }

    readonly property var wallpapers: ["orbita", "aurora", "dunas", "nebulosa", "ondas", "anillos"]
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
        Keys.onEscapePressed: first.done()
        Keys.onRightPressed: if (first.page < first.pages - 1) first.page++
        Keys.onLeftPressed: if (first.page > 0) first.page--

        Column {
            anchors.centerIn: parent
            spacing: 34
            width: 760

            // 0 · bienvenida y aspecto
            Column {
                visible: first.page === 0
                width: parent.width; spacing: 26
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    source: Qt.resolvedUrl("icons/logo.png")
                    width: 64; height: 64; sourceSize { width: 128; height: 128 }
                }
                Heading { title: "Te damos la bienvenida a Orbe"; subtitle: "Primero, elige cómo quieres verlo. Puedes cambiarlo cuando quieras en Ajustes → Apariencia." }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Repeater {
                        model: [{ key: "dark", name: "Oscuro" }, { key: "light", name: "Claro" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: Theme.mode === modelData.key
                            width: 130; height: 40; radius: 12
                            color: on ? Theme.alpha(Theme.accent, 0.16) : Theme.alpha(Theme.text, 0.06)
                            border { width: 1; color: on ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
                            Text { anchors.centerIn: parent; text: parent.modelData.name; color: parent.on ? Theme.accent : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Theme.mode = parent.modelData.key }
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
                    columns: 3; spacing: 12
                    Repeater {
                        model: first.wallpapers
                        Rectangle {
                            required property string modelData
                            readonly property bool on: (Prefs.data.wallpaper || "orbita") === modelData
                            width: 200; height: 125; radius: 14
                            color: Theme.bg; clip: true
                            border { width: on ? 2 : 1; color: on ? Theme.accent : Theme.alpha(Theme.text, 0.12) }
                            Image {
                                anchors { fill: parent; margins: parent.border.width }
                                source: "file:///usr/share/backgrounds/orbe/" + parent.modelData + "-" + (Theme.light ? "light" : "dark") + ".thumb.jpg"
                                sourceSize { width: 400; height: 250 }
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Prefs.data.wallpaper = parent.modelData }
                        }
                    }
                }
            }

            // 1 · lo básico
            Column {
                visible: first.page === 1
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

            // 2 · listo
            Column {
                visible: first.page === 2
                width: parent.width; spacing: 26
                Image {
                    anchors.horizontalCenter: parent.horizontalCenter
                    source: Quickshell.iconPath("orbe-store")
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
                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: "Saltar"; color: skipArea.containsMouse ? Theme.text : Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(14) }
                    MouseArea { id: skipArea; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: first.done() }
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
                    Btn { visible: first.page > 0; text: "Atrás"; onClicked: first.page-- }
                    Btn { visible: first.page < first.pages - 1; text: "Siguiente"; primary: true; onClicked: first.page++ }
                }
            }
        }
    }
}
