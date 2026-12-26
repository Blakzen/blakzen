import QtQuick

// Superficie de las piezas flotantes (barra, panel rápido, avisos, buscador, menús). Con «Sin cristal»
// es un rectángulo normal, opaco (solid); con cristal deja ver lo de detrás, que desenfoca Hyprland
// (y refracta hyprglass en «Líquido»): las reglas están en windows.lua. El tinte es igual en toda la
// superficie: más tenue en el canto se veía como una sombra sobre fondos oscuros.
Rectangle {
    id: glass
    property bool active: true                   // false: siempre como sin cristal
    property color solid: Theme.window
    property color solidBorder: Theme.border
    property real edge: 1
    property bool rim: true                      // false: quien lo usa pone su propio borde (avisos graves)
    readonly property bool on: active && Theme.glass

    color: on ? Theme.glassFull : solid
    border { width: on ? 0 : edge; color: solidBorder }

    GlassRim {
        visible: glass.on && glass.rim
        anchors.fill: parent
        radius: glass.radius
    }
}
