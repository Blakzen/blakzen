import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Effects

// Panel rápido: fecha, casillas, wifi, notificaciones, barras (volumen, brillo…) y energía.
// Qué casillas y barras salen, y en qué orden, se elige en Ajustes → Panel rápido (Prefs.quickShown).
PanelWindow {
    id: panel
    required property var bar

    // solo en una pantalla (Ui.panelScreen); si esa ya no está, en la primera
    visible: Ui.panelOpen && (screen?.name === Ui.panelScreen
                              || !Quickshell.screens.some(s => s.name === Ui.panelScreen) && screen === Quickshell.screens[0])
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-panel"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand      // para escribir la contraseña de la wifi
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true; right: true }
    margins { bottom: Theme.barHeight + Theme.gap * 2; right: Theme.gap }
    implicitWidth: Math.round(340 * Theme.textScale)      // crece con el texto (Accesibilidad)
    implicitHeight: column.implicitHeight + 32
    color: "transparent"

    readonly property var sink: Pipewire.defaultAudioSink
    // lista desplegada bajo las casillas: "wifi", "bt" o ninguna
    property string list: ""
    PwObjectTracker { objects: [panel.sink] }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    property var openGroups: []         // apps con su grupo de notificaciones desplegado
    onVisibleChanged: if (visible) { Notifs.unread = 0; Notifs.popups = []; Brightness.read(); } else { list = ""; openGroups = []; }

    // un clic fuera del panel o de la barra lo cierra
    HyprlandFocusGrab {
        active: panel.visible
        windows: [panel, panel.bar]
        onCleared: Ui.panelOpen = false
    }

    component Label: Text {
        color: Theme.dim
        font { family: Theme.mono; pixelSize: Theme.px(11); weight: Font.Medium; letterSpacing: 1.2; capitalization: Font.AllUppercase }
    }

    // ── casillas: qué muestra y qué hace cada una ─────────────
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [panel.source] }
    function tile(key) {
        switch (key) {
        case "wifi": return { title: Net.wifi ? "Wi-Fi" : "Red",
                              subtitle: !Net.wifi ? Net.summary : Net.active ? Net.active.name : Net.wifiOn ? "sin conectar" : "apagada",
                              on: Net.wifi ? Net.wifiOn : Net.online, list: Net.wifi ? "wifi" : "" };
        case "bt": return { title: "Bluetooth", subtitle: Bt.summary, on: Bt.on, list: Bt.available ? "bt" : "" };
        case "dnd": return { title: "No molestar", on: Notifs.dnd };
        case "mute": return { title: "Silencio", on: panel.sink?.audio?.muted ?? false };
        case "mic": return panel.source?.audio ? { title: "Micrófono", subtitle: panel.source.audio.muted ? "apagado" : "encendido",
                                                   on: !panel.source.audio.muted } : null;
        case "light": return { title: "Modo claro", on: Theme.light };
        case "night": return { title: "Luz nocturna", subtitle: NightLight.summary, on: NightLight.enabled };
        case "tiling": return { title: "Ordenar ventanas", subtitle: Ui.tiling ? "mosaico" : "libres", on: Ui.tiling };
        case "awake": return { title: "No suspender", subtitle: Ui.keepAwake ? "pantalla encendida" : "apagado", on: Ui.keepAwake };
        case "record": return { title: "Grabar pantalla", subtitle: Recorder.recording ? "grabando · " + Recorder.elapsed : "clic o arrastrar",
                                on: Recorder.recording };
        case "monitor": return { title: "Monitor", subtitle: "rendimiento", on: Ui.monitorOpen };
        case "bar": return { title: "Ocultar la barra", subtitle: Ui.barHidden ? "asoma en el borde" : "siempre visible", on: Ui.barHidden };
        case "zoom": return { title: "Lupa", subtitle: A11y.zoomOn ? Math.round(A11y.zoom * 100) + " %" : "apagada", on: A11y.zoomOn };
        }
        return null;
    }
    function toggleTile(key) {
        switch (key) {
        case "wifi": if (Net.wifi) Net.setWifi(!Net.wifiOn); break;
        case "bt": Bt.setOn(!Bt.on); break;
        case "dnd": Notifs.setDnd(!Notifs.dnd); break;
        case "mute": if (panel.sink?.audio) panel.sink.audio.muted = !panel.sink.audio.muted; break;
        case "mic": if (panel.source?.audio) panel.source.audio.muted = !panel.source.audio.muted; break;
        case "light": Theme.setMode(Theme.light ? "dark" : "light"); break;
        case "night": NightLight.setEnabled(!NightLight.enabled); break;
        case "tiling": Ui.setTiling(!Ui.tiling); break;
        case "awake": Ui.keepAwake = !Ui.keepAwake; break;
        case "record": Ui.panelOpen = false; Recorder.toggle(); break;
        case "monitor": Ui.monitorOpen = !Ui.monitorOpen; Ui.panelOpen = false; break;
        case "zoom": A11y.toggleZoom(); break;
        case "bar": Ui.barHidden = !Ui.barHidden; break;
        }
    }

    // barra con nombre a la izquierda; value de 0 a 1
    component SliderRow: Row {
        id: sr
        property string label
        property real value: 0
        signal moved(real v)
        width: column.width
        spacing: 14
        Label { text: sr.label; width: Theme.px(70); anchors.verticalCenter: parent.verticalCenter }
        Item {
            width: parent.width - Theme.px(70) - 14
            height: 22
            anchors.verticalCenter: parent.verticalCenter
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 3; color: Theme.line }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * Math.min(1, sr.value); height: 5; radius: 3
                color: Theme.accent
            }
            Rectangle {
                x: (parent.width - width) * Math.min(1, sr.value)
                anchors.verticalCenter: parent.verticalCenter
                width: 16; height: 16; radius: 8
                color: Theme.accent
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                function set(mx) { sr.moved(Math.max(0, Math.min(1, mx / width))); }
                onPressed: mouse => set(mouse.x)
                onPositionChanged: mouse => { if (pressed) set(mouse.x); }
            }
        }
    }
    Component {
        id: volumeRow
        SliderRow { label: "Volumen"; value: panel.sink?.audio?.volume ?? 0
                    onMoved: v => { if (panel.sink?.audio) panel.sink.audio.volume = v; } }
    }
    Component {
        id: micRow
        SliderRow { label: "Micrófono"; value: panel.source?.audio?.volume ?? 0
                    onMoved: v => { if (panel.source?.audio) panel.source.audio.volume = v; } }
    }
    Component {
        id: brightnessRow
        SliderRow { label: "Brillo"; value: Brightness.percent; onMoved: v => Brightness.set(Brightness.max * v) }
    }
    Component {
        id: accentRow
        Row {
            width: column.width
            spacing: 14
            Label { text: "Acento"; width: Theme.px(70); anchors.verticalCenter: parent.verticalCenter }
            Row {
                spacing: 12
                Repeater {
                    model: Theme.accents
                    Rectangle {
                        required property color modelData
                        required property int index
                        width: 22; height: 22; radius: 11
                        color: modelData
                        Rectangle {
                            visible: Theme.accentIndex === parent.index
                            anchors { fill: parent; margins: -4 }
                            radius: width / 2
                            color: "transparent"
                            border { width: 1.5; color: parent.modelData }
                        }
                        MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: Theme.accentIndex = parent.index }
                    }
                }
            }
        }
    }

    component Tile: Rectangle {
        id: tile
        property string title
        property string subtitle: on ? "activado" : "apagado"
        property bool on: false
        property string list: ""              // si tiene lista (wifi, bt), una flecha la despliega
        signal toggled()
        width: (column.width - 8) / 2
        height: 58
        radius: 12
        color: on ? Theme.alpha(Theme.accent, 0.16) : Theme.hover
        border { width: 1; color: on ? Theme.alpha(Theme.accent, 0.4) : "transparent" }
        Column {
            anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: tile.list ? 40 : 10; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text { width: parent.width; elide: Text.ElideRight; text: tile.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
            Text { width: parent.width; elide: Text.ElideRight; text: tile.subtitle; color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tile.toggled() }
        Rectangle {
            visible: tile.list !== ""
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 6 }
            width: 30; radius: 8
            color: chevArea.containsMouse || panel.list === tile.list ? Theme.alpha(Theme.text, 0.10) : "transparent"
            Image {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("icons/chevron.svg")
                sourceSize { width: 32; height: 32 }
                width: 16; height: 16
                rotation: panel.list === tile.list ? 270 : 90
                Behavior on rotation { NumberAnimation { duration: Theme.dur(150) } }
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
            }
            MouseArea { id: chevArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: panel.list = panel.list === tile.list ? "" : tile.list }
        }
    }

    // botón de icono con su nombre debajo (bloquear, suspender, apagar…)
    component PowerButton: Column {
        id: pb
        property string icon
        property string title
        signal clicked()
        width: (column.width - 4 * 6) / 5
        spacing: 6
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 44; height: 44; radius: 22
            color: pbArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.hover
            Image {
                anchors.centerIn: parent
                source: Qt.resolvedUrl("icons/" + pb.icon + ".svg")
                sourceSize { width: 40; height: 40 }
                width: 20; height: 20
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
            }
            MouseArea { id: pbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Ui.panelOpen = false; pb.clicked() } }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: pb.title
            color: Theme.dim
            font { family: Theme.ui; pixelSize: Theme.px(11) }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Theme.surfaceSolid
        border { width: 1; color: Theme.border }

        Column {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 16

            Item {
                width: parent.width; height: 30
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.locale("es_ES").toString(clock.date, "dddd, d 'de' MMMM")
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold }
                }
                // abre Ajustes
                Rectangle {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 30; height: 30; radius: 9
                    color: gearArea.containsMouse ? Theme.hover : "transparent"
                    Image {
                        anchors.centerIn: parent
                        source: Qt.resolvedUrl("icons/gear.svg")
                        sourceSize { width: 36; height: 36 }
                        width: 18; height: 18
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.dim }
                    }
                    MouseArea { id: gearArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Ui.settingsOpen = true; Ui.panelOpen = false; } }
                }
            }

            // casillas: las que se eligen en Ajustes → Panel rápido, en su orden
            Grid {
                columns: 2
                spacing: 8
                Repeater {
                    model: Prefs.quickShown("tiles")
                    Tile {
                        required property string modelData
                        readonly property var info: panel.tile(modelData)
                        visible: info !== null
                        title: info ? info.title : ""
                        subtitle: info && info.subtitle !== undefined ? info.subtitle : (on ? "activado" : "apagado")
                        on: info ? info.on : false
                        list: info && info.list ? info.list : ""
                        onToggled: panel.toggleTile(modelData)
                    }
                }
            }

            // redes wifi
            Column {
                visible: panel.list === "wifi" && Net.wifi !== null && Net.wifiOn
                width: parent.width
                spacing: 4
                Label { text: Net.networks.length ? "Redes wifi" : "Buscando redes…"; bottomPadding: 4 }
                WifiList { width: parent.width; active: panel.visible && panel.list === "wifi" }
            }

            // bluetooth
            Column {
                visible: panel.list === "bt" && Bt.on
                width: parent.width
                spacing: 4
                Label { text: Bt.sorted.length ? "Dispositivos" : "Buscando dispositivos…"; bottomPadding: 4 }
                BtList { width: parent.width; devices: Bt.sorted; limit: 6; active: panel.visible && panel.list === "bt" }
            }

            // notificaciones
            Column {
                width: parent.width
                spacing: 8
                Item {
                    width: parent.width; height: 20
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Notificaciones" }
                    Text {
                        visible: Notifs.list.length > 0
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: "Borrar todo"
                        color: clearArea.containsMouse ? Theme.text : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium }
                        MouseArea { id: clearArea; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notifs.clear() }
                    }
                }
                Text {
                    visible: Notifs.list.length === 0
                    width: parent.width
                    text: Notifs.dnd ? "No molestar está activado" : "Nada nuevo"
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                }
                Flickable {
                    visible: Notifs.list.length > 0
                    width: parent.width
                    height: Math.min(notifCol.implicitHeight, 360)
                    contentHeight: notifCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: notifCol
                        width: parent.width
                        spacing: 6
                        // una app con varias: se ve la última y «+N» despliega el resto
                        Repeater {
                            model: Notifs.groups
                            Column {
                                id: grp
                                required property var modelData
                                readonly property bool many: modelData.items.length > 1
                                readonly property bool open: panel.openGroups.indexOf(modelData.app) >= 0
                                width: notifCol.width
                                spacing: 4
                                Repeater {
                                    model: ScriptModel { values: grp.open ? grp.modelData.items : grp.modelData.items.slice(0, 1) }
                                    NotifCard { required property var modelData; n: modelData; now: clock.date.getTime() }
                                }
                                Item {
                                    visible: grp.many
                                    width: parent.width; height: 24
                                    Text {
                                        anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                                        text: grp.open ? "Mostrar menos" : "+" + (grp.modelData.items.length - 1) + " más de " + grp.modelData.app
                                        color: moreArea.containsMouse ? Theme.text : Theme.dim
                                        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium }
                                        MouseArea {
                                            id: moreArea
                                            anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: panel.openGroups = grp.open ? panel.openGroups.filter(a => a !== grp.modelData.app)
                                                                                   : panel.openGroups.concat([grp.modelData.app])
                                        }
                                    }
                                    Text {
                                        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                        text: "Borrar las " + grp.modelData.items.length
                                        color: grpClear.containsMouse ? Theme.text : Theme.dim
                                        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.Medium }
                                        MouseArea { id: grpClear; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notifs.clearGroup(grp.modelData) }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // barras: volumen, brillo, micrófono y acento, las elegidas y en su orden
            Repeater {
                model: Prefs.quickShown("rows")
                Loader {
                    required property string modelData
                    width: column.width
                    active: modelData === "brightness" ? Brightness.available
                          : modelData === "mic" ? !!panel.source?.audio : true
                    visible: active
                    sourceComponent: modelData === "accent" ? accentRow
                                   : modelData === "brightness" ? brightnessRow
                                   : modelData === "mic" ? micRow : volumeRow
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.line }

            Row {
                spacing: 6
                PowerButton { icon: "lock"; title: "Bloquear"; onClicked: Lock.lock() }
                PowerButton { icon: "moon"; title: "Suspender"; onClicked: Power.suspend() }
                PowerButton { icon: "restart"; title: "Reiniciar"; onClicked: Power.reboot() }
                PowerButton { icon: "power"; title: "Apagar"; onClicked: Power.poweroff() }
                PowerButton { icon: "logout"; title: "Salir"; onClicked: Power.logout() }
            }
        }
    }
}
