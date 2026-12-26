import QtQuick

// El logo de TailRemote (una pantalla con el puntero encima) dibujado de un solo tono, para teñirlo
// con el tema como los demás iconos de la barra. Compartiendo, la pantalla se rellena un poco.
Item {
    id: logo
    property int size: 18
    property bool on: false
    property color tint: Theme.text
    width: size; height: size
    onTintChanged: cv.requestPaint()
    onOnChanged: cv.requestPaint()
    Canvas {
        id: cv
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d"), s = width / 24;
            ctx.reset();
            ctx.scale(s, s);
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            ctx.strokeStyle = logo.tint;
            ctx.fillStyle = logo.tint;
            // la pantalla, abierta abajo a la derecha donde entra el puntero
            ctx.lineWidth = 2;
            ctx.beginPath();
            ctx.moveTo(12.5, 16.5);
            ctx.lineTo(5, 16.5);
            ctx.arcTo(2.5, 16.5, 2.5, 14, 2.5);
            ctx.lineTo(2.5, 6);
            ctx.arcTo(2.5, 3.5, 5, 3.5, 2.5);
            ctx.lineTo(19, 3.5);
            ctx.arcTo(21.5, 3.5, 21.5, 6, 2.5);
            ctx.lineTo(21.5, 11.5);
            ctx.stroke();
            if (logo.on) {
                ctx.globalAlpha = 0.28;
                ctx.fillRect(4.5, 5.5, 15, 9);
                ctx.globalAlpha = 1;
            }
            // el pie
            ctx.beginPath();
            ctx.moveTo(8, 20.5);
            ctx.lineTo(12, 20.5);
            ctx.stroke();
            // el puntero
            ctx.beginPath();
            ctx.moveTo(14.2, 12.2);
            ctx.lineTo(22.3, 15.1);
            ctx.lineTo(19.2, 16.4);
            ctx.lineTo(22.6, 19.8);
            ctx.lineTo(21, 21.4);
            ctx.lineTo(17.6, 18);
            ctx.lineTo(16.6, 21.2);
            ctx.closePath();
            ctx.fill();
        }
    }
}
