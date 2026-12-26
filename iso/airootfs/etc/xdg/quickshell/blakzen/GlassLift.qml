import QtQuick
import QtQuick.Effects

// Lo que separa del fondo una tarjeta grande de cristal (buscador y menú de inicio): va debajo de su
// Glass, con su mismo tamaño y radio. Sin cristal no se dibuja: ahí cada una lleva su sombra normal.
Item {
    id: lifted
    property real radius: 18
    visible: Theme.glass

    // muy tenue: a partir de 0.1 de opacidad contaría como superficie y se desenfocaría lo de detrás
    // (ignore_alpha en windows.lua)
    RectangularShadow {
        anchors.fill: parent
        offset.y: 5
        radius: lifted.radius; blur: 26; spread: 9
        color: Qt.rgba(0, 0, 0, 0.09)
    }
    // en claro, un contorno fino por fuera: sobre una ventana blanca el borde de luz no se ve
    Rectangle {
        visible: Theme.light
        anchors { fill: parent; margins: -1 }
        radius: lifted.radius + 1
        color: "transparent"
        border { width: 1; color: Qt.rgba(0, 0, 0, 0.18) }
    }
}
