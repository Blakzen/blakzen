import Quickshell
import Quickshell.Wayland
import QtQuick

// Zonas sugeridas mientras se arrastra una ventana (las calcula /usr/share/blakzen/hypr/windows.lua).
// Arriba, una barra de distribuciones: soltar sobre una celda coloca ahí la ventana.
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
    readonly property bool inBar: {
        for (const l of layouts) for (const c of l) if (c[0] === Ui.snapZone) return true;
        return false;
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: Ui.snapActive ? 1 : 0
        Behavior on opacity { NumberAnimation { id: fade; duration: Theme.dur(140); easing.type: Easing.OutCubic } }

        // vista previa de dónde quedará la ventana
        Rectangle {
            id: preview
            readonly property bool shown: Ui.snapActive && Ui.snapZone !== "none" && !Ui.snapAlt
            x: Ui.snapRect.x - (overlay.screen?.x ?? 0)
            y: Ui.snapRect.y - (overlay.screen?.y ?? 0)
            width: Ui.snapRect.width
            height: Ui.snapRect.height
            radius: 14
            color: Theme.alpha(Theme.accent, Theme.light ? 0.16 : 0.12)
            border.color: Theme.alpha(Theme.accent, 0.75)
            border.width: 2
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

        // barra de distribuciones
        Rectangle {
            id: bar
            readonly property int tileW: 84
            readonly property int tileH: 54
            readonly property int pad: 10
            anchors.horizontalCenter: parent.horizontalCenter
            y: 14
            width: row.width + 2 * pad
            height: tileH + 2 * pad
            radius: 18
            color: Theme.alpha(Theme.surfaceSolid, Theme.light ? 0.92 : 0.86)
            border.color: Theme.border
            border.width: 1
            opacity: Ui.snapAlt ? 0.25 : (overlay.inBar ? 1 : 0.8)
            Behavior on opacity { NumberAnimation { duration: Theme.dur(120) } }

            Row {
                id: row
                x: bar.pad; y: bar.pad
                spacing: 10
                Repeater {
                    model: overlay.layouts
                    Item {
                        id: tile
                        required property var modelData
                        width: bar.tileW; height: bar.tileH
                        Repeater {
                            model: tile.modelData
                            Rectangle {
                                required property var modelData
                                readonly property bool hot: Ui.snapZone === modelData[0]
                                x: modelData[1] * tile.width + (modelData[1] > 0 ? 2 : 0)
                                y: modelData[2] * tile.height + (modelData[2] > 0 ? 2 : 0)
                                width: modelData[3] * tile.width - (modelData[1] > 0 ? 2 : 0) - (modelData[1] + modelData[3] < 0.999 ? 2 : 0)
                                height: modelData[4] * tile.height - (modelData[2] > 0 ? 2 : 0) - (modelData[2] + modelData[4] < 0.999 ? 2 : 0)
                                radius: 7
                                color: hot ? Theme.accent : Theme.alpha(Theme.text, Theme.light ? 0.08 : 0.07)
                                border.color: hot ? Theme.accent : Theme.alpha(Theme.text, 0.18)
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.dur(100) } }

                                // la celda de «mosaico» lleva un dibujo de cuadrícula
                                Grid {
                                    visible: modelData[0] === "grid"
                                    anchors.centerIn: parent
                                    columns: 2; spacing: 3
                                    Repeater {
                                        model: 4
                                        Rectangle {
                                            width: 12; height: 8; radius: 2
                                            color: parent.parent.hot ? Theme.onAccent : Theme.alpha(Theme.text, 0.45)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // pista de teclado
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: bar.bottom
            anchors.topMargin: 8
            width: hint.implicitWidth + 22
            height: 26
            radius: 13
            color: Theme.alpha(Theme.surfaceSolid, 0.8)
            Text {
                id: hint
                anchors.centerIn: parent
                text: Ui.snapAlt ? "Libre · suelta donde quieras" : "Mantén Alt para soltarla libre"
                color: Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(12) }
            }
        }
    }
}
