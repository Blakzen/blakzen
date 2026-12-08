import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick

// Lanzador: escribe para filtrar, Intro abre, Esc cierra.
Scope {
    id: root

    IpcHandler {
        target: "launcher"
        function toggle(): void { Ui.launcherOpen = !Ui.launcherOpen }
    }

    PanelWindow {
        id: win
        visible: Ui.launcherOpen
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "orbe-launcher"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: Theme.veil

        property int selected: 0
        readonly property var results: {
            const q = input.text.trim().toLowerCase();
            const match = e => (e.name + " " + (e.genericName ?? "") + " " + (e.keywords ?? []).join(" ")).toLowerCase().includes(q);
            return DesktopEntries.applications.values
                .filter(e => !e.noDisplay && match(e))
                .sort((a, b) => a.name.localeCompare(b.name))
                .slice(0, 7);
        }

        function launch() {
            if (results.length > 0) results[Math.min(selected, results.length - 1)].execute();
            Ui.launcherOpen = false;
        }

        onVisibleChanged: if (visible) { input.text = ""; selected = 0; input.forceActiveFocus(); }

        MouseArea { anchors.fill: parent; onClicked: Ui.launcherOpen = false }

        Rectangle {
            width: Math.min(620, parent.width - 32)
            height: column.implicitHeight
            x: (parent.width - width) / 2
            y: parent.height * 0.2
            radius: 16
            color: Theme.surfaceSolid
            border { width: 1; color: Theme.border }
            MouseArea { anchors.fill: parent }

            Column {
                id: column
                width: parent.width

                Item {
                    width: parent.width
                    height: 60
                    TextInput {
                        id: input
                        anchors { fill: parent; leftMargin: 22; rightMargin: 22 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.accent, 0.4)
                        font { family: Theme.ui; pixelSize: 20; weight: Font.Medium }
                        clip: true
                        onTextChanged: win.selected = 0
                        Keys.onEscapePressed: Ui.launcherOpen = false
                        Keys.onReturnPressed: win.launch()
                        Keys.onEnterPressed: win.launch()
                        Keys.onDownPressed: win.selected = (win.selected + 1) % Math.max(1, win.results.length)
                        Keys.onUpPressed: win.selected = (win.selected - 1 + win.results.length) % Math.max(1, win.results.length)
                    }
                    Text {
                        anchors { fill: input }
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text.length === 0
                        text: "Buscar apps…"
                        color: Theme.dim
                        font: input.font
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Theme.line }

                Item { width: 1; height: 6 }

                Repeater {
                    model: win.results
                    Item {
                        id: row
                        required property var modelData
                        required property int index
                        width: column.width
                        height: 48
                        Rectangle {
                            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                            radius: 10
                            color: row.index === win.selected ? Theme.alpha(Theme.accent, 0.14) : "transparent"
                            IconImage {
                                id: icon
                                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                implicitSize: 24
                                source: Quickshell.iconPath(row.modelData.icon, true)
                            }
                            Text {
                                anchors { left: icon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                text: row.modelData.name
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: 15; weight: Font.Medium }
                            }
                            Text {
                                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                text: row.modelData.genericName ?? ""
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: 13 }
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                // solo al mover el ratón: que el puntero esté encima al abrir no cambia la selección
                                onPositionChanged: win.selected = row.index
                                onClicked: { win.selected = row.index; win.launch(); }
                            }
                        }
                    }
                }

                Text {
                    visible: win.results.length === 0
                    width: parent.width
                    height: 56
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "Sin resultados"
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: 15 }
                }

                Item { width: 1; height: 6 }
            }
        }
    }
}
