import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects

// El panel de la barra (red, sonido, batería, fecha y hora). A la izquierda, los avisos y el calendario
// (Agenda); a la derecha, los controles; en pantallas estrechas, una cosa debajo de la otra. Si no cabe, se
// desplaza. Controles: casillas grandes para lo que más se toca, interruptores redondos para el
// resto, barras (volumen, brillo…), lo que suena y un pie con usuario, Ajustes, bloqueo y apagado.
// Qué casillas y barras salen, y en qué orden, se elige en Ajustes → Panel rápido (Prefs.quickShown):
// las cuatro primeras son las grandes.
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
    readonly property real colW: Math.round(352 * Theme.textScale)      // crece con el texto (Accesibilidad)
    readonly property bool wide: (screen?.width ?? 1920) >= colW * 2 + 57 + Theme.gap * 2
    readonly property real roomH: (screen?.height ?? 1080) - Theme.barHeight - Theme.gap * 3 - 28 - 14 * 2 - 1 - 34
    implicitWidth: wide ? colW * 2 + 57 : colW + 28
    implicitHeight: Math.min(columns.implicitHeight, roomH) + 28 + 14 * 2 + 1 + 34
    color: "transparent"

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    // salidas de audio entre las que elegir (la flecha de la barra de volumen)
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && !n.isStream && n.isSink)
    PwObjectTracker { objects: [panel.sink, panel.source] }
    PwObjectTracker { objects: panel.list === "audio" ? panel.sinks : [] }
    // lista desplegada: "wifi", "bt", "audio" o ninguna
    property string list: ""
    onVisibleChanged: if (visible) Brightness.read(); else list = "";

    // lo que suena: el reproductor que está sonando o, si ninguno, el primero
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    // un clic fuera del panel o de la barra lo cierra; con el menú de apagado abierto desde el pie
    // (otra ventana, con su propio foco) el panel se queda
    HyprlandFocusGrab {
        active: panel.visible && !Ui.powerMenuOpen
        windows: [panel, panel.bar]
        onCleared: if (!Ui.powerMenuOpen) Ui.panelOpen = false
    }
    Connections { target: Ui; function onDesktopClicked() { if (!Ui.powerMenuOpen) Ui.panelOpen = false } }

    component Label: Text {
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }
    // icono de trazo de shell/icons, teñido
    component Icon: Image {
        id: icon
        property string name
        property color tint: Theme.text
        property int size: 20
        source: name ? Qt.resolvedUrl("icons/" + name + ".svg") : ""
        sourceSize { width: size * 2; height: size * 2 }
        width: size; height: size
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1; colorizationColor: icon.tint }
    }
    // botón redondo de icono (pie del panel, salida de audio, medios)
    component IconButton: Rectangle {
        id: ib
        property string icon
        property string label                  // nombre accesible
        property int iconSize: 18
        property bool flat: false               // sin fondo hasta pasar el ratón
        property bool held: false               // su menú está abierto
        property color tint: Theme.text
        signal clicked()
        width: 34; height: 34; radius: width / 2
        color: held ? Theme.alpha(Theme.text, 0.20) : ibArea.containsMouse ? Theme.alpha(Theme.text, 0.14)
             : flat ? "transparent" : Theme.tile
        border { width: 1; color: ib.flat ? "transparent" : Theme.tileEdge }
        Icon { anchors.centerIn: parent; name: ib.icon; size: ib.iconSize; tint: ib.tint }
        MouseArea { id: ibArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: ib.clicked()
    }

    // ── casillas: qué muestra y qué hace cada una ─────────────
    // «short» es el nombre bajo el interruptor redondo; «state», lo que dice el lector de pantalla
    function tile(key) {
        switch (key) {
        case "wifi": return { title: Net.wifi ? "Wi-Fi" : "Red", icon: !Net.wifi ? "ethernet" : Net.wifiOn ? "wifi-3" : "wifi-off",
                              subtitle: !Net.wifi ? Net.summary : Net.active ? Net.active.name : Net.wifiOn ? "Sin conectar" : "Apagada",
                              on: Net.wifi ? Net.wifiOn : Net.online, list: Net.wifi ? "wifi" : "" };
        case "bt": return { title: "Bluetooth", icon: "bluetooth", subtitle: Bt.summary, on: Bt.on, list: Bt.available ? "bt" : "" };
        case "dnd": return { title: "No molestar", icon: Notifs.dnd ? "bell-off" : "bell", on: Notifs.dnd };
        case "mute": return { title: "Silencio", icon: "muted", on: panel.sink?.audio?.muted ?? false };
        case "mic": return panel.source?.audio ? { title: "Micrófono", icon: "mic", on: !panel.source.audio.muted } : null;
        case "light": return { title: "Modo oscuro", icon: "contrast", on: !Theme.light,
                               subtitle: Theme.auto ? "Automático" : Theme.light ? "Apagado" : "Encendido" };
        case "night": return { title: "Luz nocturna", icon: "moon", subtitle: NightLight.summary, on: NightLight.enabled };
        case "tiling": return { title: "Ordenar ventanas", short: "Mosaico", icon: "tiling", subtitle: Ui.tiling ? "En mosaico" : "Libres", on: Ui.tiling };
        case "awake": return { title: "No suspender", icon: "eye", subtitle: Ui.keepAwake ? "Pantalla encendida" : "Apagado", on: Ui.keepAwake };
        case "record": return { title: "Grabar pantalla", icon: "record", subtitle: Recorder.recording ? "Grabando · " + Recorder.elapsed : "Área, ventana o pantalla",
                                on: Recorder.recording };
        case "monitor": return { title: "Monitor", icon: "activity", subtitle: "Rendimiento", on: Ui.appShown("monitor") };
        case "zoom": return { title: "Lupa", icon: "zoom", subtitle: A11y.zoomOn ? Math.round(A11y.zoom * 100) + " %" : "Apagada", on: A11y.zoomOn };
        }
        return null;        // «Ocultar la barra» ya solo está en Ajustes › Apariencia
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
        case "record": Ui.panelOpen = false; if (Recorder.recording || Recorder.counting) Recorder.stop(); else Capture.show("grabar"); break;
        case "monitor": Ui.toggleApp("monitor"); Ui.panelOpen = false; break;
        case "zoom": A11y.toggleZoom(); break;
        }
    }
    function cap(s) { return s ? s.charAt(0).toUpperCase() + s.slice(1) : ""; }
    // las casillas elegidas que existen en este equipo: las cuatro primeras, grandes; el resto, redondas
    readonly property var tiles: Prefs.quickShown("tiles").filter(k => panel.tile(k) !== null)
    readonly property var rows: Prefs.quickShown("rows").filter(k => k !== "accent")      // el acento, solo en Ajustes

    // datos comunes de una casilla, grande o redonda
    component TileData: Item {
        id: td
        required property string modelData
        readonly property var info: panel.tile(modelData) ?? ({})
        readonly property bool on: !!info.on
        readonly property string list: info.list || ""
        readonly property string sub: panel.cap(info.subtitle !== undefined ? info.subtitle : (on ? "Encendido" : "Apagado"))
        // sobre el cristal, el encendido va en acento macizo
        readonly property color ink: on ? (Theme.glass ? Theme.onAccent : Theme.accent) : Theme.dim
        readonly property color bg: on ? (Theme.glass ? Theme.accent : Theme.alpha(Theme.accent, 0.16)) : Theme.glass ? Theme.tileOn : Theme.alpha(Theme.text, 0.07)
        function toggle() { panel.toggleTile(modelData); }
        function toggleList() { panel.list = panel.list === list ? "" : list; }
    }

    component Tile: TileData {
        id: tile
        width: (column.width - 8) / 2
        height: 64
        Rectangle {
            anchors.fill: parent
            radius: 14
            color: bodyArea.containsMouse || panel.list !== "" && panel.list === tile.list ? Theme.tileOn : Theme.tile
            border { width: 1; color: Theme.tileEdge }
        }
        // el cuerpo despliega la lista (wifi, bluetooth); sin lista, enciende y apaga como el círculo
        MouseArea {
            id: bodyArea
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: tile.list ? tile.toggleList() : tile.toggle()
        }
        Rectangle {
            id: knob
            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
            width: 38; height: 38; radius: 19
            color: knobArea.containsMouse ? Theme.alpha(tile.on ? Theme.accent : Theme.text, tile.on ? (Theme.glass ? 0.85 : 0.26) : 0.14) : tile.bg
            border { width: 1; color: tile.on ? "transparent" : Theme.tileEdge }
            Icon { anchors.centerIn: parent; name: tile.info.icon || ""; tint: tile.ink }
            MouseArea { id: knobArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tile.toggle() }
            Accessible.role: Accessible.Button
            Accessible.name: (tile.info.title || "") + ": " + tile.sub
            Accessible.onPressAction: tile.toggle()
        }
        Column {
            anchors { left: knob.right; leftMargin: 10; right: parent.right; rightMargin: tile.list ? 30 : 10; verticalCenter: parent.verticalCenter }
            spacing: 1
            Text { width: parent.width; elide: Text.ElideRight; text: tile.info.title || ""; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
            Text { width: parent.width; elide: Text.ElideRight; text: tile.sub; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
        }
        Icon {
            visible: tile.list !== ""
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            name: "chevron"; size: 16; tint: Theme.dim
            rotation: panel.list === tile.list ? 90 : 0
            Behavior on rotation { NumberAnimation { duration: Theme.dur(150) } }
        }
    }

    component RoundToggle: TileData {
        id: rt
        width: (column.width - 4 * 8) / 5
        height: 44 + 6 + name.height
        Rectangle {
            id: circle
            anchors.horizontalCenter: parent.horizontalCenter
            width: 44; height: 44; radius: 22
            color: rtArea.containsMouse ? Theme.alpha(rt.on ? Theme.accent : Theme.text, rt.on ? (Theme.glass ? 0.85 : 0.26) : 0.14) : rt.bg
            border { width: 1; color: rt.on ? "transparent" : Theme.tileEdge }
            Icon { anchors.centerIn: parent; name: rt.info.icon || ""; tint: rt.ink }
        }
        Text {
            id: name
            anchors { top: circle.bottom; topMargin: 6 }
            width: parent.width; height: Theme.px(30)
            text: rt.info.short || rt.info.title || ""
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
            lineHeightMode: Text.FixedHeight; lineHeight: Theme.px(15)
            color: Theme.dim
            font { family: Theme.ui; pixelSize: Theme.px(11.5) }
        }
        MouseArea { id: rtArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: rt.toggle() }
        // wifi o bluetooth fuera de las cuatro grandes: una flecha en la esquina despliega su lista
        Rectangle {
            visible: rt.list !== ""
            anchors { right: circle.right; rightMargin: -6; bottom: circle.bottom; bottomMargin: -4 }
            width: 20; height: 20; radius: 10
            color: moreArea.containsMouse || panel.list === rt.list ? Theme.alpha(Theme.text, 0.30) : Theme.alpha(Theme.text, 0.16)
            Icon { anchors.centerIn: parent; name: "chevron"; size: 12; rotation: panel.list === rt.list ? 270 : 90 }
            MouseArea { id: moreArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: rt.toggleList() }
        }
        Accessible.role: Accessible.Button
        Accessible.name: (rt.info.title || "") + ": " + rt.sub
        Accessible.onPressAction: rt.toggle()
    }

    // barra con icono a la izquierda y cifra a la derecha; value de 0 a 1
    component SliderRow: Item {
        id: sr
        property string icon
        property string label                   // nombre accesible de la barra
        property string iconLabel: ""           // si el icono es un botón (silenciar), qué hace
        property real value: 0
        property bool more: false               // flecha al final (salidas de audio)
        signal moved(real v)
        signal iconClicked()
        signal moreClicked()
        width: column.width
        height: 40
        Rectangle {
            id: srIcon
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: 32; height: 32; radius: 10
            color: sr.iconLabel && srIconArea.containsMouse ? Theme.hover : "transparent"
            Icon { anchors.centerIn: parent; name: sr.icon }
            MouseArea { id: srIconArea; anchors.fill: parent; enabled: sr.iconLabel !== ""; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sr.iconClicked() }
            Accessible.role: sr.iconLabel ? Accessible.Button : Accessible.Graphic
            Accessible.name: sr.iconLabel || sr.label
            Accessible.onPressAction: sr.iconClicked()
        }
        Item {
            anchors { left: srIcon.right; leftMargin: 12; right: pct.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            height: 22
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.line }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * Math.min(1, sr.value); height: 6; radius: 3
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
                onWheel: wheel => sr.moved(Math.max(0, Math.min(1, sr.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
            }
            Accessible.role: Accessible.Slider
            Accessible.name: sr.label + ": " + pct.text
        }
        Text {
            id: pct
            anchors { right: end.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            width: Theme.px(36)
            horizontalAlignment: Text.AlignRight
            text: Math.round(Math.min(1, sr.value) * 100) + " %"
            color: Theme.dim
            font { family: Theme.ui; pixelSize: Theme.px(12); features: { "tnum": 1 } }
        }
        Item {
            id: end
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: 28; height: 28
            IconButton {
                visible: sr.more
                anchors.fill: parent
                radius: 9
                icon: "chevron"; iconSize: 15; tint: Theme.dim
                held: panel.list === "audio"
                rotation: panel.list === "audio" ? 90 : 0
                label: "Elegir salida de audio: " + panel.nodeName(panel.sink)
                onClicked: sr.moreClicked()
            }
        }
    }
    function nodeName(n) { return n ? (n.description || n.nickname || n.name || "") : ""; }
    Component {
        id: volumeRow
        Column {
            width: column.width
            spacing: 4
            SliderRow {
                readonly property bool muted: panel.sink?.audio?.muted ?? false
                icon: muted ? "muted" : "volume"
                label: "Volumen"; iconLabel: muted ? "Quitar el silencio" : "Silenciar"
                value: muted ? 0 : panel.sink?.audio?.volume ?? 0
                more: panel.sinks.length > 1
                onIconClicked: if (panel.sink?.audio) panel.sink.audio.muted = !panel.sink.audio.muted
                onMoved: v => { if (panel.sink?.audio) { panel.sink.audio.muted = false; panel.sink.audio.volume = v; } }
                onMoreClicked: panel.list = panel.list === "audio" ? "" : "audio"
            }
            // salidas de audio: la elegida va teñida
            Column {
                visible: panel.list === "audio"
                width: parent.width
                spacing: 2
                bottomPadding: 6
                Label { text: "Salida de audio"; leftPadding: 4; bottomPadding: 6 }
                Repeater {
                    model: panel.list === "audio" ? panel.sinks : []
                    Rectangle {
                        id: out
                        required property var modelData
                        readonly property bool current: modelData === panel.sink
                        width: parent.width; height: 36; radius: 9
                        color: current ? Theme.alpha(Theme.accent, 0.13) : outArea.containsMouse ? Theme.hover : "transparent"
                        Icon { id: outIcon; anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } name: "speaker"; size: 18; tint: out.current ? Theme.accent : Theme.dim }
                        Text {
                            anchors { left: outIcon.right; leftMargin: 10; right: outCheck.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: panel.nodeName(out.modelData)
                            elide: Text.ElideRight
                            color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(13); weight: out.current ? Font.DemiBold : Font.Normal }
                        }
                        Icon { id: outCheck; visible: out.current; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } name: "check"; size: 16; tint: Theme.accent }
                        MouseArea { id: outArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSink = out.modelData }
                        Accessible.role: Accessible.Button
                        Accessible.name: panel.nodeName(modelData) + (current ? ", elegida" : "")
                        Accessible.onPressAction: Pipewire.preferredDefaultAudioSink = modelData
                    }
                }
            }
        }
    }
    Component {
        id: micRow
        SliderRow {
            readonly property bool muted: panel.source?.audio?.muted ?? false
            icon: "mic"; label: "Micrófono"; iconLabel: muted ? "Encender el micrófono" : "Apagar el micrófono"
            opacity: muted ? 0.5 : 1
            value: panel.source?.audio?.volume ?? 0
            onIconClicked: if (panel.source?.audio) panel.source.audio.muted = !panel.source.audio.muted
            onMoved: v => { if (panel.source?.audio) panel.source.audio.volume = v; }
        }
    }
    Component {
        id: brightnessRow
        SliderRow { icon: "sun"; label: "Brillo"; value: Brightness.percent; onMoved: v => Brightness.set(Brightness.max * v) }
    }

    Glass {
        anchors.fill: parent
        radius: 18

        Flickable {
            id: scroll
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: footLine.top; margins: 14 }
            contentHeight: columns.implicitHeight
            clip: true
            interactive: contentHeight > height + 1
            boundsBehavior: Flickable.StopAtBounds
            Grid {
                id: columns
                columns: panel.wide ? 2 : 1
                columnSpacing: 29; rowSpacing: 18

                Agenda {
                    id: agendaView
                    width: panel.colW
                    shown: panel.visible
                    // lo que deja libre el calendario
                    maxList: Math.max(120, Math.min(360, panel.roomH - 360 * Theme.textScale))
                    Rectangle {
                        visible: panel.wide
                        x: parent.width + 14; width: 1; height: Math.max(parent.height, column.implicitHeight)
                        color: Theme.line
                    }
                }

                // controles
                Column {
                    id: column
                    width: panel.colW
                    spacing: 14

                    // las cuatro casillas grandes
                    Grid {
                        visible: panel.tiles.length > 0
                        columns: 2
                        spacing: 8
                        Repeater { model: panel.tiles.slice(0, 4); Tile {} }
                    }

                    // el resto, interruptores redondos
                    Grid {
                        visible: panel.tiles.length > 4
                        columns: 5
                        columnSpacing: 8; rowSpacing: 8
                        Repeater { model: panel.tiles.slice(4); RoundToggle {} }
                    }

                    // redes wifi
                    Column {
                        visible: panel.list === "wifi" && Net.wifi !== null && Net.wifiOn
                        width: parent.width
                        spacing: 4
                        Label { text: Net.networks.length ? "Redes wifi" : "Buscando redes…"; leftPadding: 4; bottomPadding: 4 }
                        WifiList { width: parent.width; active: panel.visible && panel.list === "wifi" }
                    }
                    Label {
                        visible: panel.list === "wifi" && Net.wifi !== null && !Net.wifiOn
                        leftPadding: 4
                        text: "La wifi está apagada"
                    }

                    // bluetooth
                    Column {
                        visible: panel.list === "bt" && Bt.on
                        width: parent.width
                        spacing: 4
                        Label { text: Bt.sorted.length ? "Dispositivos" : "Buscando dispositivos…"; leftPadding: 4; bottomPadding: 4 }
                        BtList { width: parent.width; devices: Bt.sorted; limit: 6; active: panel.visible && panel.list === "bt" }
                    }
                    Label {
                        visible: panel.list === "bt" && !Bt.on
                        leftPadding: 4
                        text: "El Bluetooth está apagado"
                    }

                    // barras: volumen, brillo y micrófono, las elegidas y en su orden
                    Column {
                        visible: panel.rows.length > 0
                        width: parent.width
                        spacing: 4
                        Repeater {
                            model: panel.rows
                            Loader {
                                required property string modelData
                                width: column.width
                                active: modelData === "brightness" ? Brightness.available
                                      : modelData === "mic" ? !!panel.source?.audio : true
                                visible: active
                                sourceComponent: modelData === "brightness" ? brightnessRow
                                               : modelData === "mic" ? micRow : volumeRow
                            }
                        }
                    }

                    // lo que suena
                    Rectangle {
                        id: media
                        readonly property var p: panel.player
                        visible: p !== null && (p.trackTitle || p.identity || "") !== ""
                        width: parent.width; height: 64; radius: 14
                        color: Theme.alpha(Theme.text, 0.05)
                        Rectangle {
                            id: cover
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            width: 44; height: 44; radius: 9
                            color: Theme.alpha(Theme.text, 0.10)
                            Icon { anchors.centerIn: parent; visible: !art.visible; name: "music"; tint: Theme.dim }
                            Image {
                                id: art
                                anchors.fill: parent
                                source: media.p?.trackArtUrl ?? ""
                                sourceSize { width: 88; height: 88 }
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: source != "" && status === Image.Ready
                                layer.enabled: true
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: artMask }
                            }
                            Rectangle { id: artMask; anchors.fill: parent; radius: 9; visible: false; layer.enabled: true }
                        }
                        Column {
                            anchors { left: cover.right; leftMargin: 12; right: mediaButtons.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 1
                            Text {
                                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: media.p?.trackTitle || media.p?.identity || ""
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold }
                            }
                            Text {
                                width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: media.p ? [media.p.trackArtist, media.p.trackTitle ? media.p.identity : ""].filter(s => s).join(" · ") : ""
                                visible: text !== ""
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(12) }
                            }
                        }
                        Row {
                            id: mediaButtons
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 30; height: 30; radius: 9; flat: true; iconSize: 16
                                icon: "media-previous"; label: "Anterior"
                                enabled: media.p?.canGoPrevious ?? false; opacity: enabled ? 1 : 0.35
                                onClicked: media.p.previous()
                            }
                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconSize: 16
                                color: Theme.alpha(Theme.text, 0.10)
                                icon: media.p?.isPlaying ? "media-pause" : "media-play"; label: media.p?.isPlaying ? "Pausa" : "Reproducir"
                                enabled: media.p?.canTogglePlaying ?? false; opacity: enabled ? 1 : 0.35
                                onClicked: media.p.togglePlaying()
                            }
                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 30; height: 30; radius: 9; flat: true; iconSize: 16
                                icon: "media-next"; label: "Siguiente"
                                enabled: media.p?.canGoNext ?? false; opacity: enabled ? 1 : 0.35
                                onClicked: media.p.next()
                            }
                        }
                    }

                }
            }
        }

        Rectangle {
            id: footLine
            anchors { left: parent.left; right: parent.right; bottom: foot.top; leftMargin: 14; rightMargin: 14; bottomMargin: 14 }
            height: 1; color: Theme.line
        }

        // pie: usuario, Ajustes, bloqueo y apagado
        Item {
            id: foot
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            height: 34
            Rectangle {
                id: avatar
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                width: 30; height: 30; radius: 15
                color: Theme.alpha(Theme.accent, 0.16)
                Text { anchors.centerIn: parent; text: Lock.userName.charAt(0).toUpperCase(); color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Bold } }
            }
            Text {
                anchors { left: avatar.right; leftMargin: 8; right: footButtons.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: Lock.userName
                elide: Text.ElideRight
                color: Theme.text
                font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium }
            }
            Row {
                id: footButtons
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8
                IconButton { icon: "gear"; label: "Ajustes"; onClicked: { Ui.settingsOpen = true; Ui.panelOpen = false; } }
                IconButton { icon: "lock"; label: "Bloquear"; onClicked: { Ui.panelOpen = false; Lock.lock(); } }
                // el menú de apagado sale como lista junto a este botón; el panel se queda abierto
                IconButton {
                    icon: "power"
                    held: Ui.powerMenuOpen && Ui.powerMenuFromPanel
                    label: "Apagar, reiniciar o suspender" + (held ? ": menú abierto" : "")
                    onClicked: {
                        if (held) { Ui.powerMenuOpen = false; return; }
                        Ui.powerMenuFromPanel = true; Ui.powerMenuOpen = true;
                    }
                }
            }
        }
    }
}
