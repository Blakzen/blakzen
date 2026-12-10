import QtQuick

// Fondo de Orbe: la imagen elegida en Ajustes → Apariencia (Prefs.data.wallpaper) o, con «lienzo» o si
// la imagen no se puede abrir, el dibujo que sigue al acento: casi negro (o gris perla en modo claro),
// dos resplandores y el arco del horizonte.
// Lo usan el fondo del escritorio, el login y la pantalla de bloqueo.
Rectangle {
    id: root
    color: Theme.bg

    readonly property string dir: "/usr/share/backgrounds/orbe/"
    readonly property string choice: Prefs.data.wallpaper || "orbita"
    readonly property string source: choice === "lienzo" ? ""
        : choice.startsWith("/") ? "file://" + choice
        : "file://" + dir + choice + "-" + (Theme.light ? "light" : "dark") + ".jpg"

    // el dibujo solo se pinta si hace falta
    readonly property bool canvasNeeded: source === "" || shown.status === Image.Error

    Connections {
        target: Theme
        function onAccentChanged() { if (root.canvasNeeded) canvas.requestPaint() }
        function onModeChanged() { if (root.canvasNeeded) canvas.requestPaint() }
    }
    onCanvasNeededChanged: if (canvasNeeded) canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        visible: root.canvasNeeded
        onPaint: {
            const c = getContext("2d"), w = width, h = height;
            c.reset();
            c.fillStyle = Theme.bg;
            c.fillRect(0, 0, w, h);

            function glow(cx, cy, rx, ry, color, a) {
                c.save();
                c.translate(cx, cy);
                c.scale(rx, ry);
                const g = c.createRadialGradient(0, 0, 0, 0, 0, 1);
                g.addColorStop(0, Theme.alpha(color, a));
                g.addColorStop(1, Theme.alpha(color, 0));
                c.fillStyle = g;
                c.fillRect(-1, -1, 2, 2);
                c.restore();
            }
            glow(w * 0.62, h * 1.18, w * 0.7, h * 0.6, Theme.accent, Theme.light ? 0.20 : 0.3);
            glow(w * 0.12, -h * 0.05, w * 0.45, h * 0.45, Qt.rgba(0.43, 0.51, 1, 1), Theme.light ? 0.10 : 0.16);

            const r = Math.max(w, h) * 0.85;
            c.beginPath();
            c.arc(w / 2, h * 0.58 + r, r, Math.PI, 2 * Math.PI);
            c.strokeStyle = Theme.alpha(Theme.accent, Theme.light ? 0.45 : 0.55);
            c.lineWidth = 1.5;
            c.stroke();
        }
    }

    // la imagen anterior se queda debajo mientras la nueva aparece encima
    Image {
        id: previous
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize { width: root.width; height: root.height }
    }
    Image {
        id: shown
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize { width: root.width; height: root.height }
        source: root.source
        opacity: 0
        onSourceChanged: opacity = 0
        onStatusChanged: if (status === Image.Ready) fade.restart()
        NumberAnimation on opacity { id: fade; running: false; to: 1; duration: Theme.dur(450); easing.type: Easing.OutCubic
            onFinished: previous.source = shown.source }
    }
}
