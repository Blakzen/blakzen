import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import QtQuick.Effects

// Bienvenida del sistema en vivo: «Probar Blakzen» o «Instalar Blakzen», y debajo el idioma y el teclado,
// para poder cambiarlos antes de escribir nada. Sale una vez por arranque; después el instalador queda
// en la barra («Instalar Blakzen»).
// El teclado se aplica al momento (Prefs.setLayout) y es el que trae elegido el instalador. El idioma
// es el del sistema que se instale (Ui.installLang): el sistema en vivo está solo en español.
PanelWindow {
    id: welcome
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Ui.welcomeOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-welcome"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"

    // una vez por arranque: marca en /run/user/…
    readonly property string mark: Quickshell.env("XDG_RUNTIME_DIR") + "/blakzen-bienvenida"
    Connections {
        target: Ui
        function onLiveChanged() { if (Ui.live) seen.running = true; }
    }
    Process {
        id: seen
        command: ["test", "-e", welcome.mark]
        onExited: code => { if (code !== 0) { Ui.welcomeOpen = true; Quickshell.execDetached(["touch", welcome.mark]); } }
    }

    function pick(install) { menu = ""; Ui.welcomeOpen = false; if (install) Ui.installerOpen = true; }

    readonly property int layoutIndex: Math.max(0, Prefs.layouts.findIndex(l => l.layout === Prefs.data.kbLayout && l.variant === Prefs.data.kbVariant))
    readonly property string langName: (Ui.installLangs.find(l => l.code === Ui.installLang) || { name: Ui.installLang }).name
    // desplegable abierto: "" | "lang" | "kb"
    property string menu: ""
    onVisibleChanged: if (!visible) menu = ""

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
    // botón que despliega una lista hacia arriba (los selectores van al pie)
    component Selector: Rectangle {
        id: sel
        property string key
        property string icon
        property string text
        property string what        // para el lector de pantalla: «Idioma», «Teclado»
        readonly property bool open: welcome.menu === key
        width: selRow.implicitWidth + 25; height: 36; radius: 11
        color: Theme.alpha(Theme.text, open || selArea.containsMouse ? 0.15 : 0.09)
        border { width: activeFocus ? 2 : 0; color: Theme.accent }
        activeFocusOnTab: true
        Accessible.role: Accessible.ComboBox
        Accessible.name: what + ": " + text + ". Cambiar"
        Accessible.onPressAction: welcome.menu = open ? "" : key
        Keys.onReturnPressed: welcome.menu = open ? "" : key
        Keys.onSpacePressed: welcome.menu = open ? "" : key
        Row {
            id: selRow
            x: 13; anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            Icon { anchors.verticalCenter: parent.verticalCenter; name: sel.icon }
            Text { anchors.verticalCenter: parent.verticalCenter; text: sel.text; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) } }
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "chevron"; size: 14; rotation: 90 }
        }
        MouseArea { id: selArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: welcome.menu = sel.open ? "" : sel.key }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.bg, 0.82)
    }
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: welcome.menu ? welcome.menu = "" : welcome.pick(false)
        // un clic fuera cierra el desplegable
        MouseArea { anchors.fill: parent; enabled: welcome.menu !== ""; onClicked: welcome.menu = "" }

        Column {
            id: main
            anchors.centerIn: parent
            opacity: welcome.visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(300) } }

            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: Qt.resolvedUrl("icons/logo.png")
                width: 64; height: 64
                sourceSize { width: 128; height: 128 }
            }
            Item { width: 1; height: 26 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Te damos la bienvenida a Blakzen"
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(30); weight: Font.DemiBold }
            }
            Item { width: 1; height: 8 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Estás usando Blakzen desde el USB. Puedes probarlo sin tocar nada de tu equipo, o instalarlo."
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(15) }
            }
            Item { width: 1; height: 30 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18
                Repeater {
                    model: [
                        { install: false, icon: "browser", title: "Probar Blakzen", text: "Úsalo tal cual. No se guarda nada en el disco y puedes instalarlo cuando quieras desde la barra." },
                        { install: true, icon: "install", title: "Instalar Blakzen", text: "Cópialo al disco de este equipo, con tu cuenta y contraseña. Tarda unos minutos." }
                    ]
                    // ninguna viene marcada: «Instalar» solo se distingue por la placa de su icono
                    Rectangle {
                        id: card
                        required property var modelData
                        width: 300; height: 204; radius: 20
                        color: Theme.alpha(Theme.text, cArea.containsMouse ? 0.11 : 0.07)
                        border { width: activeFocus ? 2 : 0; color: Theme.accent }
                        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.title
                        Accessible.description: modelData.text
                        Accessible.onPressAction: welcome.pick(modelData.install)
                        Keys.onReturnPressed: welcome.pick(modelData.install)
                        Keys.onSpacePressed: welcome.pick(modelData.install)
                        Column {
                            anchors { fill: parent; margins: 24 }
                            spacing: 12
                            Rectangle {
                                width: 44; height: 44; radius: 13
                                color: card.modelData.install ? Theme.accent : Theme.alpha(Theme.text, 0.09)
                                Icon { anchors.centerIn: parent; name: card.modelData.icon; size: 22; tint: card.modelData.install ? Theme.onAccent : Theme.text }
                            }
                            Text { text: card.modelData.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.DemiBold } }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap
                                text: card.modelData.text; color: Theme.dim; lineHeight: 1.15
                                font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                        }
                        MouseArea { id: cArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: welcome.pick(card.modelData.install) }
                    }
                }
            }
            Item { width: 1; height: 28 }
            Row {
                id: selectors
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                Selector { id: langSel; key: "lang"; icon: "language"; what: "Idioma"; text: welcome.langName }
                Selector { id: kbSel; key: "kb"; icon: "keyboard"; what: "Teclado"; text: "Teclado: " + Prefs.layouts[welcome.layoutIndex].name }
            }
        }

        // desplegable del selector abierto, encima de él
        Rectangle {
            id: pop
            readonly property Item anchor: welcome.menu === "kb" ? kbSel : langSel
            readonly property bool lang: welcome.menu === "lang"
            visible: welcome.menu !== ""
            width: 280
            height: popCol.implicitHeight + 12
            x: Math.round(main.x + selectors.x + anchor.x + (anchor.width - width) / 2)
            y: Math.round(main.y + selectors.y - height - 8)
            radius: 14
            color: Theme.window
            border { width: 1; color: Theme.border }
            MouseArea { anchors.fill: parent }      // los clics en el hueco no lo cierran
            Column {
                id: popCol
                x: 6; y: 6; width: parent.width - 12
                spacing: 2
                Text {
                    width: parent.width; leftPadding: 10; rightPadding: 10; topPadding: 6; bottomPadding: 6
                    wrapMode: Text.WordWrap
                    text: pop.lang ? "Idioma del sistema que instales. Mientras lo pruebas desde el USB, Blakzen está en español."
                                   : "Distribución del teclado. Cambia al momento."
                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                }
                Repeater {
                    model: pop.lang ? Ui.installLangs : Prefs.layouts
                    Rectangle {
                        id: opt
                        required property var modelData
                        required property int index
                        readonly property bool on: pop.lang ? modelData.code === Ui.installLang : index === welcome.layoutIndex
                        width: popCol.width; height: 32; radius: 8
                        color: on ? Theme.alpha(Theme.accent, 0.13) : oArea.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: Accessible.ListItem
                        Accessible.name: modelData.name + (on ? ", elegido" : "")
                        Accessible.onPressAction: choose()
                        function choose() {
                            if (pop.lang) Ui.installLang = modelData.code; else Prefs.setLayout(modelData);
                            welcome.menu = "";
                        }
                        Text {
                            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 34; verticalCenter: parent.verticalCenter }
                            text: opt.modelData.name; elide: Text.ElideRight
                            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: opt.on ? Font.DemiBold : Font.Normal }
                        }
                        Icon { visible: opt.on; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "check-bold"; size: 14; tint: Theme.accent }
                        MouseArea {
                            id: oArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: opt.choose()
                        }
                    }
                }
            }
        }
    }
}
