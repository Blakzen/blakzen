import QtQuick

// Gráfica del historial de batería (BatteryLog): la carga en las últimas «hours» horas, con el área
// rellena; los ratos enchufado van con una franja suave debajo y los huecos (apagado o suspendido)
// quedan en blanco. Ajustes › Energía y el Monitor la usan igual.
Item {
    id: chart
    property int hours: 24
    implicitHeight: 160

    readonly property int gap: 1200               // sin medidas en más de 20 min: hueco
    readonly property var samples: BatteryLog.samples
    property real now: BatteryLog.nowSecs()
    Timer { interval: 60000; running: chart.visible; repeat: true; onTriggered: chart.now = BatteryLog.nowSecs() }
    onVisibleChanged: if (visible) now = BatteryLog.nowSecs()

    readonly property real from: now - hours * 3600
    readonly property bool empty: !samples.some(s => s.t >= from)

    // rótulos del eje: horas (24 h) o días (una semana)
    readonly property var ticks: {
        const out = [], d = new Date(now * 1000);
        if (hours <= 48) {
            d.setMinutes(0, 0, 0);
            const step = hours <= 24 ? 6 : 12;
            d.setHours(Math.floor(d.getHours() / step) * step);
            for (let t = d.getTime() / 1000; t > from; t -= step * 3600)
                out.push({ t: t, label: new Date(t * 1000).getHours() + ":00" });
        } else {
            d.setHours(0, 0, 0, 0);
            const days = ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"];
            for (let t = d.getTime() / 1000; t > from; t -= 86400)
                out.push({ t: t, label: days[new Date(t * 1000).getDay()] });
        }
        return out;
    }

    Canvas {
        id: canvas
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: axis.top; bottomMargin: 6 }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections { target: chart; function onSamplesChanged() { canvas.requestPaint() } function onNowChanged() { canvas.requestPaint() } function onHoursChanged() { canvas.requestPaint() } }
        Connections { target: Theme; function onAccentChanged() { canvas.requestPaint() } function onModeChanged() { canvas.requestPaint() } function onContrastChanged() { canvas.requestPaint() } }
        onPaint: {
            const c = getContext("2d"), w = width, h = height;
            c.reset();
            const x = t => (t - chart.from) / (chart.now - chart.from) * w;
            const y = p => h - p / 100 * h;
            // rejilla: 25, 50 y 75 %
            c.strokeStyle = Theme.alpha(Theme.text, Theme.contrast ? 0.35 : 0.08); c.lineWidth = 1;
            for (let i = 1; i < 4; i++) {
                const gy = Math.round(h * i / 4) + 0.5;
                c.beginPath(); c.moveTo(0, gy); c.lineTo(w, gy); c.stroke();
            }
            for (const tk of chart.ticks) {
                const gx = Math.round(x(tk.t)) + 0.5;
                c.beginPath(); c.moveTo(gx, 0); c.lineTo(gx, h); c.stroke();
            }
            // tramos seguidos (sin huecos) dentro de la ventana; el primero de fuera, para empezar en el borde
            const accent = Theme.accent;
            const s = chart.samples, runs = [];
            let run = [];
            for (let i = 0; i < s.length; i++) {
                if (s[i].t < chart.from && !(i + 1 < s.length && s[i + 1].t >= chart.from)) continue;
                if (run.length && s[i].t - run[run.length - 1].t > chart.gap) { runs.push(run); run = []; }
                run.push(s[i]);
            }
            if (run.length) {
                // el último tramo llega hasta ahora si la última medida es reciente
                const last = run[run.length - 1];
                if (chart.now - last.t <= chart.gap) run = run.concat([{ t: chart.now, p: Power.hasBattery ? Power.percent : last.p, c: last.c }]);
                runs.push(run);
            }
            for (const r of runs) {
                if (r.length < 2) continue;
                // enchufado: franja bajo la línea
                c.fillStyle = Theme.alpha(accent, 0.4);
                for (let i = 0; i + 1 < r.length; i++)
                    if (r[i].c) c.fillRect(Math.max(0, x(r[i].t)), h - 3, x(r[i + 1].t) - Math.max(0, x(r[i].t)), 3);
                // línea de medida a medida y el área bajo ella
                c.beginPath();
                c.moveTo(Math.max(0, x(r[0].t)), y(r[0].p));
                for (let i = 1; i < r.length; i++) c.lineTo(Math.max(0, x(r[i].t)), y(r[i].p));
                c.strokeStyle = accent; c.lineWidth = 2; c.lineJoin = "round";
                c.stroke();
                c.lineTo(Math.max(0, x(r[r.length - 1].t)), h);
                c.lineTo(Math.max(0, x(r[0].t)), h);
                c.closePath();
                c.fillStyle = Theme.alpha(accent, 0.14);
                c.fill();
            }
        }
    }
    Text {
        visible: chart.empty
        anchors.centerIn: canvas
        text: "Todavía no hay datos de estas horas."
        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
    }
    // eje: rótulos de hora o de día
    Item {
        id: axis
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 16
        Repeater {
            model: chart.ticks
            Text {
                required property var modelData
                x: Math.max(0, Math.min(axis.width - width, (modelData.t - chart.from) / (chart.now - chart.from) * axis.width - width / 2))
                text: modelData.label
                color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(10.5) }
            }
        }
    }
    // 100 % y 0 % a la derecha
    Text { anchors { right: canvas.right; top: canvas.top; rightMargin: 4; topMargin: 2 } text: "100 %"; color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(10) } }
}
