import Quickshell
import Quickshell.Io
import QtQuick

// Monitor del sistema: rendimiento (CPU, memoria, disco, red, batería) y procesos.
// Los datos vienen de orbe-stats, que solo corre mientras la ventana está abierta.
FloatingWindow {
    id: win
    title: "Monitor del sistema"
    visible: Ui.monitorOpen
    implicitWidth: 1040
    implicitHeight: 680
    // por debajo de esto la barra lateral no deja sitio al contenido
    minimumSize: Qt.size(700, 460)
    color: Theme.window
    onVisibleChanged: if (!visible) Ui.monitorOpen = false

    // ── datos ────────────────────────────────────────────────
    readonly property int capacity: 60
    property var s: null
    property int rev: 0
    property var hist: ({ cpu: [], mem: [], rx: [], tx: [], rd: [], wr: [], cores: [] })
    property alias section: sectionProxy.value
    property alias tab: tabProxy.value
    QtObject { id: sectionProxy; property string value: Ui.monitorSection; onValueChanged: Ui.monitorSection = value }
    QtObject { id: tabProxy; property string value: Ui.monitorTab; onValueChanged: Ui.monitorTab = value }

    function push(arr, v) { arr.push(v); if (arr.length > capacity) arr.shift(); }

    function update(d) {
        const h = hist;
        push(h.cpu, d.cpu);
        push(h.mem, d.mem.total ? (d.mem.total - d.mem.available) * 100 / d.mem.total : 0);
        push(h.rx, d.net.rx); push(h.tx, d.net.tx);
        push(h.rd, d.disk.read); push(h.wr, d.disk.write);
        while (h.cores.length < d.cores.length) h.cores.push([]);
        d.cores.forEach((v, i) => push(h.cores[i], v));
        s = d;
        rev++;
    }

    function reset() { hist = { cpu: [], mem: [], rx: [], tx: [], rd: [], wr: [], cores: [] }; s = null; rev = 0; }

    Process {
        running: win.visible
        command: ["orbe-stats", "1"]
        onRunningChanged: if (!running) win.reset()
        stdout: SplitParser {
            onRead: line => { try { win.update(JSON.parse(line)); } catch (e) { console.warn("orbe-stats:", e); } }
        }
    }

    // ── formato ──────────────────────────────────────────────
    readonly property var es: Qt.locale("es_ES")
    function fmt(x, d) { return Number(x).toLocaleString(es, 'f', d); }
    // Tasas y discos en base 1000; memoria en base 1024, como la cuentan Windows y macOS.
    function bytes(b, base) {
        base = base || 1000;
        const u = ["B", "kB", "MB", "GB", "TB"];
        let i = 0; b = Math.max(0, b || 0);
        while (b >= base && i < u.length - 1) { b /= base; i++; }
        return { n: fmt(b, b >= 100 || i === 0 ? 0 : 1), u: u[i] };
    }
    function bytesStr(b, base) { const x = bytes(b, base); return x.n + " " + x.u; }
    function memStr(b) { return bytesStr(b, 1024); }
    function rateStr(b) { const x = bytes(b); return x.n + " " + x.u + "/s"; }
    function duration(sec) {
        sec = Math.floor(sec || 0);
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        if (d > 0) return d + " d " + h + " h";
        if (h > 0) return h + " h " + m + " min";
        return m + " min";
    }
    readonly property real memUsed: s ? (s.mem.total - s.mem.available) * 1024 : 0
    readonly property real memTotal: s ? s.mem.total * 1024 : 0

    // ── piezas ───────────────────────────────────────────────
    component Label: Text {
        color: Theme.dim
        font { family: Theme.mono; pixelSize: Theme.px(11); weight: Font.Medium; letterSpacing: 1.3; capitalization: Font.AllUppercase }
    }

    // Gráfica: una o varias series, con relleno degradado en la primera.
    component Graph: Canvas {
        id: g
        property var series: []          // [{ values, color }]
        property real max: 0             // 0 = automático
        property real floor: 1
        property bool grid: true
        property bool fill: true
        property real lineWidth: 2
        readonly property int r: win.rev
        onRChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections { target: Theme; function onAccentChanged() { g.requestPaint() } function onModeChanged() { g.requestPaint() } }
        onPaint: {
            const c = getContext("2d"), w = width, h = height;
            c.reset();
            let top = max;
            if (top <= 0) {
                top = floor;
                series.forEach(sr => sr.values.forEach(v => { if (v > top) top = v; }));
                top *= 1.15;
            }
            if (grid) {
                c.strokeStyle = Theme.line; c.lineWidth = 1;
                for (let i = 1; i < 4; i++) {
                    const y = Math.round(h * i / 4) + 0.5;
                    c.beginPath(); c.moveTo(0, y); c.lineTo(w, y); c.stroke();
                }
            }
            const step = w / (win.capacity - 1);
            series.forEach((sr, k) => {
                const v = sr.values, n = v.length;
                if (n < 2) return;
                const x0 = w - (n - 1) * step;
                c.beginPath();
                for (let i = 0; i < n; i++) {
                    const x = x0 + i * step, y = h - Math.min(1, v[i] / top) * (h - 2) - 1;
                    if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
                }
                if (fill && k === 0) {
                    c.save();
                    c.lineTo(w, h); c.lineTo(x0, h); c.closePath();
                    const gr = c.createLinearGradient(0, 0, 0, h);
                    gr.addColorStop(0, Theme.alpha(sr.color, 0.28));
                    gr.addColorStop(1, Theme.alpha(sr.color, 0.0));
                    c.fillStyle = gr; c.fill();
                    c.restore();
                    c.beginPath();
                    for (let i = 0; i < n; i++) {
                        const x = x0 + i * step, y = h - Math.min(1, v[i] / top) * (h - 2) - 1;
                        if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
                    }
                }
                c.strokeStyle = sr.color; c.lineWidth = lineWidth; c.lineJoin = "round";
                c.stroke();
            });
        }
    }

    // Cifra grande con unidad, como en el mock.
    component Big: Row {
        property string value
        property string unit
        property int size: 40
        spacing: 4
        Text {
            text: parent.value; color: Theme.text
            font { family: Theme.ui; pixelSize: parent.size; weight: Font.DemiBold; letterSpacing: -parent.size * 0.03; features: { "tnum": 1 } }
        }
        Text {
            text: parent.unit; color: Theme.dim
            anchors.baseline: parent.children[0].baseline
            font { family: Theme.ui; pixelSize: Math.round(parent.size * 0.38); weight: Font.Medium }
        }
    }

    component Stat: Column {
        property string label
        property string value
        property color dot: "transparent"
        spacing: 4
        Row {
            spacing: 6
            Rectangle { visible: parent.parent.dot.a > 0; width: 8; height: 8; radius: 4; color: parent.parent.dot; anchors.verticalCenter: parent.verticalCenter }
            Label { text: parent.parent.label }
        }
        Text {
            text: parent.value; color: Theme.text
            elide: Text.ElideRight; width: parent.width
            font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.DemiBold; features: { "tnum": 1 } }
        }
    }

    // Elemento de la lista lateral: nombre, cifra y mini gráfica.
    component Resource: Rectangle {
        id: res
        property string key
        property string label
        property string value
        property string sub
        property var values: []
        property real max: 0
        readonly property bool selected: win.section === key
        width: parent.width
        height: 74
        radius: 12
        color: selected ? Theme.alpha(Theme.accent, Theme.light ? 0.12 : 0.10) : area.containsMouse ? Theme.hover : "transparent"
        Rectangle {
            visible: res.selected
            width: 3; height: 28; radius: 2
            anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
            color: Theme.accent
        }
        Column {
            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
            spacing: 3
            Label { text: res.label; color: res.selected ? Theme.accent : Theme.dim }
            Text { text: res.value; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.DemiBold; features: { "tnum": 1 } } }
            Text { text: res.sub; color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) } }
        }
        Graph {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            width: 84; height: 34
            grid: false; lineWidth: 1.5
            max: res.max
            series: [{ values: res.values, color: Theme.accent }]
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.section = res.key; win.tab = "perf"; } }
    }

    // Cabecera de columna de la tabla de procesos (clic para ordenar).
    component Head: Item {
        id: hd
        property string text
        property string key
        property bool alignRight: true
        height: parent.height
        Label {
            anchors { verticalCenter: parent.verticalCenter; left: hd.alignRight ? undefined : parent.left; right: hd.alignRight ? parent.right : undefined; leftMargin: 12; rightMargin: 12 }
            text: hd.text + (procView.sortKey === hd.key ? (procView.desc ? "  ↓" : "  ↑") : "")
            color: procView.sortKey === hd.key ? Theme.text : Theme.dim
        }
        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (procView.sortKey === hd.key) procView.desc = !procView.desc;
                else { procView.sortKey = hd.key; procView.desc = hd.key !== "name"; }
            }
        }
    }

    component Pill: Rectangle {
        id: pill
        property string text
        property bool on
        signal clicked()
        width: label.implicitWidth + 28; height: 32; radius: 10
        color: on ? Theme.alpha(Theme.text, Theme.light ? 0.09 : 0.11) : pillArea.containsMouse ? Theme.hover : "transparent"
        Text { id: label; anchors.centerIn: parent; text: pill.text; color: pill.on ? Theme.text : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
        MouseArea { id: pillArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
    }

    // ── ventana ──────────────────────────────────────────────
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.monitorOpen = false

        // marco (debajo de todo: la cabecera es la barra de la ventana y se arrastra por los huecos)
        WinChrome {
            id: chrome
            window: win
            strip: 60
            onCloseRequested: Ui.monitorOpen = false
        }

        // cabecera
        Item {
            id: header
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 60
            Row {
                anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter }
                spacing: 18
                Text { text: "Monitor"; color: Theme.text; anchors.verticalCenter: parent.verticalCenter; font { family: Theme.ui; pixelSize: Theme.px(18); weight: Font.Bold } }
                Row {
                    spacing: 4
                    anchors.verticalCenter: parent.verticalCenter
                    Pill { text: "Rendimiento"; on: win.tab === "perf"; onClicked: win.tab = "perf" }
                    Pill { text: "Procesos"; on: win.tab === "procs"; onClicked: win.tab = "procs" }
                }
            }
            Row {
                anchors { right: parent.right; rightMargin: 84; verticalCenter: parent.verticalCenter }
                spacing: 16
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.s ? win.s.host + " · encendido " + win.duration(win.s.uptime) : "midiendo…"
                    color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(12) }
                }
            }
        }

        // ── Rendimiento ──────────────────────────────────────
        Item {
            visible: win.tab === "perf"
            anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom }

            // panel redondeado como la barra lateral de Ajustes
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; leftMargin: 8; bottomMargin: 8 }
                width: side.width + 8
                radius: 10
                color: Theme.sidebar
                border { width: 1; color: Theme.sidebarEdge }
            }

            Column {
                id: side
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 12 }
                width: win.width < 1000 ? 220 : 270
                spacing: 4
                Resource {
                    key: "cpu"; label: "CPU"
                    value: win.s ? win.fmt(win.s.cpu, 0) + " %" : "—"
                    sub: win.s ? win.fmt(win.s.mhz / 1000, 2) + " GHz" : ""
                    values: win.hist.cpu; max: 100
                }
                Resource {
                    key: "mem"; label: "Memoria"
                    value: win.s ? win.memStr(win.memUsed) + " / " + win.memStr(win.memTotal) : "—"
                    sub: win.s ? win.fmt(win.memUsed * 100 / win.memTotal, 0) + " % en uso" : ""
                    values: win.hist.mem; max: 100
                }
                Resource {
                    key: "disk"; label: "Disco"
                    value: win.s ? win.rateStr(win.s.disk.read + win.s.disk.write) : "—"
                    sub: win.s ? (win.s.disk.devices || "sistema en vivo") : ""
                    values: win.hist.rd
                }
                Resource {
                    key: "net"; label: "Red"
                    value: win.s ? "↓ " + win.rateStr(win.s.net.rx) : "—"
                    sub: win.s ? "↑ " + win.rateStr(win.s.net.tx) : ""
                    values: win.hist.rx
                }
                Resource {
                    visible: !!(win.s && win.s.battery)
                    key: "bat"; label: "Batería"
                    value: win.s && win.s.battery ? win.s.battery.capacity + " %" : ""
                    sub: win.s && win.s.battery ? win.s.battery.status : ""
                    values: []
                }
            }

            Item { id: divider; anchors { left: side.right; leftMargin: 4; top: parent.top; bottom: parent.bottom } width: 1 }

            // detalle del recurso elegido
            Item {
                id: detail
                anchors { left: divider.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 26 }

                // cabecera del detalle
                Column {
                    id: dhead
                    anchors { left: parent.left; top: parent.top }
                    spacing: 2
                    Label {
                        text: ({ cpu: "CPU", mem: "Memoria", disk: "Disco", net: "Red", bat: "Batería" })[win.section]
                    }
                    Big {
                        value: !win.s ? "—" :
                            win.section === "cpu" ? win.fmt(win.s.cpu, 0) :
                            win.section === "mem" ? win.bytes(win.memUsed, 1024).n :
                            win.section === "disk" ? win.bytes(win.s.disk.read + win.s.disk.write).n :
                            win.section === "net" ? win.bytes(win.s.net.rx).n :
                            (win.s.battery ? String(win.s.battery.capacity) : "—")
                        unit: !win.s ? "" :
                            win.section === "cpu" ? "%" :
                            win.section === "mem" ? win.bytes(win.memUsed, 1024).u + " de " + win.memStr(win.memTotal) :
                            win.section === "disk" ? win.bytes(win.s.disk.read + win.s.disk.write).u + "/s" :
                            win.section === "net" ? win.bytes(win.s.net.rx).u + "/s de bajada" : "%"
                    }
                }
                Column {
                    anchors { right: parent.right; top: parent.top; topMargin: 4; left: dhead.right; leftMargin: 24 }
                    spacing: 4
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                        text: !win.s ? "" :
                            win.section === "cpu" ? win.s.model :
                            win.section === "mem" ? "Memoria del sistema" :
                            win.section === "disk" ? (win.s.disk.devices ? "Discos: " + win.s.disk.devices : "Sin disco: sistema en vivo") :
                            win.section === "net" ? (win.s.net.ifaces || "Sin conexión") : "Batería"
                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                    }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                        text: !win.s ? "" :
                            win.section === "cpu" ? win.s.cores.length + " núcleos · Linux " + win.s.kernel :
                            win.section === "mem" ? win.fmt(win.memUsed * 100 / win.memTotal, 0) + " % en uso" :
                            win.section === "net" ? (win.s.net.ip ? "IP " + win.s.net.ip : "") : ""
                        color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(12) }
                    }
                }

                // gráfica grande
                Rectangle {
                    id: graphBox
                    anchors { left: parent.left; right: parent.right; top: dhead.bottom; topMargin: 18 }
                    height: Math.max(150, detail.height - dhead.height - 18 - stats.height - 26)
                    radius: 14
                    color: Theme.alpha(Theme.text, Theme.light ? 0.025 : 0.03)
                    border { width: 1; color: Theme.line }
                    Graph {
                        anchors { fill: parent; margins: 1 }
                        max: win.section === "cpu" || win.section === "mem" ? 100 : 0
                        floor: 1024 * 16
                        series: win.section === "cpu" ? [{ values: win.hist.cpu, color: Theme.accent }] :
                                win.section === "mem" ? [{ values: win.hist.mem, color: Theme.accent }] :
                                win.section === "disk" ? [{ values: win.hist.rd, color: Theme.accent }, { values: win.hist.wr, color: Theme.second }] :
                                win.section === "net" ? [{ values: win.hist.rx, color: Theme.accent }, { values: win.hist.tx, color: Theme.second }] : []
                    }
                    Label {
                        anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
                        text: "60 segundos"; font.pixelSize: Theme.px(10); opacity: 0.8
                    }
                    Label {
                        anchors { right: parent.right; top: parent.top; margins: 10 }
                        visible: win.section === "cpu" || win.section === "mem"
                        text: "100 %"; font.pixelSize: Theme.px(10); opacity: 0.8
                    }
                }

                // cifras bajo la gráfica
                Column {
                    id: stats
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    spacing: 18
                    // en media pantalla las cifras van en dos columnas
                    readonly property int cols: width < 600 ? 2 : 4

                    // CPU
                    Grid {
                        visible: win.section === "cpu"
                        width: parent.width; columns: stats.cols; rowSpacing: 16; columnSpacing: 16
                        readonly property real cw: (width - (stats.cols - 1) * 16) / stats.cols
                        Stat { width: parent.cw; label: "Uso"; value: win.s ? win.fmt(win.s.cpu, 1) + " %" : "—" }
                        Stat { width: parent.cw; label: "Velocidad"; value: win.s ? win.fmt(win.s.mhz / 1000, 2) + " GHz" : "—" }
                        Stat { width: parent.cw; label: "Procesos"; value: win.s ? String(win.s.procCount) : "—" }
                        Stat { width: parent.cw; label: "Hilos"; value: win.s ? String(win.s.threads) : "—" }
                        Stat { width: parent.cw; label: "Carga media"; value: win.s ? win.s.load.map(x => win.fmt(x, 2)).join(" · ") : "—" }
                        Stat { width: parent.cw; label: "Encendido"; value: win.s ? win.duration(win.s.uptime) : "—" }
                        Stat { width: parent.cw; label: "Temperatura"; value: win.s && win.s.temp !== null ? win.fmt(win.s.temp, 0) + " °C" : "no disponible" }
                        Stat { width: parent.cw; label: "Núcleos"; value: win.s ? String(win.s.cores.length) : "—" }
                    }
                    // núcleos, cada uno con su mini gráfica
                    Column {
                        visible: win.section === "cpu" && !!win.s && win.s.cores.length > 0
                        width: parent.width; spacing: 8
                        Label { text: "Uso por núcleo" }
                        Flow {
                            width: parent.width; spacing: 8
                            Repeater {
                                model: win.s ? win.s.cores.length : 0
                                Rectangle {
                                    required property int index
                                    readonly property int per: Math.max(4, Math.min(8, win.s ? win.s.cores.length : 4))
                                    width: (parent.width - (per - 1) * 8) / per
                                    height: 52; radius: 10
                                    color: Theme.alpha(Theme.text, Theme.light ? 0.025 : 0.03)
                                    border { width: 1; color: Theme.line }
                                    Graph {
                                        anchors { fill: parent; margins: 1; topMargin: 18 }
                                        grid: false; lineWidth: 1.5; max: 100
                                        series: [{ values: win.hist.cores[parent.index] || [], color: Theme.accent }]
                                    }
                                    Text {
                                        anchors { left: parent.left; top: parent.top; leftMargin: 8; topMargin: 5 }
                                        text: (parent.index + 1) + " · " + (win.s ? win.fmt(win.s.cores[parent.index] || 0, 0) : "0") + " %"
                                        color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(10) }
                                    }
                                }
                            }
                        }
                    }

                    // Memoria: barra de composición
                    Column {
                        visible: win.section === "mem"
                        width: parent.width; spacing: 10
                        Row {
                            id: compo
                            width: parent.width; height: 14
                            readonly property real total: win.s ? win.s.mem.total : 1
                            readonly property real used: win.s ? win.s.mem.total - win.s.mem.available : 0
                            readonly property real cache: win.s ? Math.max(0, win.s.mem.available - win.s.mem.free) : 0
                            Rectangle { width: parent.width * compo.used / compo.total; height: parent.height; radius: 4; color: Theme.accent }
                            Rectangle { width: parent.width * compo.cache / compo.total; height: parent.height; color: Theme.alpha(Theme.accent, 0.35) }
                            Rectangle { width: Math.max(0, parent.width - parent.children[0].width - parent.children[1].width); height: parent.height; radius: 4; color: Theme.line }
                        }
                    }
                    Grid {
                        visible: win.section === "mem"
                        width: parent.width; columns: stats.cols; rowSpacing: 16; columnSpacing: 16
                        readonly property real cw: (width - (stats.cols - 1) * 16) / stats.cols
                        Stat { width: parent.cw; label: "En uso"; dot: Theme.accent; value: win.s ? win.memStr(win.memUsed) : "—" }
                        Stat { width: parent.cw; label: "En caché"; dot: Theme.alpha(Theme.accent, 0.35); value: win.s ? win.memStr(Math.max(0, win.s.mem.available - win.s.mem.free) * 1024) : "—" }
                        Stat { width: parent.cw; label: "Libre"; dot: Theme.line; value: win.s ? win.memStr(win.s.mem.free * 1024) : "—" }
                        Stat { width: parent.cw; label: "Disponible"; value: win.s ? win.memStr(win.s.mem.available * 1024) : "—" }
                        Stat { width: parent.cw; label: "Compartida"; value: win.s ? win.memStr(win.s.mem.shared * 1024) : "—" }
                        Stat { width: parent.cw; label: "Intercambio"; value: !win.s ? "—" : win.s.mem.swapTotal > 0 ? win.memStr((win.s.mem.swapTotal - win.s.mem.swapFree) * 1024) + " de " + win.memStr(win.s.mem.swapTotal * 1024) : "sin intercambio" }
                        Stat { width: parent.cw; label: "Total"; value: win.s ? win.memStr(win.memTotal) : "—" }
                    }

                    // Disco
                    Grid {
                        visible: win.section === "disk"
                        width: parent.width; columns: stats.cols; rowSpacing: 16; columnSpacing: 16
                        readonly property real cw: (width - (stats.cols - 1) * 16) / stats.cols
                        Stat { width: parent.cw; label: "Lectura"; dot: Theme.accent; value: win.s ? win.rateStr(win.s.disk.read) : "—" }
                        Stat { width: parent.cw; label: "Escritura"; dot: Theme.second; value: win.s ? win.rateStr(win.s.disk.write) : "—" }
                        Stat { width: parent.cw; label: "Sistema ( / )"; value: win.s ? win.bytesStr(win.s.disk.used) + " de " + win.bytesStr(win.s.disk.size) : "—" }
                        Stat { width: parent.cw; label: "Ocupado"; value: win.s && win.s.disk.size ? win.fmt(win.s.disk.used * 100 / win.s.disk.size, 0) + " %" : "—" }
                    }
                    Rectangle {
                        visible: win.section === "disk"
                        width: parent.width; height: 8; radius: 4; color: Theme.line
                        Rectangle { width: win.s && win.s.disk.size ? parent.width * win.s.disk.used / win.s.disk.size : 0; height: parent.height; radius: 4; color: Theme.accent }
                    }

                    // Red
                    Grid {
                        visible: win.section === "net"
                        width: parent.width; columns: stats.cols; rowSpacing: 16; columnSpacing: 16
                        readonly property real cw: (width - (stats.cols - 1) * 16) / stats.cols
                        Stat { width: parent.cw; label: "Bajada"; dot: Theme.accent; value: win.s ? win.rateStr(win.s.net.rx) : "—" }
                        Stat { width: parent.cw; label: "Subida"; dot: Theme.second; value: win.s ? win.rateStr(win.s.net.tx) : "—" }
                        Stat { width: parent.cw; label: "Recibido"; value: win.s ? win.bytesStr(win.s.net.rxTotal) : "—" }
                        Stat { width: parent.cw; label: "Enviado"; value: win.s ? win.bytesStr(win.s.net.txTotal) : "—" }
                        Stat { width: parent.cw; label: "Interfaz"; value: win.s ? (win.s.net.ifaces || "ninguna") : "—" }
                        Stat { width: parent.cw; label: "Dirección IP"; value: win.s ? (win.s.net.ip || "sin dirección") : "—" }
                    }

                    // Batería
                    Grid {
                        visible: win.section === "bat"
                        width: parent.width; columns: stats.cols; columnSpacing: 16
                        readonly property real cw: (width - (stats.cols - 1) * 16) / stats.cols
                        Stat { width: parent.cw; label: "Carga"; value: win.s && win.s.battery ? win.s.battery.capacity + " %" : "—" }
                        Stat { width: parent.cw; label: "Estado"; value: win.s && win.s.battery ? win.s.battery.status : "—" }
                    }
                }
            }
        }

        // ── Procesos ─────────────────────────────────────────
        Item {
            id: procView
            visible: win.tab === "procs"
            anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 16 }

            property string sortKey: "cpu"
            property bool desc: true
            property int selectedPid: -1
            property string filter: ""

            readonly property var rows: {
                const r = win.rev;   // recalcular con cada muestra
                if (!win.s) return [];
                const f = filter.toLowerCase();
                const list = win.s.procs.filter(p => !f || p.name.toLowerCase().includes(f) || String(p.pid).includes(f));
                const k = sortKey, d = desc ? -1 : 1;
                list.sort((a, b) => {
                    const x = a[k], y = b[k];
                    if (typeof x === "string") return d * x.localeCompare(y);
                    return d * (x - y) || a.pid - b.pid;
                });
                return list;
            }
            readonly property var selected: rows.find(p => p.pid === selectedPid) || null

            // búsqueda
            Rectangle {
                id: search
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 40; radius: 12
                color: Theme.hover
                border { width: 1; color: searchInput.activeFocus ? Theme.alpha(Theme.accent, 0.6) : "transparent" }
                TextInput {
                    id: searchInput
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text; selectionColor: Theme.alpha(Theme.accent, 0.4)
                    font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                    onTextChanged: procView.filter = text
                    Text {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Buscar procesos por nombre o PID…"
                        color: Theme.dim; font: parent.font
                    }
                }
            }

            // cabecera de la tabla
            Row {
                id: thead
                anchors { left: parent.left; right: parent.right; top: search.bottom; topMargin: 14 }
                height: 30
                readonly property real wName: width - 3 * 120
                Head { width: thead.wName; text: "Nombre"; key: "name"; alignRight: false }
                Head { width: 120; text: "PID"; key: "pid" }
                Head { width: 120; text: "CPU"; key: "cpu" }
                Head { width: 120; text: "Memoria"; key: "mem" }
            }
            Rectangle { id: theadLine; anchors { left: parent.left; right: parent.right; top: thead.bottom } height: 1; color: Theme.line }

            ListView {
                id: list
                anchors { left: parent.left; right: parent.right; top: theadLine.bottom; bottom: footer.top; bottomMargin: 10 }
                clip: true
                model: procView.rows
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool sel: modelData.pid === procView.selectedPid
                    width: list.width; height: 36; radius: 8
                    color: sel ? Theme.alpha(Theme.accent, Theme.light ? 0.14 : 0.13) : rowArea.containsMouse ? Theme.hover : "transparent"
                    // la intensidad del uso de CPU tiñe suavemente la celda, como en Windows
                    Rectangle {
                        x: thead.wName; width: 3 * 120; height: parent.height
                        color: "transparent"
                        Rectangle {
                            x: 120; width: 120; height: parent.height; radius: 6
                            color: Theme.alpha(Theme.accent, Math.min(0.35, row.modelData.cpu / 100 * 0.6))
                        }
                    }
                    Row {
                        anchors.fill: parent
                        Text {
                            width: thead.wName; height: parent.height; leftPadding: 12; rightPadding: 12
                            verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                            text: row.modelData.name; color: Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                        }
                        Repeater {
                            model: [String(row.modelData.pid), win.fmt(row.modelData.cpu, 1) + " %", win.memStr(row.modelData.mem)]
                            Text {
                                required property string modelData
                                width: 120; height: parent.height; rightPadding: 12
                                horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
                                text: modelData; color: Theme.dim
                                font { family: Theme.mono; pixelSize: Theme.px(13); features: { "tnum": 1 } }
                            }
                        }
                    }
                    MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; onClicked: procView.selectedPid = row.modelData.pid }
                }
            }

            // pie: recuento y finalizar
            Item {
                id: footer
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 40
                Text {
                    anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                    text: win.s ? procView.rows.length + " procesos · " + win.s.threads + " hilos · CPU " + win.fmt(win.s.cpu, 0) + " % · memoria " + win.fmt(win.memUsed * 100 / win.memTotal, 0) + " %" : ""
                    color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(12) }
                }
                Rectangle {
                    id: endBtn
                    readonly property bool enabled: procView.selected !== null
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: endLabel.implicitWidth + 32; height: 38; radius: 10
                    opacity: enabled ? 1 : 0.45
                    color: enabled && endArea.containsMouse ? Qt.darker(Theme.accent, Theme.light ? 1.12 : 1.08) : Theme.accent
                    Text {
                        id: endLabel
                        anchors.centerIn: parent
                        text: procView.selected ? "Finalizar " + procView.selected.name : "Finalizar tarea"
                        color: Theme.onAccent; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                    }
                    MouseArea {
                        id: endArea
                        anchors.fill: parent; hoverEnabled: true
                        cursorShape: endBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (endBtn.enabled) {
                            Quickshell.execDetached(["kill", "-TERM", String(procView.selectedPid)]);
                            procView.selectedPid = -1;
                        }
                    }
                }
            }
        }
    }
}
