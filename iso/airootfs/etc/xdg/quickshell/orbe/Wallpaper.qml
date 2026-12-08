import Quickshell
import Quickshell.Wayland
import QtQuick

// Fondo: casi negro (o gris perla en modo claro), dos resplandores suaves y un arco de horizonte.
PanelWindow {
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "orbe-wallpaper"
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Theme.bg

    Connections {
        target: Theme
        function onAccentChanged() { canvas.requestPaint() }
        function onModeChanged() { canvas.requestPaint() }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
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
}
