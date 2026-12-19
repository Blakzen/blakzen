import QtQuick

// El logo de Tailscale (nueve puntos) dibujado, para teñirlo con el tema: conectado, la «T» de
// cinco puntos resalta sobre los demás; desconectado, todos apagados (como su icono en Windows).
Item {
    id: logo
    property int size: 18
    property bool on: false
    property color tint: Theme.text
    width: size; height: size
    readonly property real dot: size * 0.25
    readonly property real step: (size - dot) / 2
    Repeater {
        model: 9
        Rectangle {
            required property int index
            readonly property int r: Math.floor(index / 3)
            readonly property int c: index % 3
            // la «T»: la fila del medio y el de abajo en el centro
            readonly property bool lit: r === 1 || r === 2 && c === 1
            x: c * logo.step; y: r * logo.step
            width: logo.dot; height: logo.dot; radius: logo.dot / 2
            color: logo.tint
            opacity: logo.on && lit ? 1 : 0.35
            Behavior on opacity { NumberAnimation { duration: Theme.dur(200) } }
        }
    }
}
