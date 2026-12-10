import Quickshell
import QtQuick

// Marco de las ventanas de Blakzen (Ajustes, Tienda, Instalador, Monitor): sin la barra de título de
// Hyprland, la ventana dibuja sus botones y se arrastra desde su franja superior, como en las apps
// que dibujan su propia barra. Los botones imitan a los de la barra de Hyprland para que todas
// las ventanas se manejen igual.
//
// Solo ocupa la franja de arriba. Puede ir como último hijo (encima de todo: el contenido no debe
// poner controles en esa franja) o como primero (debajo: la franja es una barra de herramientas
// con controles propios y se arrastra por los huecos; los controles deben dejar libre la esquina
// de los botones, unos 80 píxeles).
Item {
    id: chrome
    required property var window          // la FloatingWindow
    property int strip: 44                // alto de la franja que arrastra
    property bool closable: true
    property bool maximizable: true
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

    Row {
        id: buttons
        anchors { right: parent.right; rightMargin: 16; top: parent.top; topMargin: Math.round(chrome.strip / 2 - 6.5) }
        spacing: 9
        layoutDirection: Qt.RightToLeft
        property bool hot: hover.containsMouse

        component Dot: Rectangle {
            id: dot
            property color tint
            property color ink
            property string glyph
            signal hit()
            width: 13; height: 13; radius: 6.5
            color: area.containsMouse ? Qt.lighter(tint, 1.12) : tint
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -0.5
                visible: buttons.hot
                text: dot.glyph
                color: dot.ink
                font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Bold }
            }
            MouseArea {
                id: area
                anchors { fill: parent; margins: -4 }
                hoverEnabled: true
                onClicked: dot.hit()
            }
        }

        Dot { visible: chrome.closable; tint: "#ff6b6b"; ink: "#2a0d0d"; glyph: "×"; onHit: chrome.closeRequested() }
        Dot { visible: chrome.maximizable; tint: "#6f7686"; ink: "#0b0d12"; glyph: "+"; onHit: chrome.toggleMax() }
    }
    // los iconos salen al pasar por encima de cualquiera de los dos, como en la barra de Hyprland
    MouseArea {
        id: hover
        anchors { fill: buttons; margins: -6 }
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
    }
}
