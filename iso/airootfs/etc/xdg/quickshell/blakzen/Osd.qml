import Quickshell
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
    function show(i, v, l) {
        icon = i; value = v; label = l; shown = true; hide.restart();
        // lector de pantalla: lo mismo, dicho (el lector ya anuncia él mismo que se activa)
        if (A11y.reader && i !== "accessibility") sayLater.restart();
    }
    readonly property string spoken: (icon === "volume" ? "Volumen " : icon === "sun" ? "Brillo " : "") + label
    Timer { id: sayLater; interval: 120; onTriggered: card.Accessible.announce(osd.spoken) }
    Timer { id: hide; interval: 1400; onTriggered: osd.shown = false }

    function volumeLabel(a) { return a.muted ? "silencio" : Math.round(a.volume * 100) + " %"; }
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
            show("mic", source.audio.muted ? 0 : source.audio.volume, source.audio.muted ? "micrófono apagado" : "micrófono encendido");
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
        case "power": Power.powerKey(); break;
        case "lid-close": Power.lidClosed(); break;
        case "lid-open": Power.dpms(true); break;
        }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: height / 2
        color: Theme.surfaceSolid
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
            anchors { left: ic.right; leftMargin: 14; right: pct.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            height: 6; radius: 3
            color: Theme.line
            Rectangle {
                width: parent.width * Math.min(1, osd.value); height: parent.height; radius: 3
                color: Theme.accent
                Behavior on width { NumberAnimation { duration: Theme.dur(90) } }
            }
        }
        Text {
            id: pct
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            text: osd.label
            elide: Text.ElideRight
            color: Theme.dim
            font { family: Theme.mono; pixelSize: Theme.px(12) }
        }
    }
}
