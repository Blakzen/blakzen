import QtQuick
import QtQuick.Shapes

// La luz del cristal: un único borde brillante, más fuerte arriba a la izquierda y abajo a la derecha,
// y en «Líquido» un resplandor suave por dentro, arriba y abajo. Lo usan Glass.qml y WinGlass.qml.
Item {
    id: rim
    property real radius: 12
    readonly property real w: Theme.liquid ? 1.5 : 1

    // resplandor interior
    component Glow: Rectangle {
        property bool up: true
        property real force: 0.5
        visible: Theme.liquid
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom }
        radius: rim.radius
        readonly property real reach: Math.min(0.45, 16 / Math.max(1, height))
        readonly property real a: Theme.light ? force : force * 0.36
        gradient: Gradient {
            GradientStop { position: up ? 0 : 1; color: Qt.rgba(1, 1, 1, a) }
            GradientStop { position: up ? reach * 0.4 : 1 - reach * 0.4; color: Qt.rgba(1, 1, 1, a * 0.36) }
            GradientStop { position: up ? reach : 1 - reach; color: Qt.rgba(1, 1, 1, 0) }
        }
    }
    Glow { force: 0.5 }
    Glow { up: false; force: 0.4 }

    // en claro, una línea gris muy tenue debajo del brillo: sin ella el borde se pierde sobre una ventana blanca
    Rectangle {
        visible: Theme.light
        anchors.fill: parent
        radius: rim.radius
        color: "transparent"
        border { width: 1; color: Qt.rgba(0, 0, 0, 0.09) }
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillRule: ShapePath.OddEvenFill
            fillGradient: LinearGradient {
                // la luz llega a 145°, como en CSS: la línea del degradado cubre la superficie de esquina a esquina
                readonly property real sx: Theme.liquid ? 0.574 : 0
                readonly property real sy: Theme.liquid ? 0.819 : 1
                readonly property real half: (rim.width * sx + rim.height * sy) / 2
                x1: rim.width / 2 - sx * half; y1: rim.height / 2 - sy * half
                x2: rim.width / 2 + sx * half; y2: rim.height / 2 + sy * half
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, Theme.liquid ? 0.95 : Theme.light ? 0.75 : 0.34) }
                GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, Theme.liquid ? (Theme.light ? 0.45 : 0.22) : Theme.light ? 0.6 : 0.28) }
                GradientStop { position: 0.62; color: Qt.rgba(1, 1, 1, Theme.liquid ? (Theme.light ? 0.35 : 0.12) : Theme.light ? 0.5 : 0.2) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, Theme.liquid ? 0.75 : Theme.light ? 0.4 : 0.12) }
            }
            PathRectangle { width: rim.width; height: rim.height; radius: Math.min(rim.radius, rim.height / 2) }
            PathRectangle { x: rim.w; y: rim.w; width: rim.width - 2 * rim.w; height: rim.height - 2 * rim.w; radius: Math.max(0, Math.min(rim.radius, rim.height / 2) - rim.w) }
        }
    }
}
