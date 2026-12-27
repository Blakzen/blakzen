pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Preferencias de Ajustes que viven en Hyprland (teclado, ratón, pantallas).
// Se guardan en ~/.config/blakzen/ajustes.json y se traducen a ~/.config/blakzen/hypr.lua,
// que hyprland.lua carga al arrancar; al cambiarlas se aplican también en caliente.
Singleton {
    id: prefs

    readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/blakzen"
    readonly property alias data: adapter

    // distribuciones de teclado que se ofrecen
    readonly property var layouts: [
        { name: "Español", layout: "es", variant: "" },
        { name: "Español (Latinoamérica)", layout: "latam", variant: "" },
        { name: "Catalán", layout: "es", variant: "cat" },
        { name: "Inglés (EE. UU.)", layout: "us", variant: "" },
        { name: "Inglés internacional", layout: "us", variant: "intl" },
        { name: "Inglés (Reino Unido)", layout: "gb", variant: "" },
        { name: "Francés", layout: "fr", variant: "" },
        { name: "Alemán", layout: "de", variant: "" },
        { name: "Italiano", layout: "it", variant: "" },
        { name: "Portugués", layout: "pt", variant: "" },
        { name: "Portugués (Brasil)", layout: "br", variant: "" }
    ]

    // Solo el escritorio escribe el archivo. Las apps en otro proceso (Proc) lo leen y lo siguen al
    // momento (watchChanges), y lo que cambian se lo mandan al escritorio (send), que lo guarda: así dos
    // procesos no se pisan el archivo entero.
    readonly property bool owner: Proc.core
    FileView {
        id: file
        path: prefs.dir + "/ajustes.json"
        printErrors: false
        watchChanges: !prefs.owner
        onFileChanged: reload()
        onAdapterUpdated: if (!prefs.owner) prefs.changed(); else if (!prefs.merging) writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound && prefs.owner) writeAdapter(); }
        onLoaded: { if (prefs.owner) { prefs.migrate(); prefs.fillMissing(); } else prefs.loadedCopy(); }

        JsonAdapter {
            id: adapter
            property string kbLayout: "es"
            property string kbVariant: ""
            property real mouseSpeed: 0             // -1 … 1 (sensitivity de Hyprland)
            property bool mouseNatural: false
            property bool touchpadNatural: true
            property bool tapToClick: true
            property var numLock: null              // Bloq Num al empezar: null = de serie (encendido en sobremesa)
            property var monitors: ({})             // salida → { mode, scale, vrr, hdr, white, peak }
            // vrr: 0 no, 2 a pantalla completa, 1 siempre, -1 como misc:vrr; hdr: sí o no; white: la barra de brillo con HDR (0-1); peak: nits que da la pantalla
            // notificaciones (no van a Hyprland)
            property bool dnd: false
            property var mutedApps: []
            // energía: minutos sin usar el equipo (0 = nunca)
            property int screenOff: 5
            property bool lockOnIdle: true
            property int suspendBattery: 15
            property int suspendAC: 60
            property string lidAction: "suspend"
            property bool notifSound: true
            property bool fingerUnlock: true        // desbloquear la pantalla con la huella (si hay huellas registradas)
            property bool usbNotify: true          // sonido y aviso al conectar o quitar un aparato USB (Conexiones.qml)
            property bool btBatteryWarn: true       // avisar con poca batería en un dispositivo Bluetooth
            property real kwhPrice: 0               // €/kWh para el coste en Monitor › Consumo (0 = sin poner)
            property var pinned: ["foot", "org.gnome.Nautilus", "firefox", "blakzen-store"]
            // menú de inicio (Ajustes › Barra y menú): «buscador» (el de siempre, centrado) o uno junto al botón
            // de la barra: «clasico» (lista de la A a la Z y ancladas), «columna» (ancladas y, debajo, todas),
            // «tipo» (carpetas por tipo) o «completo» (todas a pantalla completa)
            property string menuStyle: "buscador"
            property var menuPinned: ["firefox", "org.gnome.Nautilus", "foot", "blakzen-store", "blakzen-settings", "blakzen-calculator", "blakzen-monitor"]
            property bool menuRecent: true
            property string menuStart: "ancladas"       // ancladas | todas
            property string menuAllView: "cuadricula"   // en «columna»: cuadricula | lista | tipo
            property bool menuSuper: true               // la tecla Super sola abre el menú elegido
            property bool barButtonText: true           // botón de la barra: logo y «Buscar o abrir…», o solo el logo
            property int desktops: 4                    // escritorios virtuales (1 a 9)
            property bool barDesktops: true             // su indicador en la barra
            property string barWindows: "todos"         // apps abiertas en la barra: de «todos» los escritorios o solo de «este»
            property string powerAction: "ask"
            // fondo: clave del catálogo (Fondos.qml), «lienzo» (el dibujo que sigue al color de acento)
            // o la ruta de una imagen propia
            property string wallpaper: "pliegues"
            // luz nocturna: siempre o de noche (minutos desde las 0:00) y su calidez en kelvin
            property bool nightLight: false
            property bool nightAuto: true
            property int nightFrom: 1260
            property int nightTo: 420
            property int nightTemp: 4000
            // de noche: con la puesta y la salida del sol (Sun) en vez de nightFrom/nightTo
            property bool nightSun: false
            // entrar y salir poco a poco (media hora) en vez de cambiar de golpe
            property bool nightFade: true
            // color por software (ScreenColor.qml): intensidad -1…0,5 (+10 % de serie), brillo y contraste
            // solo para pantallas que no los cambian por sí mismas
            property real colorVibrance: 0.10
            property real colorBrightness: 1
            property real colorContrast: 1
            // copias de la carpeta personal en un disco externo, cada hora con el disco conectado
            property bool backupAuto: true
            // apps en segundo plano que no se muestran en la barra: clave → nombre (para listarlas
            // en Ajustes también cuando no están abiertas)
            property var trayHidden: ({})
            // las demás: «bar» (icono propio en la barra) o «menu» (dentro de ^), por clave; la que no
            // está aquí va a trayNewPlace. trayOrder: orden de las de la barra (de izquierda a derecha)
            property var trayPlace: ({})
            property var trayOrder: []
            property string trayNewPlace: "bar"
            // accesibilidad
            property real textScale: 1              // 1, 1.15, 1.3, 1.5
            property bool highContrast: false
            property bool reduceMotion: false
            property bool screenReader: false
            property real zoomLevel: 2              // último aumento de la lupa
            // panel rápido: qué casillas y barras se ven, en orden (Ajustes → Panel rápido)
            property var quickTiles: prefs.defaultTiles
            property var quickRows: ["volume", "brightness"]
            // versión de quickTiles: al subirla se añade lo nuevo a quien ya tenía su lista guardada
            property int quickTilesVersion: 0
            // barra oculta (asoma al acercar el ratón al borde)
            property bool barHidden: false
            // botón de Tailscale en la barra (si está instalado)
            property bool barTailscale: true
            // modo claro u oscuro según la salida y la puesta del sol (Theme y Sun)
            property bool themeAuto: false
            // automático: «sol» (salida y puesta) u «horario» (oscuro de themeDarkFrom a themeDarkTo)
            property string themeWhen: "sol"
            // cristal de la barra, los paneles y los avisos (Theme): solido | esmerilado | liquido; su
            // transparencia (0-100) y si va también en la barra lateral de Ajustes, Tienda y Monitor
            property string glass: "solido"
            property int glassAmount: 60
            property bool glassWindows: true
            property int themeDarkFrom: 1200
            property int themeDarkTo: 480
            // actualizaciones: buscar solas, en pausa hasta (ms) y lo último que se avisó
            property bool updatesAuto: true
            property real updatesPausedUntil: 0
            property string updatesNotified: ""
            // limpieza automática (bzn-espacio auto, que lee este archivo): días que se deja cada cosa, 0 = nunca
            property bool limpiezaAuto: true
            property int limpiezaPapelera: 30
            property int limpiezaCache: 60
            property int limpiezaDescargas: 0
            property int limpiezaRestos: 30
            property bool avisoEspacio: true
            // encuesta de hardware (Ajustes › Sistema): último envío (ms), si recordarla cada 6 meses
            // y cuándo se recordó por última vez
            property real surveyLast: 0
            property bool surveyRemind: false
            property real surveyAsked: 0
            // barra de captura (Capture.qml): lo último elegido
            property var capture: ({ grabar: false, modo: "area", sonido: false })
        }
    }

    FileView { id: luaFile; path: prefs.dir + "/hypr.lua"; printErrors: false }

    // ── en otro proceso: los cambios van al escritorio ─────────
    // Lo que se cambia aquí se compara con lo que dice el archivo en ese momento: lo que llega al
    // recargarlo es igual a él y no se manda. Esta lectura es aparte y síncrona (la de data va a su
    // ritmo y no siempre avisa al terminar).
    FileView {
        id: raw
        path: file.path
        printErrors: false
        blockLoading: true
        watchChanges: !prefs.owner
        onFileChanged: reload()
    }
    property var base: ({})          // lo último leído del archivo (en JSON por clave)
    property var pending: ({})       // cambiado aquí y todavía sin mandar
    property var inflight: ({})      // mandado, todavía no está en el archivo
    property bool commitPending: false
    // JSON con las claves en orden: el archivo las guarda ordenadas, y sin esto lo mandado (en el orden en que se
    // escribió) nunca parecía igual a lo guardado y se volvía a poner encima de lo que cambiara otro proceso
    function text(v) {
        return JSON.stringify(v, (key, x) => {
            if (Object.prototype.toString.call(x) !== "[object Object]") return x;
            const o = {};
            for (const k of Object.keys(x).sort()) o[k] = x[k];
            return o;
        });
    }
    function loadedCopy() {
        const b = readBase();
        base = b;
        // lo mandado que el archivo todavía no trae se vuelve a poner (si no, una barra que se arrastra
        // saltaría atrás un momento)
        const f = Object.assign({}, inflight);
        for (const k in f) {
            if (b[k] === f[k] || text(adapter[k]) === f[k]) delete f[k];
            else adapter[k] = JSON.parse(f[k]);
        }
        inflight = f;
    }
    function readBase() {
        let j = {};
        try { j = JSON.parse(raw.text()); } catch (e) {}
        const b = {};
        for (const k in j) b[k] = text(j[k]);
        return b;
    }
    // las claves de data (sin funciones ni señales) y sus valores de serie, antes de leer el archivo
    function adapterKeys() {
        const out = [];
        for (const k in adapter) if (k !== "objectName" && typeof adapter[k] !== "function") out.push(k);
        return out;
    }
    property var defaults: ({})
    Component.onCompleted: {
        const d = {};
        for (const k of adapterKeys()) d[k] = text(adapter[k]);
        defaults = d;
    }
    // el escritorio, al empezar: lo que trae una actualización y el archivo aún no tiene se guarda ya con
    // su valor de serie, así las apps en otro proceso lo ven igual que lo demás
    function fillMissing() {
        let j = {};
        try { j = JSON.parse(file.text()) || {}; } catch (e) { return; }
        if (adapterKeys().some(k => !(k in j))) file.writeAdapter();
    }
    function changed() {
        base = readBase();
        const p = Object.assign({}, pending);
        let any = false;
        // también las claves que el archivo aún no tiene (nuevas en una actualización): con su valor de serie
        const keys = Object.keys(base);
        for (const k of adapterKeys()) if (keys.indexOf(k) < 0) keys.push(k);
        for (const k of keys) {
            const v = text(adapter[k]);
            const known = k in p ? p[k] : k in inflight ? inflight[k] : k in base ? base[k] : defaults[k];
            if (v !== known) { p[k] = v; any = true; }
        }
        if (!any) return;
        pending = p;
        sendLater.restart();
    }
    Timer { id: sendLater; interval: 120; onTriggered: prefs.send() }
    function send() {
        if (sender.running) { sendLater.restart(); return; }
        const p = pending, o = {};
        let any = commitPending;
        for (const k in p) { o[k] = JSON.parse(p[k]); any = true; }
        if (!any) return;
        inflight = Object.assign({}, inflight, p);
        pending = {};
        sender.sent = p;
        sender.withCommit = commitPending;
        commitPending = false;
        // (con tiempo máximo: un escritorio colgado no contesta nunca)
        sender.command = ["timeout", "3", "qs", "-c", "blakzen", "ipc", "call", "prefs", "merge", JSON.stringify(o), sender.withCommit ? "true" : "false"];
        sender.running = true;
    }
    Process {
        id: sender
        property var sent: ({})
        property bool withCommit: false
        // sin escritorio (se está volviendo a abrir): se guarda para dentro de un momento. Si sigue sin
        // recogerlo (un escritorio de antes de una actualización, sin «prefs merge», hasta reiniciar),
        // lo guarda la app misma
        property int failures: 0
        onExited: code => {
            if (code === 0) { failures = 0; return; }
            if (++failures >= 2) { failures = 0; prefs.writeHere(sent, withCommit); return; }
            const i = Object.assign({}, prefs.inflight);
            for (const k in sent) if (i[k] === sent[k]) delete i[k];
            prefs.inflight = i;
            prefs.pending = Object.assign({}, sent, prefs.pending);
            if (withCommit) prefs.commitPending = true;
            retry.restart();
        }
    }
    Timer { id: retry; interval: 2000; onTriggered: prefs.send() }
    function writeHere(sent, andCommit) {
        let j = {};
        try { j = JSON.parse(raw.text()) || {}; } catch (e) {}
        for (const k in sent) j[k] = JSON.parse(sent[k]);
        file.setText(JSON.stringify(j, null, 2));
        if (andCommit) applyLua();
        const i = Object.assign({}, inflight);
        for (const k in sent) delete i[k];
        inflight = i;
    }
    property bool merging: false
    // lo que llega de otro proceso (shell.qml, ipc «prefs merge»)
    function merge(json, andCommit) {
        let o = {};
        try { o = JSON.parse(json); } catch (e) { return; }
        // se guarda una vez, con todo puesto: guardando a cada uno, los que venían detrás del primero se
        // perdían (el archivo se estaba escribiendo y el valor nuevo no entraba)
        merging = true;
        for (const k in o) if (k in adapter) adapter[k] = o[k];
        merging = false;
        file.writeAdapter();
        if (andCommit) commit();
    }

    // tipo de equipo (DMI), para el Bloq Num de serie: encendido en sobremesa, apagado en portátiles
    // (muchos llevan el teclado numérico dentro de las letras). La misma lista que windows.lua.
    FileView { id: chassisFile; path: "/sys/class/dmi/id/chassis_type"; printErrors: false }
    readonly property bool desktop: [3, 4, 5, 6, 7, 13, 15, 16, 17, 23, 24, 35].includes(parseInt(chassisFile.text()))
    readonly property bool numLockOn: adapter.numLock === null || adapter.numLock === undefined ? desktop : !!adapter.numLock

    readonly property int desktops: Math.max(1, Math.min(9, adapter.desktops || 4))
    function setDesktops(n) { adapter.desktops = Math.max(1, Math.min(9, n)); commit(); }

    function q(s) { return JSON.stringify(String(s)); }      // cadena válida también en Lua
    function b(v) { return v ? "true" : "false"; }

    function lua() {
        const a = adapter;
        const out = [
            "-- Generado por Ajustes de Blakzen a partir de ajustes.json: no se edita a mano.",
            "hl.config({ input = { kb_layout = " + q(a.kbLayout) + ", kb_variant = " + q(a.kbVariant)
                + ", sensitivity = " + Number(a.mouseSpeed).toFixed(2) + ", natural_scroll = " + b(a.mouseNatural)
                + ", touchpad = { natural_scroll = " + b(a.touchpadNatural) + ", tap_to_click = " + b(a.tapToClick) + " } } })",
            "hl.config({ animations = { enabled = " + b(!a.reduceMotion) + " } })",
            // cuántos escritorios hay, para pasar de uno a otro con el teclado (windows.lua)
            "if blakzen then blakzen.desktops = " + desktops + " end",
            // solo si se ha elegido en Ajustes; si no, manda el de serie de windows.lua
            ...(a.numLock === null || a.numLock === undefined ? [] : ["hl.config({ input = { numlock_by_default = " + b(!!a.numLock) + " } })"]),
            "hl.config({ decoration = { screen_shader = " + q(ScreenColor.shader) + " } })"
        ];
        const m = a.monitors || {};
        for (const name in m)
            out.push("hl.monitor({ output = " + q(name) + ", mode = " + q(m[name].mode || "highrr")
                + ", position = \"auto\", scale = " + (Number(m[name].scale) || 1)
                // Hyprland mezcla cada regla con la que ya tenía esa pantalla: lo que no se nombra se queda como
                // estaba. Lo que nunca se ha tocado no se escribe, pero lo que se quita hay que decirlo
                // min_luminance: Hyprland (0.57) no mira el vrr al comparar reglas y no aplicaría el cambio hasta
                // volver a entrar. Cualquier valor negativo es «el de la pantalla», así que uno distinto por
                // cada vrr hace que lo note sin cambiar nada más
                + ([-1, 0, 1, 2].includes(m[name].vrr) ? ", vrr = " + m[name].vrr + ", min_luminance = " + (-2 - m[name].vrr) : "")
                // sin 10 bits, los degradados en HDR salen a franjas
                + (m[name].hdr ? ", bitdepth = 10, cm = \"hdr\", sdrbrightness = 1.00, sdr_min_luminance = 0.005, sdr_max_luminance = " + whiteNits(name)
                   : m[name].hdr === false ? ", bitdepth = 8, cm = \"srgb\", sdrbrightness = 1.00, sdr_min_luminance = 0.2, sdr_max_luminance = 80" : "") + " })");
        // con una pantalla fija en HDR, el cambio automático la sacaría de él con apps a pantalla completa
        // que no son HDR (y cada cambio de señal puede dejarla en negro un momento)
        if (Object.values(m).some(x => x.hdr)) out.push("hl.config({ render = { cm_auto_hdr = 0 } })");
        return out.join("\n") + "\n";
    }

    // guarda y aplica: se llama después de cambiar cualquier valor de data
    function commit() {
        // en otro proceso lo hace el escritorio, con lo que se le acaba de mandar
        if (!owner) { commitPending = true; sendLater.stop(); send(); return; }
        applyLua();
    }
    function applyLua() {
        const text = lua();
        luaFile.setText(text);
        // sin la línea de comentario: hyprctl tomaría el «--» inicial por una opción
        // el Bloq Num solo al empezar: aplicarlo ahora lo volvería a encender si se ha apagado con la tecla
        Quickshell.execDetached(["hyprctl", "eval", text.split("\n").filter(l => !l.startsWith("--") && !l.includes("numlock_by_default")).join("\n")]);
        const m = adapter.monitors || {}, vrr = Object.keys(m).filter(n => m[n].vrr !== undefined).map(n => n + "=" + m[n].vrr).join();
        if (vrr !== vrrSent) { vrrSent = vrr; vrrAgain.restart(); }
    }
    // Hyprland decide el VRR antes de dar por buena la regla nueva (la aplica al dibujar): repetir la regla
    // de cada pantalla, sin cambiar nada, hace que lo decida otra vez, ya con el valor bueno
    property string vrrSent: ""
    Timer {
        id: vrrAgain
        interval: 500
        onTriggered: {
            const m = adapter.monitors || {};
            Quickshell.execDetached(["hyprctl", "eval", Object.keys(m).filter(n => m[n].vrr !== undefined)
                .map(n => "hl.monitor({ output = " + prefs.q(n) + " })").join("\n")]);
        }
    }

    // ── panel rápido ──────────────────────────────────────────
    // las cuatro primeras son las casillas grandes del panel; el resto, la fila de interruptores
    readonly property var defaultTiles: ["wifi", "bt", "dnd", "night", "mute", "light", "tiling", "awake", "record"]
    // todo lo que puede ir en el panel; lo que se ve y su orden está en data.quickTiles/quickRows
    readonly property var quickCatalog: ({
        tiles: [
            { key: "wifi", name: "Wi-Fi o red" }, { key: "bt", name: "Bluetooth" },
            { key: "dnd", name: "No molestar" }, { key: "mute", name: "Silencio" },
            { key: "mic", name: "Micrófono" }, { key: "light", name: "Modo claro" },
            { key: "night", name: "Luz nocturna" }, { key: "tiling", name: "Ordenar ventanas" },
            { key: "awake", name: "No suspender" }, { key: "record", name: "Grabar pantalla" },
            { key: "monitor", name: "Monitor" }, { key: "zoom", name: "Lupa" }
        ],
        rows: [
            { key: "volume", name: "Volumen" }, { key: "brightness", name: "Brillo" },
            { key: "mic", name: "Micrófono" }
        ]
    })
    // lo que se ve, sin claves desconocidas (de versiones futuras o borradas)
    function quickShown(kind) {
        const known = quickCatalog[kind].map(x => x.key);
        const list = kind === "tiles" ? adapter.quickTiles : adapter.quickRows;
        return (list || []).filter((k, i, a) => known.indexOf(k) >= 0 && a.indexOf(k) === i);
    }
    function setQuickShown(kind, key, on) {
        let list = quickShown(kind).filter(k => k !== key);
        if (on) list.push(key);
        if (kind === "tiles") adapter.quickTiles = list; else adapter.quickRows = list;
    }
    function moveQuick(kind, key, d) {
        const list = quickShown(kind), i = list.indexOf(key), j = i + d;
        if (i < 0 || j < 0 || j >= list.length) return;
        list.splice(i, 1); list.splice(j, 0, key);
        if (kind === "tiles") adapter.quickTiles = list; else adapter.quickRows = list;
    }
    // listas guardadas con versiones anteriores: «Ocultar la barra» y el color de acento ya solo están
    // en Ajustes › Apariencia; quien no había cambiado el orden recibe el nuevo (luz nocturna entre las grandes)
    function migrate() {
        if (adapter.quickTilesVersion >= 3) return;
        const old = ["wifi", "bt", "dnd", "mute", "light", "night", "tiling", "awake", "record"];
        const list = (adapter.quickTiles || []).filter(k => k !== "bar");
        adapter.quickTiles = list.join() === old.join() ? defaultTiles : list;
        adapter.quickRows = (adapter.quickRows || []).filter(k => k !== "accent");
        adapter.quickTilesVersion = 3;
    }
    function resetQuick() {
        adapter.quickTiles = defaultTiles;
        adapter.quickRows = ["volume", "brightness"];
    }

    // apps de la bandeja: la clave es el título (las apps de Electron comparten el mismo id)
    function trayKey(i) { return i.title || i.id || ""; }
    function trayIsHidden(i) { return (adapter.trayHidden || {})[trayKey(i)] !== undefined; }
    function setTrayHidden(key, name, hidden) {
        const m = Object.assign({}, adapter.trayHidden || {});
        if (hidden) m[key] = name; else delete m[key];
        adapter.trayHidden = m;
    }
    // dónde va cada icono de segundo plano: «bar», «menu» (dentro de ^) u «off» (no se muestra).
    // Tailscale entra en la misma lista con la clave «tailscale» (su «off» es barTailscale)
    function trayPlaceOf(key) {
        if (key === "tailscale" && !adapter.barTailscale) return "off";
        if (key !== "tailscale" && (adapter.trayHidden || {})[key] !== undefined) return "off";
        return (adapter.trayPlace || {})[key] || (key === "tailscale" ? "bar" : adapter.trayNewPlace || "bar");
    }
    function setTrayPlace(key, name, place) {
        if (key === "tailscale") adapter.barTailscale = place !== "off";
        else setTrayHidden(key, name, place === "off");
        if (place === "off") return;
        const m = Object.assign({}, adapter.trayPlace || {});
        m[key] = place;
        adapter.trayPlace = m;
    }
    // orden en la barra: las que no están en trayOrder van al final, en el orden en que llegan
    function trayRank(key) {
        const i = (adapter.trayOrder || []).indexOf(key);
        return i < 0 ? 1e6 : i;
    }
    // mueve «key» una posición (dir -1 / +1) dentro de «keys», la lista completa como se ve ahora
    function moveTray(keys, key, dir) {
        const o = keys.slice(), i = o.indexOf(key), j = i + dir;
        if (i < 0 || j < 0 || j >= o.length) return;
        o[i] = o[j]; o[j] = key;
        // las que no se ven ahora conservan su sitio relativo detrás
        adapter.trayOrder = o.concat((adapter.trayOrder || []).filter(k => o.indexOf(k) < 0));
    }
    function setLayout(l) { adapter.kbLayout = l.layout; adapter.kbVariant = l.variant; commit(); }
    function monitorOf(name) { return (adapter.monitors || {})[name] || {}; }
    // con HDR, los nits del blanco en todo lo que no es HDR (Hyprland, de serie, 80: se ve apagado). p: barra
    // de brillo, 0-1 (la guardada si no se dice); nunca a cero, que dejaría la pantalla en negro
    function whiteNits(name, p) {
        const m = monitorOf(name), v = p ?? m.white ?? 1;
        return Math.round(30 + ((m.peak || 400) - 30) * Math.max(0, Math.min(1, v)));
    }
    // value: todo lo de esa pantalla ({ mode, scale, vrr, hdr, white, peak }); sustituye a lo que hubiera
    function setMonitor(name, value) {
        const m = Object.assign({}, adapter.monitors || {});
        m[name] = value;
        adapter.monitors = m;
        commit();
    }
}
