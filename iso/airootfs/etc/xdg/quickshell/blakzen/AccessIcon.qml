import QtQuick
import QtQuick.Effects

// Icono de trazo de icons/ teñido de un color. Lo usan el inicio de sesión, el bloqueo, el menú de
// apagado y el diálogo de contraseña.
Item {
    id: icon
    property string name: ""
    property color color: Theme.text
    property int size: 20
    width: size; height: size
    Image {
        anchors.fill: parent
        source: icon.name ? Qt.resolvedUrl("icons/" + icon.name + ".svg") : ""
        sourceSize { width: icon.size * 2; height: icon.size * 2 }
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1; colorizationColor: icon.color }
    }
}
