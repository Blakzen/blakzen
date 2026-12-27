import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects

// Monitor del sistema: rendimiento (CPU, gráfica, memoria, cada disco, red, batería, consumo) y procesos
// por app, con lo que gasta cada uno de cada cosa.
// Los datos vienen de bzn-stats, que solo corre mientras la ventana está abierta; el consumo, del
// servicio bzn-energia (a través de bzn-stats).
FloatingWindow {
    id: win
    title: "Monitor del sistema"
    visible: Ui.monitorOpen
    implicitWidth: 1120
    implicitHeight: 720
    // por debajo de esto la lista lateral no deja sitio al contenido
    minimumSize: Qt.size(760, 480)
    surfaceFormat.opaque: false      // para poder poner y quitar el cristal con la ventana abierta
    color: Theme.winGlass ? "transparent" : Theme.window
    onVisibleChanged: if (!visible) Ui.monitorOpen = false

    // ── datos ────────────────────────────────────────────────
    readonly property int capacity: 60
    property var s: null
    property int rev: 0
    property var hist: freshHist()
    property alias section: sectionProxy.value
    property alias tab: tabProxy.value
    QtObject { id: sectionProxy; property string value: Ui.monitorSection; onValueChanged: Ui.monitorSection = value }
    QtObject { id: tabProxy; property string value: Ui.monitorTab; onValueChanged: Ui.monitorTab = value }
    // lo que se ve: si piden la gráfica o la batería y este equipo no da el dato, la CPU
    readonly property bool hasGpu: !!(s && s.gpu)
    readonly property bool hasBat: !!(s && s.battery)
    readonly property bool hasPower: !!(s && s.power)
    readonly property string sec: (section === "gpu" && !hasGpu) || (section === "bat" && !hasBat) || (section === "power" && !hasPower)
        || ["cpu", "gpu", "mem", "disk", "net", "bat", "power"].indexOf(section.split(":")[0]) < 0 ? "cpu" : section.split(":")[0]

    // discos: la sección es «disk:nvme0n1» («disk» a secas, el primero). El del sistema va delante
    property var diskDevs: []          // solo cambia al enchufar o quitar uno
    readonly property var disks: s && s.disks ? s.disks : []
    function diskOf(dev) { return disks.find(d => d.dev === dev) || null; }
    function isSystem(d) { return d.parts.some(p => p.mounts.indexOf("/") >= 0); }
    readonly property string diskDev: diskDevs.indexOf(section.slice(5)) >= 0 ? section.slice(5) : diskDevs.length ? diskDevs[0] : ""
    readonly property var disk: diskOf(diskDev)
    readonly property real diskUsed: disk ? disk.parts.reduce((a, p) => a + p.used, 0) : 0
    readonly property real diskFs: disk ? disk.parts.reduce((a, p) => a + p.size, 0) : 0
    readonly property var noIo: ({ rd: [], wr: [], io: [] })
    function diskHist(dev) { const r = rev; return hist.disks[dev] || noIo; }
    // con uno solo, «Disco»; con varios, lo que los distingue de un vistazo
    function diskTitle(d) {
        if (!d || disks.length < 2) return "Disco";
        if (isSystem(d)) return "Disco del sistema";
        const p = d.parts.find(p => p.label);
        return (d.bus === "usb" ? "Disco USB" : "Disco") + (p ? " «" + p.label + "»" : " " + d.dev);
    }
    function diskModel(d) { return !d ? "" : d.model || (/^vd|^xvd/.test(d.dev) ? "Disco virtual" : d.dev); }
    function diskKind(d) {
        if (!d) return "—";
        if (d.dev.startsWith("nvme")) return "SSD NVMe";
        if (d.dev.startsWith("mmcblk")) return "Tarjeta de memoria";
        if (/^vd|^xvd/.test(d.dev)) return "Virtual";
        return d.bus === "usb" ? "USB" : d.rot ? "Disco duro" : "SSD";
    }
    function partTitle(p) {
        return p.mounts.indexOf("/") >= 0 ? "Sistema" : p.mounts.indexOf("/boot") >= 0 || p.mounts.indexOf("/efi") >= 0 ? "Arranque" : p.label || p.dev;
    }
    function partMount(p) { return p.mounts.indexOf("/") >= 0 ? "/" : p.mounts[0] || ""; }

    function freshHist() { return { cpu: [], gpu: [], mem: [], rx: [], tx: [], rd: [], wr: [], io: [], bat: [], pw: [], pwm: [], disks: {} }; }
    function push(arr, v) { arr.push(v); if (arr.length > capacity) arr.shift(); }

    function update(d) {
        const h = hist;
        push(h.cpu, d.cpu);
        if (d.gpu) push(h.gpu, d.gpu.usage);
        push(h.mem, d.mem.total ? (d.mem.total - d.mem.available) * 100 / d.mem.total : 0);
        push(h.rx, d.net.rx); push(h.tx, d.net.tx);
        push(h.rd, d.disk.read); push(h.wr, d.disk.write); push(h.io, d.disk.read + d.disk.write);
        if (d.battery) push(h.bat, d.battery.capacity);
        if (d.power) { push(h.pw, d.power.wall); push(h.pwm, measuredW(d.power)); }
        const list = d.disks || [], live = {};
        for (const x of list) {
            const k = live[x.dev] = h.disks[x.dev] || { rd: [], wr: [], io: [] };
            push(k.rd, x.read); push(k.wr, x.write); push(k.io, x.read + x.write);
        }
        h.disks = live;
        const devs = list.slice().sort((a, b) => isSystem(b) - isSystem(a) || a.dev.localeCompare(b.dev)).map(x => x.dev);
        s = d;
        if (devs.join() !== diskDevs.join()) diskDevs = devs;
        rev++;
        if (tab === "procs") procView.rebuild(); else rank();
    }

    function reset() { hist = freshHist(); s = null; rev = 0; diskDevs = []; top = []; }

    Process {
        running: win.visible
        command: ["bzn-stats", "1"]
        onRunningChanged: if (!running) win.reset()
        stdout: SplitParser {
            onRead: line => { try { win.update(JSON.parse(line)); } catch (e) { console.warn("bzn-stats:", e); } }
        }
    }

    // quién gasta más de lo que se está viendo (los cinco primeros, por app)
    property var top: []
    onSecChanged: if (s) rank()
    onTabChanged: if (s && tab === "perf") rank()
    readonly property string rankKey: ({ cpu: "cpu", gpu: "gpu", mem: "mem", disk: "io", net: "net" })[sec] || ""
    function rank() {
        if (!rankKey) { top = []; return; }
        const k = rankKey, least = k === "cpu" || k === "gpu" ? 0.05 : 1;
        const val = g => k === "gpu" ? g.gpu || g.vram / 1e15 : g[k];
        top = Object.values(procView.grouped("")).filter(g => k === "gpu" ? g.gpu >= least || g.vram > 0 : g[k] >= least)
            .sort((a, b) => val(b) - val(a)).slice(0, 5)
            .map(g => ({ key: g.key, name: g.name, icon: g.icon, own: g.own, v: g[k],
                text: k === "cpu" ? fmt(g.cpu, 1) + " %" : k === "mem" ? memStr(g.mem)
                    : k === "gpu" ? fmt(g.gpu, 0) + " %" + (g.vram > 0 ? " · " + memStr(g.vram) : "")
                    : k === "io" ? rateStr(g.io) : "↓ " + rateStr(g.rx) + "  ↑ " + rateStr(g.tx) }));
    }
    function showProc(key) { procView.sortKey = rankKey || "cpu"; procView.desc = true; tab = "procs"; procView.selKey = "g:" + key; }

    // ventanas abiertas (pid → clase), para saber qué procesos son apps. Hyprland solo da los pid
    // cuando se le piden: se refresca mientras se ve la lista
    readonly property var windowPids: {
        const m = {};
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (o && o.pid > 0) m[o.pid] = o.class || o.initialClass || "";
        }
        return m;
    }
    Timer {
        running: win.visible
        interval: 3000; repeat: true; triggeredOnStart: true
        onTriggered: Hyprland.refreshToplevels()
    }

    // proceso ↔ app instalada: por el id del lanzador, la clase de su ventana o el programa que arranca
    readonly property var appIndex: {
        const m = {};
        for (const e of DesktopEntries.applications.values) {
            const keys = [e.id, e.startupClass, (e.command && e.command.length ? String(e.command[0]).split("/").pop() : "")];
            for (const k of keys) {
                const l = String(k || "").toLowerCase();
                if (l && (!m[l] || (m[l].noDisplay && !e.noDisplay))) m[l] = e;
            }
        }
        return m;
    }
    onAppIndexChanged: metaCache = ({})
    property var metaCache: ({})       // nombre e icono ya resueltos (no se busca en cada muestra)
    // (como texto: van a un ListModel)
    readonly property string genericIcon: String(Qt.resolvedUrl("icons/process.svg"))
    readonly property string desktopIcon: String(Qt.resolvedUrl("icons/logo.png"))
    readonly property string systemIcon: String(Qt.resolvedUrl("icons/gear.svg"))
    function metaOf(kind, id) {
        const key = kind + id;
        if (metaCache[key]) return metaCache[key];
        let e = null;
        if (kind === "w") e = DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
        if (!e) e = appIndex[String(id).toLowerCase()] || null;
        const icon = e && e.icon ? Quickshell.iconPath(e.icon, true) : "";
        return metaCache[key] = { name: e ? e.name : "", icon: icon || genericIcon, own: !icon };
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
    // «3,1 de 12 GB»: la unidad una sola vez si es la misma
    function ofStr(a, b) { const x = bytes(a, 1024), y = bytes(b, 1024); return x.n + (x.u === y.u ? "" : " " + x.u) + " de " + round0(y.n + " " + y.u); }
    function round0(t) { return t.replace(/,0(?= )/, ""); }
    // «12th Gen Intel(R) Core(TM) i5-12600K» → «Intel Core i5-12600K»
    function cleanModel(m) {
        return String(m || "").replace(/\((R|TM|tm|r)\)/g, "").replace(/^\d+th Gen /, "").replace(/ CPU\b| Processor\b| @ .*$|\d+-Core/g, "").replace(/\s+/g, " ").trim();
    }
    function duration(sec) {
        sec = Math.floor(sec || 0);
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        if (d > 0) return d + " d " + h + " h";
        if (h > 0) return h + " h " + m + " min";
        return m + " min";
    }
    readonly property real diskRate: disk ? disk.read + disk.write : s ? s.disk.read + s.disk.write : 0
    readonly property real memUsed: s ? (s.mem.total - s.mem.available) * 1024 : 0
    readonly property real memTotal: s ? s.mem.total * 1024 : 0
    readonly property real memPct: memTotal ? memUsed * 100 / memTotal : 0
    readonly property color danger: Theme.light ? "#b3261e" : "#ff9c9c"

    // consumo (bzn-energia): «medido» sale de un sensor; «estimado», de valores típicos; «reparto»,
    // en un portátil con batería, lo que queda del total medido repartido entre lo que no tiene sensor
    function measuredW(p) { return p ? p.parts.reduce((a, x) => a + (x.src === "medido" ? x.w : 0), 0) : 0; }
    readonly property real pwMeasured: measuredW(s ? s.power : null)
    readonly property real pwEstimated: hasPower ? s.power.wall - pwMeasured : 0
    function wStr(w) { return fmt(w, w >= 100 ? 0 : 1) + " W"; }
    function whStr(wh) { return wh < 1000 ? fmt(wh, wh < 10 ? 1 : 0) + " Wh" : fmt(wh / 1000, wh < 10000 ? 2 : 1) + " kWh"; }
    function costStr(wh) { return fmt(Prefs.data.kwhPrice * wh / 1000, 2) + " €"; }
    function avg(a) { return a.length ? a.reduce((x, y) => x + y, 0) / a.length : 0; }
    readonly property real monthWh: {
        const r = rev;
        if (!hasPower) return 0;
        let t = 0; for (const k in s.power.days) t += s.power.days[k];
        return t;
    }
    readonly property int monthDays: hasPower ? Object.keys(s.power.days).length : 0
    function srcLabel(src) { return ({ medido: "Medido", estimado: "Estimado", reparto: "Por diferencia" })[src] || src; }

    // lo que no se puede saber de cada proceso, dicho claro
    readonly property string netNote: "Cuenta las conexiones TCP de tus programas. Las llamadas y parte del vídeo de los navegadores van por UDP, que el sistema no reparte por programa, y los servicios del sistema tampoco dejan verlo: la suma puede ser menor que el total."
    readonly property string ioNote: "De los servicios del sistema no se puede ver lo que leen y escriben: la suma puede ser menor que el total."

    // ── piezas ───────────────────────────────────────────────
    // etiquetas en Inter; la monoespaciada queda para las cifras
    component Label: Text {
        color: Theme.dim
        font { family: Theme.ui; pixelSize: Theme.px(12) }
    }

    // icono de trazo de shell/icons, teñido
    component Glyph: Item {
        id: glyph
        property string name
        property color color: Theme.text
        property int size: 16
        width: size; height: size
        Image {
            anchors.fill: parent
            source: glyph.name ? Qt.resolvedUrl("icons/" + glyph.name + ".svg") : ""
            sourceSize { width: glyph.size * 2; height: glyph.size * 2 }
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: glyph.color }
        }
    }

    // Gráfica: una o varias series, con el área rellena bajo la primera.
    component Graph: Canvas {
        id: g
        property var series: []          // [{ values, color }]
        property real max: 0             // 0 = automático
        property real floor: 1
        property bool grid: true
        property bool fill: true
        property real fillAlpha: 0.12
        property real lineWidth: 2
        // tope de la escala (para rotular la gráfica)
        readonly property real peak: {
            const r = win.rev;
            if (max > 0) return max;
            let t = floor;
            series.forEach(sr => sr.values.forEach(v => { if (v > t) t = v; }));
            return t * 1.15;
        }
        readonly property int r: win.rev
        onRChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onSeriesChanged: requestPaint()
        Connections { target: Theme; function onAccentChanged() { g.requestPaint() } function onModeChanged() { g.requestPaint() } function onContrastChanged() { g.requestPaint() } }
        onPaint: {
            const c = getContext("2d"), w = width, h = height;
            c.reset();
            const top = g.peak;
            if (grid) {
                c.strokeStyle = Theme.alpha(Theme.text, Theme.contrast ? 0.35 : 0.08); c.lineWidth = 1;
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
                const trace = () => {
                    c.beginPath();
                    for (let i = 0; i < n; i++) {
                        const x = x0 + i * step, y = h - Math.min(1, v[i] / top) * (h - 2) - 1;
                        if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
                    }
                };
                if (fill && k === 0) {
                    trace();
                    c.lineTo(w, h); c.lineTo(x0, h); c.closePath();
                    c.fillStyle = Theme.alpha(sr.color, fillAlpha); c.fill();
                }
                trace();
                c.strokeStyle = sr.color; c.lineWidth = lineWidth; c.lineJoin = "round";
                c.stroke();
            });
        }
    }

    component Stat: Column {
        property string label
        property string value
        property color dot: "transparent"
        height: 44
        spacing: 2
        Row {
            spacing: 6
            Rectangle { visible: parent.parent.dot.a > 0; width: 8; height: 8; radius: 4; color: parent.parent.dot; anchors.verticalCenter: parent.verticalCenter }
            Label { text: parent.parent.label }
        }
        Text {
            text: parent.value; color: Theme.text
            elide: Text.ElideRight; width: parent.width
            font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold; features: { "tnum": 1 } }
        }
    }

    // rejilla de cifras: cuatro columnas, dos en media pantalla
    component Stats: Grid {
        readonly property int cols: width < 560 ? 2 : 4
        readonly property real cw: (width - (cols - 1) * 16) / cols
        width: parent.width; columns: cols; rowSpacing: 12; columnSpacing: 16
    }

    // barra de reparto (memoria, disco): tramos [{ part, color }] sobre el total
    component Meter: ClippingRectangle {
        id: meter
        property var parts: []
        width: parent.width; height: 10; radius: 5
        color: Theme.alpha(Theme.text, Theme.contrast ? 0.3 : 0.1)
        Row {
            anchors.fill: parent
            Repeater {
                model: meter.parts
                Rectangle { required property var modelData; width: meter.width * Math.max(0, Math.min(1, modelData.part)); height: parent.height; color: modelData.color }
            }
        }
    }

    // Elemento de la lista lateral: nombre, cifra, subtítulo y mini gráfica.
    component Resource: Rectangle {
        id: res
        property string key            // sección que abre
        property string label
        property string value
        property string sub
        property var values: []
        property real max: 0
        readonly property bool selected: win.tab === "perf" && (win.sec === key || (win.sec === "disk" && key === "disk:" + win.diskDev))
        width: parent.width
        height: 68
        radius: 10
        color: selected ? (Theme.contrast ? Theme.alpha(Theme.accent, 0.28) : Theme.winGlass ? Theme.sideTileOn : Theme.alpha(Theme.accent, 0.13)) : area.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: label + ": " + value + (sub ? ", " + sub : "")
        Accessible.onPressAction: { win.section = key; win.tab = "perf"; }
        // el nombre, a todo lo ancho (los de los discos son largos); debajo, las cifras junto a la gráfica
        Column {
            anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Text { width: parent.width; elide: Text.ElideRight; text: res.label; color: res.selected && !Theme.winGlass ? Theme.accent : res.selected ? Theme.text : Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold } }
            Text { width: parent.width - mini.width - 6; elide: Text.ElideRight; text: res.value; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(16); weight: Font.DemiBold; features: { "tnum": 1 } } }
            Text { width: parent.width - mini.width - 6; elide: Text.ElideRight; text: res.sub; color: Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(12); features: { "tnum": 1 } } }
        }
        Graph {
            id: mini
            anchors { right: parent.right; rightMargin: 10; bottom: parent.bottom; bottomMargin: 10 }
            width: 64; height: 28
            grid: false; lineWidth: 1.6; fillAlpha: 0.14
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
        readonly property bool on: procView.sortKey === key
        height: parent.height
        Accessible.role: Accessible.Button
        Accessible.name: text + (on ? (procView.desc ? ", ordenado de más a menos" : ", ordenado de menos a más") : "")
        Accessible.onPressAction: sort()
        function sort() {
            if (procView.sortKey === key) procView.desc = !procView.desc;
            else { procView.sortKey = key; procView.desc = key !== "name"; }
        }
        Row {
            anchors { verticalCenter: parent.verticalCenter; left: hd.alignRight ? undefined : parent.left; right: hd.alignRight ? parent.right : undefined; rightMargin: 10 }
            spacing: 4
            Text { text: hd.text; color: hd.on ? Theme.text : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold } }
            Glyph { visible: hd.on; name: "arrow-down"; size: 13; rotation: procView.desc ? 0 : 180; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: hd.sort() }
    }

    // pestaña del control segmentado de la barra lateral
    component Seg: Rectangle {
        id: seg
        property string text
        property bool on
        signal clicked()
        width: (parent.width - parent.spacing) / 2; height: 30; radius: 8
        color: on ? (Theme.contrast ? Theme.alpha(Theme.accent, 0.28) : Theme.sideTileOn) : segArea.containsMouse ? Theme.hover : "transparent"
        Accessible.role: Accessible.PageTab
        Accessible.name: text
        Accessible.selected: on
        Accessible.onPressAction: clicked()
        Text { anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 8); elide: Text.ElideRight; text: seg.text; color: seg.on ? Theme.text : Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(13); weight: seg.on ? Font.DemiBold : Font.Normal } }
        MouseArea { id: segArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: seg.clicked() }
    }

    // icono de una app; los propios (de trazo) van teñidos sobre una casilla
    component AppIcon: Item {
        id: ai
        property string icon
        property bool own
        property bool accent: false
        width: 26; height: 26
        Rectangle { visible: ai.own; anchors.fill: parent; radius: 8; color: Theme.alpha(Theme.text, 0.08) }
        Image {
            visible: !ai.own
            anchors.fill: parent
            source: ai.own ? "" : ai.icon
            sourceSize { width: 52; height: 52 }
            asynchronous: true
        }
        Image {
            visible: ai.own
            anchors.centerIn: parent
            width: 16; height: 16
            source: ai.own ? ai.icon : ""
            sourceSize { width: 32; height: 32 }
            layer.enabled: true
            layer.effect: MultiEffect { colorization: 1; colorizationColor: ai.accent ? Theme.accent : Theme.dim }
        }
    }

    // celda de la tabla: el gasto la tiñe más cuanto mayor es (heat, de 0 a 1), como en Windows
    component Cell: Rectangle {
        id: cell
        property string text
        property real heat: 0
        property bool dim: false
        height: 28; radius: 7
        color: Theme.alpha(Theme.accent, heat <= 0 ? 0 : Math.min(0.4, Math.sqrt(heat) * 1.2))
        Text {
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: cell.text
            color: cell.dim ? Theme.dim : Theme.alpha(Theme.text, 0.86); font { family: Theme.mono; pixelSize: Theme.px(12.5) }
        }
    }

    component DlgBtn: Rectangle {
        id: btn
        property string text
        property bool danger: false
        signal clicked()
        width: Math.max(96, btnLabel.implicitWidth + 32); height: 36; radius: 10
        color: danger ? Theme.alpha(win.danger, btnArea.containsMouse ? 0.26 : 0.15) : Theme.alpha(Theme.text, btnArea.containsMouse ? 0.14 : 0.08)
        border { width: Theme.contrast ? 1 : 0; color: Theme.border }
        Accessible.role: Accessible.Button
        Accessible.name: text
        Accessible.onPressAction: clicked()
        Text { id: btnLabel; anchors.centerIn: parent; text: btn.text; color: btn.danger ? win.danger : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
        MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    // ── ventana ──────────────────────────────────────────────
    Item {
        id: root
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: { if (procView.asking) procView.asking = null; else if (win.tab === "procs" && procView.selKey) procView.selKey = ""; else Ui.monitorOpen = false; }

        WinGlass { side: side }

        // a la derecha de la barra lateral; el contenido no se estira con la ventana: columna centrada
        readonly property real paneX: side.x + side.width
        readonly property real bodyW: Math.min(width - paneX, 1040)
        readonly property real bodyX: paneX + Math.round((width - paneX - bodyW) / 2)

        // marco (debajo de todo: la franja de arriba se arrastra por los huecos)
        WinChrome {
            id: chrome
            window: win
            strip: 52
            onCloseRequested: Ui.monitorOpen = false
        }

        // barra lateral, como la de Ajustes: panel redondeado, o franja hasta el borde con cristal
        Rectangle {
            id: side
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: Theme.winGlass ? 0 : 8 }
            width: win.width < 900 ? 220 : 250
            radius: 12
            color: Theme.winGlass ? "transparent" : Theme.sidebar
            border { width: Theme.contrast ? 1 : 0; color: Theme.sidebarEdge }
            Rectangle {
                id: segBox
                x: 10; y: Theme.winGlass ? 14 : 10
                width: parent.width - 20; height: 36; radius: 10
                color: Theme.sideTile
                border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                Row {
                    anchors { fill: parent; margins: 3 }
                    spacing: 2
                    Seg { text: "Rendimiento"; on: win.tab === "perf"; onClicked: win.tab = "perf" }
                    Seg { text: "Procesos"; on: win.tab === "procs"; onClicked: win.tab = "procs" }
                }
            }
            Flickable {
                anchors { left: parent.left; right: parent.right; top: segBox.bottom; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; topMargin: 10; bottomMargin: 8 }
                contentHeight: sideCol.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: sideCol
                    width: parent.width
                    spacing: 4
                    Resource {
                        key: "cpu"; label: "CPU"
                        value: win.s ? win.fmt(win.s.cpu, 0) + " %" : "—"
                        sub: win.s ? win.fmt(win.s.mhz / 1000, 1) + " GHz" + (win.s.temp !== null ? " · " + win.fmt(win.s.temp, 0) + " °C" : "") : ""
                        values: win.hist.cpu; max: 100
                    }
                    Resource {
                        visible: win.hasGpu
                        key: "gpu"; label: "Gráfica"
                        value: win.hasGpu ? win.s.gpu.usage + " %" : ""
                        sub: !win.hasGpu ? "" : (win.s.gpu.memTotal > 0 ? win.ofStr(win.s.gpu.memUsed, win.s.gpu.memTotal) : "")
                            + (win.s.gpu.temp !== null ? (win.s.gpu.memTotal > 0 ? " · " : "") + win.fmt(win.s.gpu.temp, 0) + " °C" : "")
                        values: win.hist.gpu; max: 100
                    }
                    Resource {
                        key: "mem"; label: "Memoria"
                        value: win.s ? win.memStr(win.memUsed) : "—"
                        sub: win.s ? "de " + win.round0(win.memStr(win.memTotal)) + " · " + win.fmt(win.memPct, 0) + " %" : ""
                        values: win.hist.mem; max: 100
                    }
                    // uno por disco, con su nombre
                    Repeater {
                        model: win.diskDevs
                        Resource {
                            required property string modelData
                            readonly property var d: win.diskOf(modelData)
                            key: "disk:" + modelData; label: win.diskTitle(d)
                            value: d ? win.rateStr(d.read + d.write) : "—"
                            sub: win.diskModel(d)
                            values: win.diskHist(modelData).io
                        }
                    }
                    Resource {
                        visible: win.diskDevs.length === 0
                        key: "disk"; label: "Disco"
                        value: win.s ? win.rateStr(win.s.disk.read + win.s.disk.write) : "—"
                        sub: win.s ? "sin disco: sistema en vivo" : ""
                        values: win.hist.io
                    }
                    Resource {
                        key: "net"; label: "Red"
                        value: win.s ? "↓ " + win.rateStr(win.s.net.rx) : "—"
                        sub: win.s ? "↑ " + win.rateStr(win.s.net.tx) : ""
                        values: win.hist.rx
                    }
                    Resource {
                        visible: win.hasBat
                        key: "bat"; label: "Batería"
                        value: win.hasBat ? win.s.battery.capacity + " %" : ""
                        sub: win.hasBat ? win.batStatus(win.s.battery.status) : ""
                        values: win.hist.bat; max: 100
                    }
                    Resource {
                        visible: win.hasPower
                        key: "power"; label: "Consumo"
                        value: win.hasPower ? (win.s.power.totalMeasured ? "" : "≈ ") + win.wStr(win.s.power.wall) : ""
                        sub: win.hasPower ? "hoy " + win.whStr(win.s.power.today.wh) : ""
                        values: win.hist.pw
                    }
                }
            }
        }

        // ── Rendimiento ──────────────────────────────────────
        Item {
            visible: win.tab === "perf"
            x: root.bodyX; width: root.bodyW
            anchors { top: parent.top; topMargin: chrome.strip; bottom: parent.bottom }

            // detalle del recurso elegido (se desplaza si la ventana es baja: la gráfica no se encoge)
            Flickable {
                id: detail
                anchors { fill: parent; leftMargin: 24; rightMargin: 28 }
                contentHeight: dcol.height + 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: dcol
                    width: parent.width

                    // nombre, cifra grande y modelo
                    Item {
                        width: parent.width; height: 68
                        Column {
                            id: dhead
                            anchors { left: parent.left; bottom: parent.bottom }
                            Text {
                                text: ({ cpu: "CPU", gpu: "Gráfica", mem: "Memoria", disk: win.diskTitle(win.disk), net: "Red", bat: "Batería", power: "Consumo" })[win.sec]
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold }
                            }
                            Row {
                                spacing: 6
                                Text {
                                    id: bigValue
                                    text: !win.s ? "—" :
                                        win.sec === "cpu" ? win.fmt(win.s.cpu, 0) :
                                        win.sec === "gpu" ? String(win.s.gpu.usage) :
                                        win.sec === "mem" ? win.bytes(win.memUsed, 1024).n :
                                        win.sec === "disk" ? win.bytes(win.diskRate).n :
                                        win.sec === "net" ? win.bytes(win.s.net.rx).n :
                                        win.sec === "power" ? (win.s.power.totalMeasured ? "" : "≈ ") + win.fmt(win.s.power.wall, 0) :
                                        String(win.s.battery.capacity)
                                    color: Theme.text
                                    font { family: Theme.ui; pixelSize: 40; weight: Font.DemiBold; features: { "tnum": 1 } }
                                }
                                Text {
                                    anchors.baseline: bigValue.baseline
                                    text: !win.s ? "" :
                                        win.sec === "mem" ? win.bytes(win.memUsed, 1024).u + " de " + win.memStr(win.memTotal) :
                                        win.sec === "disk" ? win.bytes(win.diskRate).u + "/s" :
                                        win.sec === "net" ? win.bytes(win.s.net.rx).u + "/s de bajada" :
                                        win.sec === "power" ? (win.s.power.totalMeasured ? "W, medido por la batería" : win.s.power.laptop ? "W en el enchufe" : "W en el enchufe") : "%"
                                    color: Theme.dim; font { family: Theme.ui; pixelSize: 18; weight: Font.Medium }
                                }
                            }
                        }
                        Column {
                            anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 6; left: dhead.right; leftMargin: 24 }
                            spacing: 2
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                                text: !win.s ? "midiendo…" :
                                    win.sec === "cpu" ? win.cleanModel(win.s.model) :
                                    win.sec === "gpu" ? win.s.gpu.name :
                                    win.sec === "mem" ? "Memoria del sistema" :
                                    win.sec === "disk" ? (win.disk ? win.diskModel(win.disk) : "Sin disco: sistema en vivo") :
                                    win.sec === "net" ? (win.s.net.ifaces || "Sin conexión") :
                                    win.sec === "power" ? "Medido " + win.wStr(win.pwMeasured) + " · estimado " + win.wStr(Math.max(0, win.pwEstimated)) : "Batería"
                                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                            }
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                                text: !win.s ? "" :
                                    win.sec === "cpu" ? win.s.cores.length + " núcleos · Linux " + win.s.kernel.replace(/^(\d+\.\d+).*$/, "$1") :
                                    win.sec === "gpu" ? (win.s.gpu.memTotal > 0 ? win.round0(win.memStr(win.s.gpu.memTotal)) + " de memoria de vídeo" : "") :
                                    win.sec === "mem" ? win.fmt(win.memPct, 0) + " % en uso" :
                                    win.sec === "disk" ? (win.disk ? win.diskKind(win.disk) + " · " + win.round0(win.bytesStr(win.disk.size)) + " · " + win.disk.dev : "") :
                                    win.sec === "net" ? (win.s.net.ip ? "IP " + win.s.net.ip : "") :
                                    win.sec === "power" ? "Hoy " + win.whStr(win.s.power.today.wh) + (Prefs.data.kwhPrice > 0 ? " · " + win.costStr(win.s.power.today.wh) : "") :
                                    win.batStatus(win.s.battery.status)
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                            }
                        }
                    }
                    Item { width: 1; height: 10 }

                    // gráfica de alto fijo, con su escala
                    Rectangle {
                        id: graphBox
                        readonly property bool pct: ["cpu", "gpu", "mem", "bat"].indexOf(win.sec) >= 0
                        width: parent.width; height: 300
                        radius: 12
                        color: Theme.alpha(Theme.text, 0.03)
                        border { width: 1; color: Theme.alpha(Theme.text, Theme.contrast ? 0.5 : 0.08) }
                        Accessible.role: Accessible.Graphic
                        Accessible.name: "Gráfica de los últimos 60 segundos"
                        Graph {
                            id: bigGraph
                            anchors { fill: parent; margins: 1 }
                            max: graphBox.pct ? 100 : 0
                            floor: win.sec === "power" ? 20 : 1024 * 16
                            series: win.sec === "cpu" ? [{ values: win.hist.cpu, color: Theme.accent }] :
                                    win.sec === "gpu" ? [{ values: win.hist.gpu, color: Theme.accent }] :
                                    win.sec === "mem" ? [{ values: win.hist.mem, color: Theme.accent }] :
                                    win.sec === "disk" ? [{ values: win.disk ? win.diskHist(win.diskDev).rd : win.hist.rd, color: Theme.accent }, { values: win.disk ? win.diskHist(win.diskDev).wr : win.hist.wr, color: Theme.second }] :
                                    win.sec === "net" ? [{ values: win.hist.rx, color: Theme.accent }, { values: win.hist.tx, color: Theme.second }] :
                                    win.sec === "power" ? [{ values: win.hist.pw, color: Theme.accent }, { values: win.hist.pwm, color: Theme.second }] :
                                    [{ values: win.hist.bat, color: Theme.accent }]
                        }
                        Text {
                            anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 6 }
                            text: graphBox.pct ? "100 %" : win.sec === "power" ? win.fmt(bigGraph.peak, 0) + " W" : win.rateStr(bigGraph.peak)
                            color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) }
                        }
                        Text {
                            anchors { right: parent.right; rightMargin: 10; bottom: parent.verticalCenter; bottomMargin: 3 }
                            text: graphBox.pct ? "50 %" : win.sec === "power" ? win.fmt(bigGraph.peak / 2, 0) + " W" : win.rateStr(bigGraph.peak / 2)
                            color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) }
                        }
                    }
                    Item {
                        width: parent.width; height: 22
                        Label { anchors { left: parent.left; bottom: parent.bottom } text: "Hace 60 s" }
                        Label { anchors { right: parent.right; bottom: parent.bottom } text: "Ahora" }
                    }
                    Item { width: 1; height: 14 }

                    // CPU
                    Stats {
                        visible: win.sec === "cpu"
                        Stat { width: parent.cw; label: "Uso"; value: win.s ? win.fmt(win.s.cpu, 0) + " %" : "—" }
                        Stat { width: parent.cw; label: "Velocidad"; value: win.s ? win.fmt(win.s.mhz / 1000, 2) + " GHz" : "—" }
                        Stat { width: parent.cw; label: "Temperatura"; value: win.s && win.s.temp !== null ? win.fmt(win.s.temp, 0) + " °C" : "No disponible" }
                        Stat { width: parent.cw; label: "Carga media"; value: win.s ? win.s.load.map(x => win.fmt(x, 2)).join(" · ") : "—" }
                        Stat { width: parent.cw; label: "Procesos"; value: win.s ? String(win.s.procCount) : "—" }
                        Stat { width: parent.cw; label: "Hilos"; value: win.s ? String(win.s.threads) : "—" }
                        Stat { width: parent.cw; label: "Núcleos"; value: win.s ? String(win.s.cores.length) : "—" }
                        Stat { width: parent.cw; label: "Encendido"; value: win.s ? win.duration(win.s.uptime) : "—" }
                    }
                    // núcleos: una barra por núcleo, para compararlos de un vistazo
                    Column {
                        visible: win.sec === "cpu" && !!win.s && win.s.cores.length > 0
                        width: parent.width
                        topPadding: 18; spacing: 8
                        Label { text: "Uso por núcleo" }
                        Grid {
                            id: coreGrid
                            readonly property int n: win.s ? win.s.cores.length : 0
                            width: parent.width
                            columns: Math.max(1, Math.min(n, 32))
                            columnSpacing: n > 24 ? 4 : 6; rowSpacing: 8
                            Repeater {
                                model: coreGrid.n
                                Column {
                                    id: core
                                    required property int index
                                    readonly property real use: win.s ? (win.s.cores[index] || 0) : 0
                                    width: (coreGrid.width - (coreGrid.columns - 1) * coreGrid.columnSpacing) / coreGrid.columns
                                    spacing: 4
                                    Accessible.role: Accessible.StaticText
                                    Accessible.name: "Núcleo " + (index + 1) + ": " + win.fmt(use, 0) + " %"
                                    ClippingRectangle {
                                        width: parent.width; height: 44; radius: 5
                                        color: Theme.alpha(Theme.text, Theme.contrast ? 0.2 : 0.06)
                                        Rectangle {
                                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                            height: parent.height * Math.min(100, core.use) / 100
                                            color: Theme.accent
                                            Behavior on height { NumberAnimation { duration: Theme.dur(300) } }
                                        }
                                    }
                                    Text {
                                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                                        text: core.index + 1
                                        color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) }
                                    }
                                }
                            }
                        }
                    }

                    // Gráfica
                    Stats {
                        visible: win.sec === "gpu"
                        Stat { width: parent.cw; label: "Uso"; value: win.hasGpu ? win.s.gpu.usage + " %" : "—" }
                        Stat { width: parent.cw; label: "Memoria de vídeo"; value: win.hasGpu && win.s.gpu.memTotal > 0 ? win.ofStr(win.s.gpu.memUsed, win.s.gpu.memTotal) : "No disponible" }
                        Stat { width: parent.cw; label: "Memoria libre"; value: win.hasGpu && win.s.gpu.memTotal > 0 ? win.memStr(win.s.gpu.memTotal - win.s.gpu.memUsed) : "No disponible" }
                        Stat { width: parent.cw; label: "Temperatura"; value: win.hasGpu && win.s.gpu.temp !== null ? win.fmt(win.s.gpu.temp, 0) + " °C" : "No disponible" }
                    }
                    Column {
                        visible: win.sec === "gpu" && win.hasGpu && win.s.gpu.memTotal > 0
                        width: parent.width
                        topPadding: 18; spacing: 8
                        Label { text: "Memoria de vídeo en uso" }
                        Meter { parts: win.hasGpu && win.s.gpu.memTotal > 0 ? [{ part: win.s.gpu.memUsed / win.s.gpu.memTotal, color: Theme.accent }] : [] }
                    }

                    // Memoria: cifras y barra de reparto
                    Stats {
                        visible: win.sec === "mem"
                        Stat { width: parent.cw; label: "En uso"; dot: Theme.accent; value: win.s ? win.memStr(win.memUsed) : "—" }
                        Stat { width: parent.cw; label: "En caché"; dot: Theme.alpha(Theme.accent, 0.35); value: win.s ? win.memStr(Math.max(0, win.s.mem.available - win.s.mem.free) * 1024) : "—" }
                        Stat { width: parent.cw; label: "Libre"; dot: Theme.alpha(Theme.text, 0.25); value: win.s ? win.memStr(win.s.mem.free * 1024) : "—" }
                        Stat { width: parent.cw; label: "Disponible"; value: win.s ? win.memStr(win.s.mem.available * 1024) : "—" }
                        Stat { width: parent.cw; label: "Compartida"; value: win.s ? win.memStr(win.s.mem.shared * 1024) : "—" }
                        Stat { width: parent.cw; label: "Intercambio"; value: !win.s ? "—" : win.s.mem.swapTotal > 0 ? win.ofStr((win.s.mem.swapTotal - win.s.mem.swapFree) * 1024, win.s.mem.swapTotal * 1024) : "Sin intercambio" }
                        Stat { width: parent.cw; label: "Total"; value: win.s ? win.memStr(win.memTotal) : "—" }
                    }
                    Column {
                        visible: win.sec === "mem"
                        width: parent.width
                        topPadding: 18; spacing: 8
                        Label { text: "Reparto de la memoria" }
                        Meter {
                            parts: !win.s || !win.s.mem.total ? [] : [
                                { part: (win.s.mem.total - win.s.mem.available) / win.s.mem.total, color: Theme.accent },
                                { part: Math.max(0, win.s.mem.available - win.s.mem.free) / win.s.mem.total, color: Theme.alpha(Theme.accent, 0.35) }]
                        }
                    }

                    // Disco
                    Stats {
                        visible: win.sec === "disk"
                        Stat { width: parent.cw; label: "Lectura"; dot: Theme.accent; value: win.s ? win.rateStr(win.disk ? win.disk.read : win.s.disk.read) : "—" }
                        Stat { width: parent.cw; label: "Escritura"; dot: Theme.second; value: win.s ? win.rateStr(win.disk ? win.disk.write : win.s.disk.write) : "—" }
                        Stat { width: parent.cw; visible: !!win.disk; label: "Tiempo ocupado"; value: win.disk ? win.fmt(win.disk.busy, 0) + " %" : "—" }
                        Stat { width: parent.cw; visible: !!win.disk; label: "Tipo"; value: win.diskKind(win.disk) }
                        Stat { width: parent.cw; visible: !!win.disk; label: "Capacidad"; value: win.disk ? win.round0(win.bytesStr(win.disk.size)) : "—" }
                        Stat { width: parent.cw; visible: win.diskFs > 0; label: "Ocupado"; value: win.bytesStr(win.diskUsed) }
                        Stat { width: parent.cw; visible: win.diskFs > 0; label: "Libre"; value: win.bytesStr(win.diskFs - win.diskUsed) }
                    }
                    // lo que hay en él: una barra por partición montada
                    Column {
                        visible: win.sec === "disk" && !!win.disk
                        width: parent.width
                        topPadding: 18; spacing: 12
                        Label { visible: win.diskFs === 0; text: "Sin montar: ábrelo en Archivos para ver cuánto ocupa." }
                        Repeater {
                            model: win.sec === "disk" && win.disk ? win.disk.parts.length : 0
                            Column {
                                id: part
                                required property int index
                                readonly property var p: win.disk && win.disk.parts[index] ? win.disk.parts[index] : ({ dev: "", label: "", fs: "", size: 0, used: 0, mounts: [] })
                                width: parent.width; spacing: 6
                                Accessible.role: Accessible.StaticText
                                Accessible.name: partName.text + ", " + partUse.text
                                Item {
                                    width: parent.width; height: Math.max(partName.height, partUse.height)
                                    Label { id: partName; anchors { left: parent.left; right: partUse.left; rightMargin: 12 } elide: Text.ElideRight; text: win.partTitle(part.p) + (win.partMount(part.p) ? " · " + win.partMount(part.p) : "") + " · " + part.p.fs }
                                    Label { id: partUse; anchors.right: parent.right; text: win.bytesStr(part.p.used) + " de " + win.bytesStr(part.p.size) + " · " + win.fmt(part.p.size ? part.p.used * 100 / part.p.size : 0, 0) + " %" }
                                }
                                Meter { parts: part.p.size ? [{ part: part.p.used / part.p.size, color: Theme.accent }] : [] }
                            }
                        }
                        // qué ocupa cada cosa y la limpieza: en Ajustes
                        Text {
                            visible: !!win.disk && win.isSystem(win.disk)
                            text: "Ver qué ocupa"
                            color: Theme.accent
                            font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold; underline: occArea.containsMouse }
                            Accessible.role: Accessible.Link
                            Accessible.name: text
                            Accessible.onPressAction: Ui.openApp("ajustes", "apps/almacenamiento")
                            MouseArea { id: occArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.openApp("ajustes", "apps/almacenamiento") }
                        }
                    }

                    // Red
                    Stats {
                        visible: win.sec === "net"
                        Stat { width: parent.cw; label: "Bajada"; dot: Theme.accent; value: win.s ? win.rateStr(win.s.net.rx) : "—" }
                        Stat { width: parent.cw; label: "Subida"; dot: Theme.second; value: win.s ? win.rateStr(win.s.net.tx) : "—" }
                        Stat { width: parent.cw; label: "Recibido"; value: win.s ? win.bytesStr(win.s.net.rxTotal) : "—" }
                        Stat { width: parent.cw; label: "Enviado"; value: win.s ? win.bytesStr(win.s.net.txTotal) : "—" }
                        Stat { width: parent.cw; label: "Interfaz"; value: win.s ? (win.s.net.ifaces || "Ninguna") : "—" }
                        Stat { width: parent.cw; label: "Dirección IP"; value: win.s ? (win.s.net.ip || "Sin dirección") : "—" }
                    }

                    // quién lo está usando: las apps que más gastan de esto ahora mismo
                    Column {
                        visible: win.rankKey !== "" && !!win.s && (win.sec !== "gpu" || !!win.s.procGpu)
                        width: parent.width
                        topPadding: 22; spacing: 2
                        Label { bottomPadding: 6; text: win.sec === "disk" && win.diskDevs.length > 1 ? "Qué lo está usando (entre todos los discos)" : "Qué lo está usando" }
                        Label { visible: win.top.length === 0; text: "Nada en este momento."; topPadding: 4 }
                        Repeater {
                            model: win.top.length
                            Rectangle {
                                id: tr
                                required property int index
                                readonly property var m: win.top[index] || ({ key: "", name: "", icon: "", own: true, text: "" })
                                x: -8; width: parent.width + 16; height: 38; radius: 9
                                color: trArea.containsMouse ? Theme.hover : "transparent"
                                Accessible.role: Accessible.Button
                                Accessible.name: m.name + ", " + m.text + ". Ver en Procesos"
                                Accessible.onPressAction: win.showProc(m.key)
                                AppIcon { id: trIcon; x: 8; anchors.verticalCenter: parent.verticalCenter; icon: tr.m.icon; own: tr.m.own; accent: tr.m.key === "d" }
                                Text {
                                    anchors { left: trIcon.right; leftMargin: 10; right: trVal.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight; text: tr.m.name
                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                                }
                                Text {
                                    id: trVal
                                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: tr.m.text
                                    color: Theme.alpha(Theme.text, 0.86); font { family: Theme.mono; pixelSize: Theme.px(12.5) }
                                }
                                MouseArea { id: trArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.showProc(tr.m.key) }
                            }
                        }
                        Text {
                            visible: win.sec === "net" || win.sec === "disk"
                            width: parent.width; topPadding: 6
                            wrapMode: Text.Wrap
                            text: win.sec === "net" ? win.netNote : win.ioNote
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                        }
                    }

                    // Batería
                    Stats {
                        visible: win.sec === "bat"
                        Stat { width: parent.cw; label: "Carga"; value: win.hasBat ? win.s.battery.capacity + " %" : "—" }
                        Stat { width: parent.cw; label: "Estado"; value: win.hasBat ? win.batStatus(win.s.battery.status) : "—" }
                    }
                    // lo guardado (BatteryLog), también de antes de reiniciar; el detalle, en Ajustes › Energía
                    Column {
                        visible: win.sec === "bat"
                        width: parent.width
                        topPadding: 18; spacing: 8
                        Label { text: "Últimas 24 horas" }
                        BatteryChart { width: parent.width; height: 150; hours: 24 }
                    }

                    // Consumo: cifras, reparto por componente y precio del kWh
                    Stats {
                        visible: win.sec === "power"
                        Stat { width: parent.cw; label: win.hasPower && win.s.power.totalMeasured ? "Total (batería)" : "En el enchufe"; dot: Theme.accent; value: win.hasPower ? (win.s.power.totalMeasured ? "" : "≈ ") + win.wStr(win.s.power.wall) : "—" }
                        Stat { width: parent.cw; label: "Medido con sensores"; dot: Theme.second; value: win.hasPower ? win.wStr(win.pwMeasured) : "—" }
                        Stat { width: parent.cw; label: "Media 60 s"; value: { const r = win.rev; return win.hist.pw.length ? win.wStr(win.avg(win.hist.pw)) : "—"; } }
                        Stat { width: parent.cw; label: "Máximo 60 s"; value: { const r = win.rev; return win.hist.pw.length ? win.wStr(Math.max.apply(null, win.hist.pw)) : "—"; } }
                        Stat { width: parent.cw; label: "Hoy"; value: win.hasPower ? win.whStr(win.s.power.today.wh) : "—" }
                        Stat { width: parent.cw; label: "Coste hoy"; value: !win.hasPower ? "—" : Prefs.data.kwhPrice > 0 ? win.costStr(win.s.power.today.wh) : "Pon el precio abajo" }
                        Stat { width: parent.cw; label: win.monthDays > 1 ? "Últimos " + win.monthDays + " días" : "Desde que se mide"; value: win.hasPower ? win.whStr(win.monthWh) : "—" }
                        Stat { width: parent.cw; label: "Coste " + (win.monthDays > 1 ? win.monthDays + " días" : "total"); value: !win.hasPower ? "—" : Prefs.data.kwhPrice > 0 ? win.costStr(win.monthWh) : "—" }
                    }
                    Column {
                        visible: win.sec === "power" && win.hasPower
                        width: parent.width
                        topPadding: 22; spacing: 2
                        Label { text: "Por componente"; bottomPadding: 6 }
                        Repeater {
                            model: win.hasPower ? win.s.power.parts : []
                            Item {
                                id: prow
                                required property var modelData
                                readonly property real share: win.s && win.s.power.wall > 0 ? modelData.w / win.s.power.wall : 0
                                width: parent.width; height: 50
                                Accessible.role: Accessible.StaticText
                                Accessible.name: modelData.name + ": " + win.wStr(modelData.w) + ", " + win.srcLabel(modelData.src)
                                Column {
                                    anchors { left: parent.left; right: pval.left; rightMargin: 16; top: parent.top; topMargin: 4 }
                                    spacing: 2
                                    Row {
                                        spacing: 8
                                        Text { text: prow.modelData.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            readonly property color c: prow.modelData.src === "medido" ? Theme.accent : prow.modelData.src === "reparto" ? Theme.second : Theme.dim
                                            width: tag.implicitWidth + 12; height: 18; radius: 6
                                            color: Theme.alpha(c, 0.14)
                                            Text { id: tag; anchors.centerIn: parent; text: win.srcLabel(prow.modelData.src); color: parent.c; font { family: Theme.ui; pixelSize: Theme.px(11); weight: Font.DemiBold } }
                                        }
                                    }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: {
                                            const m = prow.modelData, bits = [];
                                            if (m.kind) bits.push(m.kind + (m.util > 0.005 ? " · " + win.fmt(m.util * 100, 0) + " % ocupado" : " · en reposo"));
                                            if (m.info) bits.push(m.info);
                                            if (m.detail) for (const k in m.detail) bits.push(k + " " + win.wStr(m.detail[k]));
                                            if (m.limit) bits.push("límite " + win.fmt(m.limit, 0) + " W");
                                            if (m.asleep) bits.push("apagada para ahorrar");
                                            const wh = win.s.power.today.parts[m.id];
                                            if (wh !== undefined) bits.push("hoy " + win.whStr(wh));
                                            return bits.join(" · ");
                                        }
                                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); features: { "tnum": 1 } }
                                    }
                                }
                                Text {
                                    id: pval
                                    anchors { right: parent.right; top: parent.top; topMargin: 4 }
                                    width: 80; horizontalAlignment: Text.AlignRight
                                    text: (prow.modelData.src === "estimado" ? "≈ " : "") + win.wStr(prow.modelData.w)
                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold; features: { "tnum": 1 } }
                                }
                                ClippingRectangle {
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 6 }
                                    height: 4; radius: 2
                                    color: Theme.alpha(Theme.text, Theme.contrast ? 0.2 : 0.06)
                                    Rectangle {
                                        width: parent.width * Math.max(0, Math.min(1, prow.share)); height: parent.height
                                        color: prow.modelData.src === "medido" ? Theme.accent : Theme.alpha(Theme.accent, 0.35)
                                        Behavior on width { NumberAnimation { duration: Theme.dur(300) } }
                                    }
                                }
                            }
                        }
                    }
                    // precio del kWh (para el coste), y de dónde salen las cifras
                    Column {
                        visible: win.sec === "power" && win.hasPower
                        width: parent.width
                        topPadding: 18; spacing: 10
                        Row {
                            spacing: 10
                            Label { anchors.verticalCenter: parent.verticalCenter; text: "Precio del kWh" }
                            Rectangle {
                                width: 90; height: 32; radius: 8
                                color: Theme.alpha(Theme.text, 0.06)
                                border { width: priceInput.activeFocus || Theme.contrast ? 1 : 0; color: priceInput.activeFocus ? Theme.accent : Theme.border }
                                TextInput {
                                    id: priceInput
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                    verticalAlignment: TextInput.AlignVCenter
                                    horizontalAlignment: TextInput.AlignRight
                                    clip: true
                                    color: Theme.text; selectionColor: Theme.alpha(Theme.accent, 0.4); selectedTextColor: Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(13.5); features: { "tnum": 1 } }
                                    inputMethodHints: Qt.ImhFormattedNumbersOnly
                                    validator: RegularExpressionValidator { regularExpression: /^\d{0,2}([.,]\d{0,4})?$/ }
                                    Accessible.role: Accessible.EditableText
                                    Accessible.name: "Precio del kilovatio hora, en euros"
                                    text: Prefs.data.kwhPrice > 0 ? win.fmt(Prefs.data.kwhPrice, 3).replace(/0+$/, "").replace(/,$/, ",0") : ""
                                    function save() {
                                        const v = parseFloat(text.replace(",", "."));
                                        Prefs.data.kwhPrice = isFinite(v) && v > 0 ? v : 0;
                                    }
                                    onEditingFinished: save()
                                    Text { visible: !parent.text && !parent.activeFocus; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "0,15"; color: Theme.dim; font: parent.font }
                                }
                            }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: "€ · está en tu factura de la luz" }
                        }
                        Text {
                            width: parent.width
                            wrapMode: Text.Wrap
                            text: win.hasPower && win.s.power.totalMeasured
                                ? "Con batería, el total lo mide la propia batería. El procesador y la gráfica tienen sensor; lo que queda se reparte entre los demás componentes según lo que suele gastar cada uno."
                                : "El procesador y la gráfica tienen sensor. La memoria, los discos, la placa y " + (win.hasPower && win.s.power.laptop ? "el cargador" : "la fuente") + " no lo tienen: se estiman con valores típicos según la actividad, así que el total es aproximado. Para saberlo exacto hace falta un medidor en el enchufe."
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                        }
                    }
                }
            }
        }

        // ── Procesos ─────────────────────────────────────────
        Item {
            id: procView
            visible: win.tab === "procs"
            x: root.bodyX + 22; width: root.bodyW - 44
            anchors { top: parent.top; topMargin: 10; bottom: parent.bottom }
            onVisibleChanged: if (visible) rebuild()

            property string sortKey: "cpu"
            property bool desc: true
            property string selKey: ""         // fila elegida («g:…» grupo, «p:…» proceso)
            property string filter: ""
            property var open: ({})            // grupos desplegados
            property var index: ({})           // clave → { name, pids, sys, desktop }: lo que finaliza cada fila
            property var asking: null          // lo que espera confirmación
            property int shown: 0
            onSortKeyChanged: rebuild()
            onDescChanged: rebuild()
            onFilterChanged: rebuild()

            // columnas: las que caben dejando sitio al nombre, por este orden (la que ordena la lista,
            // siempre). En ventanas estrechas, más juntas
            readonly property real colScale: Theme.px(100) / 100 * (width < 700 ? 0.84 : 1)
            readonly property var cols: {
                const all = [{ key: "cpu", text: "CPU", w: 80 }, { key: "mem", text: "Memoria", w: 94 }];
                if (win.s && win.s.procGpu) all.push({ key: "gpu", text: "Gráfica", w: 86 });
                all.push({ key: "io", text: "Disco", w: 104 }, { key: "net", text: "Red", w: 104 });
                let left = width - 64 - 130;
                const fits = {};
                for (const c of all.filter(c => c.key === sortKey).concat(all.filter(c => c.key !== sortKey)))
                    if ((left -= c.w * colScale) >= 0) fits[c.key] = true;
                return all.filter(c => fits[c.key]);
            }
            readonly property real colsW: cols.reduce((a, c) => a + c.w * colScale, 0)
            function cellText(key, v) {
                return key === "cpu" ? win.fmt(v, 1) + " %" : key === "mem" ? win.memStr(v) : v < 0 ? "—"
                    : key === "gpu" ? win.fmt(v, 0) + " %" : win.rateStr(v);
            }
            function cellHeat(key, v) {
                return key === "cpu" || key === "gpu" ? v / 100 : key === "mem" ? (win.memTotal ? v / win.memTotal / 2 : 0) : key === "io" ? v / 4e8 : v / 1e8;
            }

            readonly property var desktopNames: ["Hyprland", "qs", "quickshell", ".quickshell-wrapped"]

            function toggle(key) {
                const o = open;
                if (o[key]) delete o[key]; else o[key] = true;
                rebuild();
            }

            // Agrupa los procesos por app (los que tienen ventana y sus descendientes), deja aparte
            // los del usuario sin ventana y pliega los del sistema; suma lo que gasta cada grupo
            // (gpu, io y net valen -1 cuando el sistema no deja saberlo)
            function grouped(f) {
                if (!win.s) return {};
                const procs = win.s.procs, me = win.s.uid, wins = win.windowPids;
                const byPid = {}, kids = {};
                for (const p of procs) { byPid[p.pid] = p; (kids[p.ppid] = kids[p.ppid] || []).push(p); }
                // grupo de cada proceso del usuario: «d» escritorio, «w:clase» app con ventana, o ninguno
                const memo = {};
                function groupOf(p, depth) {
                    if (memo[p.pid] !== undefined) return memo[p.pid];
                    let g = "";
                    if (desktopNames.indexOf(p.name) >= 0 || wins[p.pid] === "org.quickshell") g = "d";
                    else if (wins[p.pid]) g = "w:" + wins[p.pid];
                    else if (depth < 40 && byPid[p.ppid] && byPid[p.ppid].uid === me) {
                        const up = groupOf(byPid[p.ppid], depth + 1);
                        // lo que cuelga del compositor es otra app; lo que cuelga del shell, escritorio
                        g = up === "d" && byPid[p.ppid].name === "Hyprland" ? "" : up;
                    }
                    return memo[p.pid] = g;
                }
                // el envoltorio de las apps de Flatpak (bwrap) va con la app que envuelve
                function wrapped(p, depth) {
                    for (const k of kids[p.pid] || []) {
                        const g = groupOf(k, 0) || (k.name === "bwrap" && depth < 4 ? wrapped(k, depth + 1) : "");
                        if (g && g !== "d") return g;
                    }
                    return "";
                }
                const groups = {};
                for (const p of procs) {
                    let sect, key, name, meta = null;
                    if (p.uid !== me) { sect = 2; key = "sys"; name = "Servicios del sistema"; }
                    else {
                        let g = groupOf(p, 0);
                        if (!g && p.name === "bwrap") g = wrapped(p, 0);
                        if (g === "d") { sect = 0; key = "d"; name = "Escritorio de Blakzen"; }
                        else if (g) { sect = 0; key = g; meta = win.metaOf("w", g.slice(2)); name = meta.name || (byPid[p.pid] && wins[p.pid] ? p.name : g.slice(2)); }
                        else { sect = 1; key = "n:" + p.name; meta = win.metaOf("n", p.name); name = meta.name || p.name; }
                    }
                    let gr = groups[key];
                    if (!gr) gr = groups[key] = { key: key, sect: sect, name: name, cpu: 0, mem: 0, gpu: win.s.procGpu ? 0 : -1, vram: 0, io: -1, rd: 0, wr: 0, net: key === "sys" ? -1 : 0, rx: 0, tx: 0, procs: [], all: 0,
                        icon: key === "d" ? win.desktopIcon : key === "sys" ? win.systemIcon : meta.icon,
                        own: key === "d" || key === "sys" || meta.own };
                    gr.all++;
                    if (f && !(p.name.toLowerCase().includes(f) || String(p.pid).includes(f) || gr.name.toLowerCase().includes(f))) continue;
                    gr.procs.push(p); gr.cpu += p.cpu; gr.mem += p.mem;
                    if (p.gpu) gr.gpu = Math.min(100, Math.max(0, gr.gpu) + p.gpu);
                    gr.vram += p.vram || 0;
                    if (p.rd !== undefined) { gr.io = Math.max(0, gr.io) + p.rd + p.wr; gr.rd += p.rd; gr.wr += p.wr; }
                    if (p.rx !== undefined) { gr.net = Math.max(0, gr.net) + p.rx + p.tx; gr.rx += p.rx; gr.tx += p.tx; }
                }
                return groups;
            }

            // las filas, en orden, al modelo
            function rebuild() {
                if (!win.s) { rowsModel.clear(); return; }
                const me = win.s.uid, f = filter.trim().toLowerCase();
                const groups = grouped(f);
                shown = Object.values(groups).reduce((a, g) => a + g.procs.length, 0);
                const k = sortKey, d = desc ? -1 : 1;
                const val = p => ({ name: p.name, pid: p.pid, cpu: p.cpu, mem: p.mem, gpu: win.s.procGpu ? p.gpu || 0 : -1,
                    io: p.rd === undefined ? -1 : p.rd + p.wr, net: p.rx !== undefined ? p.rx + p.tx : p.uid === me ? 0 : -1, uid: p.uid });
                const cmp = (a, b) => k === "name" ? d * a.name.localeCompare(b.name) : d * (a[k] - b[k]) || a.name.localeCompare(b.name) || (a.pid || 0) - (b.pid || 0);
                const out = [], idx = {};
                const labels = ["Apps", "En segundo plano", "Sistema"];
                for (let sct = 0; sct < 3; sct++) {
                    const gs = Object.values(groups).filter(g => g.sect === sct && g.procs.length > 0).sort(cmp);
                    if (!gs.length) continue;
                    out.push({ t: "label", key: "l:" + sct, name: labels[sct], meta: "", cpu: 0, mem: 0, gpu: 0, io: 0, net: 0, icon: "", own: false, group: false, open: false, child: false, killable: false });
                    for (const g of gs) {
                        const many = g.procs.length > 1 || g.key === "sys";
                        const isOpen = many && (!!open[g.key] || f !== "");
                        const gk = "g:" + g.key;
                        out.push({ t: "group", key: gk, name: g.name, meta: many ? g.procs.length + " procesos" : "PID " + g.procs[0].pid,
                            cpu: g.cpu, mem: g.mem, gpu: g.gpu, io: g.io, net: g.net, icon: g.icon, own: g.own, group: many, open: isOpen, child: false, killable: g.key !== "sys" });
                        idx[gk] = { name: g.name, pids: g.procs.map(p => p.pid), sys: g.key === "sys", count: g.procs.length,
                            desktop: g.procs.some(p => desktopNames.indexOf(p.name) >= 0) };
                        if (!isOpen) continue;
                        for (const p of g.procs.map(val).sort(cmp)) {
                            const pk = "p:" + p.pid;
                            out.push({ t: "proc", key: pk, name: p.name, meta: "PID " + p.pid, cpu: p.cpu, mem: p.mem, gpu: p.gpu, io: p.io, net: p.net, icon: "", own: false, group: false, open: false, child: true, killable: true });
                            idx[pk] = { name: p.name, pids: [p.pid], sys: p.uid !== me, count: 1, desktop: desktopNames.indexOf(p.name) >= 0 };
                        }
                    }
                }
                index = idx;
                // en el sitio: la lista no pierde por dónde iba ni parpadea con cada muestra
                for (let i = 0; i < out.length; i++) { if (i < rowsModel.count) rowsModel.set(i, out[i]); else rowsModel.append(out[i]); }
                if (rowsModel.count > out.length) rowsModel.remove(out.length, rowsModel.count - out.length);
                if (selKey && !idx[selKey]) selKey = "";
            }

            // ── la fila elegida, al detalle ──
            // el proceso principal: el que no tiene a su padre en el grupo
            readonly property var sel: {
                const r = win.rev, e = selKey ? index[selKey] : null;
                if (!e || !win.s) return null;
                const set = {}; for (const p of e.pids) set[p] = true;
                const ps = win.s.procs.filter(p => set[p.pid]);
                if (!ps.length) return null;
                const sum = k => ps.reduce((a, p) => a + (p[k] || 0), 0);
                const main = ps.filter(p => !set[p.ppid]).sort((a, b) => a.pid - b.pid)[0] || ps[0];
                return { name: e.name, count: ps.length, main: main, sys: e.sys, cpu: sum("cpu"), mem: sum("mem"), threads: sum("threads"),
                    gpu: Math.min(100, sum("gpu")), vram: sum("vram"), rd: sum("rd"), wr: sum("wr"), rx: sum("rx"), tx: sum("tx"),
                    io: ps.some(p => p.rd !== undefined), net: ps.some(p => p.uid === win.s.uid) };
            }
            readonly property int selPid: sel ? sel.main.pid : 0
            property var selPs: ({ user: "", secs: 0, args: "" })     // lo que no da bzn-stats: se pide a ps
            onSelPidChanged: { selPs = { user: "", secs: 0, args: "" }; if (selPid) psProc.exec(["ps", "-ww", "-o", "user:32=", "-o", "etimes=", "-o", "args=", "-p", String(selPid)]); }
            Process {
                id: psProc
                stdout: StdioCollector {
                    onStreamFinished: {
                        const m = text.match(/^\s*(\S+)\s+(\d+)\s+(.*)$/m);
                        if (m) procView.selPs = { user: m[1], secs: Number(m[2]), args: m[3].trim() };
                    }
                }
            }
            function stateName(c) {
                return ({ R: "En marcha", S: "En espera", D: "Esperando al disco", T: "Parado", t: "Parado", Z: "Terminado", I: "En reposo" })[c] || c;
            }

            // «Finalizar»: los del sistema y el propio escritorio, con confirmación
            function finish(key) {
                const e = index[key];
                if (!e) return;
                if (e.sys || e.desktop) asking = e; else kill(e);
            }
            function kill(e) {
                const live = {};
                for (const p of (win.s ? win.s.procs : [])) live[p.pid] = p;
                const mine = [], other = [];
                for (const pid of e.pids) { const p = live[pid]; if (p) (p.uid === win.s.uid ? mine : other).push(String(pid)); }
                if (mine.length) Quickshell.execDetached(["kill", "-TERM"].concat(mine));
                if (other.length) {
                    // los de otros usuarios (root, servicios) piden la contraseña de administrador
                    Ui.authHint = "Para finalizar " + e.name + ".";
                    Quickshell.execDetached(["pkexec", "kill", "-TERM"].concat(other));
                }
                asking = null;
                selKey = "";
            }

            ListModel { id: rowsModel }

            // búsqueda y recuento
            Item {
                id: tools
                // en la franja de la ventana: a la derecha quedan sus botones
                anchors { left: parent.left; right: parent.right; rightMargin: Math.max(0, 124 - (root.width - procView.x - procView.width)); top: parent.top }
                height: 36
                Rectangle {
                    id: search
                    width: Math.min(320, parent.width - (tally.visible ? tally.implicitWidth + 16 : 0)); height: 36; radius: 10
                    color: Theme.alpha(Theme.text, 0.06)
                    border { width: searchInput.activeFocus || Theme.contrast ? 1 : 0; color: searchInput.activeFocus ? Theme.accent : Theme.border }
                    Glyph { id: lens; x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; color: Theme.dim }
                    TextInput {
                        id: searchInput
                        anchors { left: lens.right; leftMargin: 9; right: clearBtn.left; rightMargin: 4; top: parent.top; bottom: parent.bottom }
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Theme.text; selectionColor: Theme.alpha(Theme.accent, 0.4); selectedTextColor: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        Accessible.role: Accessible.EditableText
                        Accessible.name: "Buscar procesos por nombre o PID"
                        onTextChanged: procView.filter = text
                        Keys.onEscapePressed: event => { if (text !== "") text = ""; else event.accepted = false; }
                        Text {
                            visible: !parent.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Buscar por nombre o PID…"
                            color: Theme.dim; font: parent.font
                        }
                    }
                    Item {
                        id: clearBtn
                        visible: searchInput.text !== ""
                        anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                        width: visible ? 26 : 0; height: 26
                        Accessible.role: Accessible.Button
                        Accessible.name: "Borrar la búsqueda"
                        Accessible.onPressAction: searchInput.text = ""
                        Glyph { anchors.centerIn: parent; name: "x"; size: 14; color: Theme.dim }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: searchInput.text = "" }
                    }
                }
                Text {
                    id: tally
                    visible: parent.width > 380
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: !win.s ? "midiendo…" : procView.filter.trim() !== "" ? procView.shown + " de " + win.s.procs.length + " procesos"
                        : win.s.procs.length + " procesos · " + win.s.threads + " hilos"
                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5); features: { "tnum": 1 } }
                }
            }

            // cabecera de la tabla
            Item {
                id: thead
                anchors { left: parent.left; right: parent.right; top: tools.bottom; topMargin: 10 }
                height: 32
                Row {
                    anchors { fill: parent; leftMargin: 64; rightMargin: 6 }
                    Head { width: parent.width - procView.colsW; text: "Nombre"; key: "name"; alignRight: false }
                    Repeater {
                        model: procView.cols
                        Head { required property var modelData; width: modelData.w * procView.colScale; text: modelData.text; key: modelData.key }
                    }
                }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.alpha(Theme.text, Theme.contrast ? 0.5 : 0.1) }
            }

            ListView {
                id: list
                anchors { left: parent.left; right: parent.right; top: thead.bottom; bottom: info.visible ? info.top : parent.bottom }
                clip: true
                model: rowsModel
                boundsBehavior: Flickable.StopAtBounds
                bottomMargin: 10
                delegate: Item {
                    id: row
                    required property string t
                    required property string key
                    required property string name
                    required property string meta
                    required property real cpu
                    required property real mem
                    required property real gpu
                    required property real io
                    required property real net
                    required property string icon
                    required property bool own
                    required property bool group
                    required property bool open
                    required property bool child
                    required property bool killable
                    readonly property bool label: t === "label"
                    readonly property bool sel: !label && key === procView.selKey
                    width: list.width; height: label ? 30 : 40

                    // rótulo de sección
                    Text {
                        visible: row.label
                        x: 8; y: 12
                        text: row.name; color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                    }

                    Rectangle {
                        visible: !row.label
                        anchors.fill: parent
                        radius: 9
                        color: row.sel ? Theme.alpha(Theme.accent, 0.13) : rowArea.containsMouse ? Theme.hover : "transparent"
                        Accessible.role: Accessible.ListItem
                        Accessible.name: row.name + (row.meta ? ", " + row.meta : "") + ", " + procView.cols.map(c => c.text + " " + procView.cellText(c.key, row[c.key])).join(", ")
                        Accessible.selected: row.sel
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent; hoverEnabled: true
                            onClicked: procView.selKey = row.sel ? "" : row.key
                            onDoubleClicked: if (row.group) procView.toggle(row.key.slice(2))
                        }
                        // flecha de desplegar
                        Item {
                            x: 4; width: 22; height: parent.height
                            visible: row.group
                            Accessible.role: Accessible.Button
                            Accessible.name: (row.open ? "Plegar " : "Desplegar ") + row.name
                            Accessible.onPressAction: procView.toggle(row.key.slice(2))
                            Glyph { anchors.centerIn: parent; name: "chevron"; size: 14; color: Theme.dim; rotation: row.open ? 90 : 0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: procView.toggle(row.key.slice(2)) }
                        }
                        // icono de la app (los propios, de trazo, teñidos)
                        AppIcon {
                            visible: !row.child
                            x: 28
                            anchors.verticalCenter: parent.verticalCenter
                            icon: row.icon; own: row.own; accent: row.key === "g:d"
                        }
                        Text {
                            id: nameText
                            anchors { left: parent.left; leftMargin: row.child ? 80 : 64; verticalCenter: parent.verticalCenter }
                            width: Math.min(implicitWidth, Math.max(40, cells.x - x - 12 - (metaText.visible ? Math.min(metaText.implicitWidth + 10, 110) : 0)))
                            elide: Text.ElideRight
                            text: row.name
                            color: row.child ? Theme.alpha(Theme.text, 0.82) : Theme.text
                            font { family: Theme.ui; pixelSize: Theme.px(14); weight: row.child ? Font.Normal : Font.Medium }
                        }
                        Text {
                            id: metaText
                            visible: text !== "" && cells.x > 290      // en estrecho, todo para el nombre
                            anchors { left: nameText.right; leftMargin: 10; baseline: nameText.baseline; right: cells.left; rightMargin: 12 }
                            elide: Text.ElideRight
                            text: row.meta
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5); features: { "tnum": 1 } }
                        }
                        Row {
                            id: cells
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            Repeater {
                                model: procView.cols
                                Cell {
                                    required property var modelData
                                    readonly property real v: row[modelData.key]
                                    width: modelData.w * procView.colScale
                                    text: procView.cellText(modelData.key, v)
                                    heat: procView.cellHeat(modelData.key, v)
                                    dim: v < (modelData.key === "cpu" || modelData.key === "gpu" ? 0.05 : 1)
                                }
                            }
                        }
                    }
                }
            }

            // todo lo de la fila elegida, y «Finalizar»
            Rectangle {
                id: info
                visible: !!procView.sel
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 12 }
                height: infoCol.height + 28
                radius: 12
                color: Theme.alpha(Theme.text, 0.04)
                border { width: 1; color: Theme.alpha(Theme.text, Theme.contrast ? 0.5 : 0.08) }
                readonly property var d: procView.sel || ({ name: "", count: 0, main: { pid: 0, state: "" }, cpu: 0, mem: 0, threads: 0, gpu: 0, vram: 0, rd: 0, wr: 0, rx: 0, tx: 0, io: false, net: false })
                MouseArea { anchors.fill: parent }
                Column {
                    id: infoCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                    spacing: 12
                    Item {
                        width: parent.width; height: 36
                        Column {
                            anchors { left: parent.left; right: endBtn.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            Text { width: parent.width; elide: Text.ElideRight; text: info.d.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold } }
                            Label {
                                width: parent.width; elide: Text.ElideRight
                                text: [info.d.count > 1 ? info.d.count + " procesos · el principal, PID " + info.d.main.pid : "PID " + info.d.main.pid,
                                    procView.selPs.user ? "de " + procView.selPs.user : "", procView.selPs.user ? "abierto hace " + (procView.selPs.secs < 60 ? "menos de 1 min" : win.duration(procView.selPs.secs)) : ""].filter(x => x).join(" · ")
                            }
                        }
                        DlgBtn {
                            id: endBtn
                            visible: procView.selKey !== "g:sys"
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: "Finalizar"; danger: true
                            Accessible.name: "Finalizar " + info.d.name
                            onClicked: procView.finish(procView.selKey)
                        }
                    }
                    Grid {
                        id: infoGrid
                        readonly property real cw: (width - (columns - 1) * 16) / columns
                        width: parent.width
                        columns: width > 700 ? 6 : width > 560 ? 5 : 4
                        columnSpacing: 16; rowSpacing: 8
                        Stat { width: parent.cw; label: "CPU"; value: win.fmt(info.d.cpu, 1) + " %" }
                        Stat { width: parent.cw; label: "Memoria"; value: win.memStr(info.d.mem) }
                        Stat { width: parent.cw; visible: !!win.s && !!win.s.procGpu; label: "Gráfica"; value: win.fmt(info.d.gpu, 0) + " %" }
                        Stat { width: parent.cw; visible: !!win.s && !!win.s.procGpu; label: "Memoria gráfica"; value: info.d.vram > 0 ? win.memStr(info.d.vram) : "Nada" }
                        Stat { width: parent.cw; label: "Lee del disco"; value: info.d.io ? win.rateStr(info.d.rd) : "Sin permiso" }
                        Stat { width: parent.cw; label: "Escribe"; value: info.d.io ? win.rateStr(info.d.wr) : "Sin permiso" }
                        Stat { width: parent.cw; label: "Red, bajada"; value: info.d.net ? win.rateStr(info.d.rx) : "Sin permiso" }
                        Stat { width: parent.cw; label: "Red, subida"; value: info.d.net ? win.rateStr(info.d.tx) : "Sin permiso" }
                        Stat { width: parent.cw; label: "Hilos"; value: String(info.d.threads) }
                        Stat { width: parent.cw; label: "Estado"; value: procView.stateName(info.d.main.state) }
                    }
                    Text {
                        visible: text !== ""
                        width: parent.width; elide: Text.ElideRight; maximumLineCount: 1
                        text: procView.selPs.args
                        color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11.5) }
                        Accessible.role: Accessible.StaticText
                        Accessible.name: "Orden: " + text
                    }
                }
            }
            Text {
                visible: !!win.s && rowsModel.count === 0
                anchors { horizontalCenter: parent.horizontalCenter; top: thead.bottom; topMargin: 40 }
                text: "Ningún proceso coincide con la búsqueda."
                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
            }
        }

        // confirmación antes de finalizar algo del sistema o el propio escritorio
        Rectangle {
            visible: !!procView.asking && win.tab === "procs"
            anchors.fill: parent
            color: Theme.alpha(Theme.window, 0.72)
            MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: procView.asking = null; onWheel: wheel => wheel.accepted = true }
            Rectangle {
                anchors.centerIn: parent
                width: Math.min(440, parent.width - 48); height: askCol.height + 44
                radius: 16
                color: Theme.light ? "#ffffff" : "#15171e"
                border { width: 1; color: Theme.border }
                MouseArea { anchors.fill: parent }
                Column {
                    id: askCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
                    spacing: 10
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: procView.asking ? "¿Finalizar " + procView.asking.name + "?" : ""
                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(17); weight: Font.DemiBold }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3
                        text: !procView.asking ? ""
                            : procView.asking.desktop ? "Es el escritorio de Blakzen: se cerrará la sesión y perderás lo que no hayas guardado en las apps abiertas."
                            : "Es un servicio del sistema: sin él, el equipo puede quedarse sin red, sin sonido o dejar de responder hasta reiniciar. Te pedirá la contraseña de administrador."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                    }
                    Item { width: 1; height: 4 }
                    Row {
                        anchors.right: parent.right
                        spacing: 8
                        DlgBtn { text: "Cancelar"; onClicked: procView.asking = null }
                        DlgBtn { text: "Finalizar"; danger: true; onClicked: procView.kill(procView.asking) }
                    }
                }
            }
        }
    }

    function batStatus(st) {
        return ({ "Charging": "Cargando", "Discharging": "Descargando", "Full": "Cargada", "Not charging": "Sin cargar", "Unknown": "Desconocido" })[st] || st || "";
    }
}
