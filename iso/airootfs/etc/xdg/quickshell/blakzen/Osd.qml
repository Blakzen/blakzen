import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Effects

// Teclas especiales (volumen, brillo, música) y el indicador que aparece al usarlas, sobre la barra
// de la pantalla activa. Hyprland las manda con «qs -c blakzen ipc call keys press <tecla>».
PanelWindow {
    id: osd
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: shown || card.opacity > 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "blakzen-osd"
    exclusionMode: ExclusionMode.Ignore
    anchors { bottom: true }
    margins { bottom: Theme.barHeight + Theme.gap * 3 }
    implicitWidth: 300
    implicitHeight: 56
    color: "transparent"
    mask: Region {}           // no tapa los clics

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [osd.sink, osd.source] }

    property bool shown: false
    property string icon: "volume"
    property real value: 0
    property string label: ""
    readonly property bool hasBar: value >= 0   // < 0: aviso sin barra (modo avión, touchpad)
    function show(i, v, l) {
        icon = i; value = v; label = l; shown = true; hide.restart();
        // lector de pantalla: lo mismo, dicho (el lector ya anuncia él mismo que se activa)
        if (A11y.reader && i !== "accessibility") sayLater.restart();
    }
    readonly property string spoken: icon === "volume" ? "Volumen " + label : icon === "sun" ? "Brillo " + label : label
    Timer { id: sayLater; interval: 120; onTriggered: card.Accessible.announce(osd.spoken) }
    Timer { id: hide; interval: 1400; onTriggered: osd.shown = false }

    function volumeLabel(a) { return a.muted ? "Silencio" : Math.round(a.volume * 100) + " %"; }
    function press(key) {
        const a = sink?.audio;
        switch (key) {
        case "volume-up":
        case "volume-down":
            if (!a) return;
            a.muted = false;
            a.volume = Math.max(0, Math.min(1, Math.round(a.volume * 20 + (key === "volume-up" ? 1 : -1)) / 20));
            show("volume", a.volume, volumeLabel(a));
            break;
        case "mute":
            if (!a) return;
            a.muted = !a.muted;
            show(a.muted ? "muted" : "volume", a.muted ? 0 : a.volume, volumeLabel(a));
            break;
        case "mic-mute":
            if (!source?.audio) return;
            source.audio.muted = !source.audio.muted;
            show("mic", source.audio.muted ? 0 : source.audio.volume, source.audio.muted ? "Micrófono apagado" : "Micrófono encendido");
            break;
        case "brightness-up":
        case "brightness-down":
            if (!Brightness.available) return;
            Brightness.step(key === "brightness-up");
            show("sun", Brightness.percent, Math.round(Brightness.percent * 100) + " %");
            break;
        case "play":
        case "next":
        case "previous": {
            const ps = Mpris.players.values;
            const p = ps.find(x => x.isPlaying) ?? ps[0];
            if (!p) return;
            if (key === "play") { if (p.canTogglePlaying) p.togglePlaying(); }
            else if (key === "next") { if (p.canGoNext) p.next(); }
            else if (p.canGoPrevious) p.previous();
            break;
        }
        case "touchpad": toggleTouchpad(); break;
        case "power": Power.powerKey(); break;
        case "lid-close": Power.lidClosed(); break;
        case "lid-open": Power.dpms(true); break;
        }
    }

    // ── touchpad (tecla Fn): se apaga y enciende cada touchpad que vea Hyprland ──
    // La tecla se engancha desde aquí con hyprctl (la configuración de Hyprland es del usuario y las
    // actualizaciones no la tocan). Al reiniciar, el touchpad vuelve a estar encendido.
    property bool touchpadOff: false
    Component.onCompleted: Quickshell.execDetached(["hyprctl", "eval",
        'hl.bind("XF86TouchpadToggle", hl.dsp.exec_cmd("qs -c blakzen ipc call keys press touchpad"), { locked = true })'])
    function toggleTouchpad() { pads.running = true; }
    Process {
        id: pads
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let names = [];
                try { names = JSON.parse(text).mice.map(m => m.name).filter(n => /touchpad|trackpad|synaptics|elan.*-tp|glidepoint/i.test(n)); } catch (e) {}
                if (!names.length) return;
                osd.touchpadOff = !osd.touchpadOff;
                Quickshell.execDetached(["hyprctl", "eval", names.map(n => 'hl.device({ name = "' + n + '", enabled = ' + !osd.touchpadOff + ' })').join("\n")]);
                osd.show(osd.touchpadOff ? "touchpad-off" : "touchpad", -1, osd.touchpadOff ? "Touchpad desactivado" : "Touchpad activado");
            }
        }
    }

    // ── modo avión: la tecla la atiende el kernel (bloquea las radios) y el escritorio no la ve;
    // Net avisa cuando la wifi y el Bluetooth cambian a la vez. Al principio no se avisa.
    property bool netReady: false
    Timer { interval: 6000; running: true; onTriggered: osd.netReady = true }
    Connections {
        target: Net
        function onAirplaneToggled() {
            if (osd.netReady) osd.show(Net.airplane ? "airplane" : "wifi-3", -1, Net.airplane ? "Modo avión activado" : "Modo avión desactivado");
        }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: height / 2
        color: Theme.window        // opaca: se lee igual sobre cualquier fondo
        border { width: 1; color: Theme.border }
        opacity: osd.shown ? 1 : 0
        scale: osd.shown ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.dur(200); easing.type: Easing.OutCubic } }

        Image {
            id: ic
            anchors { left: parent.left; leftMargin: 20; verticalCenter: parent.verticalCenter }
            source: Qt.resolvedUrl("icons/" + osd.icon + ".svg")
            sourceSize { width: 40; height: 40 }
            width: 20; height: 20
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
        }
        Rectangle {
            id: track
            visible: osd.hasBar
            anchors { left: ic.right; leftMargin: 14; right: pct.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            height: 6; radius: 3
            color: Theme.line
            Rectangle {
                width: parent.width * Math.min(1, osd.value); height: parent.height; radius: 3
                color: Theme.accent
                Behavior on width { NumberAnimation { duration: Theme.dur(90) } }
            }
        }
        // la cifra, en Inter con números de ancho fijo (la monoespaciada no hace falta para «40 %»)
        Text {
            id: pct
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            // ancho calculado y no un anclaje que se pone y se quita: al cambiarlo, la cifra se salía de la
            // tarjeta. Tampoco vale track.visible, que es falso mientras la ventana está oculta
            width: osd.hasBar ? Math.max(Theme.px(34), implicitWidth) : parent.width - 20 - ic.width - 14 - 20
            horizontalAlignment: osd.hasBar ? Text.AlignRight : Text.AlignLeft
            text: osd.label
            elide: Text.ElideRight
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(osd.hasBar ? 13 : 14); weight: Font.Medium; features: { "tnum": 1 } }
        }
    }
}
