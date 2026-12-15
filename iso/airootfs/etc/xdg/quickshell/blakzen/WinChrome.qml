import Quickshell
import QtQuick
import QtQuick.Effects

// Marco de las ventanas de Blakzen (Ajustes, Tienda, Instalador, Monitor): sin la barra de título de
// Hyprland, la ventana dibuja sus botones y se arrastra desde su franja superior, como en las apps
// que dibujan su propia barra. Los botones son los mismos círculos de la barra de Hyprland
// (windows.lua) para que todas las ventanas se manejen igual.
//
// Solo ocupa la franja de arriba. Puede ir como último hijo (encima de todo: el contenido no debe
// poner controles en esa franja) o como primero (debajo: la franja es una barra de herramientas
// con controles propios y se arrastra por los huecos; los controles deben dejar libre la esquina
// de los botones, unos 115 píxeles).
Item {
    id: chrome
    required property var window          // la FloatingWindow
    property int strip: 44                // alto de la franja que arrastra
    property bool closable: true
    property bool maximizable: true
    property bool minimizable: true
    property string title: ""             // centrado en la franja (ventanas pequeñas, sin cabecera propia)
    signal closeRequested()

    anchors { left: parent.left; right: parent.right; top: parent.top }
    height: strip

    function toggleMax() {
        Quickshell.execDetached(["hyprctl", "dispatch",
            "hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\" })"]);
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        // el arrastre lo hace Hyprland (como con la barra): así funcionan las zonas de colocación
        onPressed: mouse => { if (!chrome.window.startSystemMove()) mouse.accepted = false; }
        onDoubleClicked: if (chrome.maximizable) chrome.toggleMax()
    }

    // título centrado en la franja (opcional: las ventanas con cabecera propia no lo usan)
    Text {
        anchors.centerIn: parent
        width: Math.max(0, parent.width - 2 * (buttons.width + 24))
        horizontalAlignment: Text.AlignHCenter
        visible: text !== ""
        text: chrome.title
        color: Theme.dim
        elide: Text.ElideRight
        font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium }
    }

    Row {
        id: buttons
        anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
        spacing: 8
        layoutDirection: Qt.RightToLeft

        // círculo gris con el signo siempre a la vista, igual en todas las ventanas
        component Dot: Rectangle {
            id: dot
            property string label
            property string icon
            property int iconSize: 12
            signal hit()
            width: 26; height: 26; radius: 13
            color: Theme.alpha(Theme.text, area.pressed ? 0.2 : area.containsMouse ? 0.14 : 0.08)
            border { width: Theme.contrast ? 1 : 0; color: Theme.border }
            Accessible.role: Accessible.Button
            Accessible.name: label
            Accessible.onPressAction: hit()
            Image {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("icons/" + dot.icon + ".svg")
                sourceSize { width: dot.iconSize * 2; height: dot.iconSize * 2 }
                width: dot.iconSize; height: dot.iconSize
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: Theme.contrast ? Theme.text : Theme.light ? "#3b404c" : "#c9cdd6"
                }
            }
            MouseArea {
                id: area
                anchors { fill: parent; margins: -3 }
                hoverEnabled: true
                onClicked: dot.hit()
            }
        }

        Dot { visible: chrome.closable; label: "Cerrar"; icon: "win-close"; iconSize: 13; onHit: chrome.closeRequested() }
        Dot { visible: chrome.maximizable; label: "Maximizar"; icon: "win-max"; onHit: chrome.toggleMax() }
        Dot { visible: chrome.minimizable; label: "Minimizar"; icon: "win-min"; onHit: Dock.minimize(null) }
    }
}
