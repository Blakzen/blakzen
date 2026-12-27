import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Zonas sugeridas mientras se arrastra una ventana (las calcula /usr/share/blakzen/hypr/windows.lua).
// Arriba, una barra de distribuciones: soltar sobre una celda coloca ahí la ventana. Debajo de ellas, los
// escritorios: soltarla sobre un número la lleva allí.
// Las medidas de la barra deben coincidir con BAR y LAYOUTS en windows.lua.
PanelWindow {
    id: overlay

    WlrLayershell.namespace: "blakzen-snap"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    mask: Region {}
    visible: Ui.snapActive || fade.running

    readonly property var layouts: [
        [["left", 0, 0, .5, 1], ["right", .5, 0, .5, 1]],
        [["l23", 0, 0, 2/3, 1], ["r13", 2/3, 0, 1/3, 1]],
        [["l13", 0, 0, 1/3, 1], ["r23", 1/3, 0, 2/3, 1]],
        [["tl", 0, 0, .5, .5], ["tr", .5, 0, .5, .5], ["bl", 0, .5, .5, .5], ["br", .5, .5, .5, .5]],
        [["max", 0, 0, 1, 1]],
        [["grid", 0, 0, 1, 1]]
    ]
    readonly property var names: ({
        left: "Mitad izquierda", right: "Mitad derecha",
        l23: "Dos tercios a la izquierda", r13: "Un tercio a la derecha",
        l13: "Un tercio a la izquierda", r23: "Dos tercios a la derecha",
        tl: "Cuarto de arriba a la izquierda", tr: "Cuarto de arriba a la derecha",
        bl: "Cuarto de abajo a la izquierda", br: "Cuarto de abajo a la derecha",
        max: "Pantalla completa", grid: "Volver al mosaico", tile: "Hueco del mosaico"
    })
    // «d3»: llevarla al escritorio 3
    readonly property int desk: /^d[1-9]$/.test(Ui.snapZone) ? Number(Ui.snapZone[1]) : 0
    readonly property int current: Hyprland.monitorFor(overlay.screen)?.activeWorkspace?.id ?? 0
    // lo que pasará al soltar (también vale para las zonas de los bordes de la pantalla)
    readonly property string chosen: Ui.snapAlt ? "" : desk ? "Llevar al escritorio " + desk : (names[Ui.snapZone] ?? "")

    Item {
        id: content
        anchors.fill: parent
        opacity: Ui.snapActive ? 1 : 0
        Behavior on opacity { NumberAnimation { id: fade; duration: Theme.dur(140); easing.type: Easing.OutCubic } }

        // vista previa de dónde quedará la ventana
        Rectangle {
            id: preview
            readonly property bool shown: Ui.snapActive && Ui.snapZone !== "none" && !overlay.desk && !Ui.snapAlt
            x: Ui.snapRect.x - (overlay.screen?.x ?? 0)
            y: Ui.snapRect.y - (overlay.screen?.y ?? 0)
            width: Ui.snapRect.width
            height: Ui.snapRect.height
            radius: 14
            // teñida con el acento y con un borde fino claro, como el marco de las ventanas
            color: Theme.alpha(Theme.accent, Theme.light ? 0.22 : 0.18)
            border.color: Theme.light ? Qt.rgba(0, 0, 0, 0.26) : Qt.rgba(1, 1, 1, 0.34)
            border.width: 1
            opacity: shown ? 1 : 0
            scale: shown ? 1 : 0.97
            Behavior on x { enabled: preview.opacity > 0.5; NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
            Behavior on y { enabled: preview.opacity > 0.5; NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
            Behavior on width { enabled: preview.opacity > 0.5; NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
            Behavior on height { enabled: preview.opacity > 0.5; NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }
            Behavior on scale { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }

            Text {
                anchors.centerIn: parent
                visible: Ui.snapZone === "grid"
                text: "Volver al mosaico"
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.Medium }
            }
        }

        // barra de distribuciones: opaca, con el nombre de la elegida debajo de los dibujos
        Rectangle {
            id: bar
            readonly property int tileW: 84
            readonly property int tileH: 54
            readonly property int gap: 10
            readonly property int pad: 10
            readonly property int split: 11      // hueco de más antes de «pantalla completa» y «mosaico»
            readonly property int splitAt: 4     // índice de la primera de las dos
            readonly property int label: 24
            readonly property int deskH: 34      // fila de escritorios (si hay más de uno)
            readonly property int deskGap: 12
            readonly property int deskText: 92   // «Escritorio», a la izquierda de los números
            readonly property int desks: Prefs.desktops > 1 ? Prefs.desktops : 0
            readonly property int count: overlay.layouts.length
            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            width: count * tileW + (count - 1) * gap + split + 2 * pad
            height: tileH + 2 * pad + label + (desks ? deskGap + deskH : 0)
            radius: 18
            color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.94)
            border.color: Theme.border
            border.width: 1
            opacity: Ui.snapAlt ? 0.25 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }

            Repeater {
                model: overlay.layouts
                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    x: bar.pad + index * (bar.tileW + bar.gap) + (index >= bar.splitAt ? bar.split : 0)
                    y: bar.pad
                    width: bar.tileW; height: bar.tileH
                    Repeater {
                        model: tile.modelData
                        Rectangle {
                            id: cell
                            required property var modelData
                            readonly property bool hot: Ui.snapZone === modelData[0] && !Ui.snapAlt
                            readonly property color ink: hot ? Theme.onAccent : Theme.alpha(Theme.text, 0.72)
                            x: modelData[1] * tile.width + (modelData[1] > 0 ? 2 : 0)
                            y: modelData[2] * tile.height + (modelData[2] > 0 ? 2 : 0)
                            width: modelData[3] * tile.width - (modelData[1] > 0 ? 2 : 0) - (modelData[1] + modelData[3] < 0.999 ? 2 : 0)
                            height: modelData[4] * tile.height - (modelData[2] > 0 ? 2 : 0) - (modelData[2] + modelData[4] < 0.999 ? 2 : 0)
                            radius: 7
                            color: hot ? Theme.accent : Theme.alpha(Theme.text, Theme.contrast ? 0.3 : 0.12)
                            Behavior on color { ColorAnimation { duration: Theme.dur(100) } }

                            // «mosaico»: una cuadrícula
                            Grid {
                                visible: cell.modelData[0] === "grid"
                                anchors.centerIn: parent
                                columns: 2; spacing: 3
                                Repeater {
                                    model: 4
                                    Rectangle { width: 12; height: 8; radius: 2; color: cell.ink }
                                }
                            }
                            // «pantalla completa»: cuatro esquinas
                            Item {
                                visible: cell.modelData[0] === "max"
                                anchors.centerIn: parent
                                width: 16; height: 16
                                Repeater {
                                    model: 4
                                    Item {
                                        required property int index
                                        readonly property bool r: index % 2 === 1
                                        readonly property bool b: index >= 2
                                        x: r ? 10 : 0; y: b ? 10 : 0
                                        width: 6; height: 6
                                        Rectangle { x: 0; y: parent.b ? 4 : 0; width: 6; height: 2; radius: 1; color: cell.ink }
                                        Rectangle { x: parent.r ? 4 : 0; y: 0; width: 2; height: 6; radius: 1; color: cell.ink }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // raya que aparta «pantalla completa» y «mosaico» de las distribuciones
            Rectangle {
                x: bar.pad + bar.splitAt * (bar.tileW + bar.gap)
                y: bar.pad + 6
                width: 1; height: bar.tileH - 12
                color: Theme.line
            }
            // escritorios: el de ahora, marcado y sin rellenar (soltarla ahí no la mueve)
            Item {
                visible: bar.desks > 0
                x: bar.pad; y: bar.pad + bar.tileH + bar.deskGap
                width: bar.width - 2 * bar.pad; height: bar.deskH
                Rectangle { y: -bar.deskGap / 2; width: parent.width; height: 1; color: Theme.line }
                Text {
                    x: 4; width: bar.deskText - 8
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: "Escritorio"
                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium }
                }
                Row {
                    x: bar.deskText
                    spacing: bar.gap
                    Repeater {
                        model: bar.desks
                        Rectangle {
                            id: deskCell
                            required property int index
                            readonly property bool hot: overlay.desk === index + 1 && !Ui.snapAlt
                            readonly property bool here: overlay.current === index + 1
                            width: (bar.width - 2 * bar.pad - bar.deskText - (bar.desks - 1) * bar.gap) / bar.desks
                            height: bar.deskH; radius: 7
                            color: hot ? Theme.accent : here ? "transparent" : Theme.alpha(Theme.text, Theme.contrast ? 0.3 : 0.12)
                            border { width: here ? 1 : 0; color: Theme.alpha(Theme.text, Theme.contrast ? 1 : 0.3) }
                            Behavior on color { ColorAnimation { duration: Theme.dur(100) } }
                            Text {
                                anchors.centerIn: parent
                                text: deskCell.index + 1
                                color: deskCell.hot ? Theme.onAccent : deskCell.here ? Theme.dim : Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                            }
                        }
                    }
                }
            }
            Text {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: bar.pad - 2; leftMargin: 12; rightMargin: 12 }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: overlay.chosen !== "" ? overlay.chosen : bar.desks ? "Suéltala sobre una distribución o un escritorio" : "Suéltala sobre una distribución"
                color: overlay.chosen !== "" ? Theme.text : Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.Medium }
            }
        }

        // pista de teclado, con la tecla en una ficha
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: bar.bottom
            anchors.topMargin: 8
            width: hintRow.implicitWidth + 20
            height: Math.max(28, hintRow.implicitHeight + 8)
            radius: height / 2
            color: Theme.alpha(Theme.window, Theme.contrast ? 1 : 0.94)
            Row {
                id: hintRow
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: altKey.implicitWidth + 12; height: altKey.implicitHeight + 4
                    radius: 6
                    color: Ui.snapAlt ? Theme.alpha(Theme.accent, 0.13) : "transparent"
                    border { width: 1; color: Theme.alpha(Theme.text, 0.3) }
                    Text {
                        id: altKey
                        anchors.centerIn: parent
                        text: "Alt"
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(11); weight: Font.DemiBold }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Ui.snapAlt ? "pulsada: suéltala donde quieras" : "para soltarla libre, sin encajar"
                    color: Theme.contrast ? Theme.text : Theme.light ? "#3b404c" : "#c9cdd6"
                    font { family: Theme.ui; pixelSize: Theme.px(12) }
                }
            }
        }
    }
}
