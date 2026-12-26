import QtQuick

// Fondo de las ventanas de Blakzen con barra lateral (Ajustes, Tienda, Monitor). Con cristal en las
// ventanas, la ventana es transparente y esto pinta de opaco todo menos la barra lateral: el contenido
// se lee siempre sobre un fondo liso. Va como primer hijo; la ventana necesita
// surfaceFormat.opaque: false para poder pasar de una cosa a la otra abierta.
//   strip: true   el cristal es la franja izquierda entera, hasta el borde de la ventana
//   strip: false  solo el panel redondeado de la barra lateral
Item {
    id: bg
    property Item side: null
    property bool strip: true
    visible: Theme.winGlass
    anchors.fill: parent
    z: -1

    readonly property bool sided: side !== null && side.visible
    // posición de la barra lateral dentro de este fondo (se recalcula al cambiar de tamaño)
    readonly property rect at: {
        if (!sided) return Qt.rect(0, 0, 0, 0);
        const w = [width, height, side.x, side.y];
        const p = side.mapToItem(bg, 0, 0);
        return Qt.rect(p.x, p.y, side.width, side.height);
    }

    // tinte del cristal (sin refracción tampoco en «Líquido»: en las ventanas desenfoca Hyprland, ver windows.lua)
    Rectangle {
        visible: bg.sided
        x: bg.strip ? 0 : bg.at.x; y: bg.strip ? 0 : bg.at.y
        width: bg.strip ? bg.at.x + bg.at.width : bg.at.width
        height: bg.strip ? bg.height : bg.at.height
        color: Theme.glassFull
        radius: bg.strip ? 0 : 12
    }
    // el resto, opaco
    Rectangle {
        visible: !bg.sided || bg.strip
        anchors { left: parent.left; leftMargin: bg.sided ? bg.at.x + bg.at.width : 0; right: parent.right; top: parent.top; bottom: parent.bottom }
        color: Theme.window
    }
    // hueco redondeado: un marco tan grueso que tapa toda la ventana menos la barra lateral
    Rectangle {
        visible: bg.sided && !bg.strip
        readonly property real b: Math.ceil(bg.width + bg.height)
        x: bg.at.x - b; y: bg.at.y - b
        width: bg.at.width + 2 * b; height: bg.at.height + 2 * b
        radius: 12 + b
        color: "transparent"
        border { width: b; color: Theme.window }
    }

    // la luz del borde, en toda la ventana (windows.lua le quita el borde de Hyprland)
    GlassRim { anchors.fill: parent; radius: 14 }        // ROUND de windows.lua
}
