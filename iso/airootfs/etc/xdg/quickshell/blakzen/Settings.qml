import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import QtQuick
import QtQuick.Effects

// Ajustes del sistema: red, pantalla, sonido, apariencia, ventanas, teclado y ratón, fecha y hora, y acerca de.
FloatingWindow {
    id: win
    title: "Ajustes"
    visible: Ui.settingsOpen
    implicitWidth: 1180
    implicitHeight: 780
    // por debajo de esto la barra lateral no deja sitio al contenido
    minimumSize: Qt.size(720, 480)
    surfaceFormat.opaque: false      // para poder poner y quitar el cristal con la ventana abierta
    color: Theme.winGlass ? "transparent" : Theme.window
    onVisibleChanged: if (!visible) Ui.settingsOpen = false; else { query = ""; Qt.callLater(() => focusRail(true)); Updates.readHistory(); }
    // al abrir, el teclado empieza en la sección actual de la barra lateral
    function focusRail(quiet) {
        if (quiet) lastMouse = Date.now();
        if (section === "cuenta" && query === "") { accountRow.forceActiveFocus(); return; }
        const it = railList.itemAt(railModel.findIndex(x => x.key === section));
        if (it) it.take(); else searchInput.forceActiveFocus();
    }

    // Las secciones, en los grupos de la barra lateral. «words» son las palabras por las que también las
    // encuentra el buscador (lo que hay dentro de cada una). La cuenta no va en la lista: tiene su fila arriba.
    readonly property var sections: [
        { key: "cuenta", name: "Cuenta", icon: "user", group: "", words: "usuario nombre contraseña clave perfil administrador sesión huella huellas dedo lector desbloquear" },
        { key: "red", name: "Red", icon: "wifi-3", group: "Conexiones", words: "wifi wi-fi internet cable ethernet vpn wireguard openvpn red oculta redes conexión contraseña del wifi" },
        { key: "bluetooth", name: "Bluetooth", icon: "bluetooth", group: "Conexiones", words: "auriculares altavoz mando ratón teclado inalámbrico emparejar dispositivos cerca" },
        { key: "impresoras", name: "Impresoras", icon: "printer", group: "Conexiones", words: "imprimir impresora cola usb dirección ip escáner página de prueba" },
        { key: "pantalla", name: "Pantalla", icon: "display", group: "Equipo", words: "resolución escala tamaño hercios hz frecuencia monitor brillo contraste saturación intensidad colores vibrance ddc luz nocturna filtro azul noche temperatura de color refresco variable vrr freesync g-sync adaptive sync hdr alto rango dinámico 10 bits" },
        { key: "sonido", name: "Sonido", icon: "volume", group: "Equipo", words: "volumen altavoces auriculares micrófono salida entrada audio silencio" },
        { key: "energia", name: "Energía", icon: "bolt", group: "Equipo", words: "batería suspender apagar pantalla reposo ahorro tapa botón de encendido rendimiento hibernar" },
        { key: "rendimiento", name: "Rendimiento", icon: "gauge", group: "Equipo", words: "benchmark prueba puntuación puntos nota velocidad potencia cuello de botella mejorar ampliar procesador gráfica memoria disco ranuras comparar xmp expo turbo pcie resizable bar juegos uso real límite" },
        { key: "teclado", name: "Teclado y ratón", icon: "keyboard", group: "Equipo", words: "distribución idioma del teclado bloq num bloqueo numérico teclado numérico panel táctil touchpad velocidad del puntero aceleración desplazamiento natural tocar para pulsar" },
        { key: "dispositivos", name: "Dispositivos", icon: "chip", group: "Equipo", words: "controladores drivers nvidia gráfica firmware hardware componentes tarjeta" },
        { key: "apariencia", name: "Apariencia", icon: "palette", group: "Personalizar", words: "modo claro oscuro automático tema color de acento fondo de pantalla foto wallpaper cristal transparencia transparente desenfoque esmerilado líquido blur glass" },
        { key: "barra", name: "Barra y menú", icon: "apps", group: "Personalizar", words: "barra ocultar la barra menú de inicio inicio estilo windows clásico ancladas todas las apps categorías pantalla completa lanzador buscador tecla super botón logo icono recientes iconos bandeja segundo plano escritorios virtuales número indicador" },
        { key: "panel", name: "Panel rápido", icon: "toggles", group: "Personalizar", words: "casillas barras orden interruptores accesos panel de la hora" },
        { key: "ventanas", name: "Ventanas", icon: "windows", group: "Personalizar", words: "mosaico libres ordenar atajos de teclado teclas escritorios colocar" },
        { key: "notificaciones", name: "Notificaciones", icon: "bell", group: "Personalizar", words: "avisos no molestar silenciar apps segundo plano bandeja sonidos" },
        { key: "accesibilidad", name: "Accesibilidad", icon: "accessibility", group: "Personalizar", words: "texto grande tamaño del texto contraste lupa zoom lector de pantalla orca animaciones movimiento" },
        { key: "fecha", name: "Idioma y hora", icon: "clock", group: "Sistema", words: "fecha zona horaria reloj idioma español inglés hora automática región" },
        { key: "apps", name: "Apps y almacenamiento", icon: "apps", group: "Sistema", words: "apps instaladas desinstalar quitar programas opcionales características añadir espacio disco almacenamiento lleno ocupa liberar limpiar limpieza basura caché papelera temporales automática por defecto navegador correo enlaces carpetas archivos fotos vídeos música pdf abrir con predeterminadas" },
        { key: "copias", name: "Copias", icon: "backup", group: "Sistema", words: "copia de seguridad respaldo backup disco usb restaurar volver atrás instantáneas cifrar" },
        { key: "actualizaciones", name: "Actualizaciones", icon: "restart", group: "Sistema", words: "actualizar sistema apps firmware historial paquetes versión nueva reiniciar" },
        { key: "acerca", name: "Sistema", icon: "info", group: "Sistema", words: "acerca de información nombre del equipo versión procesador memoria disco gráfica informe de errores cierres cuelgues fallos encuesta de hardware estadísticas datos anónimos instalar blakzen linux hyprland" }
    ]
    readonly property string section: Ui.settingsSection
    readonly property string sectionName: (sections.find(x => x.key === section) || { name: "Ajustes" }).name
    // si el foco estaba en la barra lateral, sigue a la sección elegida (también al cambiarla desde fuera)
    onSectionChanged: {
        // (el foco dentro de la ventana, aunque ahora mismo el teclado esté en otra)
        if (accountRow.focus) { Qt.callLater(() => focusRail()); return; }
        for (let i = 0; i < railList.count; i++)
            if (railList.itemAt(i)?.focused) { Qt.callLater(() => focusRail()); break; }
    }
    function open(key) { Ui.settingsSection = key; win.actionError = ""; flick.contentY = 0; }

    // ── buscador de la barra lateral ──
    // sin tildes ni mayúsculas: «energia» encuentra «Energía»
    function norm(t) { return String(t).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, ""); }
    property string query: ""
    readonly property var railModel: {
        const q = norm(query).trim().split(/\s+/).filter(w => w);
        if (!q.length) {
            let last = "";
            return sections.filter(x => x.group).map(x => {
                const head = x.group !== last ? x.group : "";
                last = x.group;
                return { key: x.key, name: x.name, icon: x.icon, head: head };
            });
        }
        // primero las que coinciden por el nombre, luego las que lo hacen por lo que contienen
        const byName = [], byWords = [];
        for (const x of sections) {
            const n = norm(x.name), all = n + " " + norm(x.words);
            if (q.every(w => n.indexOf(w) >= 0)) byName.push(x);
            else if (q.every(w => all.indexOf(w) >= 0)) byWords.push(x);
        }
        return byName.concat(byWords).map(x => ({ key: x.key, name: x.name, icon: x.icon, head: "" }));
    }

    // ── teclado y lector de pantalla ──
    // fila de ajuste que contiene un control: su título y explicación dan nombre al control
    function rowOf(item) { for (let p = item; p; p = p.parent) if (p.isSettingRow === true) return p; return null; }
    function rowTitle(item) { const r = rowOf(item); return r ? r.title : ""; }
    function rowText(item) { const r = rowOf(item); return r ? r.subtitle : ""; }
    // al llegar con Tab a un control fuera de la vista, la página se desplaza hasta él
    // (la de la sección, o la lista de la barra lateral si el control es de ella)
    function reveal(item) {
        if (!item) return;
        let f = null;
        for (let p = item.parent; p && !f; p = p.parent) f = p === flick.contentItem ? flick : p === railFlick.contentItem ? railFlick : null;
        if (!f) return;
        const p = item.mapToItem(f.contentItem, 0, 0);
        if (p.y < f.contentY + 12) f.contentY = Math.max(0, p.y - 24);
        else if (p.y + item.height > f.contentY + f.height - 12)
            f.contentY = Math.min(Math.max(0, f.contentHeight - f.height), p.y + item.height - f.height + 24);
    }
    // cuándo se usó el ratón por última vez (o se abrió la ventana): el foco que llega justo después no es del teclado
    property real lastMouse: 0
    property var lastFocused: null
    function shows(key) { return win.visible && win.section === key; }

    // rojo de los errores y avisos, legible también sobre el tema claro
    readonly property color bad: Theme.light ? "#c4302b" : "#ff8a8a"
    // naranja de lo que se puede liberar o quitar (Apps y almacenamiento)
    readonly property color warnInk: Theme.accents[3]

    // ── Apps y almacenamiento (Espacio.qml) ──
    property string appsTab: "instaladas"        // instaladas | opcionales | almacenamiento | limpieza | defecto
    property string appsSort: "tamano"           // tamano | nombre | uso
    property string appsQuery: ""
    property bool appsOld: false                 // solo las que no se abren desde hace meses
    property string appsOpen: ""                 // la app desplegada
    property bool appsDelData: true              // al desinstalar, también sus datos (de serie, sí)
    property string appsAsk: ""                  // «reset:id» o «trash:ruta», a falta de confirmar
    property string optFilter: "todas"
    property string cleanTab: "ahora"
    property bool folderHidden: true             // en Almacenamiento, las carpetas ocultas (con su nombre)
    readonly property string home: Quickshell.env("HOME")
    readonly property string appsView: win.shows("apps") ? appsTab : ""
    onAppsViewChanged: {
        win.appsAsk = "";
        if (appsView === "instaladas") Espacio.readApps();
        else if (appsView === "opcionales") Espacio.readOptional();
        else if (appsView === "almacenamiento") { Espacio.readMeasure(false); Espacio.readClean(); }
        else if (appsView === "limpieza") Espacio.readClean();
    }
    readonly property real appsTotal: Espacio.apps.reduce((a, x) => a + x.bytes + x.datos, 0)
    // las que no se abren desde hace más de 3 meses (y se pueden quitar)
    readonly property var appsStale: Espacio.apps.filter(x => x.quitable && x.ultimoUso && Espacio.now - x.ultimoUso > 90 * 86400)
    readonly property var appsList: {
        const q = norm(appsQuery).trim();
        let l = (appsOld ? appsStale : Espacio.apps).filter(x => !q || norm(x.nombre + " " + x.id).indexOf(q) >= 0);
        if (appsSort === "nombre") l = l.slice().sort((a, b) => a.nombre.localeCompare(b.nombre, "es"));
        else if (appsSort === "uso") l = l.slice().sort((a, b) => (b.ultimoUso || 0) - (a.ultimoUso || 0));
        return l;
    }
    function appDetail(a) {
        const when = a.instalada ? "Instalada el " + Espacio.date(a.instalada) : "Instalada";
        let t = a.origen === "flatpak" ? when + ", de Flathub, " + (a.sistema ? "para todo el equipo." : "solo para tu cuenta.")
              : a.origen === "fabricante" ? when + ", del fabricante, para todo el equipo."
              : a.origen === "sistema" ? when + ", de los repositorios de Arch, para todo el equipo."
              : "Viene con Blakzen: no se quita.";
        if (a.origen === "sistema" && !a.quitable) t = when + ", del sistema. Se quita desde la terminal.";
        if (a.runtime && a.runtimeCompartido > 0)
            t += " Usa " + a.runtime.split("/")[0].split(".").slice(1, 2).join("") + " " + a.runtime.split("/").pop()
               + ", que comparte con " + (a.runtimeCompartido === 1 ? "otra app" : "otras " + a.runtimeCompartido + " apps") + ": se queda.";
        if (a.carpetas.length) t += " Sus datos: " + a.carpetas.map(c => c.replace(win.home, "~")).join(", ") + ".";
        if (a.otras > 0) t += " Trae " + (a.otras === 1 ? "otra app" : a.otras + " apps más") + " en el mismo paquete.";
        return t;
    }
    readonly property var optGroups: {
        const gs = [];
        for (const o of Espacio.optional) {
            if (optFilter === "anadidas" && !o.anadida) continue;
            if (optFilter === "sin" && o.anadida) continue;
            let g = gs.find(x => x.name === o.grupo);
            if (!g) { g = { name: o.grupo, items: [] }; gs.push(g); }
            g.items.push(o);
        }
        return gs;
    }
    // categorías del disco del sistema: color e icono de cada grupo
    function groupColor(g) {
        return ({ apps: Theme.accent, archivos: Theme.accents[1], desarrollo: Theme.accents[2], liberable: win.warnInk,
                  sistema: Theme.second })[g] || Theme.alpha(Theme.text, 0.25);
    }
    function catIcon(k) {
        return ({ videos: "video", imagenes: "image", musica: "music", documentos: "document", descargas: "arrow-down",
                  otrosArchivos: "folder", apps: "gamepad", datos: "apps", desarrollo: "code", cache: "sparkle",
                  papelera: "trash", sistema: "chip", copias: "backup", paquetes: "archive", otros: "disk" })[k] || "folder";
    }
    readonly property var catGroups: [
        { key: "apps", name: "Apps" }, { key: "archivos", name: "Tus archivos" }, { key: "desarrollo", name: "Desarrollo" },
        { key: "sistema", name: "Sistema y copias" }, { key: "liberable", name: "Se puede liberar" }, { key: "otros", name: "Otros" }]
    function groupBytes(g) { return Espacio.measure ? Espacio.measure.categorias.filter(c => c.grupo === g).reduce((a, c) => a + c.bytes, 0) : 0; }
    // lo que se dibuja en la barra: lo medido, o lo usado si es más (Btrfs comprime: lo medido puede pasar de lo usado)
    readonly property real catScale: Espacio.measure ? Math.max(Espacio.measure.total, Espacio.measure.libre + Espacio.measure.categorias.reduce((a, c) => a + c.bytes, 0), 1) : 1
    function openCategory(c) {
        if (c.key === "apps" || c.key === "datos") win.appsTab = "instaladas";
        else if (c.key === "copias") win.open("copias");
        else if (["paquetes", "cache", "papelera"].indexOf(c.key) >= 0 && !c.carpeta) win.appsTab = "limpieza";
        else if (c.carpeta) Espacio.openFolder(c.carpeta, false);
        else if (c.key === "paquetes") win.appsTab = "limpieza";
    }
    function prettyPath(p) {
        if (p === win.home) return "Carpeta personal";
        return p.startsWith(win.home + "/") ? "~/" + p.slice(win.home.length + 1) : p;
    }
    // ancho de una miniatura de fondo: cuatro por fila
    readonly property int thumbW: Math.floor((page.width - 36) / 4)

    readonly property var es: Qt.locale("es_ES")
    function fmt(x, d) { return Number(x).toLocaleString(es, 'f', d); }
    function gb(bytes) { return fmt(bytes / 1e9, bytes >= 1e11 ? 0 : 1) + " GB"; }

    // órdenes que pueden fallar (permisos de polkit): el error se enseña en la sección
    property string actionError: ""
    property bool actionOk: false
    property bool passDone: false
    Process {
        id: action
        property string what: ""
        property var after: null
        property string input: ""
        // lo que necesita por la entrada estándar (chpasswd) se escribe al arrancar y se cierra
        onStarted: if (stdinEnabled) { write(input); stdinEnabled = false; input = ""; }
        stderr: StdioCollector { id: actionErr }
        onExited: code => {
            // pkexec sale con 126 si se cancela o no se autoriza
            win.actionError = code === 0 ? "" : "No se pudo " + what + (code === 126 || /denied|uthoriz/i.test(actionErr.text) ? ": no se autorizó." : ".");
            win.actionOk = code === 0;
            if (after) after();
        }
    }
    // Apariencia: los fondos del catálogo (Fondos.qml) y fotos propias: las que se añaden con el selector
    // (copiadas a ~/.local/share/blakzen/fondos) y las últimas de la carpeta Imágenes
    property var ownPhotos: []
    property var photos: []
    Process {
        id: photoScan
        running: win.shows("apariencia")
        command: ["sh", "-c", "find \"$1\" -maxdepth 1 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) -printf 'u\\t%T@\\t%p\\n' 2>/dev/null | sort -t\"$(printf '\\t')\" -k2 -rn; "
            + "d=$(xdg-user-dir PICTURES 2>/dev/null); [ -n \"$d\" ] && [ \"$d\" != \"$HOME\" ] || d=\"$HOME/Imágenes\"; "
            + "find \"$d\" -maxdepth 3 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) -size +20k -printf 'p\\t%T@\\t%p\\n' 2>/dev/null | sort -t\"$(printf '\\t')\" -k2 -rn | head -24",
            "sh", Fondos.userDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n").filter(x => x.split("\t").length >= 3);
                win.ownPhotos = l.filter(x => x.startsWith("u\t")).map(x => x.split("\t").slice(2).join("\t"));
                win.photos = l.filter(x => x.startsWith("p\t")).map(x => x.split("\t").slice(2).join("\t"));
            }
        }
    }
    // «Añadir foto…»: el selector de archivos del sistema; la copia pasa a ser el fondo
    Process {
        id: pickWall
        command: ["bzn-elegir-fondo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim();
                if (p.startsWith("/")) {
                    Prefs.data.wallpaper = p;
                    photoScan.running = true;
                }
            }
        }
    }
    function removeOwnPhoto(path) {
        Quickshell.execDetached(["rm", "-f", "--", path]);
        win.ownPhotos = win.ownPhotos.filter(p => p !== path);
        if (Prefs.data.wallpaper === path) Prefs.data.wallpaper = Fondos.fallback;
    }

    // Red: formulario de red oculta y archivos de VPN que se pueden importar
    property bool hiddenOpen: false
    property bool hiddenSecured: true
    property bool vpnImportOpen: false
    property var vpnFiles: []
    Process {
        id: vpnFind
        running: win.vpnImportOpen
        command: ["sh", Quickshell.shellDir + "/scripts/vpn-files.sh"]
        stdout: StdioCollector {
            onStreamFinished: win.vpnFiles = text.trim().split("\n").filter(l => l.indexOf("\t") > 0)
                .map(l => ({ kind: l.split("\t")[0], path: l.split("\t")[1] }))
        }
    }
    Connections {
        target: Net
        function onHiddenConnected() { win.hiddenOpen = false; }
    }

    // una orden a medias (puede estar esperando la contraseña): el proceso espera a que acabe (ajustes.qml)
    readonly property bool busy: action.running
    function run(cmd, what, after, input) {
        if (action.running) return;          // una cada vez: la anterior puede estar esperando la contraseña
        Ui.authHint = "Para " + what + ".";
        action.what = what; action.after = after || null; action.command = cmd;
        action.input = input || "";
        action.stdinEnabled = input !== undefined;
        action.running = true;
    }

    // ── piezas ───────────────────────────────────────────────
    component Icon: Image {
        id: ic
        property color tint: Theme.text
        sourceSize { width: 40; height: 40 }
        width: 20; height: 20
        layer.enabled: true
        layer.effect: MultiEffect { colorization: 1; colorizationColor: ic.tint }
    }

    // dibujo de cada estilo del menú de inicio (Barra y menú): pantalla con la barra abajo y el menú
    component MenuSketch: Item {
        id: sk
        property string kind
        readonly property color ink: Theme.light ? Qt.rgba(0.08, 0.09, 0.12, 0.28) : Qt.rgba(0.91, 0.92, 0.95, 0.26)
        readonly property color pin: Theme.alpha(Theme.accent, 0.6)
        readonly property color card: Theme.light ? "#f7f8fa" : "#0b0c11"
        readonly property real u: width / 162           // las medidas, sobre una miniatura de 162 de ancho
        // la barra
        Rectangle { x: 4 * sk.u; y: sk.height - 11 * sk.u; width: sk.width - 8 * sk.u; height: 8 * sk.u; radius: 3 * sk.u; color: Theme.alpha(Theme.text, 0.12) }
        Rectangle { x: 7 * sk.u; y: sk.height - 9 * sk.u; width: 18 * sk.u; height: 4 * sk.u; radius: 2 * sk.u; color: sk.pin }
        // pantalla completa: velo
        Rectangle { visible: sk.kind === "completo"; width: parent.width; height: sk.height - 13 * sk.u; color: Theme.alpha(Theme.bg, 0.5) }
        Rectangle {
            id: frame
            visible: sk.kind !== "completo"
            readonly property var box: sk.kind === "buscador" ? [36, 16, 90, 56] : sk.kind === "clasico" ? [4, 18, 104, 68] : sk.kind === "columna" ? [4, 8, 92, 78] : [4, 12, 100, 74]
            x: box[0] * sk.u; y: box[1] * sk.u; width: box[2] * sk.u; height: box[3] * sk.u
            radius: 6 * sk.u
            color: sk.card
            border { width: 1; color: Theme.alpha(Theme.text, 0.12) }
        }
        // bloques: [x, y, w, h, tipo] (p: app anclada, a: app, l: renglón)
        readonly property var blocks: {
            const out = [], add = (x, y, w, h, t) => out.push([x, y, w, h, t]);
            if (kind === "buscador") {
                add(42, 21, 78, 7, "l");
                for (let i = 0; i < 6; i++) add(43 + i * 13, 35, 9, 9, "p");
                for (let i = 0; i < 3; i++) add(43, 50 + i * 6, 60, 3, "l");
            } else if (kind === "clasico") {
                add(9, 22, 94, 6, "l");
                for (let i = 0; i < 8; i++) add(10, 33 + i * 6, 30, 3, "l");
                add(45, 31, 1, 52, "l");
                for (let i = 0; i < 12; i++) add(50 + (i % 4) * 13, 33 + Math.floor(i / 4) * 13, 9, 9, "p");
                for (let i = 0; i < 2; i++) add(50, 74 + i * 5, 40, 2, "l");
            } else if (kind === "columna") {
                add(9, 12, 82, 6, "l");
                for (let i = 0; i < 12; i++) add(10 + (i % 6) * 13, 22 + Math.floor(i / 6) * 12, 9, 9, "p");
                for (let i = 0; i < 4; i++) add(10 + (i % 2) * 40, 48 + Math.floor(i / 2) * 6, 32, 3, "l");
                for (let i = 0; i < 12; i++) add(10 + (i % 6) * 13, 63 + Math.floor(i / 6) * 11, 9, 9, "a");
            } else if (kind === "tipo") {
                add(9, 16, 90, 6, "l");
                for (let i = 0; i < 7; i++) add(10 + i * 13, 26, 9, 9, "p");
                for (let i = 0; i < 8; i++) add(10 + (i % 4) * 22, 41 + Math.floor(i / 4) * 22, 19, 19, "l");
            } else {
                add(56, 8, 50, 7, "l");
                for (let i = 0; i < 32; i++) add(25 + (i % 8) * 14, 22 + Math.floor(i / 8) * 15, 10, 10, i < 8 ? "p" : "a");
            }
            return out;
        }
        Repeater {
            model: sk.blocks
            Rectangle {
                required property var modelData
                x: modelData[0] * sk.u; y: modelData[1] * sk.u; width: modelData[2] * sk.u; height: modelData[3] * sk.u
                radius: (modelData[4] === "l" && modelData[3] > 10 ? 4 : 2) * sk.u
                color: modelData[4] === "p" ? sk.pin : sk.ink
                opacity: modelData[4] === "l" && modelData[3] > 10 ? 0.5 : 1
            }
        }
    }

    // marca de lo elegido en las tarjetas (modo, fondo): un círculo relleno con el visto dentro
    component Chosen: Rectangle {
        width: 20; height: 20; radius: 10
        color: Theme.accent
        Icon { anchors.centerIn: parent; width: 12; height: 12; source: Qt.resolvedUrl("icons/check-bold.svg"); tint: Theme.onAccent }
    }

    // miniatura de un fondo (de Blakzen, una foto, el lienzo o una foto propia); al pulsarla pasa a ser el fondo.
    // Las fotos añadidas desde aquí llevan una × para quitarlas.
    component WallThumb: Column {
        id: wt
        required property var modelData
        readonly property bool on: Fondos.resolve(Prefs.data.wallpaper) === modelData.key
        readonly property bool removable: modelData.removable === true
        width: win.thumbW
        spacing: 8
        Rectangle {
            id: wtFrame
            width: parent.width; height: Math.round(width * 10 / 16); radius: 10
            color: Theme.bg
            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: wt.modelData.name
            Accessible.checkable: true
            Accessible.checked: wt.on
            Accessible.onPressAction: Prefs.data.wallpaper = wt.modelData.key
            Keys.onSpacePressed: Prefs.data.wallpaper = wt.modelData.key
            Keys.onReturnPressed: Prefs.data.wallpaper = wt.modelData.key
            FocusRing {}
            // la imagen (o el dibujo del lienzo), recortada con las esquinas del marco
            Item {
                anchors.fill: parent
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: wtMask }
                Image {
                    anchors.fill: parent
                    visible: wt.modelData.thumb !== ""
                    source: wt.modelData.thumb
                    sourceSize { width: 344; height: 216 }
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                // el lienzo: su dibujo en pequeño, con el acento actual
                Rectangle {
                    visible: wt.modelData.thumb === ""
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 58 }
                    width: 260; height: 260; radius: 130
                    color: "transparent"
                    border { width: 1.5; color: Theme.alpha(Theme.accent, 0.6) }
                }
            }
            Rectangle { id: wtMask; anchors.fill: parent; radius: wtFrame.radius; visible: false; layer.enabled: true }
            // sin borde propio se perdería sobre la ventana una foto clara (o una oscura)
            Rectangle { anchors.fill: parent; radius: wtFrame.radius; color: "transparent"; border { width: 1; color: Theme.contrast ? Theme.border : Theme.alpha(Theme.text, 0.10) } }
            MouseArea {
                id: wtArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Prefs.data.wallpaper = wt.modelData.key
            }
            // la marca de la elegida (no es un Chosen: un componente en línea dentro de otro que ya usa Icon no carga)
            Rectangle {
                visible: wt.on
                anchors { top: parent.top; right: parent.right; margins: 8 }
                width: 20; height: 20; radius: 10
                color: Theme.accent
                Icon { anchors.centerIn: parent; width: 12; height: 12; source: Qt.resolvedUrl("icons/check-bold.svg"); tint: Theme.onAccent }
            }
            // quitar una foto propia: a la izquierda, para no pisar la marca de la elegida
            Rectangle {
                visible: wt.removable && (wtArea.containsMouse || wtX.containsMouse || wtFrame.activeFocus)
                anchors { top: parent.top; left: parent.left; margins: 7 }
                width: 22; height: 22; radius: 11
                color: wtX.containsMouse ? Theme.alpha("#000000", 0.8) : Theme.alpha("#000000", 0.55)
                Accessible.role: Accessible.Button
                Accessible.name: "Quitar la foto " + wt.modelData.name
                Accessible.onPressAction: win.removeOwnPhoto(wt.modelData.key)
                Icon { anchors.centerIn: parent; width: 12; height: 12; source: Qt.resolvedUrl("icons/x.svg"); tint: "#ffffff" }
                MouseArea {
                    id: wtX
                    anchors { fill: parent; margins: -4 }
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.removeOwnPhoto(wt.modelData.key)
                }
            }
        }
        Text {
            width: parent.width
            elide: Text.ElideMiddle
            text: wt.modelData.name
            color: wt.on ? Theme.text : Theme.dim
            font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: wt.on ? Font.DemiBold : Font.Normal }
        }
    }

    // título de cada sección de fondos («Blakzen», «Montañas»…)
    component WallSection: Text {
        topPadding: 2
        color: Theme.text
        Accessible.role: Accessible.Heading
        Accessible.name: text
        font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold }
    }

    // aro del control que tiene el foco del teclado
    component FocusRing: Rectangle {
        anchors { fill: parent; margins: -3 }
        radius: (parent && parent.radius !== undefined ? parent.radius : 8) + 3
        color: "transparent"
        border { width: 2; color: Theme.accent }
        // solo si el foco llegó con el teclado: al abrir la ventana o al pinchar no se dibuja
        id: ring
        property bool keys: false
        Connections {
            target: ring.parent
            // al volver a la ventana el foco regresa al mismo control: eso no cuenta como llegar con el teclado
            function onActiveFocusChanged() {
                if (!ring.parent.activeFocus) return;
                if (win.lastFocused !== ring.parent) ring.keys = Date.now() - win.lastMouse > 200;
                win.lastFocused = ring.parent;
            }
        }
        visible: parent ? parent.activeFocus && keys : false
        onVisibleChanged: if (visible) win.reveal(parent)
    }

    component Label: Text {
        color: Theme.dim
        topPadding: 10
        leftPadding: 2
        Accessible.role: Accessible.Heading
        Accessible.name: text
        font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
    }

    // explicación de la página (su título va fijo en la cabecera de la ventana)
    component Title: Text {
        property string title
        property string subtitle
        visible: subtitle !== ""
        width: parent ? parent.width : 400
        bottomPadding: 4
        text: subtitle
        wrapMode: Text.WordWrap
        color: Theme.dim
        lineHeight: 1.25
        font { family: Theme.ui; pixelSize: Theme.px(13.5) }
    }

    component Card: Rectangle {
        default property alias content: inner.data
        width: parent ? parent.width : 600
        height: inner.implicitHeight
        radius: 12
        color: Theme.alpha(Theme.text, Theme.light ? 0.035 : 0.04)
        border { width: Theme.contrast ? 1 : 0; color: Theme.border }
        Column { id: inner; width: parent.width }
    }

    component Divider: Rectangle {
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: 16; rightMargin: 16 }
        height: 1
        color: Theme.line
    }

    // fila de ajuste: título y explicación a la izquierda, control a la derecha
    component Setting: Item {
        id: st
        property string title
        property string subtitle
        property bool first: false
        readonly property bool isSettingRow: true
        default property alias control: slot.data
        property alias gap: slot.spacing
        width: parent ? parent.width : 600
        // si el control es ancho (con el texto grande, sobre todo), va debajo del texto y no lo aplasta
        readonly property bool stacked: slot.implicitWidth > (width - 32) * 0.45
        height: stacked ? texts.implicitHeight + slot.implicitHeight + 38 : Math.max(58, texts.implicitHeight + 26)
        Divider { visible: !st.first }
        Column {
            id: texts
            x: 16
            y: st.stacked ? 14 : (st.height - implicitHeight) / 2
            width: (st.stacked ? st.width : slot.x) - 32
            spacing: 3
            Text { width: parent.width; text: st.title; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
            Text { width: parent.width; visible: text !== ""; text: st.subtitle; wrapMode: Text.WordWrap; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
        }
        Row {
            id: slot
            x: st.stacked ? 16 : st.width - 16 - width
            y: st.stacked ? texts.y + texts.implicitHeight + 12 : (st.height - height) / 2
            spacing: 10
        }
    }

    // opción de una lista: se elige con un clic y la elegida lleva una marca
    component Option: Rectangle {
        id: op
        property string title
        property string detail
        property bool selected: false
        property bool first: false
        signal picked()
        width: parent ? parent.width : 600
        height: 46
        radius: 12
        color: opArea.containsMouse ? Theme.hover : "transparent"
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: op.title + (op.detail ? ", " + op.detail : "")
        Accessible.checkable: true
        Accessible.checked: op.selected
        Accessible.focusable: true
        Accessible.onPressAction: op.picked()
        Keys.onSpacePressed: op.picked()
        Keys.onReturnPressed: op.picked()
        FocusRing { anchors.margins: 1 }
        Divider { visible: !op.first && !opArea.containsMouse }
        Text {
            anchors { left: parent.left; leftMargin: 16; right: opDetail.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            text: op.title; elide: Text.ElideRight
            color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(14); weight: op.selected ? Font.DemiBold : Font.Normal }
        }
        Text {
            id: opDetail
            anchors { right: opCheck.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: op.detail; color: Theme.dim
            font { family: Theme.mono; pixelSize: Theme.px(11) }
        }
        Icon {
            id: opCheck
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            source: Qt.resolvedUrl("icons/check.svg"); tint: Theme.accent
            width: 18; height: 18
            opacity: op.selected ? 1 : 0
        }
        MouseArea { id: opArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: op.picked() }
    }

    component Switch: Rectangle {
        id: sw
        property bool checked: false
        property string label: ""          // sin él, el título de su fila
        signal toggled()
        width: 42; height: 24; radius: 12
        activeFocusOnTab: true
        Accessible.role: Accessible.CheckBox
        Accessible.name: sw.label || win.rowTitle(sw)
        Accessible.description: win.rowText(sw)
        Accessible.checkable: true
        Accessible.checked: sw.checked
        Accessible.focusable: true
        Accessible.onPressAction: sw.toggled()
        Accessible.onToggleAction: sw.toggled()
        Keys.onSpacePressed: sw.toggled()
        Keys.onReturnPressed: sw.toggled()
        FocusRing {}
        color: checked ? Theme.accent : Theme.alpha(Theme.text, 0.18)
        Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
        Rectangle {
            y: 3; x: sw.checked ? sw.width - width - 3 : 3
            width: 18; height: 18; radius: 9
            color: sw.checked ? Theme.onAccent : "#ffffff"
            Behavior on x { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled() }
    }

    component Slider: Item {
        id: sl
        property real value: 0
        property real from: 0
        property real to: 1
        signal moved(real v)
        readonly property real frac: Math.max(0, Math.min(1, (value - from) / (to - from)))
        width: 240; height: 24
        property real radius: 6
        activeFocusOnTab: true
        Accessible.role: Accessible.Slider
        Accessible.name: win.rowTitle(sl) + ", " + Math.round(sl.frac * 100) + " %"
        Accessible.focusable: true
        Keys.onLeftPressed: sl.moved(Math.max(sl.from, sl.value - (sl.to - sl.from) / 20))
        Keys.onRightPressed: sl.moved(Math.min(sl.to, sl.value + (sl.to - sl.from) / 20))
        Keys.onDownPressed: sl.moved(Math.max(sl.from, sl.value - (sl.to - sl.from) / 20))
        Keys.onUpPressed: sl.moved(Math.min(sl.to, sl.value + (sl.to - sl.from) / 20))
        FocusRing {}
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 3; color: Theme.line }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * sl.frac; height: 5; radius: 3; color: Theme.accent }
        Rectangle {
            x: (parent.width - width) * sl.frac
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 8; color: Theme.accent
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function set(mx) { sl.moved(sl.from + Math.max(0, Math.min(1, mx / width)) * (sl.to - sl.from)); }
            onPressed: mouse => set(mouse.x)
            onPositionChanged: mouse => { if (pressed) set(mouse.x); }
        }
    }

    // fila con una barra que ocupa todo el ancho de la tarjeta: el título arriba y debajo icono (o texto
    // inicial), la barra y la cifra (o texto final). Así no se queda a medias ni se sale con el texto grande.
    component Level: Item {
        id: lv
        property string title
        property string subtitle
        property bool first: false
        property string icon: ""           // icono a la izquierda de la barra
        property string lead: ""           // o un texto («Lenta»)
        property string tail: ""           // cifra o texto a la derecha («40 %», «Rápida»)
        property string tailWidest: ""     // la cifra más ancha posible, para que la barra no baile
        property alias value: lvSlider.value
        property alias from: lvSlider.from
        property alias to: lvSlider.to
        signal moved(real v)
        readonly property bool isSettingRow: true
        width: parent ? parent.width : 600
        height: lvTexts.implicitHeight + 14 + 10 + 24 + 14
        Divider { visible: !lv.first }
        Column {
            id: lvTexts
            x: 16; y: 14; width: lv.width - 32
            spacing: 3
            Text { width: parent.width; text: lv.title; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
            Text { width: parent.width; visible: text !== ""; text: lv.subtitle; wrapMode: Text.WordWrap; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
        }
        Item {
            id: lvStart
            x: 16; y: lvTexts.y + lvTexts.implicitHeight + 10
            width: lv.icon ? 18 : lvLead.implicitWidth; height: 24
            Icon { visible: lv.icon !== ""; anchors.centerIn: parent; width: 18; height: 18; source: lv.icon ? Qt.resolvedUrl("icons/" + lv.icon + ".svg") : ""; tint: Theme.dim }
            Text { id: lvLead; visible: !lv.icon; anchors.verticalCenter: parent.verticalCenter; text: lv.lead; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
        }
        TextMetrics { id: lvWide; text: lv.tailWidest; font: lvTail.font }
        Text {
            id: lvTail
            anchors { right: parent.right; rightMargin: 16; verticalCenter: lvStart.verticalCenter }
            width: Math.max(implicitWidth, lvWide.width)
            horizontalAlignment: lv.tailWidest ? Text.AlignRight : Text.AlignLeft
            text: lv.tail; color: Theme.dim
            font { family: lv.tailWidest ? Theme.mono : Theme.ui; pixelSize: Theme.px(12) }
        }
        Slider {
            id: lvSlider
            anchors { left: lvStart.right; leftMargin: lvStart.width ? 14 : 0; right: lvTail.left; rightMargin: lv.tail ? 14 : 0; verticalCenter: lvStart.verticalCenter }
            onMoved: v => lv.moved(v)
        }
    }

    // selector desplegable dentro de una tarjeta: enseña lo elegido y abre la lista debajo
    component Picker: Rectangle {
        id: pk
        property string text
        property bool open: false
        signal clicked()
        width: Math.max(150, pkText.implicitWidth + 50); height: 34; radius: 10
        activeFocusOnTab: visible && enabled
        opacity: enabled ? 1 : 0.5
        Accessible.role: Accessible.ComboBox
        Accessible.name: win.rowTitle(pk) + ", " + pk.text
        Accessible.focusable: true
        Accessible.onPressAction: pk.clicked()
        Keys.onSpacePressed: pk.clicked()
        Keys.onReturnPressed: pk.clicked()
        FocusRing {}
        color: pkArea.containsMouse || pk.open ? Theme.alpha(Theme.text, 0.12) : Theme.alpha(Theme.text, 0.07)
        Text { id: pkText; x: 14; anchors.verticalCenter: parent.verticalCenter; text: pk.text; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
        Icon { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 14; height: 14; source: Qt.resolvedUrl("icons/chevron.svg"); rotation: pk.open ? -90 : 90; tint: Theme.dim }
        MouseArea { id: pkArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pk.clicked() }
    }

    // casilla de una lista de datos que se pueden marcar o no (encuesta de hardware)
    component Check: Rectangle {
        id: ck
        property bool checked: false
        property string label
        signal toggled()
        width: 20; height: 20; radius: 6
        activeFocusOnTab: true
        Accessible.role: Accessible.CheckBox
        Accessible.name: ck.label
        Accessible.checkable: true
        Accessible.checked: ck.checked
        Accessible.focusable: true
        Accessible.onPressAction: ck.toggled()
        Accessible.onToggleAction: ck.toggled()
        Keys.onSpacePressed: ck.toggled()
        Keys.onReturnPressed: ck.toggled()
        FocusRing {}
        color: checked ? Theme.accent : "transparent"
        border { width: checked ? 0 : 1.5; color: Theme.alpha(Theme.text, 0.35) }
        Icon { visible: ck.checked; anchors.centerIn: parent; width: 12; height: 12; source: Qt.resolvedUrl("icons/check-bold.svg"); tint: Theme.onAccent }
        MouseArea { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: ck.toggled() }
    }

    // selector en píldoras para pocas opciones
    // una hora del día que se cambia de media en media hora
    component TimeBox: Rectangle {
        id: tb
        property int minutes: 0
        signal changed(int m)
        anchors.verticalCenter: parent.verticalCenter
        width: 116; height: 34; radius: 9
        color: Theme.hover
        activeFocusOnTab: true
        Accessible.role: Accessible.SpinBox
        Accessible.name: NightLight.clock(tb.minutes)
        Accessible.description: win.rowTitle(tb) + ". Flechas arriba y abajo: media hora más o menos."
        Accessible.focusable: true
        Keys.onUpPressed: tb.changed((tb.minutes + 30) % 1440)
        Keys.onDownPressed: tb.changed((tb.minutes + 1410) % 1440)
        FocusRing {}
        Text {
            anchors.centerIn: parent
            text: NightLight.clock(tb.minutes)
            color: Theme.text
            font { family: Theme.mono; pixelSize: Theme.px(13); weight: Font.Medium }
        }
        Repeater {
            model: [-30, 30]
            Rectangle {
                required property int modelData
                x: modelData < 0 ? 3 : tb.width - width - 3
                anchors.verticalCenter: parent.verticalCenter
                width: 28; height: 28; radius: 7
                color: stepArea.containsMouse ? Theme.alpha(Theme.text, 0.08) : "transparent"
                Text { anchors.centerIn: parent; text: parent.modelData < 0 ? "−" : "+"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(16) } }
                MouseArea {
                    id: stepArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: tb.changed((tb.minutes + parent.modelData + 1440) % 1440)
                }
            }
        }
    }

    component Segmented: Row {
        id: seg
        property var options: []          // [{ label, value }]
        property var current
        signal picked(var value)
        spacing: 4
        Repeater {
            model: seg.options
            Rectangle {
                required property var modelData
                readonly property bool on: modelData.value === seg.current
                width: segText.implicitWidth + 24; height: 32; radius: 9
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.label
                Accessible.description: win.rowTitle(seg)
                Accessible.checkable: true
                Accessible.checked: on
                Accessible.focusable: true
                Accessible.onPressAction: seg.picked(modelData.value)
                Keys.onSpacePressed: seg.picked(modelData.value)
                Keys.onReturnPressed: seg.picked(modelData.value)
                FocusRing {}
                // el elegido, teñido y sin contorno
                color: on ? Theme.alpha(Theme.accent, Theme.contrast ? 0.3 : 0.16) : segArea.containsMouse ? Theme.hover : Theme.alpha(Theme.text, 0.05)
                Text { id: segText; anchors.centerIn: parent; text: modelData.label; color: on ? Theme.accent : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: on ? Font.DemiBold : Font.Medium } }
                MouseArea { id: segArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: seg.picked(modelData.value) }
            }
        }
    }

    // nota de 0 a 10 en una barra, con la marca de la gama media (el 7)
    component GradeBar: Rectangle {
        id: gb
        property real grade: 0
        height: 6; radius: 3
        color: Theme.alpha(Theme.text, Theme.contrast ? 0.25 : 0.1)
        Rectangle { width: Math.max(gb.grade > 0 ? 6 : 0, gb.width * gb.grade / 10); height: 6; radius: 3; color: gb.grade < 5 ? win.warnInk : Theme.accent }
        Rectangle { x: gb.width * 0.7 - 1; y: -4; width: 2; height: 14; radius: 1; color: Theme.text }
    }

    // flecha para subir o bajar una fila del panel rápido
    component QuickMove: Rectangle {
        id: mv
        property var item
        property bool up
        property bool can
        property var action: null         // otra lista (iconos de la barra): función(dir)
        width: 30; height: 30; radius: 9
        opacity: can ? 1 : 0.3
        color: mvArea.containsMouse && can ? Theme.hover : "transparent"
        activeFocusOnTab: can && visible
        Accessible.role: Accessible.Button
        Accessible.name: (up ? "Subir " : "Bajar ") + (item ? item.title : "")
        Accessible.focusable: true
        Accessible.onPressAction: go()
        Keys.onSpacePressed: go()
        Keys.onReturnPressed: go()
        FocusRing {}
        function go() { if (!can) return; if (action) action(up ? -1 : 1); else Prefs.moveQuick(item.kind, item.key, up ? -1 : 1); }
        Icon { anchors.centerIn: parent; source: Qt.resolvedUrl("icons/chevron.svg"); width: 16; height: 16; rotation: mv.up ? -90 : 90; tint: Theme.dim }
        MouseArea { id: mvArea; anchors.fill: parent; hoverEnabled: true; cursorShape: mv.can ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: mv.go() }
    }

    // fila del panel rápido: interruptor para que salga y flechas para subirla o bajarla
    component QuickItem: Setting {
        id: qi
        property string kind
        property string key
        property bool shown
        property bool canUp
        property bool canDown
        QuickMove { visible: qi.shown; item: qi; up: true; can: qi.canUp; anchors.verticalCenter: parent.verticalCenter }
        QuickMove { visible: qi.shown; item: qi; up: false; can: qi.canDown; anchors.verticalCenter: parent.verticalCenter }
        Switch { checked: qi.shown; label: qi.title; anchors.verticalCenter: parent.verticalCenter
                 onToggled: Prefs.setQuickShown(qi.kind, qi.key, !qi.shown) }
    }

    component Button: Rectangle {
        id: btn
        property string text
        property bool primary: false
        property bool warn: false           // lo que quita algo (desinstalar): naranja
        signal clicked()
        width: Math.max(96, btnText.implicitWidth + 30); height: 34; radius: 10
        activeFocusOnTab: visible && enabled
        // deshabilitado: se ve apagado y no responde (enabled también apaga su MouseArea)
        opacity: enabled ? 1 : 0.45
        Accessible.role: Accessible.Button
        Accessible.name: btn.text
        Accessible.description: win.rowTitle(btn)
        Accessible.focusable: true
        Accessible.onPressAction: btn.clicked()
        Keys.onSpacePressed: btn.clicked()
        Keys.onReturnPressed: btn.clicked()
        FocusRing {}
        color: primary ? Theme.accent : warn ? Theme.alpha(win.warnInk, btnArea.containsMouse ? 0.26 : 0.16)
             : btnArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
        Text { id: btnText; anchors.centerIn: parent; text: btn.text; color: btn.primary ? Theme.onAccent : btn.warn ? win.warnInk : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
        MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
    }

    // valor de solo lectura a la derecha de una fila
    // campo de texto con su marco (contraseñas, nombres)
    component Field: Rectangle {
        id: fld
        property alias text: fldInput.text
        property alias input: fldInput
        property string placeholder
        property bool password: false
        signal accepted()
        width: 240; height: 36; radius: 9
        color: Theme.hover
        border { width: 1; color: fldInput.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
        TextInput {
            id: fldInput
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            echoMode: fld.password ? TextInput.Password : TextInput.Normal
            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14) }
            clip: true
            onAccepted: fld.accepted()
            activeFocusOnTab: true
            // «Por su dirección, 192.168.1.50», «Contraseña, Otra vez»
            Accessible.name: [win.rowTitle(fld), fld.placeholder].filter(t => t).join(", ")
            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: fld.placeholder; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
        }
    }

    // un dato de la ficha del equipo: nombre a la izquierda y valor a la derecha, siempre en una línea
    // (si no cabe, se corta con «…»)
    component Spec: Item {
        id: sp
        property string title
        property string value
        property bool first: false
        readonly property bool isSettingRow: true
        width: parent ? parent.width : 600
        height: 46
        Divider { visible: !sp.first }
        Text {
            id: spTitle
            x: 16; anchors.verticalCenter: parent.verticalCenter
            text: sp.title; color: Theme.text
            font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
        }
        Text {
            id: spValue
            anchors { left: spTitle.right; leftMargin: 24; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            text: sp.value; elide: Text.ElideRight; horizontalAlignment: Text.AlignRight
            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
        }
    }

    component Value: Text {
        color: Theme.dim
        horizontalAlignment: Text.AlignRight
        font { family: Theme.ui; pixelSize: Theme.px(14) }
    }

    component Error: Text {
        visible: text !== ""
        width: parent ? parent.width : 400
        wrapMode: Text.WordWrap
        color: win.bad
        font { family: Theme.ui; pixelSize: Theme.px(13) }
    }

    // ── datos: copias ────────────────────────────────────────
    // Discos externos conectados (USB o extraíbles), sin el del sistema ni el USB de la versión en vivo.
    property var backupDisks: []
    property string backupConfirm: ""      // disco que se va a borrar, pendiente de confirmar
    property string backupNote: ""
    // iconos de segundo plano para Ajustes › Apariencia: las apps de la bandeja abiertas, las que
    // se dejaron de mostrar alguna vez, Tailscale y TailRemote. Primero las de la barra, en su orden (el mismo
    // que en la barra), luego las de ^ y al final las que no se muestran
    readonly property var trayApps: {
        const out = {}, hidden = Prefs.data.trayHidden || {};
        let n = 0;
        for (const i of SystemTray.items.values) {
            const k = Prefs.trayKey(i) || "app";
            if (!out[k]) out[k] = { key: k, name: i.title || i.tooltipTitle || i.id || "App", open: true, n: n++ };
        }
        if (Tailscale.installed) out.tailscale = { key: "tailscale", name: "Tailscale", open: true, n: n++ };
        if (TailRemote.installed) out.tailremote = { key: "tailremote", name: "TailRemote", open: true, n: n++ };
        for (const k in hidden) if (!out[k]) out[k] = { key: k, name: hidden[k], open: false, n: n++ };
        const rank = { bar: 0, menu: 1, off: 2 };
        return Object.values(out).map(a => Object.assign(a, { place: Prefs.trayPlaceOf(a.key) }))
            .sort((a, b) => rank[a.place] - rank[b.place]
                || (a.place === "bar" ? Prefs.trayRank(a.key) - Prefs.trayRank(b.key) || a.n - b.n : a.name.localeCompare(b.name)));
    }
    readonly property var trayBarKeys: trayApps.filter(a => a.place === "bar").map(a => a.key)
    property bool backupEncrypt: true      // al preparar un disco nuevo, cifrarlo (lo normal)
    property string backupAskPass: ""      // disco cifrado de otro equipo: se pide su contraseña
    Process {
        id: disksRead
        // NAME hace falta para que lsblk anide las particiones dentro de su disco
        command: ["lsblk", "-J", "-b", "-o", "NAME,PATH,SIZE,VENDOR,MODEL,TRAN,HOTPLUG,RM,TYPE,FSTYPE,LABEL,MOUNTPOINTS"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    const all = JSON.parse(text).blockdevices || [];
                    const mounts = d => [].concat(d.mountpoints || [], ...(d.children || []).map(c => c.mountpoints || []));
                    const system = ["/", "/boot", "/home", "/run/archiso/bootmnt"];
                    list = all.filter(d => d.type === "disk" && (d.tran === "usb" || d.hotplug || d.rm)
                                        && !mounts(d).some(m => system.indexOf(m) >= 0))
                              .map(d => ({
                                  path: d.path,
                                  name: win.diskName(d.vendor, d.model),
                                  size: d.size,
                                  ready: (d.children || []).some(c => c.label === "Copias Blakzen"),
                                  encrypted: (d.children || []).some(c => c.label === "Copias Blakzen" && c.fstype === "crypto_LUKS")
                              }));
                } catch (e) {}
                win.backupDisks = list;
            }
        }
    }
    Timer {
        interval: 3000; repeat: true; triggeredOnStart: true
        running: win.shows("copias")
        onTriggered: { Backup.refresh(); if (!Backup.configured && !disksRead.running) disksRead.running = true; }
    }
    // «SanDisk Extreme», sin espacios de relleno ni el fabricante repetido
    function diskName(vendor, model) {
        const v = (vendor || "").trim().replace(/\s+/g, " "), m = (model || "").trim().replace(/\s+/g, " ").replace(/_/g, " ");
        return (m.toLowerCase().startsWith(v.toLowerCase()) ? m : (v + " " + m).trim()) || "Disco externo";
    }
    function sizeLabel(b) { return b >= 1e12 ? (b / 1e12).toFixed(1).replace(".", ",") + " TB" : Math.round(b / 1e9) + " GB"; }
    // la contraseña va por la entrada del proceso, nunca en la orden (se vería en la lista de procesos)
    Process {
        id: backupUse
        property string secret: ""
        property string disk: ""
        stdinEnabled: true
        onStarted: { write(secret + "\n"); secret = ""; stdinEnabled = false; }
        stdout: StdioCollector {
            onStreamFinished: {
                const last = text.trim().split("\n").pop() || "";
                if (last === "ERROR CONTRASEÑA") {          // cifrado y sin la contraseña en este equipo
                    win.backupAskPass = backupUse.disk;
                    win.backupNote = "";
                } else {
                    win.backupNote = last.startsWith("ERROR ") ? last.slice(6) + "." : "";
                    if (!win.backupNote) { win.backupConfirm = ""; win.backupAskPass = ""; }
                }
                Backup.refresh();
            }
        }
    }
    function useDisk(path, encrypt, pass) {
        if (backupUse.running) return;
        win.backupNote = "";
        backupUse.secret = pass || "";
        backupUse.disk = path;
        backupUse.stdinEnabled = true;
        backupUse.command = ["bzn-copias", "usar", path].concat(encrypt ? ["cifrar"] : []);
        backupUse.running = true;
    }

    // ── datos: impresoras ────────────────────────────────────
    // Las de la red y las USB modernas (ipp-usb) salen solas y se usan sin controladores.
    property var printers: []
    property bool printersLoaded: false
    property string printerNote: ""
    property string printerAddr: ""
    Process {
        id: printersRead
        command: ["python3", Quickshell.shellDir + "/scripts/printers.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.printers = JSON.parse(text); } catch (e) { win.printers = []; }
                win.printersLoaded = true;
            }
        }
    }
    Timer {
        interval: 4000; repeat: true; triggeredOnStart: true
        running: win.shows("impresoras")
        onTriggered: if (!printersRead.running) printersRead.running = true
    }
    // órdenes de usuario (sin contraseña): predeterminada, página de prueba, vaciar la cola
    Process {
        id: printerAct
        property string ok: ""
        property string fail: ""
        stderr: StdioCollector { id: printerErr }
        onExited: code => {
            win.printerNote = code === 0 ? ok : fail + (printerErr.text.trim() ? " (" + printerErr.text.trim().split("\n")[0] + ")" : "");
            printersRead.running = true;
        }
    }
    function printerDo(cmd, ok, fail) {
        if (printerAct.running) return;
        win.printerNote = "";
        printerAct.ok = ok; printerAct.fail = fail; printerAct.command = cmd;
        printerAct.running = true;
    }
    function printerState(p) {
        const bits = [];
        if (p.default) bits.push("Predeterminada");
        bits.push(p.state === "busy" ? "Imprimiendo" : p.state === "stopped" ? "Detenida" : "Lista");
        if (p.jobs > 0) bits.push(p.jobs === 1 ? "1 trabajo en cola" : p.jobs + " trabajos en cola");
        if (p.reason && /error|jam|empty|low|open|offline/.test(p.reason))
            bits.push(/jam/.test(p.reason) ? "Papel atascado" : /media-empty/.test(p.reason) ? "Sin papel"
                    : /toner|marker|ink/.test(p.reason) ? "Poca tinta o tóner" : /door|cover|open/.test(p.reason) ? "Tapa abierta"
                    : /offline/.test(p.reason) ? "No responde" : "Revisa la impresora");
        return bits.join(" · ");
    }
    // nombre de cola a partir de la dirección (lpadmin solo admite letras, números y _)
    function printerQueue(addr) { return "Impresora_" + addr.replace(/[^A-Za-z0-9]+/g, "_").replace(/^_+|_+$/g, ""); }
    function addPrinter() {
        const a = win.printerAddr.trim();
        if (!/^[A-Za-z0-9.:\-\[\]]+$/.test(a)) { win.actionError = "Escribe solo la dirección, por ejemplo 192.168.1.50."; return; }
        const host = a.indexOf(":") > 0 && a.indexOf("[") < 0 && a.split(":").length > 2 ? "[" + a + "]" : a;
        win.run(["pkexec", "lpadmin", "-p", win.printerQueue(a), "-E", "-v", "ipp://" + host + "/ipp/print", "-m", "everywhere"],
                "añadir la impresora", () => { if (win.actionOk) { win.printerAddr = ""; win.printerNote = "Impresora añadida."; } printersRead.running = true; });
    }

    // ── datos: pantalla ──────────────────────────────────────
    property var monitors: []
    Process {
        id: monRead
        running: win.shows("pantalla")
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { win.monitors = JSON.parse(text).filter(m => !m.disabled); } catch (e) {} } }
    }
    // los nits que dice dar cada pantalla con HDR (EDID, bloque «HDR Static Metadata»): hasta ahí llega la barra
    // de brillo con HDR. El menor entre el máximo y el sostenido a pantalla completa, que es lo que da un blanco
    property var peaks: ({})
    Process {
        running: win.shows("pantalla")
        command: ["sh", "-c", "for d in /sys/class/drm/card*-*; do echo ${d##*/} $(od -An -v -tu1 $d/edid 2>/dev/null); done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const line of text.split("\n")) {
                    const [con, ...b] = line.trim().split(/\s+/), nits = win.edidPeak(b.map(Number));
                    if (nits) out[con.replace(/^card\d+-/, "")] = nits;
                }
                win.peaks = out;
                // con el HDR puesto desde antes de que se guardara este dato
                for (const o in out) {
                    const v = Prefs.monitorOf(o);
                    if (v.hdr && !v.peak) Prefs.setMonitor(o, Object.assign({}, v, { peak: out[o] }));
                }
            }
        }
    }
    function edidPeak(b) {
        for (let e = 128; e + 127 < b.length; e += 128) {
            if (b[e] !== 2) continue;
            for (let i = e + 4; i < e + b[e + 2]; i += (b[i] & 31) + 1) {
                if (b[i] >> 5 !== 7 || b[i + 1] !== 6) continue;
                const len = b[i] & 31, nits = [len >= 4 ? b[i + 4] : 0, len >= 5 ? b[i + 5] : 0].filter(v => v).map(v => 50 * Math.pow(2, v / 32));
                return nits.length ? Math.round(Math.max(200, Math.min(600, ...nits))) : 0;
            }
        }
        return 0;
    }
    // poner o quitar el HDR de una pantalla: al ponerlo, con el brillo que ya tenía
    function toggleHdr(m, on) {
        const d = Ddc.find(m.name), p = d ? Ddc.percent(d, "brightness") : -1;
        changeMonitor(m, modeOf(m), m.scale, on ? { hdr: true, white: p >= 0 ? p : 1, peak: peaks[m.name] || 400 } : { hdr: false });
    }
    Timer { id: monRefresh; interval: 900; onTriggered: monRead.running = true }
    function modeOf(m) { return m.width + "x" + m.height + "@" + Number(m.refreshRate).toFixed(2); }
    // modos de una salida, uno por tamaño y frecuencia redondeada (60,00 y 59,94 son «60 Hz»: se queda
    // la más alta), de mayor a menor. Se guardan como hoy: «2560x1440@164.83».
    function modes(m) {
        const seen = {}, out = [];
        const all = (m.availableModes || []).map(s => /^(\d+)x(\d+)@([\d.]+)/.exec(s)).filter(r => r)
            .map(r => ({ value: r[1] + "x" + r[2] + "@" + Number(r[3]).toFixed(2), w: +r[1], h: +r[2], hz: Number(r[3]) }))
            .sort((a, b) => b.w * b.h - a.w * a.h || b.w - a.w || b.hz - a.hz);
        for (const x of all) {
            const key = x.w + "x" + x.h + "@" + Math.round(x.hz);
            if (!seen[key]) { seen[key] = true; out.push(x); }
        }
        // sin lista (alguna pantalla virtual), al menos el modo actual
        return out.length ? out : [{ value: modeOf(m), w: m.width, h: m.height, hz: Number(m.refreshRate) }];
    }
    // los tamaños, sin repetir (el primer modo de cada uno es su frecuencia más alta)
    function sizes(list) { return list.filter((x, i) => list.findIndex(y => y.w === x.w && y.h === x.h) === i); }
    function rates(list, w, h) { return list.filter(x => x.w === w && x.h === h); }
    function resLabel(w, h) { return w + " × " + h; }
    function hzLabel(hz) { return Math.round(hz) + " Hz"; }

    // un cambio de resolución, escala, refresco variable o HDR se deshace solo si no se confirma (por si la pantalla queda en negro)
    property var pending: null
    property int pendingLeft: 0
    Timer {
        id: revertTimer
        interval: 1000; repeat: true
        onTriggered: if (--win.pendingLeft <= 0) win.revertMonitor()
    }
    // more: lo demás que cambia ({ vrr } o { hdr }); lo que no se diga se queda como está
    function changeMonitor(m, mode, scale, more) {
        const now = Prefs.monitorOf(m.name);
        const before = pending ? pending.value : Object.assign({}, now, { mode: modeOf(m), scale: m.scale });
        // para deshacer algo que no se había tocado nunca hay que decir su valor de serie (ver Prefs.lua)
        for (const k in more || {}) if (before[k] === undefined) before[k] = { vrr: -1, hdr: false }[k];
        pending = { name: pending ? pending.name : m.name, value: before };
        Prefs.setMonitor(m.name, Object.assign({}, now, { mode: mode, scale: scale }, more || {}));
        pendingLeft = 15; revertTimer.restart();
        monRefresh.restart();
    }
    function revertMonitor() {
        revertTimer.stop();
        if (pending) Prefs.setMonitor(pending.name, pending.value);
        pending = null;
        monRefresh.restart();
    }
    function keepMonitor() { revertTimer.stop(); pending = null; }
    property string openMonitor: ""      // lista desplegada: «salida|res» (resoluciones) o «salida|hz» (frecuencias)

    // brillo: Brightness.qml
    property bool readBacklight: win.shows("pantalla")
    onReadBacklightChanged: if (readBacklight) Brightness.read()

    // ── datos: sonido ────────────────────────────────────────
    readonly property var audioNodes: Pipewire.nodes.values.filter(n => n.audio && !n.isStream)
    readonly property var sinks: audioNodes.filter(n => n.isSink)
    readonly property var sources: audioNodes.filter(n => !n.isSink)
    PwObjectTracker { objects: win.visible ? win.audioNodes : [] }
    function nodeName(n) { return n.description || n.nickname || n.name; }

    // ── datos: fecha y hora ──────────────────────────────────
    property string tz: ""
    property bool ntp: false
    property bool ntpSynced: false
    property var zones: []
    Process {
        id: tdRead
        running: win.shows("fecha")
        command: ["timedatectl", "show", "-p", "Timezone", "-p", "NTP", "-p", "NTPSynchronized"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const l of text.trim().split("\n")) {
                    const [k, v] = l.split("=");
                    if (k === "Timezone") win.tz = v;
                    else if (k === "NTP") win.ntp = v === "yes";
                    else if (k === "NTPSynchronized") win.ntpSynced = v === "yes";
                }
            }
        }
    }
    Process {
        running: win.shows("fecha") && win.zones.length === 0
        command: ["timedatectl", "list-timezones"]
        stdout: StdioCollector { onStreamFinished: win.zones = text.trim().split("\n").filter(z => z.indexOf("/") > 0) }
    }
    function readTime() { tdRead.running = true; }
    SystemClock { id: clock; precision: SystemClock.Seconds; enabled: win.shows("fecha") }

    // ── datos: acerca de ─────────────────────────────────────
    property var about: ({})
    Process {
        running: win.shows("acerca")
        command: ["sh", "-c", [
            ". /etc/os-release; echo \"os=$NAME\"; echo \"ver=${IMAGE_VERSION:-$BUILD_ID}\"",
            "echo \"host=$(cat /etc/hostname 2>/dev/null)\"",
            "echo \"cpu=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//')\"",
            "echo \"cores=$(nproc)\"",
            "echo \"mem=$(awk '/MemTotal/{print $2 * 1024}' /proc/meminfo)\"",
            "echo \"gpu=$(lspci -mm 2>/dev/null | grep -E '\"(VGA|3D|Display)' | head -1 | awk -F'\"' '{print $4 \" \" $6}')\"",
            "echo \"disk=$(df -B1 --output=size,avail / | tail -1 | tr -s ' ' ' ' | sed 's/^ //')\"",
            "echo \"kernel=$(uname -r)\"",
            "echo \"hypr=$(hyprctl version 2>/dev/null | head -1 | awk '{print $2}')\"",
            // los sobremesa montados por piezas no traen modelo («System Product Name»…): entonces, la placa
            "d=/sys/class/dmi/id; p=$(cat $d/product_name 2>/dev/null); case \"$p\" in ''|*'Product Name'*|*'To be filled'*|*'Default string'*|*'O.E.M'*) m=\"$(cat $d/board_vendor 2>/dev/null) $(cat $d/board_name 2>/dev/null)\" ;; *) m=\"$(cat $d/sys_vendor 2>/dev/null) $p\" ;; esac; echo \"model=$(echo $m)\"",
            "echo \"live=$([ -d /run/archiso ] && echo 1)\""
        ].join("; ")]
        stdout: StdioCollector {
            onStreamFinished: {
                const a = {};
                for (const l of text.split("\n")) { const i = l.indexOf("="); if (i > 0) a[l.slice(0, i)] = l.slice(i + 1); }
                win.about = a;
            }
        }
    }

    // ── datos: encuesta de hardware (bzn-encuesta) ───────────
    // Se ve exactamente lo que se mandaría y se elige por bloques. Idioma y teclado va sin marcar: dice
    // de dónde es uno y, junto con el resto, ayuda más que nada a distinguir un equipo.
    readonly property var surveyBlocks: [
        { key: "procesador", name: "Procesador", on: true },
        { key: "grafica", name: "Gráfica", on: true },
        { key: "memoria", name: "Memoria", on: true },
        { key: "pantallas", name: "Pantallas", on: true },
        { key: "disco", name: "Disco", on: true },
        { key: "sistema", name: "Sistema", on: true },
        { key: "equipo", name: "Portátil o sobremesa", on: true },
        { key: "idioma", name: "Idioma y teclado", on: false }
    ]
    property bool surveyOpen: false
    property var surveyData: null           // el JSON de «bzn-encuesta datos»
    property var surveyPick: ({})           // bloque → se envía
    property bool surveyCan: false          // hay destino configurado
    property string surveyNote: ""          // «Copiada…», o el error al enviar
    onSurveyOpenChanged: if (surveyOpen) {
        const p = {};
        for (const b of surveyBlocks) p[b.key] = b.on;
        surveyPick = p; surveyNote = ""; surveyRead.running = true; surveyDest.running = true;
    }
    Process {
        id: surveyRead
        command: ["bzn-encuesta", "datos"]
        stdout: StdioCollector { onStreamFinished: { try { win.surveyData = JSON.parse(text); } catch (e) { win.surveyData = {}; } } }
    }
    Process {
        id: surveyDest
        command: ["bzn-encuesta", "destino"]
        onExited: code => win.surveyCan = code === 0
    }
    // lo que se envía o se copia: solo los bloques marcados
    function surveyPayload() {
        const o = { formato: surveyData ? surveyData.formato : 1 };
        for (const b of surveyBlocks) if (surveyPick[b.key] && surveyData && surveyData[b.key] !== undefined) o[b.key] = surveyData[b.key];
        return o;
    }
    readonly property int surveyCount: surveyBlocks.filter(b => surveyPick[b.key]).length
    // el dato tal cual, legible: listas una por línea, objetos «clave: valor · …»
    function surveyText(v) {
        if (v === null || v === undefined) return "No se pudo leer.";
        if (Array.isArray(v)) return v.length ? v.map(x => surveyText(x)).join("\n") : "Ninguno";
        if (typeof v === "object") return Object.keys(v).map(k => k + ": " + surveyText(v[k])).join(" · ");
        if (typeof v === "boolean") return v ? "sí" : "no";
        return v === "" ? "—" : String(v);
    }
    function surveySetPick(key, on) { const p = Object.assign({}, surveyPick); p[key] = on; surveyPick = p; }
    function surveyCopy() {
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", JSON.stringify(surveyPayload(), null, 2)]);
        surveyNote = "Copiada al portapapeles.";
    }
    Process {
        id: surveySend
        stderr: StdioCollector { id: surveyErr }
        onExited: code => {
            if (code === 0) { Prefs.data.surveyLast = Date.now(); win.surveyNote = ""; win.surveyOpen = false; }
            else win.surveyNote = "No se pudo enviar" + (surveyErr.text.trim() ? ": " + surveyErr.text.trim().split("\n").pop() : ".");
        }
    }
    function surveySubmit() {
        if (surveySend.running || !surveyCan || !surveyCount) return;
        surveyNote = "";
        surveySend.command = ["bzn-encuesta", "enviar"].concat(surveyBlocks.filter(b => surveyPick[b.key]).map(b => b.key));
        surveySend.running = true;
    }
    // (el recordatorio de cada 6 meses lo da el escritorio, shell.qml: esta ventana no siempre está abierta)

    // ── datos: informes de cierres del escritorio (bzn-escritorio los guarda, bzn-informe los lista) ──
    // Se guardan solos y no se envían nunca solos: «Ver» abre el texto tal cual se mandaría.
    property var reports: []                // [{ file, date (ms), what, sent }], del más nuevo al más viejo
    property bool reportsCan: false         // hay destino configurado (bzn-informe destino)
    property string reportNote: ""          // «Copiado…», «Enviado…» o el error al enviar
    readonly property bool reportsShown: win.shows("acerca")
    onReportsShownChanged: if (reportsShown) { reportNote = ""; reportsRead.running = true; reportsDest.running = true; }
    Process {
        id: reportsRead
        command: ["bzn-informe", "lista"]
        stdout: StdioCollector {
            onStreamFinished: win.reports = text.split("\n").filter(l => l.indexOf("\t") > 0).map(l => {
                const f = l.split("\t");
                return { file: f[0], date: (+f[1] || 0) * 1000, what: f[2] || "Informe", sent: f[3] === "1" };
            })
        }
    }
    Process {
        id: reportsDest
        command: ["bzn-informe", "destino"]
        onExited: code => win.reportsCan = code === 0
    }
    Process {
        id: reportSend
        stderr: StdioCollector { id: reportErr }
        onExited: code => {
            win.reportNote = code === 0 ? "Enviado. Gracias: con esto se puede arreglar."
                : "No se pudo enviar" + (reportErr.text.trim() ? ": " + reportErr.text.trim().split("\n").pop() : ".");
            reportsRead.running = true;
        }
    }
    function reportSubmit(file) {
        if (reportSend.running || !reportsCan) return;
        reportNote = "";
        reportSend.command = ["bzn-informe", "enviar", file];
        reportSend.running = true;
    }
    function reportCopy(file) {
        Quickshell.execDetached(["sh", "-c", "wl-copy < \"$1\"", "sh", file]);
        reportNote = "Copiado al portapapeles: pégalo donde quieras mandarlo.";
    }
    Process {
        id: reportsDel
        command: ["bzn-informe", "borrar"]
        onExited: { win.reportNote = ""; reportsRead.running = true; }
    }

    // ── datos: copias del sistema (bzn-instantanea, solo con Btrfs) ──
    property bool snapsAvailable: false
    property var snaps: []                  // [{ name, date, why }]
    property string snapAsk: ""             // la copia a la que se va a volver (pide confirmación)
    property string snapRestored: ""        // fecha de la copia ya preparada: falta reiniciar
    Process {
        id: snapRead
        running: win.shows("copias")
        command: ["sh", "-c", "findmnt -nro FSTYPE /; bzn-instantanea lista"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n").filter(x => x.length);
                win.snapsAvailable = l.shift() === "btrfs";
                win.snaps = l.map(x => { const p = x.split("\t"); return { name: p[0], date: p[1] || p[0], why: p[2] || "" }; });
            }
        }
    }

    // ── datos: cuenta ────────────────────────────────────────
    readonly property string login: Quickshell.env("USER") ?? ""
    property string fullName: ""
    Process {
        id: nameRead
        running: win.shows("cuenta")
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        stdout: StdioCollector { onStreamFinished: win.fullName = text.trim() }
    }

    // ── datos: idioma ────────────────────────────────────────
    readonly property var languages: [
        { code: "es_ES", name: "Español (España)" }, { code: "ca_ES", name: "Català" }, { code: "gl_ES", name: "Galego" },
        { code: "eu_ES", name: "Euskara" }, { code: "en_US", name: "English (US)" }, { code: "en_GB", name: "English (UK)" },
        { code: "fr_FR", name: "Français" }, { code: "de_DE", name: "Deutsch" }, { code: "it_IT", name: "Italiano" },
        { code: "pt_PT", name: "Português (Portugal)" }, { code: "pt_BR", name: "Português (Brasil)" }
    ]
    property string lang: ""
    Process {
        id: langRead
        running: win.shows("fecha")
        command: ["sh", "-c", "localectl status | sed -n 's/.*LANG=\\([^ ]*\\).*/\\1/p' | head -1"]
        stdout: StdioCollector { onStreamFinished: win.lang = text.trim().replace(/\.UTF-8$/i, "") }
    }
    property string langAtStart: ""
    property bool langOpen: false
    onLangChanged: if (!langAtStart) langAtStart = lang

    // ── datos: apps por defecto ──────────────────────────────
    // cada tipo: los tipos de archivo que cubre, las apps instaladas que los abren y la elegida
    readonly property var appKinds: [
        { key: "web", name: "Navegador", mimes: ["x-scheme-handler/https", "x-scheme-handler/http", "text/html"] },
        { key: "files", name: "Archivos", mimes: ["inode/directory"] },
        { key: "mail", name: "Correo", mimes: ["x-scheme-handler/mailto"] },
        { key: "image", name: "Imágenes", mimes: ["image/png", "image/jpeg", "image/webp", "image/gif"] },
        { key: "video", name: "Vídeo", mimes: ["video/mp4", "video/x-matroska", "video/webm"] },
        { key: "audio", name: "Música", mimes: ["audio/mpeg", "audio/flac", "audio/ogg"] },
        { key: "pdf", name: "PDF", mimes: ["application/pdf"] },
        { key: "text", name: "Texto", mimes: ["text/plain"] }
    ]
    property var appChoices: ({})        // key → { current, apps: [ids] }
    Process {
        id: appsRead
        running: win.shows("apps")
        command: [Quickshell.shellDir + "/scripts/default-apps.sh"].concat(win.appKinds.map(k => k.key + "=" + k.mimes.join(",")))
        stdout: StdioCollector {
            onStreamFinished: {
                const c = {};
                for (const l of text.trim().split("\n")) {
                    const [k, cur, apps] = l.split("|");
                    c[k] = { current: cur || "", apps: (apps || "").trim().split(" ").filter(a => a) };
                }
                win.appChoices = c;
            }
        }
    }
    function appName(id) {
        const e = DesktopEntries.byId(id.replace(/\.desktop$/, ""));
        return e ? e.name : id.replace(/\.desktop$/, "");
    }
    function setDefault(kind, id) {
        Quickshell.execDetached(["xdg-mime", "default", id].concat(kind.mimes));
        const c = Object.assign({}, appChoices); c[kind.key] = Object.assign({}, c[kind.key], { current: id }); appChoices = c;
    }

    // ── datos: actualizaciones (Updates.qml) ─────────────────
    function ago(ms) {
        if (!ms) return "nunca";
        const m = Math.round((Date.now() - ms) / 60000);
        if (m < 1) return "ahora mismo";
        if (m < 60) return "hace " + m + " min";
        const h = Math.round(m / 60);
        if (h < 24) return "hace " + h + (h === 1 ? " hora" : " horas");
        const d = Math.round(h / 24);
        return d === 1 ? "ayer" : "hace " + d + " días";
    }
    function longDate(ms) { return Qt.locale("es_ES").toString(new Date(ms), "d 'de' MMMM, HH:mm"); }
    property bool updAll: false        // lista del sistema entera o solo el principio
    property string benchOpen: ""      // pieza desplegada en Rendimiento
    property string benchUse: "dia"    // uso elegido en Rendimiento: dia | juegos | trabajo
    property bool btUnnamed: false     // Bluetooth: enseñar también los dispositivos sin nombre
    // si alguna actualización del sistema toca lo que arranca o está en uso, se instala al reiniciar
    readonly property bool updNeedsReboot: Updates.system.some(u => Updates.critical.test(u.name))

    // ── datos: dispositivos (bzn-dispositivos) ──────────────
    property var devices: []           // [{ type, name, driver, ok }]
    property var drivers: []           // [{ key, name, pkgs, why, installed }]
    property var fwDevices: []         // [{ name, version }]
    property bool devLoading: false
    property string devInstalling: ""
    property bool devReboot: false
    readonly property var devTypes: ({
        video: ["Gráfica", "display"], red: ["Red por cable", "ethernet"], wifi: ["Wifi", "wifi-3"], sonido: ["Sonido", "speaker"],
        bluetooth: ["Bluetooth", "bluetooth"], camara: ["Cámara", "display"], huella: ["Lector de huellas", "lock"],
        impresora: ["Impresora", "printer"], almacenamiento: ["Almacenamiento", "backup"], entrada: ["Teclado, ratón…", "keyboard"],
        otro: ["Otro", "chip"]
    })
    // La primera lectura tarda (fwupd arranca y repasa el hardware): se hace en segundo plano un rato
    // después de entrar, y al abrir la sección ya está. Al abrirla se vuelve a leer sin borrar lo que hay.
    property bool devRead0: false
    Timer { interval: 30000; running: true; onTriggered: devRead.running = true }
    Connections {
        target: win
        function onSectionChanged() { if (win.shows("dispositivos")) devRead.running = true; }
        function onVisibleChanged() { if (win.shows("dispositivos")) devRead.running = true; }
    }
    Process {
        id: devRead
        command: ["bzn-dispositivos", "lista"]
        onRunningChanged: if (running && !win.devRead0) win.devLoading = true
        stdout: StdioCollector {
            onStreamFinished: {
                const d = [], x = [], f = [];
                for (const l of text.split("\n")) {
                    const p = l.split("|");
                    if (p[0] === "DISP") d.push({ type: p[1], name: p[2], driver: p[3], ok: p[4] === "ok", nocompat: p[4] === "nocompat" });
                    else if (p[0] === "EXTRA") x.push({ key: p[1], name: p[2], pkgs: p[3], why: p[4], installed: p[5] === "1" });
                    else if (p[0] === "FIRMWARE") f.push({ name: p[1], version: p[2] });
                }
                const order = Object.keys(win.devTypes);
                win.devices = d.sort((a, b) => order.indexOf(a.type) - order.indexOf(b.type));
                win.drivers = x; win.fwDevices = f; win.devLoading = false; win.devRead0 = true;
            }
        }
    }
    function installDriver(key) {
        devInstalling = key;
        run(["pkexec", "/usr/local/bin/bzn-dispositivos", "instalar", key], "instalar el controlador", () => {
            devInstalling = "";
            if (actionOk) { devReboot = devReboot || key === "nvidia" || key === "broadcom"; devRead.running = true; }
            if (key === "huella") Huellas.refresh();
        });
    }

    // ── ventana ──────────────────────────────────────────────
    WinGlass { side: rail }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.settingsOpen = false
        // sin ningún control con el foco (tras pinchar en una zona vacía), Tab vuelve a la barra lateral
        Keys.onTabPressed: win.focusRail()
        Keys.onBacktabPressed: win.focusRail()
        // el ratón quita el aro del foco hasta que se vuelva a usar el teclado
        PointHandler { onActiveChanged: win.lastMouse = Date.now() }

        // Ctrl+F: al buscador
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) { searchInput.forceActiveFocus(); searchInput.selectAll(); event.accepted = true; }
        }

        // barra lateral: buscador, la cuenta y las secciones en cuatro grupos
        Rectangle {
            id: rail
            // panel redondeado dentro de la ventana, sin barra de título encima (WinChrome)
            // (con cristal, franja entera hasta el borde de la ventana: WinGlass)
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: Theme.winGlass ? 0 : 8 }
            width: Theme.winGlass ? 236 : 250
            radius: 12
            color: Theme.winGlass ? "transparent" : Theme.sidebar
            border { width: Theme.contrast ? 1 : 0; color: Theme.sidebarEdge }

            // buscador: filtra por el nombre de la sección y por lo que contiene; Intro abre la primera
            Rectangle {
                id: searchBox
                x: 10; y: Theme.winGlass ? 14 : 10
                width: parent.width - 20; height: 36; radius: 10
                color: Theme.sideTile
                border { width: searchInput.activeFocus ? 2 : Theme.contrast ? 1 : 0; color: searchInput.activeFocus ? Theme.accent : Theme.border }
                Icon { id: searchIcon; x: 11; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; source: Qt.resolvedUrl("icons/search.svg"); tint: Theme.sideDim }
                TextInput {
                    id: searchInput
                    anchors { left: searchIcon.right; leftMargin: 9; right: searchClear.visible ? searchClear.left : parent.right; rightMargin: 8; top: parent.top; bottom: parent.bottom }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                    selectionColor: Theme.alpha(Theme.accent, 0.35); selectedTextColor: Theme.text
                    clip: true
                    activeFocusOnTab: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Buscar en Ajustes"
                    Accessible.description: win.query === "" ? "" : win.railModel.length ? win.railModel.length + " resultados. Intro abre " + win.railModel[0].name + "." : "Sin resultados."
                    text: win.query
                    onTextChanged: { if (win.query !== text) win.query = text; railFlick.contentY = 0; }
                    // Intro abre la primera coincidencia; flecha abajo pasa a la lista; Esc borra la búsqueda
                    onAccepted: if (win.query !== "" && win.railModel.length) { win.open(win.railModel[0].key); win.query = ""; Qt.callLater(() => win.focusRail()); }
                    Keys.onDownPressed: { const it = railList.itemAt(0); if (it) it.take(); }
                    Keys.onEscapePressed: event => { if (win.query !== "") win.query = ""; else event.accepted = false; }
                    Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar en Ajustes…"; color: Theme.sideDim; font: parent.font }
                }
                Rectangle {
                    id: searchClear
                    visible: win.query !== ""
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    width: 22; height: 22; radius: 11
                    color: clearArea.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Borrar la búsqueda"
                    Accessible.onPressAction: win.query = ""
                    Icon { anchors.centerIn: parent; width: 12; height: 12; source: Qt.resolvedUrl("icons/x.svg"); tint: Theme.sideDim }
                    MouseArea { id: clearArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { win.query = ""; searchInput.forceActiveFocus(); } }
                }
            }

            // la cuenta: inicial, nombre y «Cuenta»; abre su sección
            Rectangle {
                id: accountRow
                readonly property bool on: win.section === "cuenta"
                readonly property string who: win.fullName || win.login
                anchors { left: searchBox.left; right: searchBox.right; top: searchBox.bottom; topMargin: 8 }
                height: 44; radius: 9
                color: on ? (Theme.contrast ? Theme.alpha(Theme.accent, 0.28) : Theme.sideTileOn) : accountArea.containsMouse ? Theme.hover : "transparent"
                activeFocusOnTab: true
                Accessible.role: Accessible.PageTab
                Accessible.name: "Cuenta: " + who
                Accessible.selectable: true
                Accessible.selected: on
                Accessible.focusable: true
                Accessible.onPressAction: win.open("cuenta")
                Keys.onSpacePressed: win.open("cuenta")
                Keys.onReturnPressed: win.open("cuenta")
                Keys.onUpPressed: searchInput.forceActiveFocus()
                Keys.onDownPressed: { const it = railList.itemAt(0); if (it) { it.pick(); it.take(); } }
                FocusRing {}
                Rectangle {
                    id: accountDot
                    x: 8; anchors.verticalCenter: parent.verticalCenter
                    width: 30; height: 30; radius: 15
                    color: Theme.alpha(Theme.accent, 0.16)
                    Text { anchors.centerIn: parent; text: accountRow.who.charAt(0).toUpperCase(); color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Bold } }
                }
                Column {
                    anchors { left: accountDot.right; leftMargin: 10; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    Text { width: parent.width; elide: Text.ElideRight; text: accountRow.who; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
                    Text { text: "Cuenta"; color: Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                }
                MouseArea { id: accountArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.open("cuenta") }
            }

            // la lista ocupa todo el ancho del panel y deja el margen dentro: el recorte (clip) no se come
            // los bordes del fondo de la elegida ni el aro del foco, tampoco en la primera ni en la última
            Flickable {
                id: railFlick
                anchors { left: parent.left; right: parent.right; top: accountRow.bottom; topMargin: 2; bottom: parent.bottom; bottomMargin: 6 }
                contentHeight: railCol.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: railCol
                    x: searchBox.x; y: 2
                    width: searchBox.width
                    Text {
                        visible: win.query !== "" && win.railModel.length === 0
                        width: parent.width; topPadding: 14; leftPadding: 10; rightPadding: 10
                        wrapMode: Text.WordWrap
                        text: "Nada con «" + win.query.trim() + "»."
                        color: Theme.sideDim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Item { visible: win.query !== "" && win.railModel.length > 0; width: 1; height: 8 }
                    Repeater {
                        id: railList
                        model: win.railModel
                        Item {
                            id: railEntry
                            required property var modelData
                            required property int index
                            readonly property bool on: win.section === modelData.key
                            readonly property bool focused: railItem.focus
                            readonly property int headH: modelData.head ? Math.max(32, railHead.implicitHeight + 4) : 0
                            width: railCol.width; height: headH + railItem.height + 2
                            function pick() { win.open(modelData.key); }
                            function take() { railItem.forceActiveFocus(); }
                            // etiqueta del grupo («Conexiones», «Equipo»…)
                            Text {
                                id: railHead
                                visible: railEntry.modelData.head !== ""
                                x: 12; y: railEntry.headH - height - 4
                                text: railEntry.modelData.head
                                color: Theme.sideDim
                                Accessible.role: Accessible.Heading
                                Accessible.name: text
                                font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                            }
                            Rectangle {
                                id: railItem
                                y: railEntry.headH
                                width: parent.width; height: Math.max(36, railName.implicitHeight + 14); radius: 9
                                // flechas: sección anterior o siguiente (y la abre); Tab: a su contenido.
                                // Con una búsqueda en marcha las flechas solo recorren los resultados, e Intro abre.
                                activeFocusOnTab: railEntry.on || (win.query !== "" && railEntry.index === 0)
                                Accessible.role: Accessible.PageTab
                                Accessible.name: railEntry.modelData.name
                                Accessible.selectable: true
                                Accessible.selected: railEntry.on
                                Accessible.focusable: true
                                Accessible.onPressAction: railEntry.pick()
                                function go(d) {
                                    const i = railEntry.index + d;
                                    if (i < 0) { if (win.query !== "") searchInput.forceActiveFocus(); else { win.open("cuenta"); accountRow.forceActiveFocus(); } return; }
                                    const it = railList.itemAt(Math.min(railList.count - 1, i));
                                    if (win.query === "") it.pick();
                                    it.take();
                                }
                                Keys.onUpPressed: go(-1)
                                Keys.onDownPressed: go(1)
                                Keys.onSpacePressed: railEntry.pick()
                                Keys.onReturnPressed: railEntry.pick()
                                // escribir con el foco en la lista empieza una búsqueda
                                Keys.onPressed: event => {
                                    if (event.text.length === 1 && event.text > " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                                        searchInput.forceActiveFocus(); win.query += event.text; searchInput.cursorPosition = searchInput.text.length; event.accepted = true;
                                    }
                                }
                                FocusRing { anchors.margins: -1 }
                                // la elegida: casilla más marcada, sin tinte de acento (salvo con alto contraste)
                                color: railEntry.on ? (Theme.contrast ? Theme.alpha(Theme.accent, 0.28) : Theme.sideTileOn) : railArea.containsMouse ? Theme.hover : "transparent"
                                Icon {
                                    id: railIcon
                                    x: 12; anchors.verticalCenter: parent.verticalCenter
                                    source: Qt.resolvedUrl("icons/" + railEntry.modelData.icon + ".svg")
                                    tint: Theme.text
                                    width: 17; height: 17
                                }
                                Text {
                                    id: railName
                                    anchors { left: railIcon.right; leftMargin: 11; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight
                                    text: railEntry.modelData.name
                                    color: Theme.text
                                    font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: railEntry.on ? Font.DemiBold : Font.Normal }
                                }
                                MouseArea {
                                    id: railArea
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { railEntry.pick(); railEntry.take(); }
                                }
                            }
                        }
                    }
                }
            }
        }

        // cabecera: el título de la página, fijo arriba junto a los botones de la ventana (WinChrome)
        Text {
            id: header
            anchors { left: rail.right; leftMargin: 28; right: parent.right; rightMargin: 130 }
            y: Math.round((chrome.strip - height) / 2)
            elide: Text.ElideRight
            text: win.sectionName
            color: Theme.text
            Accessible.role: Accessible.Heading
            Accessible.name: text
            font { family: Theme.ui; pixelSize: Theme.px(17); weight: Font.DemiBold }
        }

        // contenido de la sección: pegado a la barra lateral y sin pasar de 720 px aunque la ventana crezca
        Flickable {
            id: flick
            anchors { left: rail.right; right: parent.right; top: parent.top; topMargin: chrome.strip; bottom: parent.bottom }
            contentHeight: page.implicitHeight + 44
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: page
                // Apps y almacenamiento, más ancha: listas con tamaños y dos columnas
                width: Math.min(win.section === "apps" ? 860 : 664, flick.width - 56)
                x: 28
                y: 4
                spacing: 12

                // ── red ──
                Column {
                    visible: win.section === "red"
                    width: parent.width; spacing: 12
                    Title { title: "Red"; subtitle: "Wifi y cable. Las redes guardadas se conectan solas cuando están cerca." }
                    Card {
                        Setting {
                            first: true
                            title: "Wi-Fi"
                            subtitle: !Net.wifi ? "Este equipo no tiene wifi." : Net.active ? "Conectada a " + Net.active.name : Net.wifiOn ? "Sin conectar" : "Apagada"
                            Switch { visible: Net.wifi !== null; checked: Net.wifiOn; onToggled: Net.setWifi(!Net.wifiOn) }
                        }
                    }
                    Label { visible: Net.wifi !== null && Net.wifiOn; text: Net.networks.length ? "Redes disponibles" : "Buscando redes…" }
                    WifiList {
                        visible: Net.wifi !== null && Net.wifiOn
                        width: parent.width
                        limit: 12
                        active: win.shows("red")
                    }
                    // red oculta: no sale en la lista, hay que escribir su nombre
                    Card {
                        visible: Net.wifi !== null && Net.wifiOn
                        Setting {
                            first: true
                            title: "Red oculta"
                            subtitle: "Para una red que no anuncia su nombre."
                            Button { visible: !win.hiddenOpen; text: "Conectar…"; onClicked: { win.hiddenOpen = true; Net.hiddenState = ""; ssidField.text = ""; hidPass.text = ""; ssidField.input.forceActiveFocus(); } }
                        }
                        Column {
                            visible: win.hiddenOpen
                            width: parent.width
                            leftPadding: 16; rightPadding: 16; bottomPadding: 16
                            spacing: 10
                            Row {
                                spacing: 10
                                Field { id: ssidField; width: 220; placeholder: "Nombre de la red"; onAccepted: hidPass.input.forceActiveFocus() }
                                Segmented {
                                    anchors.verticalCenter: parent.verticalCenter
                                    options: [{ label: "Con contraseña", value: true }, { label: "Abierta", value: false }]
                                    current: win.hiddenSecured
                                    onPicked: value => win.hiddenSecured = value
                                }
                            }
                            Row {
                                spacing: 10
                                readonly property bool ready: ssidField.text.trim() !== "" && (!win.hiddenSecured || hidPass.text.length >= 8)
                                Field { id: hidPass; visible: win.hiddenSecured; width: 220; password: true; placeholder: "Contraseña"; onAccepted: hidGo.clicked() }
                                Button {
                                    id: hidGo
                                    text: Net.hiddenState === "connecting" ? "Conectando…" : "Conectar"
                                    primary: parent.ready && Net.hiddenState !== "connecting"
                                    onClicked: if (parent.ready && Net.hiddenState !== "connecting") Net.connectHidden(ssidField.text.trim(), win.hiddenSecured ? hidPass.text : "")
                                }
                                Button { text: "Cancelar"; onClicked: win.hiddenOpen = false }
                            }
                            Error { text: Net.hiddenState === "failed" ? "No se pudo conectar. Revisa el nombre (distingue mayúsculas) y la contraseña." : "" }
                        }
                    }
                    Label { text: "Cable" }
                    Card {
                        Repeater {
                            model: Net.devices.filter(d => d.type === DeviceType.Wired)
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.name
                                subtitle: modelData.connected ? "Conectado" : "Sin cable"
                                Icon { source: Qt.resolvedUrl("icons/ethernet.svg"); tint: modelData.connected ? Theme.accent : Theme.dim }
                            }
                        }
                        Setting {
                            visible: !Net.devices.some(d => d.type === DeviceType.Wired)
                            first: true
                            title: "Sin puerto de red"
                            subtitle: "Este equipo no tiene conexión por cable."
                        }
                    }

                    Label { text: "VPN" }
                    Card {
                        Repeater {
                            model: Net.vpns
                            Column {
                                id: vpnRow
                                required property var modelData
                                required property int index
                                readonly property bool busy: Net.vpnBusy === modelData.uuid
                                readonly property bool login: Net.vpnNeedsLogin === modelData.uuid
                                width: parent.width
                                Setting {
                                    first: vpnRow.index === 0
                                    title: vpnRow.modelData.name
                                    subtitle: (vpnRow.modelData.type === "wireguard" ? "WireGuard" : "OpenVPN") + " · "
                                              + (vpnRow.busy ? "un momento…" : vpnRow.modelData.active ? "conectada" : "sin conectar")
                                    Button { text: "Quitar"; onClicked: Net.vpnRemove(vpnRow.modelData) }
                                    Switch {
                                        anchors.verticalCenter: parent.verticalCenter
                                        checked: vpnRow.modelData.active
                                        opacity: vpnRow.busy ? 0.5 : 1
                                        onToggled: if (!vpnRow.busy) vpnRow.modelData.active ? Net.vpnDown(vpnRow.modelData) : Net.vpnUp(vpnRow.modelData)
                                    }
                                }
                                // OpenVPN con usuario y contraseña
                                Row {
                                    visible: vpnRow.login
                                    leftPadding: 16; bottomPadding: 14
                                    spacing: 10
                                    Field { id: vpnUser; width: 180; placeholder: "Usuario"; onAccepted: vpnPass.input.forceActiveFocus() }
                                    Field { id: vpnPass; width: 180; password: true; placeholder: "Contraseña"; onAccepted: vpnLoginGo.clicked() }
                                    Button {
                                        id: vpnLoginGo
                                        text: "Conectar"; primary: vpnUser.text !== "" && vpnPass.text !== ""
                                        onClicked: if (primary) { Net.vpnLogin(vpnRow.modelData, vpnUser.text, vpnPass.text); vpnPass.text = ""; }
                                    }
                                }
                            }
                        }
                        Setting {
                            first: Net.vpns.length === 0
                            title: Net.vpns.length ? "Añadir otra VPN" : "Ninguna VPN"
                            subtitle: "Importa el archivo que te da tu proveedor o tu empresa: WireGuard (.conf) u OpenVPN (.ovpn)."
                            Button { text: win.vpnImportOpen ? "Cerrar" : "Importar…"; onClicked: win.vpnImportOpen = !win.vpnImportOpen }
                        }
                        Column {
                            visible: win.vpnImportOpen
                            width: parent.width
                            bottomPadding: 8
                            Text {
                                visible: !vpnFind.running && win.vpnFiles.length === 0
                                leftPadding: 16; bottomPadding: 8
                                width: parent.width - 32; wrapMode: Text.WordWrap
                                text: "No hay archivos de VPN en Descargas, Documentos ni en tu carpeta personal. Guárdalo en una de ellas y vuelve a abrir esto."
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                            Repeater {
                                model: win.vpnFiles
                                Option {
                                    required property var modelData
                                    title: modelData.path.split("/").pop()
                                    detail: (modelData.kind === "wireguard" ? "WireGuard · " : "OpenVPN · ") + modelData.path.replace(/^\/home\/[^/]+/, "~").replace(/\/[^/]*$/, "")
                                    onPicked: { win.vpnImportOpen = false; Net.vpnImport(modelData.kind, modelData.path); }
                                }
                            }
                        }
                    }
                    Error { text: Net.vpnError }
                }

                // ── cuenta ──
                Column {
                    visible: win.section === "cuenta"
                    width: parent.width; spacing: 12
                    Row {
                        spacing: 18
                        bottomPadding: 6
                        Rectangle {
                            width: 64; height: 64; radius: 32
                            color: Theme.alpha(Theme.accent, 0.16)
                            Text { anchors.centerIn: parent; text: (win.fullName || win.login).charAt(0).toUpperCase(); color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(26); weight: Font.Bold } }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Text { text: win.fullName || win.login; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(22); weight: Font.Bold } }
                            Text { text: win.login + " · administrador"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) } }
                        }
                    }
                    Error { text: win.actionError }
                    Card {
                        Setting {
                            first: true
                            title: "Nombre"
                            subtitle: "El que se ve al entrar y en la pantalla de bloqueo."
                            Field {
                                id: nameField
                                placeholder: win.fullName || "Tu nombre"
                                onAccepted: saveName.clicked()
                            }
                            Button {
                                id: saveName
                                text: "Guardar"
                                visible: nameField.text.trim() !== "" && nameField.text.trim() !== win.fullName
                                onClicked: {
                                    const n = nameField.text.trim().replace(/[:,]/g, "");
                                    if (!n) return;
                                    win.run(["pkexec", "usermod", "-c", n, win.login], "cambiar tu nombre", () => { nameRead.running = true; if (win.actionOk) nameField.text = ""; });
                                }
                            }
                        }
                    }
                    Label { text: "Contraseña" }
                    Card {
                        Setting {
                            first: true
                            title: "Contraseña nueva"
                            subtitle: "Para entrar, desbloquear la pantalla y hacer cambios en el sistema."
                            Field { id: pass1; password: true; placeholder: "Nueva"; onAccepted: pass2.input.forceActiveFocus() }
                            Item { width: changePass.width; height: 1 }      // alinea los dos campos
                        }
                        Setting {
                            title: "Repítela"
                            subtitle: pass2.text && pass1.text !== pass2.text ? "No coinciden." : pass1.text && pass1.text.length < 6 ? "Usa al menos 6 caracteres." : win.passDone ? "Contraseña cambiada." : ""
                            Field { id: pass2; password: true; placeholder: "Otra vez"; onAccepted: changePass.clicked() }
                            Button {
                                id: changePass
                                text: "Cambiar"
                                primary: pass1.text.length >= 6 && pass1.text === pass2.text
                                onClicked: {
                                    if (!primary) return;
                                    const p = pass1.text;
                                    win.passDone = false;
                                    // te pide la contraseña actual (la de administrador) y cambia la tuya con chpasswd
                                    win.run(["pkexec", "chpasswd"], "cambiar la contraseña", () => { if (win.actionOk) { pass1.text = ""; pass2.text = ""; win.passDone = true; } }, win.login + ":" + p + "\n");
                                }
                            }
                        }
                    }

                    // huellas: solo si hay un lector (aunque no funcione, para decirlo)
                    Connections {
                        target: win
                        function onSectionChanged() { if (win.shows("cuenta")) Huellas.refresh(); }
                        function onVisibleChanged() { if (win.shows("cuenta")) Huellas.refresh(); }
                    }
                    Label { text: "Huellas"; visible: Huellas.present }
                    Card {
                        visible: Huellas.present && !Huellas.fprintd
                        Setting {
                            first: true
                            title: "Lector de huellas"
                            subtitle: "Hay un lector conectado. Para usarlo falta instalar el servicio de huellas (fprintd)."
                            Button {
                                text: win.devInstalling === "huella" ? "Instalando…" : "Instalar"
                                primary: true
                                onClicked: if (!win.devInstalling) win.installDriver("huella")
                            }
                        }
                    }
                    Card {
                        visible: Huellas.fprintd && Huellas.usb && !Huellas.available
                        Setting {
                            first: true
                            title: "Este lector no funciona en Linux"
                            subtitle: "Está conectado, pero el servicio de huellas no lo reconoce: su fabricante no ha publicado cómo manejarlo. Los lectores que sí funcionan están en fprint.freedesktop.org."
                        }
                    }
                    Card {
                        visible: Huellas.available
                        // registrando un dedo: cuántas veces van y qué hacer ahora
                        Setting {
                            first: true
                            visible: Huellas.enrolling !== ""
                            title: (Huellas.ok ? "Huella registrada: " : "Registrando: ") + Huellas.fingerName(Huellas.enrolling)
                            subtitle: Huellas.error || (Huellas.ok ? "Ya puedes usarla." : Huellas.waiting ? "Preparando el lector…" : Huellas.hint)
                            // la yema del dedo, con la zona que toca apoyar ahora
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: Huellas.zone !== "" && !Huellas.ok && !Huellas.error
                                width: 26; height: 36; radius: 13
                                color: "transparent"
                                border.width: 1.5; border.color: Theme.alpha(Theme.text, 0.35)
                                Rectangle {
                                    readonly property string zone: Huellas.zone
                                    width: 14; height: 14; radius: 7
                                    color: Theme.accent
                                    x: zone === "izquierda" ? 3 : zone === "derecha" ? parent.width - width - 3 : (parent.width - width) / 2
                                    y: zone === "punta" ? 4 : zone === "centro" ? (parent.height - height) / 2 + 3 : (parent.height - height) / 2
                                    Behavior on x { NumberAnimation { duration: Theme.dur(250); easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: Theme.dur(250); easing.type: Easing.OutCubic } }
                                }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !Huellas.error
                                width: 140; height: 6; radius: 3
                                color: Theme.alpha(Theme.text, 0.1)
                                Rectangle {
                                    width: parent.width * Math.min(1, Huellas.done / Math.max(1, Huellas.stages)); height: parent.height; radius: 3
                                    color: Theme.accent
                                    Behavior on width { NumberAnimation { duration: Theme.dur(200) } }
                                }
                            }
                            Button {
                                text: Huellas.ok || Huellas.error ? "Listo" : "Cancelar"
                                primary: Huellas.ok
                                onClicked: Huellas.cancel()
                            }
                        }
                        Repeater {
                            model: Huellas.fingers
                            Setting {
                                required property string modelData
                                required property int index
                                first: index === 0 && Huellas.enrolling === ""
                                title: Huellas.fingerName(modelData)
                                subtitle: "Registrada"
                                Button {
                                    text: "Borrar"
                                    enabled: !Huellas.removing && Huellas.enrolling === ""
                                    onClicked: { Ui.authHint = "Para borrar una huella."; Huellas.remove(modelData); }
                                }
                            }
                        }
                        Setting {
                            id: addFinger
                            first: Huellas.fingers.length === 0 && Huellas.enrolling === ""
                            visible: Huellas.nextFinger !== "" && Huellas.enrolling === ""
                            // el dedo elegido: el primero libre, o el que se escoja con «Otro dedo»
                            property string pick: ""
                            readonly property var free: Huellas.fingerKeys.filter(k => Huellas.fingers.indexOf(k) < 0)
                            readonly property string finger: free.indexOf(pick) >= 0 ? pick : Huellas.nextFinger
                            title: Huellas.fingers.length ? "Añadir otra huella" : "Añadir una huella"
                            subtitle: "Dedo: " + Huellas.fingerName(finger) + (Huellas.swipe ? ". Lo deslizarás " : ". Lo apoyarás ") + Huellas.stages + (Huellas.swipe ? " veces, moviéndolo un poco cada vez." : " veces: primero el centro y luego los bordes.")
                            Button {
                                text: "Otro dedo"
                                visible: addFinger.free.length > 1
                                enabled: Huellas.enrolling === ""
                                onClicked: addFinger.pick = addFinger.free[(addFinger.free.indexOf(addFinger.finger) + 1) % addFinger.free.length]
                            }
                            Button {
                                text: "Añadir"
                                primary: true
                                enabled: Huellas.enrolling === ""
                                onClicked: { Ui.authHint = "Para registrar tu huella."; Huellas.enroll(addFinger.finger); }
                            }
                        }
                    }
                    Label { text: "Usar la huella para"; visible: Huellas.available }
                    Card {
                        visible: Huellas.available
                        Setting {
                            first: true
                            title: "Desbloquear la pantalla"
                            subtitle: Huellas.fingers.length ? (Huellas.swipe ? "Con la pantalla bloqueada, desliza el dedo o escribe la contraseña." : "Con la pantalla bloqueada, apoya el dedo o escribe la contraseña.") : "Registra una huella primero."
                            Switch {
                                enabled: Huellas.fingers.length > 0
                                checked: Prefs.data.fingerUnlock && Huellas.fingers.length > 0
                                onToggled: Prefs.data.fingerUnlock = !Prefs.data.fingerUnlock
                            }
                        }
                        Setting {
                            title: "Permisos de administrador"
                            subtitle: Huellas.fingers.length || Huellas.perms
                                ? "Cuando algo pide tu contraseña para cambiar el sistema, y en sudo. Primero espera el dedo unos segundos; si no, escribe la contraseña."
                                : "Registra una huella primero."
                            Switch {
                                enabled: Huellas.fingers.length > 0 || Huellas.perms
                                checked: Huellas.perms
                                onToggled: win.run(["pkexec", "/usr/local/bin/bzn-huellas", "permisos", Huellas.perms ? "off" : "on"],
                                                   Huellas.perms ? "dejar de usar la huella para los permisos" : "usar la huella para los permisos",
                                                   () => Huellas.refresh())
                            }
                        }
                        Setting {
                            title: "Entrar al encender"
                            subtitle: "Siempre con la contraseña: así se abre también el llavero donde las apps guardan tus sesiones y contraseñas."
                        }
                    }
                }

                // ── impresoras ──
                Column {
                    visible: win.section === "impresoras"
                    width: parent.width; spacing: 12
                    Title { title: "Impresoras"; subtitle: "Las impresoras de tu red y las USB modernas aparecen solas y se usan sin instalar nada." }
                    Card {
                        Setting {
                            first: true
                            visible: win.printers.length === 0
                            title: win.printersLoaded ? "No hay impresoras a la vista" : "Buscando impresoras…"
                            subtitle: win.printersLoaded ? "Enciéndela y conéctala a la misma red que este equipo, o por USB. Si aun así no sale, añádela por su dirección." : ""
                        }
                        Repeater {
                            model: win.printers
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.info
                                subtitle: win.printerState(modelData) + (modelData.location ? " · " + modelData.location : "")
                                Button {
                                    text: "Usar esta"; visible: !modelData.default
                                    onClicked: win.printerDo(["lpoptions", "-d", modelData.name], "«" + modelData.info + "» es ahora la impresora predeterminada.", "No se pudo elegir la impresora")
                                }
                                Button {
                                    text: modelData.jobs > 0 ? "Vaciar cola" : "Probar"
                                    onClicked: modelData.jobs > 0
                                        ? win.printerDo(["cancel", "-a", modelData.name], "Cola vaciada.", "No se pudo vaciar la cola")
                                        : win.printerDo(["lp", "-d", modelData.name, "-t", "Página de prueba de Blakzen", "/usr/share/cups/data/testprint"],
                                                        "Página de prueba enviada a «" + modelData.info + "».", "No se pudo imprimir")
                                }
                                Button {
                                    text: "Quitar"; visible: modelData.fixed
                                    onClicked: win.run(["pkexec", "lpadmin", "-x", modelData.name], "quitar la impresora", () => printersRead.running = true)
                                }
                            }
                        }
                    }
                    Text {
                        visible: win.printerNote !== ""
                        width: parent.width; wrapMode: Text.WordWrap
                        text: win.printerNote; color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }

                    Label { text: "Añadir a mano" }
                    Card {
                        Setting {
                            first: true
                            title: "Por su dirección"
                            subtitle: "Para una impresora de red que no aparece sola. La dirección sale en su pantalla o en la hoja de configuración que imprime."
                            Field {
                                width: 170; placeholder: "192.168.1.50"
                                text: win.printerAddr
                                onTextChanged: win.printerAddr = text
                                onAccepted: win.addPrinter()
                            }
                            Button { text: "Añadir"; onClicked: win.addPrinter() }
                        }
                    }
                    Error { text: win.section === "impresoras" ? win.actionError : "" }
                }

                // ── bluetooth ──
                Column {
                    visible: win.section === "bluetooth"
                    width: parent.width; spacing: 12
                    Title { title: "Bluetooth"; subtitle: "Auriculares, altavoces, ratones, teclados y mandos sin cable." }
                    Card {
                        Setting {
                            first: true
                            title: Bt.available ? "Bluetooth" : "Sin Bluetooth"
                            subtitle: !Bt.available ? "Este equipo no tiene adaptador Bluetooth, o está bloqueado."
                                    : Bt.on ? "Otros equipos te ven como «" + (Bt.adapter.name || "Blakzen") + "» mientras esta página está abierta."
                                    : "Apagado"
                            Switch { visible: Bt.available; checked: Bt.on; onToggled: Bt.setOn(!Bt.on) }
                        }
                        Setting {
                            visible: Bt.available
                            title: "Avisar con poca batería"
                            subtitle: "Una notificación cuando a unos auriculares, un ratón o un mando conectados les quede un " + Bt.lowAt + " % o menos."
                            Switch { checked: Prefs.data.btBatteryWarn; onToggled: Prefs.data.btBatteryWarn = !Prefs.data.btBatteryWarn }
                        }
                    }
                    // visible para otros (un móvil que quiere emparejarse) solo con esta página abierta
                    Binding {
                        when: Bt.adapter !== null
                        target: Bt.adapter; property: "discoverable"
                        value: win.visible && win.section === "bluetooth" && Bt.on
                        restoreMode: Binding.RestoreNone
                    }

                    Label { text: "Mis dispositivos"; visible: Bt.on && Bt.paired.length > 0 }
                    Card {
                        visible: Bt.on && Bt.paired.length > 0
                        Item {
                            width: parent.width; height: pairedList.implicitHeight + 16
                            BtList { id: pairedList; x: 8; y: 8; width: parent.width - 16; devices: Bt.paired; limit: 20; active: win.visible }
                        }
                    }
                    Label { text: Bt.nearby.length || Bt.unnamed.length ? "Cerca" : "Buscando dispositivos…"; visible: Bt.on }
                    Card {
                        visible: Bt.on && (Bt.nearby.length > 0 || Bt.unnamed.length > 0)
                        // con muchos cerca la lista no pasa de unos 10 y se desplaza por dentro
                        Item {
                            visible: Bt.nearby.length > 0 || win.btUnnamed && Bt.unnamed.length > 0
                            width: parent.width; height: Math.min(nearCol.implicitHeight, 440) + 16
                            Flickable {
                                id: nearFlick
                                readonly property bool scrolls: contentHeight > height + 1
                                x: 8; y: 8; width: parent.width - 16; height: parent.height - 16
                                contentHeight: nearCol.implicitHeight
                                clip: true
                                interactive: scrolls
                                boundsBehavior: Flickable.StopAtBounds
                                Column {
                                    id: nearCol
                                    width: nearFlick.width - (nearFlick.scrolls ? 12 : 0)
                                    spacing: 4
                                    BtList { width: parent.width; devices: Bt.nearby; limit: 200; active: win.visible }
                                    Text {
                                        visible: win.btUnnamed && Bt.unnamed.length > 0
                                        width: parent.width; topPadding: Bt.nearby.length ? 10 : 2; bottomPadding: 2; leftPadding: 10
                                        text: "Sin nombre"
                                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                                    }
                                    BtList { visible: win.btUnnamed; width: parent.width; devices: win.btUnnamed ? Bt.unnamed : []; limit: 200; active: win.visible }
                                }
                            }
                            // barra de desplazamiento
                            Rectangle {
                                visible: nearFlick.scrolls
                                x: parent.width - 10; width: 4; radius: 2
                                y: nearFlick.y + nearFlick.visibleArea.yPosition * nearFlick.height
                                height: nearFlick.visibleArea.heightRatio * nearFlick.height
                                color: Theme.alpha(Theme.text, 0.25)
                            }
                        }
                        Setting {
                            first: !(Bt.nearby.length > 0 || win.btUnnamed && Bt.unnamed.length > 0)
                            title: "Mostrar los que no tienen nombre"
                            subtitle: (Bt.unnamed.length === 1 ? "Hay 1 cerca" : "Hay " + Bt.unnamed.length + " cerca")
                                    + " (móviles, relojes, balizas…). Salen con su dirección: para saber cuál es el tuyo, apágalo y vuelve a encenderlo; es el que desaparece y vuelve."
                            Switch { checked: win.btUnnamed; onToggled: win.btUnnamed = !win.btUnnamed }
                        }
                    }
                    Text {
                        visible: Bt.on
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "La batería se ve junto a cada dispositivo conectado que la comunica; algunos mandos y auriculares no lo hacen."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                    Text {
                        visible: Bt.on
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Pon el dispositivo en modo de emparejamiento (suele ser mantener pulsado su botón de encendido o el de Bluetooth) y pulsa su nombre."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                }

                // ── pantalla ──
                Column {
                    visible: win.section === "pantalla"
                    width: parent.width; spacing: 12
                    Title { title: "Pantalla"; subtitle: "Resolución, frecuencia y tamaño de lo que se ve en cada pantalla." }

                    // confirmar o deshacer un cambio
                    Rectangle {
                        visible: win.pending !== null
                        width: parent.width; height: 64; radius: 12
                        color: Theme.alpha(Theme.accent, 0.13)
                        Text {
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter; right: keepRow.left; rightMargin: 12 }
                            text: "¿Mantener estos cambios? Se desharán en " + win.pendingLeft + " s."
                            wrapMode: Text.WordWrap
                            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                        }
                        Row {
                            id: keepRow
                            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Button { text: "Deshacer"; onClicked: win.revertMonitor() }
                            Button { text: "Mantener"; primary: true; onClicked: win.keepMonitor() }
                        }
                    }

                    Repeater {
                        model: win.monitors
                        Column {
                            id: mon
                            required property var modelData
                            readonly property var m: modelData
                            readonly property var list: win.modes(m)
                            readonly property var sizeList: win.sizes(list)
                            readonly property var rateList: win.rates(list, m.width, m.height)
                            width: parent.width; spacing: 8
                            // «Dell U2723QE · DP-1»; sin fabricante conocido, solo la salida
                            Label {
                                readonly property string what: (m.make && m.make !== "Unknown" ? m.make + " " + m.model : m.description || "").trim()
                                text: what && what !== m.name ? what + " · " + m.name : m.name
                            }
                            Card {
                                Setting {
                                    first: true
                                    title: "Resolución"
                                    subtitle: mon.sizeList.length > 1 && mon.m.width === mon.sizeList[0].w && mon.m.height === mon.sizeList[0].h ? "La máxima de esta pantalla." : ""
                                    Picker {
                                        text: win.resLabel(mon.m.width, mon.m.height)
                                        open: win.openMonitor === mon.m.name + "|res"
                                        enabled: mon.sizeList.length > 1
                                        onClicked: win.openMonitor = open ? "" : mon.m.name + "|res"
                                    }
                                }
                                Column {
                                    visible: win.openMonitor === mon.m.name + "|res"
                                    width: parent.width
                                    Repeater {
                                        model: mon.sizeList
                                        Option {
                                            required property var modelData
                                            required property int index
                                            title: win.resLabel(modelData.w, modelData.h)
                                            detail: index === 0 ? "máxima" : ""
                                            selected: modelData.w === mon.m.width && modelData.h === mon.m.height
                                            // al cambiar de tamaño, su frecuencia más alta (el primer modo de ese tamaño)
                                            onPicked: { win.openMonitor = ""; if (!selected) win.changeMonitor(mon.m, modelData.value, mon.m.scale); }
                                        }
                                    }
                                }
                                Setting {
                                    title: "Frecuencia"
                                    subtitle: mon.rateList.length > 1 ? "Más hercios, movimiento más suave." : ""
                                    Picker {
                                        text: win.hzLabel(mon.m.refreshRate)
                                        open: win.openMonitor === mon.m.name + "|hz"
                                        enabled: mon.rateList.length > 1
                                        onClicked: win.openMonitor = open ? "" : mon.m.name + "|hz"
                                    }
                                }
                                Column {
                                    visible: win.openMonitor === mon.m.name + "|hz"
                                    width: parent.width
                                    Repeater {
                                        model: mon.rateList
                                        Option {
                                            required property var modelData
                                            required property int index
                                            title: win.hzLabel(modelData.hz)
                                            detail: index === 0 && mon.rateList.length > 1 ? "máxima" : ""
                                            selected: Math.round(modelData.hz) === Math.round(mon.m.refreshRate)
                                            onPicked: { win.openMonitor = ""; if (!selected) win.changeMonitor(mon.m, modelData.value, mon.m.scale); }
                                        }
                                    }
                                }
                                Setting {
                                    title: "Tamaño"
                                    subtitle: "Más grande se lee mejor; más pequeño cabe más."
                                    Segmented {
                                        options: [{ label: "100 %", value: 1 }, { label: "125 %", value: 1.25 }, { label: "150 %", value: 1.5 }, { label: "200 %", value: 2 }]
                                        current: Math.round(mon.m.scale * 100) / 100
                                        onPicked: value => win.changeMonitor(mon.m, win.modeOf(mon.m), value)
                                    }
                                }
                                // refresco variable (VRR). Lo que admite la pantalla lo dice el controlador; si ya
                                // no lo admite (otro cable, otro kernel), se puede seguir apagando
                                Setting {
                                    id: vrrRow
                                    readonly property bool can: !mon.m.hardwareDetails || mon.m.hardwareDetails.vrrCapable !== false
                                    readonly property int now: Math.max(0, Prefs.monitorOf(mon.m.name).vrr || 0)
                                    title: "Refresco variable"
                                    subtitle: can ? "La pantalla sigue el ritmo del juego: menos tirones y cortes. Si parpadea, déjalo en pantalla completa."
                                                  : "El controlador dice que esta pantalla no lo admite. Mira si se activa en su menú (FreeSync, G-Sync o Adaptive Sync) o prueba con DisplayPort."
                                    Segmented {
                                        visible: vrrRow.can || vrrRow.now !== 0
                                        options: [{ label: "No", value: 0 }, { label: "Pantalla completa", value: 2 }, { label: "Siempre", value: 1 }]
                                        current: vrrRow.now
                                        onPicked: value => win.changeMonitor(mon.m, win.modeOf(mon.m), mon.m.scale, { vrr: value })
                                    }
                                }
                                // HDR fijo. Hyprland lo da por experimental. Hace falta que la pantalla diga que admite HDR
                                // y sus colores (BT.2020); si no, Hyprland la deja en SDR y no se ofrece
                                Setting {
                                    id: hdrRow
                                    readonly property var hw: mon.m.hardwareDetails || {}
                                    readonly property bool can: hw.hdr === true && hw.bt2020 === true
                                    readonly property bool now: !!Prefs.monitorOf(mon.m.name).hdr
                                    visible: can || now
                                    title: "HDR (experimental)"
                                    subtitle: "Más brillo y color en los vídeos y juegos hechos para HDR. Lo demás sigue la barra de brillo."
                                    Switch { checked: hdrRow.now; onToggled: win.toggleHdr(mon.m, !hdrRow.now) }
                                }
                            }
                        }
                    }

                    // brillo y contraste: los de la propia pantalla (portátil o DDC/CI); si no se puede, por
                    // software. La intensidad del color siempre por software (ScreenColor.qml).
                    Label { text: "Brillo y color" }
                    Card {
                        Level {
                            visible: Brightness.mode === "backlight" || Brightness.mode === "software"
                            first: true
                            title: "Brillo"
                            subtitle: Brightness.mode === "software" ? "Esta pantalla no deja cambiar su brillo desde el equipo: se oscurece la imagen." : ""
                            icon: "sun"
                            tail: Math.round(Brightness.percent * 100) + " %"
                            tailWidest: "100 %"
                            value: Brightness.value; from: Brightness.minimum; to: Brightness.max
                            onMoved: v => Brightness.set(v)
                        }
                        Level {
                            visible: Brightness.mode === "software"
                            title: "Contraste"
                            icon: "contrast"
                            tail: Math.round(Prefs.data.colorContrast * 100) + " %"
                            tailWidest: "100 %"
                            from: 0.6; to: 1.4
                            value: Prefs.data.colorContrast
                            onMoved: v => Prefs.data.colorContrast = Math.round(v * 100) / 100
                        }
                        // monitores externos con DDC/CI: por posición, para que mover uno no rehaga la lista
                        Repeater {
                            model: Ddc.monitors.length
                            Column {
                                id: ddcMon
                                required property int index
                                readonly property var m: Ddc.monitors[index] || null
                                readonly property string suffix: Ddc.monitors.length > 1 && m ? " · " + (m.model || m.output) : ""
                                width: parent.width
                                Level {
                                    visible: ddcMon.m && ddcMon.m.brightnessMax > 0
                                    first: ddcMon.index === 0 && Brightness.mode !== "backlight"
                                    title: "Brillo" + ddcMon.suffix
                                    subtitle: ddcMon.m && Ddc.hdr(ddcMon.m.output) ? "Con el HDR puesto, el de todo lo que no es HDR."
                                            : ddcMon.index === 0 ? "El del propio monitor, como con sus botones." : ""
                                    icon: "sun"
                                    tail: ddcMon.m ? Math.round(Ddc.percent(ddcMon.m, "brightness") * 100) + " %" : ""
                                    tailWidest: "100 %"
                                    from: 0; to: 1
                                    value: ddcMon.m ? Ddc.percent(ddcMon.m, "brightness") : 0
                                    onMoved: v => Ddc.set(ddcMon.m, "brightness", v)
                                }
                                Level {
                                    visible: ddcMon.m && ddcMon.m.contrastMax > 0
                                    title: "Contraste" + ddcMon.suffix
                                    icon: "contrast"
                                    tail: ddcMon.m ? Math.round(Ddc.percent(ddcMon.m, "contrast") * 100) + " %" : ""
                                    tailWidest: "100 %"
                                    from: 0; to: 1
                                    value: ddcMon.m ? Ddc.percent(ddcMon.m, "contrast") : 0
                                    onMoved: v => Ddc.set(ddcMon.m, "contrast", v)
                                }
                            }
                        }
                        Level {
                            first: Brightness.mode === "" || Brightness.mode === "ddc" && Ddc.monitors.length === 0
                            title: "Intensidad del color"
                            subtitle: "Aviva los colores apagados sin pasarse con los que ya son vivos. De serie, +10 %; a la izquierda, hasta el blanco y negro."
                            icon: "palette"
                            readonly property int pct: Math.round(Prefs.data.colorVibrance * 100)
                            tail: (pct > 0 ? "+" : "") + pct + " %"
                            tailWidest: "−100 %"
                            from: -1; to: 0.5
                            value: Prefs.data.colorVibrance
                            onMoved: v => Prefs.data.colorVibrance = Math.round(v * 100) / 100
                        }
                        Setting {
                            visible: !ScreenColor.isDefault
                            title: "Volver al color de serie"
                            subtitle: "Intensidad +10 %" + (Brightness.mode === "software" ? ", brillo y contraste al 100 %." : ".")
                            Button { text: "Restablecer"; onClicked: ScreenColor.reset() }
                        }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: (Ddc.available ? "El brillo y el contraste de los monitores externos son los suyos (DDC/CI): cambian lo mismo que sus botones. " : "")
                            + "La intensidad del color se aplica por software a todas las pantallas: para retocar fotos, déjala en 0. Mientras está puesta, los juegos a pantalla completa pueden ir con una pizca más de retraso."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }

                    Label { text: "Luz nocturna" }
                    Card {
                        Setting {
                            first: true
                            title: "Luz nocturna"
                            subtitle: NightLight.unsupported && Prefs.data.nightLight
                                      ? "La tarjeta gráfica de este equipo no permite cambiar el color de la pantalla."
                                      : "Colores más cálidos, que cansan menos la vista por la noche."
                            Switch { checked: Prefs.data.nightLight; onToggled: NightLight.setEnabled(!Prefs.data.nightLight) }
                        }
                        Setting {
                            visible: Prefs.data.nightLight
                            title: "Cuándo"
                            subtitle: (NightLight.active ? (NightLight.scheduled ? "Activa hasta las " + NightLight.clock(NightLight.to) + "." : "Activa ahora.")
                                                         : "Se activará a las " + NightLight.clock(NightLight.from) + ".")
                                      + (Prefs.data.nightAuto && Prefs.data.nightSun && !NightLight.bySun ? " No se sabe cuándo anochece en tu zona horaria: se usa el horario." : "")
                            Segmented {
                                options: [{ label: "Al anochecer", value: "sol" }, { label: "Horario", value: "horario" }, { label: "Siempre", value: "siempre" }]
                                current: !Prefs.data.nightAuto ? "siempre" : Prefs.data.nightSun ? "sol" : "horario"
                                onPicked: value => { Prefs.data.nightAuto = value !== "siempre"; if (value !== "siempre") Prefs.data.nightSun = value === "sol"; }
                            }
                        }
                        Setting {
                            visible: Prefs.data.nightLight && Prefs.data.nightAuto && !Prefs.data.nightSun
                            title: "Horario"
                            TimeBox { minutes: Prefs.data.nightFrom; onChanged: m => Prefs.data.nightFrom = m }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "a"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                            TimeBox { minutes: Prefs.data.nightTo; onChanged: m => Prefs.data.nightTo = m }
                        }
                        Setting {
                            visible: Prefs.data.nightLight && Prefs.data.nightAuto
                            title: "Poco a poco"
                            subtitle: "Entra y sale en media hora, sin que se note el cambio."
                            Switch { checked: Prefs.data.nightFade; onToggled: Prefs.data.nightFade = !Prefs.data.nightFade }
                        }
                        // la barra va de menos a más cálida: 5500 K → 1500 K (el extremo ya es rojo, lo que
                        // menos molesta para dormir)
                        Level {
                            visible: Prefs.data.nightLight
                            title: "Calidez"
                            subtitle: Prefs.data.nightTemp <= 2200 ? "Rojiza: la que menos quita el sueño." : ""
                            lead: "Menos"
                            tail: "Más"
                            from: 2500; to: 6500
                            value: 8000 - Prefs.data.nightTemp
                            onMoved: v => Prefs.data.nightTemp = Math.round((8000 - v) / 100) * 100
                        }
                    }
                }

                // ── sonido ──
                Column {
                    visible: win.section === "sonido"
                    width: parent.width; spacing: 12
                    Title { title: "Sonido"; subtitle: "Por dónde suena y por dónde se escucha." }
                    Label { text: "Salida" }
                    Card {
                        Level {
                            first: true
                            title: "Volumen"
                            icon: Pipewire.defaultAudioSink?.audio?.muted ? "muted" : "volume"
                            tail: Math.round((Pipewire.defaultAudioSink?.audio?.volume ?? 0) * 100) + " %"
                            tailWidest: "100 %"
                            value: Pipewire.defaultAudioSink?.audio?.volume ?? 0
                            onMoved: v => { if (Pipewire.defaultAudioSink?.audio) Pipewire.defaultAudioSink.audio.volume = v; }
                        }
                        Setting {
                            title: "Silencio"
                            Switch {
                                checked: Pipewire.defaultAudioSink?.audio?.muted ?? false
                                onToggled: if (Pipewire.defaultAudioSink?.audio) Pipewire.defaultAudioSink.audio.muted = !Pipewire.defaultAudioSink.audio.muted
                            }
                        }
                        Repeater {
                            model: win.sinks
                            Option {
                                required property var modelData
                                title: win.nodeName(modelData)
                                selected: Pipewire.defaultAudioSink === modelData
                                onPicked: Pipewire.preferredDefaultAudioSink = modelData
                            }
                        }
                    }
                    Label { text: "Entrada" }
                    Card {
                        Level {
                            visible: win.sources.length > 0
                            first: true
                            title: "Volumen del micrófono"
                            icon: "mic"
                            tail: Math.round((Pipewire.defaultAudioSource?.audio?.volume ?? 0) * 100) + " %"
                            tailWidest: "100 %"
                            value: Pipewire.defaultAudioSource?.audio?.volume ?? 0
                            onMoved: v => { if (Pipewire.defaultAudioSource?.audio) Pipewire.defaultAudioSource.audio.volume = v; }
                        }
                        Repeater {
                            model: win.sources
                            Option {
                                required property var modelData
                                title: win.nodeName(modelData)
                                selected: Pipewire.defaultAudioSource === modelData
                                onPicked: Pipewire.preferredDefaultAudioSource = modelData
                            }
                        }
                        Setting { visible: win.sources.length === 0; first: true; title: "No hay micrófono"; subtitle: "Conecta uno para elegirlo aquí." }
                    }
                }

                // ── notificaciones ──
                Column {
                    visible: win.section === "notificaciones"
                    width: parent.width; spacing: 12
                    Title { title: "Notificaciones"; subtitle: "Los avisos de las apps salen arriba a la derecha y se guardan en el panel rápido, también al apagar." }
                    Card {
                        Setting {
                            first: true
                            title: "No molestar"
                            subtitle: "Los avisos no salen en pantalla, pero se guardan. Los urgentes, como batería baja, salen igual."
                            Switch { checked: Notifs.dnd; onToggled: Notifs.setDnd(!Notifs.dnd) }
                        }
                        Setting {
                            title: "Sonido"
                            subtitle: "Un aviso corto al llegar una notificación (no suena con «No molestar» ni en las apps silenciadas)."
                            Switch { checked: Prefs.data.notifSound; onToggled: Prefs.data.notifSound = !Prefs.data.notifSound }
                        }
                        Setting {
                            title: "Al conectar aparatos"
                            subtitle: "Suena al conectar o quitar un aparato USB, y al conectarlo sale un aviso con su nombre (no con «No molestar»)."
                            Switch { checked: Prefs.data.usbNotify; onToggled: Prefs.data.usbNotify = !Prefs.data.usbNotify }
                        }
                        Setting {
                            title: "Probar"
                            subtitle: "Envía un aviso de ejemplo."
                            Button {
                                text: "Enviar"
                                onClicked: Quickshell.execDetached(["notify-send", "-a", "Ajustes", "-i", "blakzen-settings",
                                    "Así se ven los avisos", "Se cierran solos a los pocos segundos y quedan guardados en el panel rápido."])
                            }
                        }
                    }
                    Label { text: "Apps"; visible: Notifs.apps.length > 0 }
                    Card {
                        visible: Notifs.apps.length > 0
                        Repeater {
                            model: Notifs.apps
                            Setting {
                                required property string modelData
                                required property int index
                                first: index === 0
                                title: modelData
                                subtitle: Notifs.muted(modelData) ? "Silenciada: solo se guarda en el panel" : "Muestra avisos"
                                Switch { checked: !Notifs.muted(modelData); onToggled: Notifs.setMuted(modelData, !Notifs.muted(modelData)) }
                            }
                        }
                    }
                    Text {
                        visible: Notifs.apps.length === 0
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Cuando una app te avise, aparecerá aquí para que puedas silenciarla."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }

                }

                // ── energía ──
                Column {
                    visible: win.section === "energia"
                    width: parent.width; spacing: 12
                    Title {
                        title: "Energía"
                        subtitle: "Cuándo se apaga la pantalla, cuándo se suspende el equipo y cuánta batería queda."
                    }

                    // batería: porcentaje grande, estado y barra
                    Card {
                        visible: Power.hasBattery
                        Item {
                            width: parent.width; height: 96
                            Text {
                                id: batPct
                                anchors { left: parent.left; leftMargin: 20; top: parent.top; topMargin: 16 }
                                text: Power.percent + " %"
                                color: Theme.text
                                font { family: Theme.ui; pixelSize: Theme.px(30); weight: Font.Bold }
                            }
                            Text {
                                anchors { left: batPct.right; leftMargin: 14; baseline: batPct.baseline }
                                text: Power.status
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(14) }
                            }
                            Text {
                                anchors { right: parent.right; rightMargin: 20; baseline: batPct.baseline }
                                visible: Power.battery !== null && Power.battery.healthSupported
                                text: Power.battery ? "Salud " + Math.round(Power.battery.healthPercentage) + " %" : ""
                                color: Theme.dim
                                font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20 }
                                height: 8; radius: 4
                                color: Theme.line
                                Rectangle {
                                    width: parent.width * Power.percent / 100; height: parent.height; radius: 4
                                    color: Power.unplugged && Power.percent <= 15 ? win.bad : Theme.accent
                                }
                            }
                        }
                    }

                    // historial guardado (BatteryLog): sigue ahí después de reiniciar
                    Label { visible: Power.hasBattery; text: "Historial" }
                    Card {
                        visible: Power.hasBattery
                        Setting {
                            id: batHist
                            first: true
                            property int hours: 24
                            title: BatteryLog.lastUnplug ? "Con batería desde hace " + (Power.duration(BatteryLog.sinceUnplug()) || "un momento") : "Carga"
                            subtitle: "Lo enchufado va marcado abajo. Los huecos son ratos con el equipo apagado o suspendido."
                            Segmented {
                                options: [{ label: "24 h", value: 24 }, { label: "7 días", value: 168 }]
                                current: batHist.hours
                                onPicked: value => batHist.hours = value
                            }
                        }
                        Item {
                            width: parent.width; height: 196
                            BatteryChart {
                                anchors { fill: parent; leftMargin: 16; rightMargin: 16; bottomMargin: 14 }
                                hours: batHist.hours
                            }
                        }
                    }

                    Card {
                        visible: Power.profilesAvailable
                        Setting {
                            first: true
                            title: "Modo de energía"
                            subtitle: Power.profile === PowerProfile.PowerSaver ? "Ahorro: la batería dura más, el equipo va algo más lento."
                                    : Power.profile === PowerProfile.Performance ? "Rendimiento: lo más rápido posible; gasta más y se calienta más."
                                    : "Equilibrado: rápido cuando hace falta y ahorra el resto del tiempo."
                            Segmented {
                                options: [{ label: "Ahorro", value: PowerProfile.PowerSaver }, { label: "Equilibrado", value: PowerProfile.Balanced }]
                                         .concat(PowerProfiles.hasPerformanceProfile ? [{ label: "Rendimiento", value: PowerProfile.Performance }] : [])
                                current: Power.profile
                                onPicked: value => Power.setProfile(value)
                            }
                        }
                    }

                    Label { text: "Si no usas el equipo" }
                    Card {
                        Setting {
                            first: true
                            title: "Apagar la pantalla"
                            Segmented {
                                options: [{ label: "2 min", value: 2 }, { label: "5 min", value: 5 }, { label: "10 min", value: 10 }, { label: "30 min", value: 30 }, { label: "Nunca", value: 0 }]
                                current: Prefs.data.screenOff
                                onPicked: value => Prefs.data.screenOff = value
                            }
                        }
                        Setting {
                            title: "Bloquear al apagar la pantalla"
                            subtitle: "Para volver hará falta tu contraseña. Al suspender siempre se bloquea."
                            Switch { checked: Prefs.data.lockOnIdle; onToggled: Prefs.data.lockOnIdle = !Prefs.data.lockOnIdle }
                        }
                        Setting {
                            visible: Power.hasBattery
                            title: "Suspender con batería"
                            Segmented {
                                options: [{ label: "5 min", value: 5 }, { label: "15 min", value: 15 }, { label: "30 min", value: 30 }, { label: "1 h", value: 60 }, { label: "Nunca", value: 0 }]
                                current: Prefs.data.suspendBattery
                                onPicked: value => Prefs.data.suspendBattery = value
                            }
                        }
                        Setting {
                            title: Power.hasBattery ? "Suspender enchufado" : "Suspender"
                            subtitle: "Suspendido gasta muy poca energía y vuelve al instante, tal como lo dejaste."
                            Segmented {
                                options: [{ label: "15 min", value: 15 }, { label: "30 min", value: 30 }, { label: "1 h", value: 60 }, { label: "2 h", value: 120 }, { label: "Nunca", value: 0 }]
                                current: Prefs.data.suspendAC
                                onPicked: value => Prefs.data.suspendAC = value
                            }
                        }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Mientras ves un vídeo o una videollamada, la pantalla no se apaga."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                    Label { text: "Botones" }
                    Card {
                        Setting {
                            first: true
                            visible: Power.hasBattery
                            title: "Al cerrar la tapa"
                            Segmented {
                                options: [{ label: "Suspender", value: "suspend" }, { label: "Bloquear", value: "lock" }, { label: "Nada", value: "nothing" }]
                                current: Prefs.data.lidAction
                                onPicked: value => Prefs.data.lidAction = value
                            }
                        }
                        Setting {
                            first: !Power.hasBattery
                            title: "Al pulsar el botón de encendido"
                            Segmented {
                                options: [{ label: "Preguntar", value: "ask" }, { label: "Suspender", value: "suspend" }, { label: "Apagar", value: "poweroff" }]
                                current: Prefs.data.powerAction
                                onPicked: value => Prefs.data.powerAction = value
                            }
                        }
                    }

                    Label { text: "Ahora" }
                    Card {
                        Setting {
                            first: true
                            title: "Bloquear la pantalla"
                            subtitle: "Super + L"
                            Button { text: "Bloquear"; onClicked: Lock.lock() }
                        }
                        Setting {
                            title: "Suspender"
                            Button { text: "Suspender"; onClicked: Power.suspend() }
                        }
                        Setting {
                            visible: Power.canHibernate
                            title: "Hibernar"
                            Button { text: "Hibernar"; onClicked: Power.hibernate() }
                        }
                    }

                    // hibernar: guarda lo abierto en el disco y apaga; necesita un archivo de intercambio
                    // del tamaño de la memoria (bzn-hibernar lo crea o lo quita)
                    Label { visible: Power.hibernation.size > 0; text: "Hibernar" }
                    Card {
                        visible: Power.hibernation.size > 0
                        Setting {
                            id: hibRow
                            first: true
                            readonly property var h: Power.hibernation
                            readonly property bool on: Power.canHibernate
                            title: "Permitir hibernar"
                            subtitle: hibAction.running ? (on ? "Quitando…" : "Preparando el disco…")
                                : on ? "Hibernar aparece en el menú de apagado. Guarda lo abierto en el disco, apaga del todo y al encender vuelve tal como lo dejaste."
                                : !h.ours && h.free < h.need ? "Hacen falta " + h.need + " GB libres en el disco para guardar la memoria."
                                : "Guarda lo abierto en el disco y apaga del todo" + (Power.hasBattery ? ", sin gastar batería" : "") + ". Ocupa " + h.size + " GB del disco."
                            Switch {
                                // si ya se podía hibernar sin nosotros (una partición de intercambio), no hay nada que quitar
                                enabled: !hibAction.running && (Power.hibernation.ours || (!hibRow.on && Power.hibernation.free >= Power.hibernation.need))
                                opacity: enabled ? 1 : 0.5
                                checked: hibRow.on
                                onToggled: {
                                    Ui.authHint = hibRow.on ? "Para dejar de hibernar y liberar el disco." : "Para preparar el disco para hibernar.";
                                    hibAction.command = ["pkexec", "/usr/local/bin/bzn-hibernar", hibRow.on ? "quitar" : "activar"];
                                    hibAction.running = true;
                                }
                            }
                        }
                    }
                    Error { visible: text !== ""; text: hibAction.error }
                    Process {
                        id: hibAction
                        property string error: ""
                        onStarted: error = ""
                        stdout: StdioCollector { id: hibOut }
                        onExited: code => {
                            const m = /ERROR (.*)/.exec(hibOut.text);
                            error = code === 0 ? "" : code === 126 ? "No se autorizó." : m ? m[1] + "." : "No se pudo preparar el disco.";
                            Power.checkHibernate();
                        }
                    }
                }

                // ── actualizaciones ──
                Column {
                    visible: win.section === "actualizaciones"
                    width: parent.width; spacing: 12
                    Title { title: "Actualizaciones"; subtitle: "Sistema, apps y firmware de los dispositivos. Antes de cada actualización del sistema se guarda una copia para poder volver atrás." }
                    Text {
                        visible: Updates.version !== ""
                        text: "Tienes Blakzen " + Updates.version + "."
                        color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                    }
                    Text {
                        visible: Ui.live
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "En el sistema en vivo no se actualiza: los cambios se perderían al apagar. Instala Blakzen para tenerlo siempre al día."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    // estado
                    Card {
                        visible: !Ui.live || Updates.state !== "idle"
                        Item {
                            width: parent.width
                            height: Math.max(updHead.implicitHeight, updBtns.visible ? updBtns.implicitHeight : 0, 44) + 36
                            Rectangle {
                                id: updBadge
                                x: 18; y: 18; width: 44; height: 44; radius: 14
                                color: Theme.alpha(Theme.accent, Updates.count || Updates.pending ? 0.18 : 0.1)
                                Icon {
                                    id: updIcon
                                    anchors.centerIn: parent; width: 22; height: 22
                                    source: Qt.resolvedUrl("icons/" + (Updates.state === "none" && !Updates.pending ? "check" : "restart") + ".svg")
                                    tint: Theme.accent
                                    RotationAnimation on rotation { running: Updates.state === "checking" || Updates.job !== ""; from: 0; to: 360; duration: 1400; loops: Animation.Infinite
                                                                    onRunningChanged: if (!running) updIcon.rotation = 0 }
                                }
                            }
                            Column {
                                id: updHead
                                anchors { left: updBadge.right; leftMargin: 16; right: updBtns.left; rightMargin: 16; top: parent.top; topMargin: 18 }
                                spacing: 4
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap
                                    text: Updates.job === "system" ? "Instalando actualizaciones…"
                                        : Updates.job === "reboot" ? "Descargando actualizaciones…"
                                        : Updates.job === "apps" ? "Actualizando las apps…"
                                        : Updates.job === "firmware" ? "Instalando el firmware…"
                                        : Updates.pending ? "Se instalarán al reiniciar"
                                        : Updates.rebootNeeded ? "Reinicia para terminar"
                                        : Updates.state === "checking" ? "Buscando actualizaciones…"
                                        : Updates.state === "ready" ? (Updates.count === 1 ? "Hay 1 actualización" : "Hay " + Updates.count + " actualizaciones")
                                        : Updates.state === "none" ? "Está todo al día"
                                        : Updates.state === "net" ? "Sin conexión"
                                        : Updates.state === "error" ? "No se pudo comprobar"
                                        : Updates.state === "failed" ? "La actualización no terminó"
                                        : "Actualizaciones"
                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(17); weight: Font.DemiBold }
                                }
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap
                                    text: Updates.job || Updates.state === "failed" ? Updates.line
                                        : Updates.pending ? "Ya están descargadas. Al reiniciar se instalan antes de entrar, sin nada abierto."
                                        : Updates.rebootNeeded ? "Algunas partes del sistema se han actualizado y se usan al reiniciar."
                                        : Updates.state === "net" ? "Conéctate a internet y vuelve a buscar."
                                        : Updates.state === "error" ? Updates.error
                                        : Updates.paused ? "En pausa hasta el " + win.longDate(Prefs.data.updatesPausedUntil) + "."
                                        // un solo botón, y aquí se dice qué hará
                                        : Updates.system.length > 0 && !Ui.live
                                            ? (win.updNeedsReboot ? "Cambian partes del sistema que están en uso: se descargan ahora y se instalan al reiniciar, antes de entrar y sin nada abierto."
                                                                  : "Se instalan ahora, sin reiniciar ni cerrar nada.")
                                              + " Antes se guarda una copia del sistema."
                                        : "Última comprobación: " + win.ago(Updates.lastCheck) + "."
                                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                                }
                                Rectangle {
                                    visible: Updates.job !== ""
                                    width: parent.width; height: 6; radius: 3; color: Theme.line
                                    Rectangle {
                                        height: parent.height; radius: 3; color: Theme.accent
                                        width: Updates.progress >= 0 ? parent.width * Updates.progress / 100 : parent.width * 0.3
                                        x: Updates.progress >= 0 ? 0 : busyX
                                        property real busyX: 0
                                        SequentialAnimation on busyX {
                                            running: Updates.job !== "" && Updates.progress < 0; loops: Animation.Infinite
                                            NumberAnimation { from: 0; to: updHead.width * 0.7; duration: 900; easing.type: Easing.InOutQuad }
                                            NumberAnimation { from: updHead.width * 0.7; to: 0; duration: 900; easing.type: Easing.InOutQuad }
                                        }
                                    }
                                }
                            }
                            Column {
                                id: updBtns
                                anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 18 }
                                spacing: 8
                                visible: Updates.job === "" && Updates.state !== "checking"
                                // en el sistema en vivo solo se busca: lo instalado se perdería al apagar
                                Button {
                                    visible: Updates.pending || Updates.rebootNeeded
                                    text: "Reiniciar ahora"; primary: true
                                    onClicked: Power.reboot()
                                }
                                // núcleo, systemd, gráficos…: al reiniciar (sin nada en uso); el resto, en el momento
                                Button {
                                    visible: !Ui.live && !Updates.pending && Updates.system.length > 0
                                    // con partes en uso solo descarga y prepara: el reinicio lo propone después («Reiniciar ahora»)
                                    text: "Actualizar"
                                    primary: !Updates.rebootNeeded
                                    onClicked: win.updNeedsReboot ? Updates.prepareReboot() : Updates.installNow()
                                }
                                Button {
                                    visible: Updates.pending
                                    text: "Cancelar"
                                    onClicked: Updates.cancelPending()
                                }
                                Button {
                                    visible: !Updates.pending && (Updates.system.length === 0 || Ui.live)
                                    text: "Buscar"; primary: !Updates.rebootNeeded && Updates.count === 0
                                    onClicked: Updates.check()
                                }
                            }
                        }
                    }

                    // sistema
                    Label { text: "Sistema · " + Updates.system.length; visible: Updates.system.length > 0 && !Updates.pending }
                    Card {
                        visible: Updates.system.length > 0 && !Updates.pending
                        Repeater {
                            model: win.updAll ? Updates.system : Updates.system.slice(0, 6)
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.name
                                subtitle: modelData.from + "  →  " + modelData.to + (Updates.critical.test(modelData.name) ? "  ·  se usa al reiniciar" : "")
                            }
                        }
                        Setting {
                            visible: Updates.system.length > 6
                            title: win.updAll ? "Mostrar menos" : "Y " + (Updates.system.length - 6) + " más"
                            Button { text: win.updAll ? "Menos" : "Ver todas"; onClicked: win.updAll = !win.updAll }
                        }
                    }

                    // apps
                    Label { text: "Apps · " + Updates.apps.length; visible: Updates.apps.length > 0 }
                    Card {
                        visible: Updates.apps.length > 0
                        Setting {
                            first: true
                            title: Updates.apps.slice(0, 4).map(a => a.name).join(", ") + (Updates.apps.length > 4 ? " y " + (Updates.apps.length - 4) + " más" : "")
                            subtitle: "Las apps de la Tienda se actualizan sin reiniciar."
                            Button { text: "Actualizar apps"; visible: Updates.job === "" && !Ui.live; onClicked: Updates.updateApps() }
                        }
                    }

                    // firmware
                    Label { text: "Firmware · " + Updates.firmware.length; visible: Updates.firmware.length > 0 }
                    Card {
                        visible: Updates.firmware.length > 0
                        Repeater {
                            model: Updates.firmware
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.name
                                subtitle: (modelData.what ? modelData.what + "\n" : "") + "Versión " + modelData.from + "  →  " + modelData.to
                            }
                        }
                        Setting {
                            title: "Instalar el firmware"
                            subtitle: "Viene del fabricante (LVFS). Algunos se aplican al reiniciar: no apagues el equipo mientras tanto y, si es un portátil, déjalo enchufado."
                            Button { text: "Instalar"; visible: Updates.job === "" && !Ui.live; onClicked: Updates.installFirmware() }
                        }
                    }

                    // opciones
                    Label { text: "Opciones"; visible: !Ui.live }
                    Card {
                        visible: !Ui.live
                        Setting {
                            first: true
                            title: "Buscar solas"
                            subtitle: "Blakzen mira si hay algo nuevo al entrar y cada pocas horas, y te avisa. Nunca instala sin preguntar."
                            Switch { checked: Prefs.data.updatesAuto !== false; onToggled: Prefs.data.updatesAuto = !checked }
                        }
                        Setting {
                            title: Updates.paused ? "En pausa hasta el " + win.longDate(Prefs.data.updatesPausedUntil) : "Pausar una semana"
                            subtitle: "Sin avisos ni búsquedas automáticas. Puedes seguir buscando a mano."
                            Button { text: Updates.paused ? "Reanudar" : "Pausar"; onClicked: Updates.pause(Updates.paused ? 0 : 7) }
                        }
                    }

                    // historial
                    Label { text: "Historial"; visible: Updates.history.length > 0 }
                    Card {
                        visible: Updates.history.length > 0
                        Repeater {
                            model: Updates.history.slice(0, 8)
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: win.longDate(modelData.date) + "  ·  " + modelData.count + (modelData.count === 1 ? " paquete" : " paquetes")
                                subtitle: modelData.names.length > 140 ? modelData.names.slice(0, 140) + "…" : modelData.names
                            }
                        }
                    }
                }

                // ── dispositivos ──
                Column {
                    visible: win.section === "dispositivos"
                    width: parent.width; spacing: 12
                    Title { title: "Dispositivos"; subtitle: "Casi todo funciona con lo que trae Blakzen. Si algún componente necesita un controlador aparte, sale aquí." }

                    // controladores adicionales
                    Label { text: "Controladores adicionales" }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Solo salen si este equipo tiene una pieza que los aprovecha (gráfica NVIDIA, wifi Broadcom, impresora HP, lector de huellas). «Instalar» los descarga e instala al momento; después se actualizan con el resto del sistema. Las huellas se registran en Ajustes › Cuenta."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Card {
                        Setting {
                            first: true
                            visible: win.drivers.length === 0
                            title: win.devLoading ? "Revisando el equipo…" : "No hace falta nada más"
                            subtitle: win.devLoading ? "" : "Todo lo que tiene este equipo funciona con los controladores de serie."
                        }
                        Repeater {
                            model: win.drivers
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.name + (modelData.installed ? "  ·  instalado" : "")
                                subtitle: modelData.why
                                Button {
                                    visible: !modelData.installed
                                    text: win.devInstalling === modelData.key ? "Instalando…" : "Instalar"
                                    // un solo botón de acento: el primero que falte (o «Reiniciar», si ya toca)
                                    primary: !win.devReboot && win.drivers.findIndex(d => !d.installed) === index
                                    onClicked: if (!win.devInstalling) win.installDriver(modelData.key)
                                }
                            }
                        }
                        Setting {
                            visible: win.devReboot
                            title: "Reinicia para usar el controlador nuevo"
                            Button { text: "Reiniciar"; primary: true; onClicked: Power.reboot() }
                        }
                    }

                    // firmware
                    Label { text: "Firmware"; visible: win.fwDevices.length > 0 }
                    Text {
                        visible: win.fwDevices.length > 0
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "El programa que llevan dentro algunas piezas (placa, disco, cámara…). Estas pueden actualizarlo desde Blakzen, con lo que su fabricante publica en LVFS, el servicio de firmware para Linux. Cuando haya una versión nueva saldrá en Actualizaciones; si no hay, no hace falta hacer nada."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Card {
                        visible: win.fwDevices.length > 0
                        Repeater {
                            model: win.fwDevices
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.name
                                subtitle: "Versión " + (modelData.version || "desconocida")
                            }
                        }
                        Setting {
                            title: Updates.firmware.length ? (Updates.firmware.length === 1 ? "Hay 1 actualización de firmware" : "Hay " + Updates.firmware.length + " actualizaciones de firmware") : "Está al día"
                            Button { text: "Abrir"; onClicked: Ui.settingsSection = "actualizaciones" }
                        }
                    }

                    // lo que hay
                    Label { text: "En este equipo" }
                    Card {
                        Repeater {
                            model: win.devices
                            Item {
                                required property var modelData
                                required property int index
                                readonly property bool isSettingRow: true
                                width: parent.width; height: 54
                                Divider { visible: index > 0 }
                                Icon {
                                    id: devIcon
                                    x: 18; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18
                                    source: Qt.resolvedUrl("icons/" + (win.devTypes[modelData.type] || win.devTypes.otro)[1] + ".svg")
                                    tint: Theme.dim
                                }
                                Column {
                                    anchors { left: devIcon.right; leftMargin: 14; right: devState.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    spacing: 2
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
                                    Text { width: parent.width; elide: Text.ElideRight; text: (win.devTypes[modelData.type] || win.devTypes.otro)[0] + (modelData.driver ? "  ·  " + modelData.driver : "")
                                           color: Theme.dim; font { family: Theme.mono; pixelSize: Theme.px(11) } }
                                }
                                Text {
                                    id: devState
                                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                                    // un lector de huellas que fprintd no conoce: no hay nada que instalar
                                    text: modelData.ok ? "Funciona" : modelData.nocompat ? "No compatible" : "Sin controlador"
                                    color: modelData.ok ? Theme.accent : "#e5484d"
                                    font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold }
                                }
                            }
                        }
                    }
                }

                // ── panel rápido ──
                Column {
                    visible: win.section === "panel"
                    width: parent.width; spacing: 12
                    Title { title: "Panel rápido"; subtitle: "Lo que sale al pulsar la hora en la barra. Elige qué casillas y barras ves y en qué orden; lo que quites sigue en Ajustes." }
                    Repeater {
                        model: [{ kind: "tiles", name: "Casillas", note: "Van de dos en dos, de izquierda a derecha." },
                                { kind: "rows", name: "Barras", note: "Debajo de las notificaciones. El brillo cambia el de la propia pantalla (un portátil o un monitor con DDC/CI) o, si no se puede, oscurece la imagen." }]
                        Column {
                            id: qgroup
                            required property var modelData
                            readonly property var shown: Prefs.quickShown(modelData.kind)
                            // primero las que se ven, en su orden; después el resto, en el del catálogo
                            readonly property var items: shown.map(k => Prefs.quickCatalog[modelData.kind].find(x => x.key === k))
                                .concat(Prefs.quickCatalog[modelData.kind].filter(x => shown.indexOf(x.key) < 0))
                            width: parent.width; spacing: 12
                            Label { text: qgroup.modelData.name; topPadding: 4 }
                            Card {
                                Repeater {
                                    model: qgroup.items
                                    QuickItem {
                                        required property var modelData
                                        required property int index
                                        first: index === 0
                                        kind: qgroup.modelData.kind
                                        key: modelData.key
                                        title: modelData.name
                                        shown: index < qgroup.shown.length
                                        canUp: index > 0
                                        canDown: index < qgroup.shown.length - 1
                                    }
                                }
                            }
                            Text { width: parent.width; text: qgroup.modelData.note; wrapMode: Text.WordWrap; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                        }
                    }
                    Button { text: "Volver a lo de siempre"; onClicked: Prefs.resetQuick() }
                }

                // ── accesibilidad ──
                Column {
                    visible: win.section === "accesibilidad"
                    width: parent.width; spacing: 12
                    Title { title: "Accesibilidad"; subtitle: "Texto más grande, más contraste, una lupa y un lector de pantalla. Se aplica a Blakzen y a las apps." }
                    Label { text: "Ver" }
                    Card {
                        Setting {
                            first: true
                            title: "Tamaño del texto"
                            subtitle: "En la barra, en Ajustes y en las apps."
                            Segmented {
                                options: [{ label: "100 %", value: 1 }, { label: "115 %", value: 1.15 }, { label: "130 %", value: 1.3 }, { label: "150 %", value: 1.5 }]
                                current: Prefs.data.textScale
                                onPicked: v => Prefs.data.textScale = v
                            }
                        }
                        Setting {
                            title: "Alto contraste"
                            subtitle: "Fondos opacos, bordes marcados y texto más nítido."
                            Switch { checked: Prefs.data.highContrast; onToggled: Prefs.data.highContrast = !Prefs.data.highContrast }
                        }
                        Setting {
                            title: "Menos animaciones"
                            subtitle: "Ventanas, menús y paneles aparecen y desaparecen sin movimiento."
                            Switch { checked: Prefs.data.reduceMotion; onToggled: Prefs.data.reduceMotion = !Prefs.data.reduceMotion }
                        }
                    }
                    Label { text: "Lupa" }
                    Card {
                        Setting {
                            first: true
                            title: "Lupa"
                            subtitle: "Amplía la pantalla alrededor del puntero. Super + Alt + 8 la enciende; Super + Alt + «+» y «−» acercan y alejan."
                            Switch { checked: A11y.zoomOn; onToggled: A11y.toggleZoom() }
                        }
                        Setting {
                            title: "Aumento"
                            subtitle: A11y.zoomOn ? "Ahora al " + Math.round(A11y.zoom * 100) + " %." : "El que usará al encenderla."
                            Segmented {
                                options: [{ label: "150 %", value: 1.5 }, { label: "200 %", value: 2 }, { label: "300 %", value: 3 }, { label: "400 %", value: 4 }]
                                // la más cercana: con los atajos se puede quedar entre dos (250 %)
                                readonly property real level: A11y.zoomOn ? A11y.zoom : A11y.zoomLevel
                                current: [1.5, 2, 3, 4].reduce((a, b) => Math.abs(b - level) < Math.abs(a - level) ? b : a)
                                onPicked: v => { if (A11y.zoomOn) A11y.setZoom(v); else Prefs.data.zoomLevel = v; }
                            }
                        }
                    }
                    Label { text: "Lector de pantalla" }
                    Card {
                        Setting {
                            first: true
                            title: "Leer la pantalla en voz alta"
                            subtitle: "Orca lee lo que tiene el foco al moverte con el teclado. Super + Alt + S lo activa y lo para."
                            Switch { checked: A11y.reader; onToggled: A11y.toggleReader() }
                        }
                        Setting {
                            title: "Voz, velocidad y teclas"
                            subtitle: "Las preferencias del propio Orca."
                            Button { text: "Abrir"; onClicked: Quickshell.execDetached(["orca", "-s"]) }
                        }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Se leen Ajustes (Tab y flechas para moverse, Espacio para elegir), el lanzador, los avisos y los cambios de volumen y brillo, además de Archivos, Firefox y las apps de GNOME. Al panel rápido y a la barra todavía no se llega con el teclado."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                }

                // ── barra y menú ──
                Column {
                    visible: win.section === "barra"
                    width: parent.width; spacing: 12
                    Label { text: "Menú de inicio"; topPadding: 0 }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Lo que abren el botón de la barra y la tecla Super. Todos llevan Portapapeles, Emojis y el botón de apagar. Super + Espacio abre siempre el buscador."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Grid {
                        id: styleGrid
                        width: parent.width
                        columns: width > 620 ? 5 : 3
                        columnSpacing: 12; rowSpacing: 14
                        Repeater {
                            model: [{ key: "buscador", name: "Buscador", detail: "Centrado · de serie" },
                                    { key: "clasico", name: "Clásico", detail: "Lista y ancladas" },
                                    { key: "columna", name: "Ancladas y todas", detail: "En una columna" },
                                    { key: "tipo", name: "Por tipo", detail: "En carpetas" },
                                    { key: "completo", name: "Pantalla completa", detail: "Todas a la vez" }]
                            Column {
                                id: styleOpt
                                required property var modelData
                                readonly property bool on: (Prefs.data.menuStyle || "buscador") === modelData.key
                                function pick() { Prefs.data.menuStyle = modelData.key; }
                                width: (styleGrid.width - styleGrid.columnSpacing * (styleGrid.columns - 1)) / styleGrid.columns
                                spacing: 8
                                Rectangle {
                                    width: parent.width; height: Math.round(width * 0.62); radius: 10
                                    color: Theme.light ? "#dfe3ea" : "#131820"
                                    border { width: styleOpt.on ? 2 : 1; color: styleOpt.on ? Theme.accent : Theme.alpha(Theme.text, 0.12) }
                                    clip: true
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: styleOpt.modelData.name + ", " + styleOpt.modelData.detail
                                    Accessible.description: "Menú de inicio"
                                    Accessible.checkable: true
                                    Accessible.checked: styleOpt.on
                                    Accessible.focusable: true
                                    Accessible.onPressAction: styleOpt.pick()
                                    Keys.onSpacePressed: styleOpt.pick()
                                    Keys.onReturnPressed: styleOpt.pick()
                                    FocusRing {}
                                    MenuSketch { anchors.fill: parent; anchors.margins: 1; kind: styleOpt.modelData.key }
                                    Chosen { visible: styleOpt.on; anchors { top: parent.top; right: parent.right; margins: 6 } }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: styleOpt.pick() }
                                }
                                Column {
                                    width: parent.width
                                    Text { width: parent.width; elide: Text.ElideRight; text: styleOpt.modelData.name; color: styleOpt.on ? Theme.text : Theme.dim
                                           font { family: Theme.ui; pixelSize: Theme.px(13); weight: styleOpt.on ? Font.DemiBold : Font.Medium } }
                                    Text { width: parent.width; elide: Text.ElideRight; text: styleOpt.modelData.detail; color: Theme.dim
                                           font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                }
                            }
                        }
                    }
                    Card {
                        Setting {
                            first: true
                            title: "Abrir con la tecla Super"
                            subtitle: "Al soltarla sin pulsar nada más."
                            Switch { checked: Prefs.data.menuSuper !== false; onToggled: Prefs.data.menuSuper = !checked }
                        }
                        Setting {
                            visible: (Prefs.data.menuStyle || "buscador") !== "buscador"
                            title: "Mostrar archivos recientes"
                            subtitle: "Lo último que has abierto, junto a las ancladas."
                            Switch { checked: Prefs.data.menuRecent !== false; onToggled: Prefs.data.menuRecent = !checked }
                        }
                        Setting {
                            visible: ["columna", "tipo", "completo"].indexOf(Prefs.data.menuStyle) >= 0
                            title: "Al abrir, empezar en"
                            subtitle: "Escribir busca siempre, estés donde estés."
                            Segmented {
                                options: [{ label: "Ancladas", value: "ancladas" }, { label: "Todas las apps", value: "todas" }]
                                current: Prefs.data.menuStart === "todas" ? "todas" : "ancladas"
                                onPicked: value => Prefs.data.menuStart = value
                            }
                        }
                        Setting {
                            title: "Botón de inicio"
                            subtitle: "Junto al campo de búsqueda, o solo el icono para dejar más sitio a las apps."
                            Segmented {
                                options: [{ label: "Con búsqueda", value: true }, { label: "Solo el icono", value: false }]
                                current: Prefs.data.barButtonText !== false
                                onPicked: value => Prefs.data.barButtonText = value
                            }
                        }
                    }
                    Text {
                        visible: (Prefs.data.menuStyle || "buscador") !== "buscador"
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Para anclar o quitar una app del inicio, o de la barra, haz clic derecho sobre ella en el menú."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Label { text: "Barra" }
                    Card {
                        Setting {
                            first: true
                            title: "Ocultar la barra"
                            subtitle: "Deja toda la pantalla para las ventanas: la barra asoma al llevar el ratón al borde de abajo."
                            Switch { checked: Ui.barHidden; onToggled: Ui.barHidden = !Ui.barHidden }
                        }
                    }
                    Label { text: "Escritorios" }
                    Card {
                        Setting {
                            first: true
                            title: "Número de escritorios"
                            subtitle: "Las ventanas que queden en uno que quites no se cierran: su punto sigue en la barra hasta que las muevas."
                            Segmented {
                                options: [1, 2, 3, 4, 5, 6, 7, 8, 9].map(n => ({ label: String(n), value: n }))
                                current: Prefs.desktops
                                onPicked: value => Prefs.setDesktops(value)
                            }
                        }
                        Setting {
                            title: "Mostrar los escritorios en la barra"
                            subtitle: "Los puntos junto al botón de inicio. Sin ellos se cambia con Super + Ctrl + ← →."
                            Switch { checked: Prefs.data.barDesktops !== false; onToggled: Prefs.data.barDesktops = !checked }
                        }
                        Setting {
                            title: "Apps abiertas en la barra"
                            subtitle: "Las de todos los escritorios, o solo las del que tienes delante. Las ancladas salen siempre."
                            Segmented {
                                options: [{ label: "De todos", value: "todos" }, { label: "Solo de este", value: "este" }]
                                current: Prefs.data.barWindows
                                onPicked: value => Prefs.data.barWindows = value
                            }
                        }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Para llevar una ventana a otro escritorio, arrástrala y suéltala sobre su número, arriba. También con Super + Mayús + ← →, o con el clic derecho en su icono de la barra."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }

                    // iconos de segundo plano: en la barra (con su icono), dentro de ^ o sin mostrar
                    Label { text: "Iconos de la barra" }
                    Card {
                        Repeater {
                            model: win.trayApps
                            Setting {
                                id: trayRow
                                required property var modelData
                                required property int index
                                readonly property int barAt: win.trayBarKeys.indexOf(modelData.key)
                                first: index === 0
                                title: modelData.name
                                subtitle: (modelData.place === "bar" ? "Con su icono en la barra"
                                           : modelData.place === "menu" ? "Dentro de ^, junto a la hora"
                                           : "No se muestra; sigue funcionando")
                                          + (modelData.open ? "" : " · No está abierta")
                                QuickMove {
                                    visible: trayRow.modelData.place === "bar"
                                    anchors.verticalCenter: parent.verticalCenter
                                    item: trayRow; up: true; can: trayRow.barAt > 0
                                    action: dir => Prefs.moveTray(win.trayBarKeys, trayRow.modelData.key, dir)
                                }
                                QuickMove {
                                    visible: trayRow.modelData.place === "bar"
                                    anchors.verticalCenter: parent.verticalCenter
                                    item: trayRow; up: false; can: trayRow.barAt >= 0 && trayRow.barAt < win.trayBarKeys.length - 1
                                    action: dir => Prefs.moveTray(win.trayBarKeys, trayRow.modelData.key, dir)
                                }
                                Segmented {
                                    anchors.verticalCenter: parent.verticalCenter
                                    options: [{ label: "En la barra", value: "bar" }, { label: "Dentro de ^", value: "menu" }, { label: "No mostrar", value: "off" }]
                                    current: trayRow.modelData.place
                                    onPicked: v => Prefs.setTrayPlace(trayRow.modelData.key, trayRow.modelData.name, v)
                                }
                            }
                        }
                        Setting {
                            first: win.trayApps.length === 0
                            title: "Apps nuevas"
                            subtitle: "Dónde sale una app la primera vez que se queda en segundo plano."
                            Segmented {
                                anchors.verticalCenter: parent.verticalCenter
                                options: [{ label: "En la barra", value: "bar" }, { label: "Dentro de ^", value: "menu" }]
                                current: Prefs.data.trayNewPlace
                                onPicked: v => Prefs.data.trayNewPlace = v
                            }
                        }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Las apps que siguen abiertas sin ventana, como las de mensajes o sincronización, y Tailscale. Un clic en su icono abre su menú o su ventana; con el clic derecho se pasan a ^ o a la barra. Las flechas cambian el orden en la barra."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                }

                // ── apariencia ──
                Column {
                    visible: win.section === "apariencia"
                    width: parent.width; spacing: 12
                    Label { text: "Modo"; topPadding: 0 }
                    Row {
                        spacing: 14
                        Repeater {
                            model: [{ key: "auto", name: "Automático" }, { key: "light", name: "Claro" }, { key: "dark", name: "Oscuro" }]
                            Column {
                                id: modeOpt
                                required property var modelData
                                readonly property bool isAuto: modelData.key === "auto"
                                readonly property bool on: isAuto ? Theme.auto : !Theme.auto && Theme.mode === modelData.key
                                function pick() { if (isAuto) Theme.setAuto(); else Theme.setMode(modelData.key); }
                                spacing: 8
                                Rectangle {
                                    id: modeCard
                                    width: 168; height: 100; radius: 12
                                    color: modeOpt.modelData.key === "dark" ? "#14161c" : "#eef0f4"
                                    // automático: mitad día, mitad noche
                                    gradient: modeOpt.isAuto ? autoGrad : null
                                    Gradient {
                                        id: autoGrad
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0.5; color: "#eef0f4" }
                                        GradientStop { position: 0.501; color: "#0b0c11" }
                                    }
                                    border { width: 1; color: Theme.contrast ? Theme.border : Theme.alpha(Theme.text, 0.12) }
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: modeOpt.modelData.name
                                    Accessible.description: "Modo"
                                    Accessible.checkable: true
                                    Accessible.checked: modeOpt.on
                                    Accessible.focusable: true
                                    Accessible.onPressAction: modeOpt.pick()
                                    Keys.onSpacePressed: modeOpt.pick()
                                    Keys.onReturnPressed: modeOpt.pick()
                                    FocusRing {}
                                    // dibujo: dos renglones y un botón con el acento, en claro, en oscuro o en los dos
                                    Repeater {
                                        model: modeOpt.isAuto ? [{ x: 0, dark: false }, { x: 84, dark: true }] : [{ x: 0, dark: modeOpt.modelData.key === "dark" }]
                                        Item {
                                            id: sketch
                                            required property var modelData
                                            x: modelData.x + 16; y: 18
                                            Rectangle { width: modeOpt.isAuto ? 44 : 60; height: 6; radius: 3; color: sketch.modelData.dark ? "#e9ebf1" : "#14161d" }
                                            Rectangle { y: 12; width: modeOpt.isAuto ? 56 : 92; height: 6; radius: 3; color: sketch.modelData.dark ? "#5f6676" : "#a8aebb" }
                                            Rectangle { y: 28; width: 28; height: 8; radius: 4; color: sketch.modelData.dark ? Theme.accentsDark[Theme.accentIndex] : Theme.accentsLight[Theme.accentIndex] }
                                        }
                                    }
                                    Chosen { visible: modeOpt.on; anchors { top: parent.top; right: parent.right; margins: 8 } }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: modeOpt.pick() }
                                }
                                Text {
                                    leftPadding: 1
                                    text: modeOpt.modelData.name
                                    color: modeOpt.on ? Theme.text : Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(13); weight: modeOpt.on ? Font.DemiBold : Font.Medium }
                                }
                            }
                        }
                    }
                    Card {
                        visible: Theme.auto
                        Setting {
                            first: true
                            title: "Cambiar"
                            Segmented {
                                options: [{ label: "Con el sol", value: "sol" }, { label: "Horario", value: "horario" }]
                                current: Prefs.data.themeWhen === "horario" ? "horario" : "sol"
                                onPicked: value => Prefs.data.themeWhen = value
                            }
                        }
                        Setting {
                            visible: Theme.bySchedule
                            title: "Oscuro"
                            TimeBox { minutes: Prefs.data.themeDarkFrom; onChanged: m => Prefs.data.themeDarkFrom = m }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "a"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                            TimeBox { minutes: Prefs.data.themeDarkTo; onChanged: m => Prefs.data.themeDarkTo = m }
                        }
                    }
                    Text {
                        visible: Theme.auto && !Theme.bySchedule
                        width: parent.width; wrapMode: Text.WordWrap
                        text: !Sun.ready ? "No sé cuándo anochece en tu zona horaria (" + (Sun.zone || "sin zona") + "), así que se queda como está. Elige la zona en Ajustes › Idioma y hora."
                            : Sun.rise < 0 || Sun.set < 0 ? (Sun.polarDay ? "Hoy no se pone el sol donde estás: modo claro todo el día." : "Hoy no sale el sol donde estás: modo oscuro todo el día.")
                            : "Claro desde las " + Sun.clock(Sun.rise) + " y oscuro desde las " + Sun.clock(Sun.set) + ", con la salida y la puesta del sol de hoy en tu zona horaria (" + Sun.city + "). No se usa tu ubicación."
                        color: Theme.dim; lineHeight: 1.25; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                    }
                    Item { width: 1; height: 1 }
                    Card {
                        Setting {
                            id: accentRow
                            readonly property var names: ["Menta", "Azul", "Lila", "Naranja", Theme.light ? "Grafito" : "Blanco"]
                            first: true
                            title: "Color de acento: " + (names[Theme.accentIndex] ?? "")
                            subtitle: "Botones, lo elegido y las carpetas."
                            gap: 16
                            Repeater {
                                model: Theme.accents
                                Rectangle {
                                    id: swatch
                                    required property color modelData
                                    required property int index
                                    readonly property bool on: Theme.accentIndex === index
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22; height: 22; radius: 11
                                    color: modelData
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: accentRow.names[index]
                                    Accessible.description: "Color de acento"
                                    Accessible.checkable: true
                                    Accessible.checked: on
                                    Accessible.focusable: true
                                    Accessible.onPressAction: Theme.accentIndex = index
                                    Keys.onSpacePressed: Theme.accentIndex = index
                                    Keys.onReturnPressed: Theme.accentIndex = index
                                    FocusRing { anchors.margins: -7; radius: width / 2 }
                                    // el elegido: anillo de su color y el visto dentro
                                    Rectangle {
                                        visible: swatch.on
                                        anchors { fill: parent; margins: -4.5 }
                                        radius: width / 2
                                        color: "transparent"
                                        border { width: 1.5; color: swatch.modelData }
                                    }
                                    Icon { visible: swatch.on; anchors.centerIn: parent; width: 12; height: 12; source: Qt.resolvedUrl("icons/check-bold.svg"); tint: Theme.onAccent }
                                    MouseArea { anchors { fill: parent; margins: -5 } cursorShape: Qt.PointingHandCursor; onClicked: Theme.accentIndex = swatch.index }
                                }
                            }
                            Item { width: 1; height: 1 }      // sitio para el anillo del último
                        }
                    }

                    // cristal: la barra, el panel rápido, el buscador, los avisos y, si se quiere, las barras laterales
                    Label { text: "Cristal" }
                    Row {
                        id: glassRow
                        readonly property int cardW: Math.min(200, Math.floor((page.width - 28) / 3))
                        spacing: 14
                        Repeater {
                            model: [{ key: "solido", name: "Sin cristal", note: "Superficies opacas" }, { key: "esmerilado", name: "Esmerilado", note: "Deja pasar el color" }, { key: "liquido", name: "Líquido", note: "Con bordes que refractan" }]
                            Column {
                                id: glassOpt
                                required property var modelData
                                readonly property bool on: Theme.glassLevel === modelData.key
                                readonly property bool usable: !Theme.contrast || modelData.key === "solido"
                                function pick() { if (!Theme.contrast) Prefs.data.glass = modelData.key; }
                                spacing: 8
                                opacity: usable ? 1 : 0.45
                                Rectangle {
                                    id: glassCard
                                    width: glassRow.cardW; height: 112; radius: 12
                                    color: Theme.bg
                                    activeFocusOnTab: glassOpt.usable
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: glassOpt.modelData.name
                                    Accessible.description: "Cristal. " + glassOpt.modelData.note
                                    Accessible.checkable: true
                                    Accessible.checked: glassOpt.on
                                    Accessible.focusable: true
                                    Accessible.onPressAction: glassOpt.pick()
                                    Keys.onSpacePressed: glassOpt.pick()
                                    Keys.onReturnPressed: glassOpt.pick()
                                    FocusRing {}
                                    // dibujo: el fondo elegido con un panel y una barra encima
                                    component GlassSketch: Item {
                                        id: gs
                                        property real r: 9
                                        readonly property string level: glassOpt.modelData.key
                                        readonly property bool clear: level !== "solido"
                                        ShaderEffectSource {
                                            id: behind
                                            anchors.fill: parent
                                            visible: false
                                            sourceItem: wallPic
                                            // «Líquido»: el canto toma la imagen un poco más ancha
                                            sourceRect: gs.level === "liquido" ? Qt.rect(gs.x - 4, gs.y - 4, gs.width + 8, gs.height + 8) : Qt.rect(gs.x, gs.y, gs.width, gs.height)
                                        }
                                        Rectangle { id: gsMask; anchors.fill: parent; radius: gs.r; visible: false; layer.enabled: true }
                                        MultiEffect {
                                            visible: gs.clear
                                            anchors.fill: parent
                                            source: behind
                                            blurEnabled: true; blurMax: 24; blur: gs.level === "liquido" ? 0.25 : 1
                                            autoPaddingEnabled: false
                                            maskEnabled: true; maskSource: gsMask
                                        }
                                        Rectangle {
                                            anchors.fill: parent; radius: gs.r
                                            color: !gs.clear ? Theme.window : Theme.light ? Qt.rgba(1, 1, 1, gs.level === "liquido" ? 0.4 : 0.6) : Qt.rgba(0.04, 0.05, 0.07, gs.level === "liquido" ? 0.38 : 0.55)
                                            border { width: 1; color: !gs.clear ? Theme.border : Theme.light ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(1, 1, 1, gs.level === "liquido" ? 0.55 : 0.22) }
                                        }
                                    }
                                    Image {
                                        id: wallPic
                                        anchors.fill: parent
                                        source: Fondos.thumb(Fondos.resolve(Prefs.data.wallpaper), Theme.light)
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        layer.enabled: true
                                        layer.effect: MultiEffect { maskEnabled: true; maskSource: wallMask }
                                    }
                                    Rectangle { id: wallMask; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
                                    GlassSketch {
                                        x: parent.width - width - 12; y: 14; width: 88; height: 56
                                        Rectangle { x: 11; y: 12; width: 40; height: 6; radius: 3; color: Theme.text }
                                        Rectangle { x: 11; y: 25; width: 62; height: 6; radius: 3; color: Theme.alpha(Theme.text, 0.55) }
                                    }
                                    GlassSketch { x: 10; y: 82; width: parent.width - 20; height: 20; r: 8 }
                                    Rectangle { anchors.fill: parent; radius: 12; color: "transparent"; border { width: 1; color: Theme.contrast ? Theme.border : Theme.alpha(Theme.text, 0.12) } }
                                    Chosen { visible: glassOpt.on; anchors { top: parent.top; left: parent.left; margins: 8 } }
                                    MouseArea { anchors.fill: parent; enabled: glassOpt.usable; cursorShape: Qt.PointingHandCursor; onClicked: glassOpt.pick() }
                                }
                                Column {
                                    spacing: 1
                                    Text { leftPadding: 1; text: glassOpt.modelData.name; color: glassOpt.on ? Theme.text : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13); weight: glassOpt.on ? Font.DemiBold : Font.Medium } }
                                    Text { width: glassRow.cardW; wrapMode: Text.WordWrap; leftPadding: 1; text: glassOpt.modelData.note; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                }
                            }
                        }
                    }
                    Card {
                        visible: Theme.glass
                        Setting {
                            first: true
                            title: "Transparencia"
                            subtitle: "Por encima del 60 % cuesta más leer sobre fondos claros."
                            Slider { from: 0; to: 100; value: Prefs.data.glassAmount; onMoved: v => Prefs.data.glassAmount = Math.round(v) }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Theme.px(40); horizontalAlignment: Text.AlignRight
                                text: Prefs.data.glassAmount + " %"
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13); features: { "tnum": 1 } }
                            }
                        }
                        Setting {
                            title: "También en las ventanas de Blakzen"
                            subtitle: "La barra lateral de Ajustes, Tienda y Monitor. El contenido sigue opaco."
                            Switch { checked: Prefs.data.glassWindows; onToggled: Prefs.data.glassWindows = !Prefs.data.glassWindows }
                        }
                    }
                    Text {
                        visible: Theme.contrast
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Con el alto contraste activado no hay cristal: las superficies son opacas."
                        color: Theme.dim; lineHeight: 1.25; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                    }

                    Label { text: "Fondo de pantalla" }
                    Repeater {
                        model: Fondos.sections
                        Column {
                            id: wsec
                            required property var modelData
                            width: parent.width; spacing: 10
                            // con una sola colección sobra su título
                            WallSection { visible: Fondos.sections.length > 1; text: wsec.modelData.title }
                            Grid {
                                columns: 4; columnSpacing: 12; rowSpacing: 14
                                Repeater {
                                    model: wsec.modelData.items.map(w => ({ key: w.key, name: w.name, thumb: Fondos.thumb(w.key, Theme.light) }))
                                    WallThumb {}
                                }
                            }
                        }
                    }
                    Column {
                        width: parent.width; spacing: 10
                        WallSection { text: "Tus fotos" }
                        Grid {
                            columns: 4; columnSpacing: 12; rowSpacing: 14
                            // añadir una foto con el selector de archivos
                            Column {
                                width: win.thumbW
                                spacing: 8
                                Rectangle {
                                    id: addWall
                                    width: parent.width; height: Math.round(width * 10 / 16); radius: 10
                                    color: addArea.containsMouse ? Theme.alpha(Theme.text, 0.10) : Theme.alpha(Theme.text, 0.06)
                                    border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Añadir foto"
                                    Accessible.onPressAction: pickWall.running = true
                                    Keys.onSpacePressed: pickWall.running = true
                                    Keys.onReturnPressed: pickWall.running = true
                                    FocusRing {}
                                    Text {
                                        anchors.centerIn: parent
                                        text: pickWall.running ? "…" : "+"
                                        color: Theme.dim
                                        font { family: Theme.ui; pixelSize: 30; weight: Font.Light }
                                    }
                                    MouseArea {
                                        id: addArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (!pickWall.running) pickWall.running = true
                                    }
                                }
                                Text {
                                    width: parent.width
                                    text: "Añadir foto…"
                                    color: Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                                }
                            }
                            Repeater {
                                model: win.ownPhotos.map(p => ({ key: p, name: p.split("/").pop(), thumb: "file://" + p, removable: true }))
                                WallThumb {}
                            }
                            Repeater {
                                model: win.photos.map(p => ({ key: p, name: p.split("/").pop(), thumb: "file://" + p }))
                                WallThumb {}
                            }
                        }
                    }
                    Text {
                        // crédito de la foto de naturaleza elegida (lo piden sus licencias)
                        readonly property var c: Fondos.credit(Prefs.data.wallpaper)
                        visible: c !== null
                        width: parent.width
                        wrapMode: Text.Wrap
                        textFormat: Text.StyledText
                        text: c ? "Foto actual: " + c.nombre + ", de " + c.autor + " (" + c.licencia + "). "
                            + "<a href=\"" + c.original + "\">Ver el original</a>" : ""
                        color: Theme.text
                        linkColor: Theme.accent
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                        onLinkActivated: link => Qt.openUrlExternally(link)
                        HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }
                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: "Los fondos de Blakzen cambian solos con el modo claro u oscuro. Las fotos de naturaleza son de Wikimedia Commons, "
                            + "con licencia libre (autores en /usr/share/backgrounds/blakzen/naturaleza/CREDITOS.txt). "
                            + "Las fotos que añades se guardan aparte, así que puedes borrar o mover la original; también salen aquí las últimas de tu carpeta Imágenes."
                        color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                }

                // ── ventanas ──
                Column {
                    visible: win.section === "ventanas"
                    width: parent.width; spacing: 12
                    Title { title: "Ventanas"; subtitle: "Cómo se colocan las ventanas y los atajos para manejarlas." }
                    Card {
                        Setting {
                            first: true
                            title: "Ordenar ventanas"
                            subtitle: Ui.tiling ? "Mosaico: cada ventana nueva ocupa su hueco y nada queda tapado."
                                                : "Libres: las ventanas se quedan donde las dejas, como en Windows o macOS."
                            Switch { checked: Ui.tiling; onToggled: Ui.setTiling(!Ui.tiling) }
                        }
                    }
                    Label { text: "Atajos de teclado" }
                    Card {
                        Repeater {
                            model: [
                                ["Super + Espacio", "Buscar y abrir apps"],
                                ["Super + Intro", "Terminal"],
                                ["Super + B", "Navegador"],
                                ["Super + E", "Archivos"],
                                ["Super + I", "Ajustes"],
                                ["Super + L", "Bloquear la pantalla"],
                                ["Super + Q", "Cerrar la ventana"],
                                ["Super + F", "Pantalla completa"],
                                ["Super + V", "Ventana libre o en el mosaico"],
                                ["Super + ← → ↑ ↓", "Colocar la ventana"],
                                ["Super + Alt + flechas", "Pasar a otra ventana"],
                                ["Super + Ctrl + ← →", "Ir al escritorio de al lado"],
                                ["Super + Mayús + ← →", "Llevar la ventana al escritorio de al lado"],
                                ["Super + 1 … 9", "Ir a un escritorio"],
                                ["Super + Mayús + 1 … 9", "Llevar la ventana a un escritorio"],
                                ["Super + arrastrar", "Mover la ventana"],
                                ["Super + botón derecho", "Cambiar su tamaño"],
                                ["Ctrl + Mayús + Esc", "Monitor del sistema"]
                            ]
                            Setting {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData[1]
                                height: 46
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: keyText.implicitWidth + 16; height: 26; radius: 7
                                    color: Theme.alpha(Theme.text, 0.07)
                                    border { width: 1; color: Theme.alpha(Theme.text, 0.10) }
                                    Text { id: keyText; anchors.centerIn: parent; text: modelData[0]; color: Theme.text; font { family: Theme.mono; pixelSize: Theme.px(12) } }
                                }
                            }
                        }
                    }
                }

                // ── teclado y ratón ──
                Column {
                    visible: win.section === "teclado"
                    width: parent.width; spacing: 12
                    Title { title: "Teclado y ratón"; subtitle: "Distribución del teclado y cómo responden el ratón y el panel táctil." }
                    Label { text: "Distribución del teclado" }
                    Card {
                        Repeater {
                            model: Prefs.layouts
                            Option {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: modelData.name
                                detail: modelData.layout + (modelData.variant ? " · " + modelData.variant : "")
                                selected: Prefs.data.kbLayout === modelData.layout && Prefs.data.kbVariant === modelData.variant
                                onPicked: Prefs.setLayout(modelData)
                            }
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 42; radius: 11
                        color: Theme.hover
                        border { width: 1; color: tryIt.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                        TextInput {
                            id: tryIt
                            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15) }
                            clip: true
                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Prueba a escribir aquí: ñ, ç, @, €…"; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
                        }
                    }
                    Card {
                        Setting {
                            first: true
                            title: "Bloq Num al iniciar"
                            subtitle: "El teclado numérico listo para escribir cifras al entrar en tu sesión. "
                                    + (Prefs.data.numLock === null || Prefs.data.numLock === undefined
                                       ? (Prefs.desktop ? "De serie, encendido en este equipo de sobremesa." : "De serie, apagado en los portátiles: muchos llevan el teclado numérico dentro de las letras.")
                                       : "Con la tecla Bloq Num se cambia en cualquier momento.")
                            Switch {
                                checked: Prefs.numLockOn
                                onToggled: {
                                    const on = !Prefs.numLockOn;
                                    Prefs.data.numLock = on;
                                    Prefs.commit();
                                    // encenderlo se nota ya; apagarlo, al volver a entrar (o con la tecla)
                                    if (on) Quickshell.execDetached(["hyprctl", "eval", "hl.config({ input = { numlock_by_default = true } })"]);
                                }
                            }
                        }
                    }
                    Label { text: "Ratón" }
                    Card {
                        Level {
                            first: true
                            title: "Velocidad del puntero"
                            lead: "Lenta"
                            tail: "Rápida"
                            from: -1; to: 1
                            value: Prefs.data.mouseSpeed
                            onMoved: v => { Prefs.data.mouseSpeed = Math.round(v * 20) / 20; speedCommit.restart(); }
                            Timer { id: speedCommit; interval: 150; onTriggered: Prefs.commit() }
                        }
                        Setting {
                            title: "Desplazamiento natural"
                            subtitle: "La rueda mueve el contenido, como en un móvil."
                            Switch { checked: Prefs.data.mouseNatural; onToggled: { Prefs.data.mouseNatural = !Prefs.data.mouseNatural; Prefs.commit(); } }
                        }
                    }
                    Label { text: "Panel táctil" }
                    Card {
                        Setting {
                            first: true
                            title: "Tocar para hacer clic"
                            Switch { checked: Prefs.data.tapToClick; onToggled: { Prefs.data.tapToClick = !Prefs.data.tapToClick; Prefs.commit(); } }
                        }
                        Setting {
                            title: "Desplazamiento natural"
                            subtitle: "Los dedos mueven el contenido."
                            Switch { checked: Prefs.data.touchpadNatural; onToggled: { Prefs.data.touchpadNatural = !Prefs.data.touchpadNatural; Prefs.commit(); } }
                        }
                    }
                }

                // ── fecha y hora ──
                Column {
                    visible: win.section === "fecha"
                    width: parent.width; spacing: 12
                    Title { title: "Idioma y hora"; subtitle: { const t = win.es.toString(clock.date, "dddd, d 'de' MMMM 'de' yyyy · HH:mm:ss"); return t.charAt(0).toUpperCase() + t.slice(1); } }
                    Error { text: win.actionError }
                    Label { text: "Idioma" }
                    Card {
                        Setting {
                            first: true
                            title: (win.languages.find(l => l.code === win.lang) || { name: win.lang }).name
                            subtitle: win.lang !== win.langAtStart ? "Se aplicará la próxima vez que entres."
                                    : "El idioma de las apps y de los formatos de fecha y número. El escritorio de Blakzen, de momento, solo está en español."
                            Button { text: win.langOpen ? "Cerrar" : "Cambiar"; onClicked: win.langOpen = !win.langOpen }
                        }
                        Column {
                            visible: win.langOpen
                            width: parent.width
                            Repeater {
                                model: win.languages
                                Option {
                                    required property var modelData
                                    title: modelData.name
                                    selected: modelData.code === win.lang
                                    onPicked: {
                                        win.langOpen = false;
                                        win.run(["localectl", "set-locale", "LANG=" + modelData.code + ".UTF-8"], "cambiar el idioma", () => langRead.running = true);
                                    }
                                }
                            }
                        }
                    }
                    Label { text: "Hora" }
                    Card {
                        Setting {
                            first: true
                            title: "Hora automática"
                            subtitle: win.ntp ? (win.ntpSynced ? "Sincronizada por internet." : "Esperando a la red para sincronizar.") : "La hora no se corrige sola."
                            Switch {
                                checked: win.ntp
                                onToggled: win.run(["timedatectl", "set-ntp", win.ntp ? "false" : "true"], "cambiar la hora automática", win.readTime)
                            }
                        }
                        Setting {
                            title: "Zona horaria"
                            subtitle: win.tz.replace(/_/g, " ")
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 42; radius: 11
                        color: Theme.hover
                        border { width: 1; color: tzSearch.activeFocus ? Theme.alpha(Theme.accent, 0.7) : "transparent" }
                        TextInput {
                            id: tzSearch
                            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15) }
                            clip: true
                            Text { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar ciudad para cambiar la zona…"; color: Theme.alpha(Theme.dim, 0.7); font: parent.font }
                        }
                    }
                    Card {
                        visible: tzSearch.text.length > 0
                        Repeater {
                            model: tzSearch.text ? win.zones.filter(z => z.toLowerCase().replace(/_/g, " ").indexOf(tzSearch.text.toLowerCase()) >= 0).slice(0, 8) : []
                            Option {
                                required property string modelData
                                required property int index
                                first: index === 0
                                title: modelData.replace(/_/g, " ").replace("/", " · ")
                                selected: modelData === win.tz
                                onPicked: {
                                    win.run(["timedatectl", "set-timezone", modelData], "cambiar la zona horaria", win.readTime);
                                    tzSearch.text = "";           // al vaciar la búsqueda esta fila desaparece: lo último
                                }
                            }
                        }
                    }
                }

                // ── apps y almacenamiento ──
                Column {
                    visible: win.section === "apps"
                    width: parent.width; spacing: 14
                    Title { title: "Apps y almacenamiento"; subtitle: "Lo que tienes instalado, lo que ocupa cada cosa y la limpieza." }
                    Segmented {
                        options: [{ label: "Instaladas", value: "instaladas" }, { label: "Opcionales", value: "opcionales" },
                                  { label: "Almacenamiento", value: "almacenamiento" }, { label: "Limpieza", value: "limpieza" },
                                  { label: "Por defecto", value: "defecto" }]
                        current: win.appsTab
                        onPicked: value => { win.appsTab = value; flick.contentY = 0; }
                    }
                    // lo que se está haciendo, o cómo acabó lo último
                    Rectangle {
                        visible: win.appsTab !== "defecto" && (Espacio.busy || Espacio.jobError !== "" || Espacio.jobDone !== "")
                        width: parent.width; height: 42; radius: 10
                        color: Espacio.jobError ? Theme.alpha(win.bad, 0.12) : Theme.alpha(Espacio.busy ? Theme.text : Theme.accent, Espacio.busy ? 0.05 : 0.12)
                        Text {
                            anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            elide: Text.ElideRight
                            text: Espacio.busy ? Espacio.job.text : Espacio.jobError || Espacio.jobDone
                            color: Espacio.jobError ? win.bad : Espacio.busy ? Theme.text : Theme.accent
                            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium }
                        }
                    }

                    // ── instaladas ──
                    Column {
                        visible: win.appsTab === "instaladas"
                        width: parent.width; spacing: 12
                        Item {
                            width: parent.width; height: 36
                            Field {
                                id: appsSearch
                                width: 240; anchors.verticalCenter: parent.verticalCenter
                                placeholder: "Buscar apps…"
                                onTextChanged: win.appsQuery = text
                            }
                            Segmented {
                                anchors { left: appsSearch.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                options: [{ label: "Por tamaño", value: "tamano" }, { label: "Por nombre", value: "nombre" }, { label: "Por uso", value: "uso" }]
                                current: win.appsSort
                                onPicked: value => win.appsSort = value
                            }
                            Text {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: Espacio.apps.length ? Espacio.apps.length + " apps · " + Espacio.size(win.appsTotal) : Espacio.appsLoading ? "Buscando…" : ""
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                            }
                        }
                        Rectangle {
                            visible: win.appsStale.length > 0 || win.appsOld
                            width: parent.width; height: 44; radius: 10
                            color: Theme.alpha(win.warnInk, 0.10)
                            Icon { id: staleIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; source: Qt.resolvedUrl("icons/clock.svg"); tint: win.warnInk }
                            Text {
                                anchors { left: staleIcon.right; leftMargin: 10; right: staleBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideRight
                                text: win.appsStale.length === 1 ? "1 app sin abrir en más de 3 meses ocupa " + Espacio.size(win.appsStale[0].bytes + win.appsStale[0].datos) + "."
                                    : win.appsStale.length + " apps sin abrir en más de 3 meses ocupan " + Espacio.size(win.appsStale.reduce((a, x) => a + x.bytes + x.datos, 0)) + "."
                                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                            Button { id: staleBtn; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } text: win.appsOld ? "Ver todas" : "Ver cuáles"; onClicked: win.appsOld = !win.appsOld }
                        }
                        Card {
                            Setting {
                                visible: Espacio.apps.length === 0 || win.appsList.length === 0
                                first: true
                                title: Espacio.appsLoading ? "Buscando las apps instaladas…" : Espacio.apps.length ? "Ninguna coincide" : "No hay apps instaladas"
                                subtitle: Espacio.appsLoading ? "" : Espacio.apps.length ? "Prueba con otro nombre." : "Las que instales desde la Tienda aparecerán aquí."
                            }
                            Repeater {
                                model: win.appsList
                                Item {
                                    id: ar
                                    required property var modelData
                                    required property int index
                                    readonly property var a: modelData
                                    readonly property bool open: win.appsOpen === a.id
                                    readonly property bool here: Espacio.busy && (Espacio.job.key === "app:" + a.id || Espacio.job.key === "reset:" + a.id)
                                    readonly property bool stale: a.ultimoUso > 0 && Espacio.now - a.ultimoUso > 90 * 86400
                                    width: parent.width
                                    height: 60 + (open ? arMore.implicitHeight + 16 : 0)
                                    Rectangle {
                                        anchors.fill: parent
                                        color: ar.open ? Theme.alpha(Theme.text, 0.035) : arArea.containsMouse ? Theme.hover : "transparent"
                                        radius: 12
                                    }
                                    Divider { visible: ar.index > 0 && !ar.open }
                                    Item {
                                        width: parent.width; height: 60
                                        activeFocusOnTab: true
                                        Accessible.role: Accessible.Button
                                        Accessible.name: ar.a.nombre + ", " + Espacio.size(ar.a.bytes + ar.a.datos) + (ar.a.ultimoUso ? ", usada " + Espacio.ago(ar.a.ultimoUso).toLowerCase() : "")
                                        Accessible.onPressAction: arArea.clicked(null)
                                        Keys.onSpacePressed: arArea.clicked(null)
                                        Keys.onReturnPressed: arArea.clicked(null)
                                        FocusRing { anchors.margins: 1 }
                                        MouseArea {
                                            id: arArea
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { win.appsOpen = ar.open ? "" : ar.a.id; win.appsDelData = true; win.appsAsk = ""; }
                                        }
                                        Rectangle {
                                            id: arTile
                                            x: 16; anchors.verticalCenter: parent.verticalCenter
                                            width: 36; height: 36; radius: 10
                                            color: arImg.status === Image.Ready ? "transparent" : Theme.alpha(Theme.accent, 0.16)
                                            Text { visible: arImg.status !== Image.Ready; anchors.centerIn: parent; text: ar.a.nombre.slice(0, 1).toUpperCase(); color: Theme.accent; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.Bold } }
                                            Image { id: arImg; anchors.fill: parent; source: Espacio.iconOf(ar.a); sourceSize: Qt.size(72, 72); asynchronous: true; fillMode: Image.PreserveAspectFit }
                                        }
                                        Column {
                                            anchors { left: arTile.right; leftMargin: 14; right: arSizes.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                            spacing: 4
                                            Text { width: parent.width; text: ar.a.nombre; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: ar.open ? Font.DemiBold : Font.Medium } }
                                            Row {
                                                spacing: 8
                                                Rectangle {
                                                    readonly property color ink: ({ flatpak: Theme.accents[1], sistema: Theme.accents[2], fabricante: win.warnInk })[ar.a.origen] || Theme.dim
                                                    width: arOrigin.implicitWidth + 14; height: 20; radius: 6
                                                    color: Theme.alpha(ink, 0.14)
                                                    Text { id: arOrigin; anchors.centerIn: parent; text: Espacio.originLabel(ar.a); color: parent.ink; font { family: Theme.ui; pixelSize: Theme.px(11.5); weight: Font.DemiBold } }
                                                }
                                                Text { anchors.verticalCenter: parent.verticalCenter; text: ar.a.version; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                            }
                                        }
                                        Column {
                                            id: arSizes
                                            anchors { right: arUse.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                            width: 230; spacing: 2
                                            Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: Espacio.size(ar.a.bytes + ar.a.datos); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold } }
                                            Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: ar.a.datos > 0 ? "app " + Espacio.size(ar.a.bytes) + " · datos " + Espacio.size(ar.a.datos) : "sin datos"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                        }
                                        Text {
                                            id: arUse
                                            anchors { right: arChev.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                            width: 104; horizontalAlignment: Text.AlignRight
                                            text: ar.a.ultimoUso ? Espacio.ago(ar.a.ultimoUso) : "—"
                                            color: ar.stale ? win.warnInk : Theme.dim
                                            font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                                        }
                                        Icon { id: arChev; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } width: 14; height: 14; source: Qt.resolvedUrl("icons/chevron.svg"); rotation: ar.open ? -90 : 90; tint: Theme.dim }
                                    }
                                    Column {
                                        id: arMore
                                        visible: ar.open
                                        x: 66; y: 60
                                        width: parent.width - 66 - 16
                                        spacing: 12
                                        Text {
                                            width: parent.width; wrapMode: Text.WordWrap
                                            text: win.appDetail(ar.a) + (ar.a.usoDe === "datos" ? " El último uso sale de sus archivos: desde ahora lo apunta el lanzador." : "")
                                            color: Theme.dim; lineHeight: 1.2; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                                        }
                                        Row {
                                            spacing: 8
                                            Button {
                                                text: "Abrir"
                                                onClicked: Espacio.launch(ar.a)
                                            }
                                            Button {
                                                visible: ar.a.datos > 0 && win.appsAsk !== "reset:" + ar.a.id
                                                enabled: !Espacio.busy
                                                text: "Restablecer"
                                                onClicked: win.appsAsk = "reset:" + ar.a.id
                                            }
                                            Button { visible: win.appsAsk === "reset:" + ar.a.id; text: "Cancelar"; onClicked: win.appsAsk = "" }
                                            Button {
                                                visible: win.appsAsk === "reset:" + ar.a.id
                                                warn: true
                                                text: "Borrar sus datos (" + Espacio.size(ar.a.datos) + ")"
                                                onClicked: { win.appsAsk = ""; Espacio.reset(ar.a); }
                                            }
                                        }
                                        Text {
                                            visible: win.appsAsk === "reset:" + ar.a.id
                                            width: parent.width; wrapMode: Text.WordWrap
                                            text: "Se borran sus ajustes, sesiones y lo que guarda en su carpeta de datos: empieza como recién instalada. Ciérrala antes."
                                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                                        }
                                        Rectangle {
                                            visible: ar.a.quitable
                                            width: parent.width; height: 64; radius: 10
                                            color: Theme.alpha(Theme.text, 0.05)
                                            Check {
                                                id: arData
                                                x: 14; anchors.verticalCenter: parent.verticalCenter
                                                visible: ar.a.datos > 0
                                                checked: win.appsDelData
                                                label: "Borrar también sus datos"
                                                onToggled: win.appsDelData = !win.appsDelData
                                            }
                                            Column {
                                                anchors { left: arData.visible ? arData.right : parent.left; leftMargin: 14; right: arRemove.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                                spacing: 2
                                                Text { width: parent.width; elide: Text.ElideRight; text: ar.a.datos > 0 ? "Borrar también sus datos (" + Espacio.size(ar.a.datos) + ")" : "No guarda datos en tu carpeta"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
                                                Text { width: parent.width; elide: Text.ElideRight; text: ar.a.datos > 0 ? "Ajustes, sesiones y caché. Tus documentos no se tocan." : "Al quitarla no queda nada suyo."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                            }
                                            Button {
                                                id: arRemove
                                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                                warn: true
                                                enabled: !Espacio.busy
                                                text: ar.here ? "Quitando…" : "Desinstalar · libera " + Espacio.size(ar.a.bytes + (win.appsDelData ? ar.a.datos : 0))
                                                onClicked: Espacio.uninstall(ar.a, win.appsDelData && ar.a.datos > 0)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── opcionales ──
                    Column {
                        visible: win.appsTab === "opcionales"
                        width: parent.width; spacing: 14
                        Item {
                            width: parent.width; height: Math.max(optIntro.implicitHeight, 34)
                            Text {
                                id: optIntro
                                anchors { left: parent.left; right: optSeg.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                wrapMode: Text.WordWrap
                                text: "Piezas de Blakzen que no todo el mundo necesita. Vienen del repositorio de Blakzen y se actualizan con el sistema."
                                color: Theme.dim; lineHeight: 1.2; font { family: Theme.ui; pixelSize: Theme.px(13) }
                            }
                            Segmented {
                                id: optSeg
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                readonly property int added: Espacio.optional.filter(o => o.anadida).length
                                options: [{ label: "Todas", value: "todas" }, { label: "Añadidas · " + added, value: "anadidas" },
                                          { label: "Sin añadir · " + (Espacio.optional.length - added), value: "sin" }]
                                current: win.optFilter
                                onPicked: value => win.optFilter = value
                            }
                        }
                        Text {
                            visible: Espacio.optional.length === 0
                            text: Espacio.optLoading ? "Buscando…" : "No hay piezas opcionales."
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                        }
                        Repeater {
                            model: win.optGroups
                            Column {
                                id: og
                                required property var modelData
                                width: parent.width; spacing: 8
                                Label { text: og.modelData.name; topPadding: 0 }
                                Grid {
                                    columns: 2; columnSpacing: 10; rowSpacing: 10
                                    width: parent.width
                                    Repeater {
                                        model: og.modelData.items
                                        Rectangle {
                                            id: ot
                                            required property var modelData
                                            readonly property var o: modelData
                                            readonly property bool here: Espacio.busy && Espacio.job.key === "opt:" + o.id
                                            width: (og.width - 10) / 2
                                            height: Math.max(74, otText.implicitHeight + 24)
                                            radius: 12
                                            color: Theme.alpha(Theme.text, Theme.light ? 0.035 : 0.04)
                                            Rectangle {
                                                id: otIcon
                                                x: 14; anchors.verticalCenter: parent.verticalCenter
                                                width: 34; height: 34; radius: 10
                                                color: Theme.alpha(Theme.text, 0.06)
                                                Icon { anchors.centerIn: parent; width: 18; height: 18; source: Qt.resolvedUrl("icons/" + (ot.o.icono || "apps") + ".svg"); tint: Theme.text }
                                            }
                                            Column {
                                                id: otText
                                                anchors { left: otIcon.right; leftMargin: 12; right: otSide.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                                spacing: 2
                                                Text { width: parent.width; wrapMode: Text.WordWrap; text: ot.o.nombre; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
                                                Text { width: parent.width; wrapMode: Text.WordWrap; text: ot.o.desc; color: Theme.dim; lineHeight: 1.15; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                            }
                                            Row {
                                                id: otSide
                                                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                                spacing: 8
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    visible: ot.here || ot.o.anadida || ot.o.descarga > 0
                                                    text: ot.here ? "…" : ot.o.anadida ? "✓ Añadida" : Espacio.size(ot.o.descarga)
                                                    color: ot.o.anadida && !ot.here ? Theme.accent : Theme.dim
                                                    font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: ot.o.anadida ? Font.DemiBold : Font.Normal }
                                                }
                                                Button {
                                                    width: Math.max(76, implicitWidth)
                                                    visible: !ot.here
                                                    enabled: !Espacio.busy
                                                    text: ot.o.seccion ? (ot.o.anadida ? "Ver" : "Instalar") : ot.o.anadida ? "Quitar" : "Añadir"
                                                    onClicked: ot.o.seccion ? win.open(ot.o.seccion) : Espacio.setOptional(ot.o, !ot.o.anadida)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── almacenamiento: los discos y el del sistema por categorías ──
                    Column {
                        visible: win.appsTab === "almacenamiento" && Espacio.folder === ""
                        width: parent.width; spacing: 16
                        Row {
                            spacing: 10
                            Repeater {
                                model: Espacio.disks
                                Rectangle {
                                    id: dk
                                    required property var modelData
                                    readonly property bool sys: modelData.tipo === "sistema"
                                    width: Math.min(280, (page.width - 10 * (Espacio.disks.length - 1)) / Math.max(1, Espacio.disks.length))
                                    height: 82; radius: 12
                                    color: sys ? Theme.alpha(Theme.accent, 0.10) : dkArea.containsMouse ? Theme.hover : Theme.alpha(Theme.text, 0.04)
                                    border { width: sys ? 1 : 0; color: Theme.alpha(Theme.accent, 0.35) }
                                    activeFocusOnTab: !sys
                                    Accessible.role: Accessible.Button
                                    Accessible.name: modelData.nombre + ", " + Espacio.size(modelData.libre) + " libres de " + Espacio.size(modelData.total)
                                    Accessible.onPressAction: dkArea.clicked(null)
                                    Keys.onReturnPressed: dkArea.clicked(null)
                                    FocusRing {}
                                    Column {
                                        anchors { fill: parent; margins: 14 }
                                        spacing: 8
                                        Row {
                                            spacing: 8
                                            Icon { width: 16; height: 16; source: Qt.resolvedUrl("icons/" + (dk.modelData.tipo === "usb" ? "usb" : "disk") + ".svg"); tint: dk.sys ? Theme.accent : Theme.text }
                                            Text { text: dk.modelData.nombre; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold } }
                                        }
                                        Rectangle {
                                            width: parent.width; height: 6; radius: 3; color: Theme.alpha(Theme.text, 0.1)
                                            Rectangle { width: parent.width * Math.min(1, dk.modelData.usado / Math.max(1, dk.modelData.total)); height: parent.height; radius: 3
                                                        color: dk.modelData.libre / Math.max(1, dk.modelData.total) < 0.1 ? win.bad : dk.sys ? Theme.accent : Theme.text }
                                        }
                                        Text {
                                            width: parent.width; elide: Text.ElideRight
                                            text: Espacio.size(dk.modelData.usado) + " de " + Espacio.size(dk.modelData.total) + (dk.modelData.modelo ? " · " + dk.modelData.modelo : "")
                                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                                        }
                                    }
                                    MouseArea { id: dkArea; anchors.fill: parent; hoverEnabled: !dk.sys; cursorShape: dk.sys ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: if (!dk.sys) Espacio.openFolder(dk.modelData.montaje, false) }
                                }
                            }
                        }
                        Text {
                            visible: !Espacio.measure
                            text: Espacio.measuring ? Espacio.phase + " La primera vez tarda un poco." : ""
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        }
                        Column {
                            visible: !!Espacio.measure
                            width: parent.width; spacing: 10
                            Item {
                                width: parent.width; height: freeText.implicitHeight
                                Text {
                                    id: freeText
                                    text: Espacio.measure ? Espacio.size(Espacio.measure.libre) + " libres" : ""
                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(26); weight: Font.DemiBold }
                                }
                                Text {
                                    anchors { left: freeText.right; leftMargin: 12; baseline: freeText.baseline }
                                    text: Espacio.measure ? "de " + Espacio.size(Espacio.measure.total) + " en el disco del sistema" : ""
                                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                                }
                                Row {
                                    anchors { right: parent.right; verticalCenter: freeText.verticalCenter }
                                    spacing: 8
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Espacio.measuring ? Espacio.phase : Espacio.measure ? "Medido " + Espacio.since(Espacio.measure.t) : ""
                                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                                    }
                                    Button { text: "Volver a medir"; enabled: !Espacio.measuring; onClicked: Espacio.readMeasure(true) }
                                }
                            }
                            // la barra: cada grupo con su color, sobre el total del disco
                            Rectangle {
                                width: parent.width; height: 14; radius: 7
                                color: Theme.alpha(Theme.text, 0.08)
                                clip: true
                                Row {
                                    height: parent.height; spacing: 2
                                    Repeater {
                                        model: win.catGroups
                                        Rectangle {
                                            required property var modelData
                                            readonly property real part: win.groupBytes(modelData.key) / win.catScale
                                            visible: part > 0.002
                                            width: Math.max(2, (page.width - 12) * part); height: parent.height
                                            color: win.groupColor(modelData.key)
                                        }
                                    }
                                }
                            }
                            Flow {
                                width: parent.width; spacing: 16
                                Repeater {
                                    model: win.catGroups.filter(g => win.groupBytes(g.key) > 0)
                                    Row {
                                        required property var modelData
                                        spacing: 6
                                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: win.groupColor(parent.modelData.key) }
                                        Text { text: parent.modelData.name; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                    }
                                }
                            }
                        }
                        Rectangle {
                            visible: Espacio.cleanable >= 1e8
                            width: parent.width; height: 48; radius: 10
                            color: Theme.alpha(win.warnInk, 0.10)
                            Icon { id: freeIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; source: Qt.resolvedUrl("icons/sparkle.svg"); tint: win.warnInk }
                            Text {
                                anchors { left: freeIcon.right; leftMargin: 10; right: freeBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideRight; textFormat: Text.StyledText
                                text: "<b>Puedes liberar " + Espacio.size(Espacio.cleanable) + "</b> en cachés, papelera, copias viejas y restos de apps."
                                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                            }
                            Button { id: freeBtn; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } text: "Ir a Limpieza"; onClicked: win.appsTab = "limpieza" }
                        }
                        Row {
                            visible: !!Espacio.measure
                            width: parent.width; spacing: 10
                            Repeater {
                                model: {
                                    const c = Espacio.measure ? Espacio.measure.categorias : [];
                                    const h = Math.ceil(c.length / 2);
                                    return [c.slice(0, h), c.slice(h)];
                                }
                                Card {
                                    id: catCol
                                    required property var modelData
                                    width: (page.width - 10) / 2
                                    Repeater {
                                        model: catCol.modelData
                                        Item {
                                            id: cr
                                            required property var modelData
                                            required property int index
                                            readonly property real max: Espacio.measure.categorias.length ? Espacio.measure.categorias[0].bytes : 1
                                            width: parent.width; height: 54
                                            activeFocusOnTab: true
                                            Accessible.role: Accessible.Button
                                            Accessible.name: modelData.nombre + ", " + Espacio.size(modelData.bytes)
                                            Accessible.onPressAction: win.openCategory(modelData)
                                            Keys.onReturnPressed: win.openCategory(modelData)
                                            FocusRing { anchors.margins: 1 }
                                            Rectangle { anchors.fill: parent; radius: 12; color: crArea.containsMouse ? Theme.hover : "transparent" }
                                            Divider { visible: cr.index > 0 && !crArea.containsMouse }
                                            Icon { id: crIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; source: Qt.resolvedUrl("icons/" + win.catIcon(cr.modelData.key) + ".svg"); tint: win.groupColor(cr.modelData.grupo) }
                                            Column {
                                                anchors { left: crIcon.right; leftMargin: 12; right: crChev.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                                spacing: 5
                                                Item {
                                                    width: parent.width; height: crName.implicitHeight
                                                    Text { id: crName; text: cr.modelData.nombre; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
                                                    Text { anchors.right: parent.right; text: Espacio.size(cr.modelData.bytes); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
                                                }
                                                Rectangle {
                                                    width: parent.width; height: 4; radius: 2; color: Theme.alpha(Theme.text, 0.07)
                                                    Rectangle { width: Math.max(3, parent.width * cr.modelData.bytes / Math.max(1, cr.max)); height: 4; radius: 2; color: win.groupColor(cr.modelData.grupo) }
                                                }
                                            }
                                            Icon { id: crChev; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } width: 13; height: 13; source: Qt.resolvedUrl("icons/chevron.svg"); tint: Theme.dim
                                                   visible: cr.modelData.carpeta !== "" || ["apps", "datos", "copias", "paquetes"].indexOf(cr.modelData.key) >= 0 }
                                            MouseArea { id: crArea; anchors.fill: parent; hoverEnabled: true; cursorShape: crChev.visible ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (crChev.visible) win.openCategory(cr.modelData) }
                                        }
                                    }
                                }
                            }
                        }
                        Text {
                            visible: !!Espacio.measure
                            width: parent.width; wrapMode: Text.WordWrap
                            text: "Las cifras son lo que ocupan los archivos. El disco comprime parte de ellos, así que pueden sumar algo más que lo usado."
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                        }
                    }

                    // ── almacenamiento: dentro de una carpeta ──
                    Column {
                        visible: win.appsTab === "almacenamiento" && Espacio.folder !== ""
                        width: parent.width; spacing: 14
                        Item {
                            width: parent.width; height: 34
                            Rectangle {
                                id: fBack
                                width: 34; height: 34; radius: 9
                                color: fBackArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: "Volver"
                                Accessible.onPressAction: Espacio.folderBack()
                                Keys.onReturnPressed: Espacio.folderBack()
                                FocusRing {}
                                Icon { anchors.centerIn: parent; width: 15; height: 15; source: Qt.resolvedUrl("icons/chevron.svg"); rotation: 180; tint: Theme.text }
                                MouseArea { id: fBackArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Espacio.folderBack() }
                            }
                            Text {
                                anchors { left: fBack.right; leftMargin: 12; right: fTools.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideMiddle; textFormat: Text.StyledText
                                text: win.prettyPath(Espacio.folder) + (Espacio.folderData && !Espacio.folderData.error ? "  <font color=\"" + Theme.dim + "\">" + Espacio.size(Espacio.folderData.total) + "</font>" : "")
                                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                            }
                            Row {
                                id: fTools
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                Text { anchors.verticalCenter: parent.verticalCenter; text: "Carpetas ocultas"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                Switch { anchors.verticalCenter: parent.verticalCenter; label: "Carpetas ocultas"; checked: win.folderHidden; onToggled: win.folderHidden = !win.folderHidden }
                                Button { text: "Abrir en Archivos"; onClicked: Quickshell.execDetached(["gio", "open", Espacio.folder]) }
                            }
                        }
                        Text {
                            visible: !Espacio.folderData || !!Espacio.folderData.error
                            text: !Espacio.folderData ? "Midiendo…" : Espacio.folderData.error === "Sin permiso" ? "No tienes permiso para ver lo que hay aquí." : "Esta carpeta ya no existe."
                            color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                        }
                        Row {
                            visible: !!Espacio.folderData && !Espacio.folderData.error
                            width: parent.width; spacing: 14
                            Card {
                                id: fList
                                width: parent.width - fSide.width - 14
                                readonly property var kids: Espacio.folderData && Espacio.folderData.hijos ? Espacio.folderData.hijos.filter(k => win.folderHidden || !k.oculta) : []
                                readonly property real max: kids.length ? kids[0].bytes : 1
                                Repeater {
                                    model: fList.kids
                                    Item {
                                        id: fr
                                        required property var modelData
                                        required property int index
                                        readonly property bool asking: win.appsAsk === "trash:" + modelData.ruta
                                        width: parent.width; height: 54
                                        Rectangle { anchors.fill: parent; radius: 12; color: frArea.containsMouse || fr.asking ? Theme.hover : "transparent" }
                                        Divider { visible: fr.index > 0 && !frArea.containsMouse && !fr.asking }
                                        MouseArea {
                                            id: frArea
                                            anchors.fill: parent; hoverEnabled: true
                                            cursorShape: fr.modelData.carpeta ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: if (fr.modelData.carpeta) Espacio.openFolder(fr.modelData.ruta, true)
                                        }
                                        Icon { id: frIcon; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; source: Qt.resolvedUrl("icons/" + (fr.modelData.carpeta ? "folder" : "document") + ".svg"); tint: fr.modelData.carpeta ? Theme.accents[1] : Theme.dim }
                                        Column {
                                            anchors { left: frIcon.right; leftMargin: 12; right: frTail.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                            spacing: 5
                                            Item {
                                                width: parent.width; height: frName.implicitHeight
                                                Text {
                                                    id: frName
                                                    width: Math.min(implicitWidth, parent.width - frSize.implicitWidth - 16)
                                                    elide: Text.ElideRight
                                                    text: fr.modelData.amigable || fr.modelData.nombre
                                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium }
                                                }
                                                Text {
                                                    anchors { left: frName.right; leftMargin: 8; right: frSize.left; rightMargin: 8; baseline: frName.baseline }
                                                    visible: fr.modelData.amigable !== ""
                                                    elide: Text.ElideRight
                                                    text: fr.modelData.nombre
                                                    color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                                                }
                                                Text { id: frSize; anchors.right: parent.right; text: Espacio.size(fr.modelData.bytes); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
                                            }
                                            Rectangle {
                                                width: parent.width; height: 4; radius: 2; color: Theme.alpha(Theme.text, 0.07)
                                                Rectangle { width: Math.max(3, parent.width * fr.modelData.bytes / Math.max(1, fList.max)); height: 4; radius: 2; color: fr.modelData.carpeta ? Theme.accents[1] : Theme.dim }
                                            }
                                        }
                                        // al pasar por encima: abrir y a la papelera (pide confirmarlo)
                                        Row {
                                            id: frTail
                                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                            spacing: 2
                                            readonly property bool show: frArea.containsMouse || fr.asking || frOpenArea.containsMouse || frTrashArea.containsMouse
                                            Rectangle {
                                                visible: !fr.asking
                                                width: 30; height: 30; radius: 8
                                                opacity: frTail.show ? 1 : 0
                                                color: frOpenArea.containsMouse ? Theme.alpha(Theme.text, 0.12) : "transparent"
                                                Accessible.role: Accessible.Button
                                                Accessible.name: "Abrir " + fr.modelData.nombre
                                                Icon { anchors.centerIn: parent; width: 15; height: 15; source: Qt.resolvedUrl("icons/folder.svg"); tint: Theme.text }
                                                MouseArea { id: frOpenArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                            onClicked: Quickshell.execDetached(["gio", "open", fr.modelData.carpeta ? fr.modelData.ruta : Espacio.folder]) }
                                            }
                                            Rectangle {
                                                visible: !fr.asking
                                                width: 30; height: 30; radius: 8
                                                opacity: frTail.show ? 1 : 0
                                                color: frTrashArea.containsMouse ? Theme.alpha(win.warnInk, 0.18) : "transparent"
                                                Accessible.role: Accessible.Button
                                                Accessible.name: "Mandar " + fr.modelData.nombre + " a la papelera"
                                                Icon { anchors.centerIn: parent; width: 15; height: 15; source: Qt.resolvedUrl("icons/trash.svg"); tint: frTrashArea.containsMouse ? win.warnInk : Theme.text }
                                                MouseArea { id: frTrashArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.appsAsk = "trash:" + fr.modelData.ruta }
                                            }
                                            Button { visible: fr.asking; text: "Cancelar"; onClicked: win.appsAsk = "" }
                                            Button { visible: fr.asking; warn: true; text: "A la papelera"; enabled: !Espacio.busy; onClicked: { win.appsAsk = ""; Espacio.trash(fr.modelData.ruta); } }
                                        }
                                    }
                                }
                                Setting {
                                    visible: !!Espacio.folderData && !!Espacio.folderData.sueltos && Espacio.folderData.sueltos.n > 0
                                    first: fList.kids.length === 0
                                    title: Espacio.folderData && Espacio.folderData.sueltos ? (Espacio.folderData.sueltos.n === 1 ? "Otro archivo" : "Otros " + Espacio.folderData.sueltos.n + " archivos más pequeños") : ""
                                    Value { text: Espacio.folderData && Espacio.folderData.sueltos ? Espacio.size(Espacio.folderData.sueltos.bytes) : "" }
                                }
                            }
                            Column {
                                id: fSide
                                width: 280; spacing: 10
                                Label { text: "Archivos más grandes"; topPadding: 0; visible: fBig.count > 0 }
                                Card {
                                    visible: fBig.count > 0
                                    Repeater {
                                        id: fBig
                                        model: Espacio.folderData && Espacio.folderData.grandes ? Espacio.folderData.grandes : []
                                        Item {
                                            id: fb
                                            required property var modelData
                                            required property int index
                                            width: parent.width; height: 52
                                            Rectangle { anchors.fill: parent; radius: 12; color: fbArea.containsMouse ? Theme.hover : "transparent" }
                                            Divider { visible: fb.index > 0 && !fbArea.containsMouse }
                                            Column {
                                                anchors { left: parent.left; leftMargin: 14; right: fbSize.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                                spacing: 1
                                                Text { width: parent.width; elide: Text.ElideMiddle; text: fb.modelData.ruta.split("/").pop(); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.Medium } }
                                                Text { width: parent.width; elide: Text.ElideMiddle; text: win.prettyPath(fb.modelData.ruta.split("/").slice(0, -1).join("/")) + " · " + Espacio.ago(fb.modelData.mtime).toLowerCase(); color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(11.5) } }
                                            }
                                            Text { id: fbSize; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: Espacio.size(fb.modelData.bytes); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.DemiBold } }
                                            MouseArea { id: fbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: Quickshell.execDetached(["gio", "open", fb.modelData.ruta.split("/").slice(0, -1).join("/")]) }
                                        }
                                    }
                                }
                                Rectangle {
                                    readonly property real old: Espacio.measure ? Espacio.measure.descargasViejas : 0
                                    visible: old >= 1e9 && Espacio.folder === win.home
                                    width: parent.width; height: oldCol.implicitHeight + 24; radius: 12
                                    color: Theme.alpha(win.warnInk, 0.10)
                                    Column {
                                        id: oldCol
                                        x: 14; y: 12; width: parent.width - 28; spacing: 8
                                        Text { text: "Descargas olvidadas"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
                                        Text { width: parent.width; wrapMode: Text.WordWrap; text: Espacio.size(parent.parent.old) + " llevan más de 6 meses sin abrirse. Revísalas: no se borran solas."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                        Button { text: "Revisar"; onClicked: { const d = (Espacio.measure.categorias.find(c => c.key === "descargas") || {}).carpeta; if (d) Espacio.openFolder(d, true); } }
                                    }
                                }
                            }
                        }
                    }

                    // ── limpieza ──
                    Column {
                        visible: win.appsTab === "limpieza"
                        width: parent.width; spacing: 14
                        Segmented {
                            options: [{ label: "Ahora", value: "ahora" }, { label: "Automática", value: "auto" }]
                            current: win.cleanTab
                            onPicked: value => win.cleanTab = value
                        }
                        Column {
                            visible: win.cleanTab === "ahora"
                            width: parent.width; spacing: 12
                            Rectangle {
                                width: parent.width; height: 70; radius: 12
                                color: Theme.alpha(Theme.text, Theme.light ? 0.035 : 0.04)
                                Column {
                                    anchors { left: parent.left; leftMargin: 16; right: cleanBtn.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                    spacing: 8
                                    Text {
                                        width: parent.width; elide: Text.ElideRight; textFormat: Text.StyledText
                                        text: Espacio.cleanLoading && !Espacio.cleanItems.length ? "Mirando qué se puede limpiar…"
                                            : "Elegido <b>" + Espacio.size(Espacio.cleanPicked) + "</b> de " + Espacio.size(Espacio.cleanable) + " que se pueden liberar"
                                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                                    }
                                    Rectangle {
                                        width: parent.width; height: 6; radius: 3; color: Theme.alpha(Theme.text, 0.08)
                                        Rectangle { width: parent.width * (Espacio.cleanable ? Espacio.cleanPicked / Espacio.cleanable : 0); height: 6; radius: 3; color: win.warnInk }
                                    }
                                }
                                Button {
                                    id: cleanBtn
                                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                    primary: true
                                    enabled: Espacio.cleanPicked > 0 && !Espacio.busy
                                    text: Espacio.busy && Espacio.job.key === "limpieza" ? "Limpiando…" : "Liberar " + Espacio.size(Espacio.cleanPicked)
                                    onClicked: Espacio.cleanNow()
                                }
                            }
                            Card {
                                Repeater {
                                    model: Espacio.cleanItems
                                    Item {
                                        id: ci
                                        required property var modelData
                                        required property int index
                                        readonly property bool none: modelData.bytes <= 0
                                        width: parent.width; height: 56
                                        opacity: none ? 0.55 : 1
                                        Divider { visible: ci.index > 0 }
                                        Check {
                                            id: ciCheck
                                            x: 16; anchors.verticalCenter: parent.verticalCenter
                                            enabled: !ci.none
                                            checked: Espacio.picked(ci.modelData)
                                            label: ci.modelData.nombre + ", " + Espacio.size(ci.modelData.bytes)
                                            onToggled: Espacio.pick(ci.modelData.key, !checked)
                                        }
                                        Column {
                                            anchors { left: ciCheck.right; leftMargin: 14; right: ciLock.visible ? ciLock.left : ciSize.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                            spacing: 2
                                            Text { width: parent.width; elide: Text.ElideRight; text: ci.modelData.nombre; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
                                            Text { width: parent.width; elide: Text.ElideRight; text: ci.modelData.detalle; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                        }
                                        Row {
                                            id: ciLock
                                            visible: !!ci.modelData.pide && !ci.none
                                            anchors { right: ciSize.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                            spacing: 4
                                            Icon { anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; source: Qt.resolvedUrl("icons/lock.svg"); tint: Theme.dim }
                                            Text { text: "Contraseña"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(11.5) } }
                                        }
                                        Text {
                                            id: ciSize
                                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                            width: 80; horizontalAlignment: Text.AlignRight
                                            text: ci.modelData.key === "copias" && ci.modelData.medido === false ? "Sin medir" : Espacio.size(ci.modelData.bytes)
                                            color: Espacio.picked(ci.modelData) ? Theme.text : Theme.dim
                                            font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold }
                                        }
                                        MouseArea { anchors { fill: parent; leftMargin: 50 } enabled: !ci.none; cursorShape: Qt.PointingHandCursor; onClicked: Espacio.pick(ci.modelData.key, !Espacio.picked(ci.modelData)) }
                                    }
                                }
                            }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap
                                text: "Lo de la caché que se haya usado en los últimos minutos se queda, para no estropear las apps abiertas. Las copias del sistema y los paquetes piden tu contraseña."
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                            }
                        }
                        Column {
                            visible: win.cleanTab === "auto"
                            width: parent.width; spacing: 12
                            Card {
                                Setting {
                                    first: true
                                    title: "Limpieza automática"
                                    subtitle: !Prefs.data.limpiezaAuto ? "Apagada: el espacio solo se libera cuando lo hagas tú."
                                        : Espacio.autoHistory.length ? "La última, " + Espacio.ago(Espacio.autoHistory[0].t).toLowerCase() + ": liberó " + Espacio.size(Espacio.autoHistory[0].bytes) + "."
                                          + (Espacio.autoHistory.length > 1 ? " Antes, " + Espacio.autoHistory.slice(1, 3).map(h => Espacio.size(h.bytes) + " " + Espacio.ago(h.t).toLowerCase()).join(" y ") + "." : "")
                                        : "Cada semana, o antes si falta sitio. Con prioridad baja y solo con el equipo enchufado."
                                    Switch { checked: Prefs.data.limpiezaAuto; onToggled: Espacio.setAuto(!Prefs.data.limpiezaAuto) }
                                }
                            }
                            Card {
                                enabled: Prefs.data.limpiezaAuto
                                opacity: enabled ? 1 : 0.5
                                Setting {
                                    first: true
                                    title: "Papelera"
                                    subtitle: "Lo que lleve en ella más de ese tiempo."
                                    Segmented {
                                        options: [{ label: "15 días", value: 15 }, { label: "30 días", value: 30 }, { label: "60 días", value: 60 }, { label: "Nunca", value: 0 }]
                                        current: Prefs.data.limpiezaPapelera
                                        onPicked: value => Prefs.data.limpiezaPapelera = value
                                    }
                                }
                                Setting {
                                    title: "Caché de apps"
                                    subtitle: "Lo que las apps no usen en ese tiempo."
                                    Segmented {
                                        options: [{ label: "30 días", value: 30 }, { label: "60 días", value: 60 }, { label: "90 días", value: 90 }, { label: "Nunca", value: 0 }]
                                        current: Prefs.data.limpiezaCache
                                        onPicked: value => Prefs.data.limpiezaCache = value
                                    }
                                }
                                Setting {
                                    title: "Descargas"
                                    subtitle: "Lo que no hayas abierto en ese tiempo. Se borra del todo, sin pasar por la papelera."
                                    Segmented {
                                        options: [{ label: "Nunca", value: 0 }, { label: "90 días", value: 90 }, { label: "180 días", value: 180 }]
                                        current: Prefs.data.limpiezaDescargas
                                        onPicked: value => Prefs.data.limpiezaDescargas = value
                                    }
                                }
                                Setting {
                                    title: "Restos de apps desinstaladas"
                                    subtitle: "Los datos que dejan las apps Flatpak que quitas."
                                    Segmented {
                                        options: [{ label: "Al mes", value: 30 }, { label: "Nunca", value: 0 }]
                                        current: Prefs.data.limpiezaRestos
                                        onPicked: value => Prefs.data.limpiezaRestos = value
                                    }
                                }
                                Setting {
                                    title: "Del sistema"
                                    subtitle: "Cada semana: la caché de paquetes (deja la última versión de cada uno), los registros de más de un mes y los informes de fallos viejos. Las copias del sistema siguen su regla: se guardan las 8 últimas automáticas."
                                }
                            }
                            Card {
                                Setting {
                                    first: true
                                    title: "Avisar con poco espacio"
                                    subtitle: "Cuando a un disco le quede menos del 10 % libre. Como mucho, una vez al día."
                                    Switch { checked: Prefs.data.avisoEspacio; onToggled: Prefs.data.avisoEspacio = !Prefs.data.avisoEspacio }
                                }
                            }
                        }
                    }

                    // ── apps por defecto ──
                    Column {
                        visible: win.appsTab === "defecto"
                        width: parent.width; spacing: 12
                        Text { text: "Con qué app se abre cada cosa: enlaces, carpetas, fotos, vídeos…"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                        Repeater {
                            model: win.appKinds
                            Column {
                                id: kind
                                required property var modelData
                                readonly property var choice: win.appChoices[modelData.key] || { current: "", apps: [] }
                                width: parent.width; spacing: 8
                                Label { text: kind.modelData.name }
                                Card {
                                    Setting {
                                        visible: kind.choice.apps.length === 0
                                        first: true
                                        title: "Ninguna app instalada"
                                        subtitle: "Cuando instales una que sepa abrirlo, aparecerá aquí."
                                    }
                                    Repeater {
                                        model: kind.choice.apps
                                        Option {
                                            required property string modelData
                                            required property int index
                                            first: index === 0
                                            title: win.appName(modelData)
                                            selected: modelData === kind.choice.current
                                            onPicked: win.setDefault(kind.modelData, modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ── copias ──
                Column {
                    visible: win.section === "copias"
                    width: parent.width; spacing: 12
                    Title { title: "Copias"; subtitle: "Dos tipos de copia que se complementan: la de tus archivos, en un disco USB, y la del sistema, en este equipo." }
                    Label { text: "Tus archivos · en un disco USB" }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Una copia de tu carpeta personal (documentos, fotos, descargas…) en un disco externo. Se hace sola cada hora mientras está conectado. Es la que te salva si pierdes o se rompe el equipo."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }

                    Card {
                        visible: Backup.configured
                        Setting {
                            first: true
                            title: Backup.name
                            subtitle: (Backup.encrypted ? "Cifrado · " : "") + Backup.summary + (Backup.present || Backup.running ? "" : " · El disco no está conectado.")
                            Button {
                                text: Backup.running ? "Copiando…" : "Copiar ahora"
                                primary: !Backup.running && Backup.present
                                onClicked: if (Backup.present) Backup.copyNow(true)
                            }
                        }
                        // progreso
                        Item {
                            visible: Backup.running
                            width: parent.width; height: 22
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; leftMargin: 16; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                height: 6; radius: 3
                                color: Theme.hover
                                Rectangle {
                                    width: parent.width * Math.max(0.02, Backup.progress / 100); height: parent.height; radius: 3
                                    color: Theme.accent
                                    Behavior on width { NumberAnimation { duration: Theme.dur(300) } }
                                }
                            }
                        }
                        Setting {
                            title: "Copias automáticas"
                            subtitle: "Cada hora, con el disco conectado. Se guardan todas las del último día, una por día del último mes y una por semana de antes; si el disco se llena, se borran las más antiguas."
                            Switch { checked: Prefs.data.backupAuto; onToggled: Prefs.data.backupAuto = !Prefs.data.backupAuto }
                        }
                        Setting {
                            title: "Recuperar archivos"
                            subtitle: "Cada copia es una carpeta con su fecha. Copia de ella lo que quieras recuperar."
                            Button { text: "Ver las copias"; onClicked: Quickshell.execDetached(["bzn-copias", "abrir"]) }
                        }
                        Setting {
                            title: "Dejar de usar este disco"
                            subtitle: "Las copias que ya tiene se quedan en él."
                            Button { text: "Dejar de usar"; enabled: !Backup.running; onClicked: { Quickshell.execDetached(["bzn-copias", "olvidar"]); Backup.configured = false; } }
                        }
                    }
                    Text {
                        visible: Backup.configured && Backup.error !== "" && !Backup.running
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "La última copia no terminó: " + Backup.error + "."; color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }

                    // elegir disco
                    Label { visible: !Backup.configured; text: "Discos conectados" }
                    Card {
                        visible: !Backup.configured
                        Setting {
                            first: true
                            visible: win.backupDisks.length === 0
                            title: "Conecta un disco externo"
                            subtitle: "Un disco USB con más capacidad que tu carpeta personal. Blakzen lo prepara para las copias."
                        }
                        Repeater {
                            model: win.backupDisks
                            Column {
                                required property var modelData
                                required property int index
                                width: parent.width
                                Setting {
                                    first: index === 0
                                    title: modelData.name
                                    subtitle: win.sizeLabel(modelData.size) + " · " + (modelData.ready ? "Ya tiene copias de Blakzen" + (modelData.encrypted ? ", cifradas" : "") + ": se sigue usando tal cual."
                                                                                                   : "Para usarlo hay que borrar todo lo que contiene.")
                                    Button {
                                        visible: win.backupConfirm !== modelData.path && win.backupAskPass !== modelData.path
                                        text: backupUse.running ? "Abriendo…" : "Usar para copias"
                                        onClicked: if (!backupUse.running) { if (modelData.ready) win.useDisk(modelData.path, false, ""); else win.backupConfirm = modelData.path; }
                                    }
                                    Button {
                                        visible: win.backupConfirm === modelData.path || win.backupAskPass === modelData.path
                                        text: "Cancelar"
                                        onClicked: { win.backupConfirm = ""; win.backupAskPass = ""; win.backupNote = ""; }
                                    }
                                    Button {
                                        id: eraseGo
                                        readonly property bool passOk: !win.backupEncrypt || (bkPass1.text.length >= 6 && bkPass1.text === bkPass2.text)
                                        visible: win.backupConfirm === modelData.path
                                        text: backupUse.running ? "Preparando…" : "Borrar y usar"
                                        primary: passOk
                                        onClicked: if (passOk) win.useDisk(modelData.path, win.backupEncrypt, win.backupEncrypt ? bkPass1.text : "")
                                    }
                                }
                                Text {
                                    visible: win.backupConfirm === modelData.path
                                    x: 16; width: parent.width - 32; bottomPadding: 12
                                    wrapMode: Text.WordWrap
                                    text: "Se borrará todo lo que hay en «" + modelData.name + "» (" + win.sizeLabel(modelData.size) + ") y no se podrá recuperar. Se pedirá la contraseña de tu cuenta."
                                    color: win.bad
                                    font { family: Theme.ui; pixelSize: Theme.px(13) }
                                }
                                // disco nuevo: cifrarlo con una contraseña (lo normal)
                                Column {
                                    visible: win.backupConfirm === modelData.path
                                    x: 16; width: parent.width - 32; spacing: 10; bottomPadding: 8
                                    Row {
                                        spacing: 12
                                        Switch { anchors.verticalCenter: parent.verticalCenter; checked: win.backupEncrypt; onToggled: win.backupEncrypt = !win.backupEncrypt }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Cifrar las copias con una contraseña"
                                            color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                                        }
                                    }
                                    Row {
                                        visible: win.backupEncrypt
                                        spacing: 8
                                        Field { id: bkPass1; width: 200; password: true; placeholder: "Contraseña"; onAccepted: bkPass2.input.forceActiveFocus() }
                                        Field { id: bkPass2; width: 200; password: true; placeholder: "Otra vez"; onAccepted: eraseGo.clicked() }
                                    }
                                    Text {
                                        visible: win.backupEncrypt
                                        width: parent.width; wrapMode: Text.WordWrap
                                        text: bkPass1.text.length > 0 && bkPass1.text.length < 6 ? "Al menos 6 caracteres."
                                            : bkPass2.text.length > 0 && bkPass1.text !== bkPass2.text ? "Las dos contraseñas no coinciden."
                                            : "Sin ella nadie puede leer el disco si lo pierdes. Si la olvidas, no se podrán recuperar las copias; en este equipo no hará falta escribirla."
                                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                                    }
                                }
                                // disco cifrado de otro equipo (o de antes de reinstalar): su contraseña
                                Row {
                                    visible: win.backupAskPass === modelData.path
                                    x: 16; spacing: 8; bottomPadding: 14
                                    Field { id: bkOld; width: 240; password: true; placeholder: "Contraseña del disco"; onAccepted: bkOldGo.clicked() }
                                    Button { id: bkOldGo; text: backupUse.running ? "Abriendo…" : "Usar"; primary: bkOld.text !== ""; onClicked: if (bkOld.text) win.useDisk(modelData.path, false, bkOld.text) }
                                }
                            }
                        }
                    }
                    Text {
                        visible: win.backupNote !== ""
                        width: parent.width; wrapMode: Text.WordWrap
                        text: win.backupNote; color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                }

                // la sección de copias sigue: copias del sistema
                Column {
                    visible: win.section === "copias"
                    width: parent.width; spacing: 12
                    // copias del sistema: se hace una antes de cada actualización y se puede volver a ellas
                    Label { text: "Copias del sistema · en este equipo"; visible: win.snapsAvailable }
                    Text {
                        visible: win.snapsAvailable
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "Fotos del sistema (programas y ajustes) guardadas en el propio disco. Se guarda una sola antes de cada actualización, y puedes crear otra cuando quieras. Sirven para volver atrás si algo deja de ir bien; no guardan tus archivos ni te protegen si se estropea el disco."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
                    }
                    Card {
                        visible: win.snapsAvailable
                        Setting {
                            first: true
                            title: win.snapRestored ? "Reinicia para volver al " + win.snapRestored : "Volver atrás si algo deja de ir bien"
                            subtitle: win.snapRestored ? "El sistema actual también queda guardado como copia, por si quieres regresar."
                                    : "Volver a una deja programas y ajustes del sistema como estaban; tus archivos no cambian."
                            Button {
                                visible: !win.snapRestored
                                text: "Crear una ahora"
                                onClicked: win.run(["pkexec", "/usr/local/bin/bzn-instantanea", "crear", "Copia manual"], "guardar una copia del sistema", () => snapRead.running = true)
                            }
                            Button { visible: !!win.snapRestored; text: "Reiniciar"; primary: true; onClicked: Power.reboot() }
                        }
                        Repeater {
                            model: win.snapRestored ? [] : win.snaps.slice(0, 10)
                            Setting {
                                required property var modelData
                                title: modelData.date
                                subtitle: modelData.why
                                Button {
                                    visible: win.snapAsk !== modelData.name
                                    text: "Volver aquí"
                                    onClicked: win.snapAsk = modelData.name
                                }
                                Button { visible: win.snapAsk === modelData.name; text: "Cancelar"; onClicked: win.snapAsk = "" }
                                Button {
                                    visible: win.snapAsk === modelData.name
                                    text: "Volver"; primary: true
                                    onClicked: {
                                        const d = modelData.date;
                                        win.run(["pkexec", "/usr/local/bin/bzn-instantanea", "volver", modelData.name], "volver a una copia del sistema",
                                                () => { win.snapAsk = ""; if (win.actionOk) win.snapRestored = d; });
                                    }
                                }
                            }
                        }
                        Setting {
                            visible: !win.snapRestored && win.snaps.length === 0
                            title: "Aún no hay copias"
                            subtitle: "La primera se guarda en la próxima actualización, o crea una ahora."
                        }
                    }

                }

                // ── rendimiento (Bench.qml, bzn-bench) ──
                Column {
                    id: perf
                    visible: win.section === "rendimiento"
                    width: parent.width; spacing: 12
                    readonly property var res: Bench.result
                    readonly property var diag: Bench.data?.diagnostico ?? null
                    readonly property var uses: diag?.usos ?? []
                    readonly property var use: uses.find(u => u.clave === win.benchUse) ?? uses[0] ?? null
                    readonly property var hist: Bench.data?.historial ?? []
                    readonly property bool ready: !!res && !!use && !Bench.running
                    function levelColor(l) {
                        return l === "aviso" ? win.bad : l === "importante" ? win.warnInk : l === "sugerencia" ? Theme.accent : Theme.dim;
                    }
                    function pts(x) { return Number(x).toLocaleString(win.es, 'f', 0); }
                    function grade(x) { return x === null || x === undefined ? "—" : Number(x).toLocaleString(win.es, 'f', x >= 10 ? 0 : 1); }
                    function pieceColor(k) {
                        return Qt.color(Theme.light ? ({ procesador: "#2f6fe0", memoria: "#7a4fd6", disco: "#bd4c18", grafica: "#09805e" })[k]
                                                    : ({ procesador: "#8ab4ff", memoria: "#c6a8ff", disco: "#ff9d6e", grafica: "#7cf5c8" })[k]);
                    }
                    function pieceIcon(k) { return "icons/" + ({ procesador: "chip", memoria: "ram", disco: "disk", grafica: "gpu", pantalla: "display" })[k] + ".svg"; }
                    function clockText(s) { return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
                    Connections {
                        target: win
                        function onSectionChanged() { if (win.section === "rendimiento" && !Bench.running) Bench.refresh(); }
                        function onVisibleChanged() { if (win.shows("rendimiento") && !Bench.running) Bench.refresh(); }
                    }
                    Component.onCompleted: if (win.section === "rendimiento") Bench.refresh()

                    // ── sin puntuar ──
                    Card {
                        visible: !Bench.running && !!Bench.data && !perf.res
                        Column {
                            x: 20; width: parent.width - 40; topPadding: 20; bottomPadding: 20; spacing: 14
                            Text { width: parent.width; wrapMode: Text.WordWrap; text: "¿Qué frena tu PC?"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Bold } }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2
                                text: "La prueba pone nota al procesador, la gráfica, la memoria y el disco, y dice cuál cambiaría más las cosas según para qué lo uses. Dura alrededor de un minuto y no se envía nada."
                                color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) }
                            }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2
                                text: "Conecta el cargador y cierra lo que no uses: el equipo trabaja al máximo y el ventilador puede sonar."
                                      + (Bench.data?.antiguas ? " Tus pruebas anteriores eran de otra versión y no se pueden comparar con esta." : "")
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                            }
                            Button { text: "Pasar la prueba"; primary: true; enabled: !Bench.analyzing; onClicked: Bench.start() }
                        }
                    }

                    // ── durante la prueba ──
                    Card {
                        visible: Bench.running
                        Column {
                            x: 20; width: parent.width - 40; topPadding: 20; bottomPadding: 20; spacing: 14
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: Bench.step; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(20); weight: Font.Bold }
                                Accessible.role: Accessible.StaticText
                                Accessible.name: Bench.step + ", " + Math.round(Bench.progress * 100) + " %"
                            }
                            Rectangle {
                                width: parent.width; height: 6; radius: 3
                                color: Theme.alpha(Theme.text, 0.1)
                                Rectangle {
                                    width: parent.width * Bench.progress; height: parent.height; radius: 3
                                    color: Theme.accent
                                    Behavior on width { NumberAnimation { duration: Theme.dur(250) } }
                                }
                            }
                            Repeater {
                                model: [["procesador", "Procesador"], ["memoria", "Memoria"], ["grafica", "Gráfica"], ["disco", "Disco"]]
                                Item {
                                    required property var modelData
                                    readonly property string st: Bench.pieces[modelData[0]] ?? ""
                                    readonly property bool now: st === "midiendo"
                                    width: parent.width; height: Math.max(20, stepName.implicitHeight)
                                    Icon { width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter; source: Qt.resolvedUrl(perf.pieceIcon(parent.modelData[0])); tint: parent.st ? Theme.text : Theme.dim }
                                    Text { id: stepName; x: 32; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[1]; color: parent.st ? Theme.text : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: parent.now ? Font.DemiBold : Font.Normal } }
                                    Text { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: parent.st || "después"; color: parent.st && !parent.now ? Theme.text : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: parent.st && !parent.now ? Font.DemiBold : Font.Normal } }
                                }
                            }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2
                                text: "No uses otras apps hasta que acabe, para que las notas sean justas."
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                            }
                            Button { text: "Cancelar"; onClicked: Bench.cancel() }
                        }
                    }
                    Error { text: Bench.error }

                    // ── avisos: escala de otro año, y antes y después ──
                    Card {
                        visible: perf.ready && !!Bench.data?.cambio_escala
                        Setting {
                            first: true
                            title: "Notas al día con " + (Bench.data?.cambio_escala?.a ?? "")
                            subtitle: "Tu PC rinde igual que antes. Los nuevos han mejorado, y la nota se mide contra ellos: "
                                      + (Bench.data?.cambio_escala?.usos ?? []).map(u => u.nombre + ", de " + perf.grade(u.antes) + " a " + perf.grade(u.ahora)).join("; ") + ". Los puntos no cambian."
                            Button { text: "Entendido"; onClicked: Bench.scaleSeen() }
                        }
                    }
                    Card {
                        visible: perf.ready && !!Bench.data?.comparacion
                        Setting {
                            first: true
                            readonly property var c: Bench.data?.comparacion ?? null
                            title: c?.titulo ?? ""
                            subtitle: c ? c.texto + (c.cambios.length ? "\n" + c.cambios.join("\n") : "") + "\n" + c.usos.map(u => u.nombre + ": de " + perf.grade(u.antes) + " a " + perf.grade(u.ahora)).join(" · ") : ""
                        }
                    }

                    // ── para qué lo usas, la nota y el cuello de botella ──
                    Item {
                        visible: perf.ready
                        width: parent.width; height: Math.max(useSeg.height, againBtn.height)
                        Segmented {
                            id: useSeg
                            anchors.verticalCenter: parent.verticalCenter
                            options: perf.uses.map(u => ({ label: u.nombre, value: u.clave }))
                            current: perf.use?.clave
                            onPicked: v => win.benchUse = v
                        }
                        Button {
                            id: againBtn
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            text: "Repetir"; enabled: !Bench.analyzing
                            Accessible.name: "Repetir la prueba"
                            onClicked: Bench.start()
                        }
                    }
                    Card {
                        visible: perf.ready
                        Column {
                            x: 20; width: parent.width - 40; topPadding: 18; bottomPadding: 18; spacing: 18
                            Flow {
                                id: verdict
                                width: parent.width; spacing: 24
                                readonly property bool wide: width - gradeCol.width - spacing >= 260
                                Column {
                                    id: gradeCol
                                    spacing: 2
                                    Row {
                                        spacing: 10
                                        Text { id: bigGrade; text: perf.grade(perf.use?.nota); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(56); weight: Font.Bold; letterSpacing: -1.5 } }
                                        Text { anchors.baseline: bigGrade.baseline; text: "de 10 · escala " + (perf.diag?.escala ?? ""); color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                                    }
                                    Text { text: perf.pts(perf.use?.puntos ?? 0) + " puntos"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                }
                                Column {
                                    width: verdict.wide ? verdict.width - gradeCol.width - verdict.spacing : verdict.width
                                    topPadding: verdict.wide ? 14 : 0
                                    spacing: 5
                                    Text { width: parent.width; wrapMode: Text.WordWrap; text: perf.use?.titulo ?? ""; color: perf.use?.cuello ? win.warnInk : Theme.text; font { family: Theme.ui; pixelSize: Theme.px(19); weight: Font.Bold } }
                                    Text { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.2; text: perf.use?.texto ?? ""; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5) } }
                                }
                            }
                            Column {
                                width: parent.width; spacing: 9
                                Text { text: "En qué se va el tiempo"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                Row {
                                    id: shares
                                    width: parent.width; spacing: 3
                                    readonly property var parts: perf.use?.reparto ?? []
                                    readonly property real sum: parts.reduce((a, b) => a + b.pct, 0) || 1
                                    Repeater {
                                        model: shares.parts
                                        Rectangle {
                                            required property var modelData
                                            width: Math.max(4, (shares.width - shares.spacing * (shares.parts.length - 1)) * modelData.pct / shares.sum)
                                            height: 14; radius: 4; color: perf.pieceColor(modelData.clave)
                                        }
                                    }
                                }
                                Flow {
                                    width: parent.width; spacing: 18
                                    Repeater {
                                        model: shares.parts
                                        Row {
                                            required property var modelData
                                            readonly property bool hot: modelData.clave === perf.use?.cuello
                                            spacing: 7
                                            Rectangle { width: 8; height: 8; radius: 3; anchors.verticalCenter: parent.verticalCenter; color: perf.pieceColor(parent.modelData.clave) }
                                            Text { text: parent.modelData.nombre + " " + parent.modelData.pct + " %"; color: parent.hot ? Theme.text : Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: parent.hot ? Font.DemiBold : Font.Normal } }
                                        }
                                    }
                                }
                            }
                        }
                        // avisos sobre la propia prueba (con batería, equipo ocupado, no válida…)
                        Repeater {
                            model: perf.diag?.prueba ?? []
                            Setting {
                                required property var modelData
                                title: modelData.titulo
                                subtitle: modelData.texto
                            }
                        }
                    }

                    // ── las piezas ──
                    Label { visible: perf.ready; text: "Tus piezas" }
                    Text {
                        visible: perf.ready
                        width: parent.width; wrapMode: Text.WordWrap; leftPadding: 2
                        text: "La marca de cada barra es un PC nuevo de gama media de " + (perf.diag?.escala ?? "") + "."
                        color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                    Card {
                        visible: perf.ready
                        Repeater {
                            model: perf.ready ? perf.diag.componentes : []
                            Column {
                                id: comp
                                required property var modelData
                                required property int index
                                readonly property string key: modelData.clave + index
                                readonly property bool open: win.benchOpen === key
                                readonly property bool graded: modelData.nota !== null
                                readonly property var worst: modelData.avisos.find(a => a.nivel !== "info") ?? null
                                readonly property bool neck: perf.use?.cuello === modelData.clave && modelData.puntos !== null
                                width: parent.width
                                function toggle() { win.benchOpen = open ? "" : key; }

                                Item {
                                    id: compHead
                                    readonly property bool isSettingRow: true
                                    readonly property string title: comp.modelData.nombre
                                    readonly property string subtitle: comp.modelData.valor
                                    width: parent.width; height: Math.max(62, compTexts.implicitHeight + 24)
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.Button
                                    Accessible.name: comp.modelData.nombre + ": " + comp.modelData.valor
                                                     + (comp.graded ? ", nota " + perf.grade(comp.modelData.nota) + " de 10" : "")
                                                     + (comp.neck ? ", cuello de botella" : "") + (comp.worst ? ", " + comp.worst.titulo : "")
                                    Accessible.focusable: true
                                    Accessible.onPressAction: comp.toggle()
                                    Keys.onSpacePressed: comp.toggle()
                                    Keys.onReturnPressed: comp.toggle()
                                    FocusRing { anchors.margins: 1 }
                                    Rectangle { anchors.fill: parent; anchors.margins: 1; radius: 11; color: compArea.containsMouse ? Theme.hover : "transparent" }
                                    Divider { visible: comp.index > 0 }
                                    Icon { id: compIcon; x: 16; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; source: Qt.resolvedUrl(perf.pieceIcon(comp.modelData.clave)); tint: Theme.dim }
                                    Column {
                                        id: compTexts
                                        anchors { left: compIcon.right; leftMargin: 14; right: compRight.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                        spacing: 3
                                        Text { width: parent.width; text: comp.modelData.nombre; elide: Text.ElideRight; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
                                        Text { width: parent.width; text: comp.modelData.valor; elide: Text.ElideRight; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                        Text { width: parent.width; visible: comp.neck || comp.worst !== null; text: comp.neck ? "Cuello de botella" : comp.worst?.titulo ?? ""; elide: Text.ElideRight; color: comp.neck ? win.warnInk : perf.levelColor(comp.worst?.nivel ?? ""); font { family: Theme.ui; pixelSize: Theme.px(12); weight: Font.DemiBold } }
                                    }
                                    Row {
                                        id: compRight
                                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                        spacing: 14
                                        GradeBar {
                                            visible: comp.graded && compHead.width > 520
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.min(210, compHead.width * 0.24); grade: comp.modelData.nota ?? 0
                                        }
                                        Column {
                                            visible: comp.graded
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Theme.px(84)
                                            Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: perf.grade(comp.modelData.nota); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(19); weight: Font.Bold } }
                                            Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: perf.pts(comp.modelData.puntos ?? 0) + " puntos"; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(11.5) } }
                                        }
                                        Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 14; height: 14
                                            source: Qt.resolvedUrl("icons/chevron.svg"); tint: Theme.dim
                                            rotation: comp.open ? 90 : 0
                                            Behavior on rotation { NumberAnimation { duration: Theme.dur(150) } }
                                        }
                                    }
                                    MouseArea { id: compArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: comp.toggle() }
                                }

                                // desplegada: de qué sale la nota, los datos y los avisos
                                Column {
                                    visible: comp.open
                                    x: 50; width: parent.width - 66
                                    spacing: 7
                                    topPadding: 4; bottomPadding: 16
                                    Repeater {
                                        model: comp.open ? comp.modelData.partes : []
                                        Item {
                                            id: part
                                            required property var modelData
                                            width: parent.width; height: Math.max(22, partName.implicitHeight)
                                            Text { id: partName; width: Math.min(220, parent.width * 0.38); anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: part.modelData.nombre; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                            GradeBar { anchors { left: partName.right; leftMargin: 12; right: partGrade.left; rightMargin: 12; verticalCenter: parent.verticalCenter } grade: part.modelData.nota ?? 0 }
                                            Text { id: partGrade; width: Theme.px(34); anchors { right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: perf.grade(part.modelData.nota); color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.DemiBold } }
                                        }
                                    }
                                    Item { visible: comp.modelData.partes.length > 0; width: 1; height: 2 }
                                    Repeater {
                                        model: comp.open ? comp.modelData.datos : []
                                        Item {
                                            required property var modelData
                                            width: parent.width; height: Math.max(dT.implicitHeight, dV.implicitHeight)
                                            Text { id: dT; width: Math.min(220, parent.width * 0.38); wrapMode: Text.WordWrap; text: modelData[0]; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                            Text { id: dV; anchors { left: dT.right; leftMargin: 12; right: parent.right } text: modelData[1]; wrapMode: Text.WordWrap; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                        }
                                    }
                                    Text { visible: text !== ""; width: parent.width; wrapMode: Text.WordWrap; text: comp.modelData.aclaracion ?? ""; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                    Text { visible: comp.modelData.avisos.length === 0; width: parent.width; wrapMode: Text.WordWrap; topPadding: 4; text: comp.neck ? "Bien configurado: para ir más rápido habría que cambiar la pieza." : "Bien configurado: nada que cambiar."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                    Repeater {
                                        model: comp.open ? comp.modelData.avisos : []
                                        Item {
                                            id: av
                                            required property var modelData
                                            readonly property bool slotsRow: modelData.titulo.indexOf("anuras de memoria") >= 0
                                            width: parent.width; height: Math.max(avTexts.implicitHeight, avBtn.visible ? 34 : 0) + 10
                                            Rectangle { x: 0; y: 13; width: 8; height: 8; radius: 4; color: perf.levelColor(av.modelData.nivel) }
                                            Column {
                                                id: avTexts
                                                x: 18; y: 8
                                                width: parent.width - 18 - (avBtn.visible ? avBtn.width + 12 : 0)
                                                spacing: 2
                                                Text { width: parent.width; text: av.modelData.titulo; wrapMode: Text.WordWrap; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.Medium } }
                                                Text { width: parent.width; text: av.modelData.texto; wrapMode: Text.WordWrap; color: Theme.dim; lineHeight: 1.15; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                            }
                                            Button { id: avBtn; visible: av.slotsRow; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: Bench.slotsBusy ? "Leyendo…" : "Comprobar"; enabled: !Bench.slotsBusy; onClicked: Bench.checkSlots() }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── qué hacer, con lo gratis primero ──
                    Label { visible: perf.ready; text: "Qué hacer, empezando por lo gratis" }
                    Card {
                        visible: perf.ready
                        Setting {
                            visible: (perf.use?.acciones ?? []).length === 0
                            first: true
                            title: "Nada que cambiar"
                            subtitle: "Está bien configurado para este uso y ninguna pieza lo frena."
                        }
                        Repeater {
                            model: perf.ready ? perf.use.acciones : []
                            Setting {
                                id: act
                                required property var modelData
                                required property int index
                                readonly property bool slotsRow: modelData.titulo.indexOf("anuras de memoria") >= 0
                                first: index === 0
                                title: modelData.titulo
                                subtitle: ({ gratis: "Gratis", ampliar: "Ampliar", cambiar: "Cambiar la pieza" })[modelData.coste] + " · " + modelData.texto
                                Text {
                                    visible: act.modelData.gana > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: act.modelData.gana >= 100 ? "unas " + perf.grade(Math.round(act.modelData.gana / 10) / 10 + 1).replace(",0", "") + " veces más" : "+" + act.modelData.gana + " %"
                                    color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold }
                                }
                                Button { visible: act.slotsRow; text: Bench.slotsBusy ? "Leyendo…" : "Comprobar"; enabled: !Bench.slotsBusy; onClicked: Bench.checkSlots() }
                            }
                        }
                    }

                    // ── uso real ──
                    Label { visible: !Bench.running && !!Bench.data; text: "En uso real" }
                    Card {
                        visible: !Bench.running && !!Bench.data
                        Setting {
                            first: true
                            title: Bench.analyzing ? "Analizando · " + perf.clockText(Bench.seconds) : "Analizar mientras uso el PC"
                            subtitle: !Bench.analyzing ? "Juega o trabaja como siempre y te dirá qué pieza llega al límite. No sale nada del equipo."
                                    : "Puedes cerrar esta ventana: sigue solo. Ahora: "
                                      + [["grafica", "gráfica"], ["procesador", "procesador"], ["disco", "disco"]].filter(k => (Bench.live?.uso?.[k[0]] ?? null) !== null)
                                        .map(k => k[1] + " " + Bench.live.uso[k[0]] + " %").join(", ")
                            Button {
                                text: Bench.stopping ? "Terminando…" : Bench.analyzing ? "Terminar" : "Empezar"
                                primary: Bench.analyzing || (perf.ready && !perf.use.cuello)
                                enabled: !Bench.stopping
                                onClicked: Bench.analyzing ? Bench.stopAnalysis() : Bench.analyze()
                            }
                        }
                        Item {
                            visible: !!Bench.summary && !Bench.analyzing
                            width: parent.width; height: visible ? sumCol.implicitHeight : 0
                            Divider {}
                            Column {
                                id: sumCol
                                x: 16; width: parent.width - 32; topPadding: 16; bottomPadding: 16; spacing: 9
                                Text { width: parent.width; wrapMode: Text.WordWrap; text: Bench.summary?.titulo ?? ""; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(17); weight: Font.Bold } }
                                Text { width: parent.width; wrapMode: Text.WordWrap; bottomPadding: 4; text: Bench.summary?.texto ?? ""; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13) } }
                                Repeater {
                                    model: Bench.summary?.piezas ?? []
                                    Item {
                                        id: lane
                                        required property var modelData
                                        width: parent.width; height: Math.max(22, laneName.implicitHeight)
                                        Accessible.role: Accessible.StaticText
                                        Accessible.name: modelData.nombre + ", al límite el " + modelData.pct + " % del tiempo"
                                        Text { id: laneName; width: Theme.px(88); anchors.verticalCenter: parent.verticalCenter; text: lane.modelData.nombre; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5) } }
                                        Row {
                                            id: cells
                                            anchors { left: laneName.right; right: lanePct.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                            spacing: 2
                                            Repeater {
                                                model: lane.modelData.tramos
                                                Rectangle {
                                                    required property real modelData
                                                    width: (cells.width - 2 * (lane.modelData.tramos.length - 1)) / lane.modelData.tramos.length; height: 20; radius: 2
                                                    color: modelData > 0 ? Theme.alpha(perf.pieceColor(lane.modelData.clave), 0.3 + 0.7 * modelData) : Theme.alpha(Theme.text, 0.08)
                                                }
                                            }
                                        }
                                        Text { id: lanePct; width: Theme.px(42); anchors { right: parent.right; verticalCenter: parent.verticalCenter } horizontalAlignment: Text.AlignRight; text: lane.modelData.pct + " %"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(12.5); weight: Font.DemiBold } }
                                    }
                                }
                                Text { width: parent.width; wrapMode: Text.WordWrap; topPadding: 2; text: "Tiempo que cada pieza ha estado al límite, de principio a fin." + (Bench.summary?.nota ? " " + Bench.summary.nota : ""); color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(12) } }
                                Button { text: "Descartar"; onClicked: Bench.discard() }
                            }
                        }
                    }

                    Label { text: "Pruebas anteriores"; visible: perf.ready && perf.hist.length > 1 }
                    Card {
                        visible: perf.ready && perf.hist.length > 1
                        Repeater {
                            model: perf.hist.slice(0, 8)
                            Spec {
                                required property var modelData
                                required property int index
                                first: index === 0
                                title: win.longDate(Date.parse(modelData.fecha))
                                value: perf.uses.filter(u => modelData.notas[u.clave] !== undefined).map(u => u.nombre + " " + perf.grade(modelData.notas[u.clave])).join(" · ") + (modelData.completa ? "" : " (incompleta)")
                            }
                        }
                    }
                    Text {
                        visible: perf.ready
                        width: parent.width; wrapMode: Text.WordWrap
                        text: "La nota compara tu PC con los nuevos de " + (perf.diag?.escala ?? "") + ": 7 es la gama media y el doble de rendimiento suma 2. Los puntos son lo que rinde cada pieza y no cambian con los años: 1.000 es un Intel Core i5-12600K con 32 GB DDR5, SSD WD_BLACK SN770 y RTX 4070 SUPER. Las mejoras son estimaciones. Blakzen Bench 2 · no se envía nada."
                        color: Theme.dim; lineHeight: 1.2; font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                }

                // ── acerca de ──
                Column {
                    visible: win.section === "acerca"
                    width: parent.width; spacing: 12
                    Row {
                        spacing: 18
                        bottomPadding: 10
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            source: Qt.resolvedUrl("icons/logo.png")
                            width: 64; height: 64; sourceSize: Qt.size(128, 128)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.accent }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Text { text: win.about.os || "Blakzen OS"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(26); weight: Font.Bold } }
                            Text {
                                text: (win.about.live ? "Sistema en vivo · " : "") + "Versión " + (Updates.version || win.about.ver || "—")
                                color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(14) }
                            }
                        }
                    }
                    Card {
                        visible: win.about.live === "1"
                        Setting {
                            first: true
                            title: "Instalar Blakzen en este equipo"
                            subtitle: "Ahora mismo funciona desde el USB y no guarda nada al apagar."
                            Button { text: "Instalar"; primary: true; onClicked: { Ui.installerOpen = true; Ui.settingsOpen = false; } }
                        }
                    }

                    Label { text: "Tu equipo" }
                    Card {
                        Spec { first: true; title: "Modelo"; visible: !!win.about.model; value: win.about.model || "" }
                        Spec {
                            title: "Procesador"
                            value: (win.about.cpu || "").replace(/\(R\)|\(TM\)|CPU|Processor/g, "").replace(/\s+/g, " ").trim() + (win.about.cores ? " · " + win.about.cores + " hilos" : "")
                        }
                        // el sistema ve algo menos de lo instalado (31,3 de 32): se redondea al par de arriba, como se venden
                        Spec { title: "Memoria"; readonly property real g: (+win.about.mem || 0) / 1073741824; value: g ? (g >= 6 ? Math.ceil(g / 2) * 2 : Math.ceil(g)) + " GB" : "" }
                        Spec { title: "Gráficos"; value: win.about.gpu || "" }
                        Spec {
                            visible: !win.about.live      // en vivo, «/» es la memoria del USB, no un disco
                            readonly property var d: (win.about.disk || "").split(" ")
                            title: "Disco"
                            value: d.length === 2 ? win.gb(+d[1]) + " libres de " + win.gb(+d[0]) : ""
                        }
                        Spec { title: "Linux"; value: win.about.kernel || "" }
                        Spec { title: "Hyprland"; value: win.about.hypr || "" }
                    }
                    Card {
                        Setting {
                            first: true
                            title: "Notas y cuello de botella"
                            subtitle: "Cómo rinde cada pieza y cuál frena el equipo."
                            Button { text: "Ver rendimiento"; onClicked: win.open("rendimiento") }
                        }
                    }
                    Error { text: win.actionError }
                    Card {
                        Setting {
                            first: true
                            title: "Nombre del equipo"
                            subtitle: "Así lo ven otros equipos de la red y los dispositivos Bluetooth."
                            Field {
                                id: hostField
                                placeholder: win.about.host || ""
                                // solo letras, números y guiones (es un nombre de red)
                                input.validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9-]{0,63}/ }
                                onAccepted: saveHost.clicked()
                            }
                            Button {
                                id: saveHost
                                text: "Guardar"
                                visible: hostField.text !== "" && hostField.text !== win.about.host
                                onClicked: win.run(["hostnamectl", "set-hostname", hostField.text.toLowerCase()], "cambiar el nombre del equipo",
                                                   () => { if (win.actionOk) { const a = Object.assign({}, win.about); a.host = hostField.text.toLowerCase(); win.about = a; hostField.text = ""; } })
                            }
                        }
                    }

                    Card {
                        Setting {
                            first: true
                            title: "Informe de errores"
                            subtitle: report.running ? "Reuniendo los datos…"
                                    : "Crea un archivo de texto con lo necesario para entender un fallo (sin tus archivos ni tu nombre). No se envía nada: tú lo lees y decides si lo compartes."
                            Button { text: "Crear informe"; visible: !report.running; onClicked: report.running = true }
                            Process {
                                id: report
                                command: ["bzn-informe"]
                                stdout: StdioCollector { onStreamFinished: if (text.trim()) Quickshell.execDetached(["xdg-open", text.trim()]) }
                            }
                        }
                        // los cierres del escritorio que ha guardado bzn-escritorio (los 5 últimos)
                        Repeater {
                            model: win.reports.slice(0, 5)
                            Setting {
                                required property var modelData
                                // «Se cerró por un fallo»: lo de «el escritorio» va debajo, con la fecha
                                readonly property string what: modelData.what.replace(/\.$/, "").replace(/^El escritorio /, "")
                                title: what.charAt(0).toUpperCase() + what.slice(1)
                                subtitle: "Escritorio · " + win.longDate(modelData.date) + (modelData.sent ? " · Enviado" : "")
                                Button { text: "Ver"; onClicked: Quickshell.execDetached(["xdg-open", modelData.file]) }
                                Button {
                                    visible: win.reportsCan && !modelData.sent
                                    text: reportSend.running ? "Enviando…" : "Enviar"; primary: true
                                    enabled: !reportSend.running
                                    onClicked: win.reportSubmit(modelData.file)
                                }
                                Button { visible: !win.reportsCan; text: "Copiar"; onClicked: win.reportCopy(modelData.file) }
                            }
                        }
                        Setting {
                            visible: win.reports.length > 0
                            title: win.reports.length === 1 ? "1 cierre guardado" : win.reports.length + " cierres guardados"
                            subtitle: win.reportNote
                                || (win.reportsCan ? "Cuando el escritorio se cierra o se cuelga, vuelve a abrirse solo y guarda aquí lo que pasó. Nada se envía si no lo pides; «Ver» enseña exactamente lo que se mandaría."
                                                   : "Cuando el escritorio se cierra o se cuelga, vuelve a abrirse solo y guarda aquí lo que pasó. Todavía no se pueden recibir informes: cópialo y mándalo como prefieras.")
                            Button { text: "Borrar todos"; enabled: !reportsDel.running; onClicked: reportsDel.running = true }
                        }
                    }

                    // encuesta anónima de hardware: se ve lo que se mandaría y se elige qué, por bloques
                    Card {
                        Setting {
                            first: true
                            title: "Encuesta de hardware"
                            subtitle: "Ayuda a que Blakzen funcione mejor en equipos como el tuyo. Es anónima: no lleva tu nombre, ni archivos, ni direcciones."
                            Button {
                                text: win.surveyOpen ? "Cerrar" : "Ver qué se enviaría…"
                                onClicked: win.surveyOpen = !win.surveyOpen
                            }
                        }
                        Column {
                            visible: win.surveyOpen
                            width: parent.width
                            Setting {
                                visible: win.surveyData === null
                                title: "Reuniendo los datos…"
                            }
                            Repeater {
                                model: win.surveyData === null ? [] : win.surveyBlocks
                                Item {
                                    id: sb
                                    required property var modelData
                                    readonly property bool on: win.surveyPick[modelData.key] === true
                                    readonly property string shown: win.surveyText(win.surveyData[modelData.key])
                                    width: parent.width
                                    height: sbTexts.implicitHeight + 24
                                    Divider {}
                                    Check {
                                        id: sbCheck
                                        x: 16; y: 14
                                        checked: sb.on
                                        label: sb.modelData.name + ": " + sb.shown
                                        onToggled: win.surveySetPick(sb.modelData.key, !sb.on)
                                    }
                                    Column {
                                        id: sbTexts
                                        anchors { left: sbCheck.right; leftMargin: 12; right: parent.right; rightMargin: 16 }
                                        y: 12; spacing: 3
                                        Text { width: parent.width; text: sb.modelData.name; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium } }
                                        // el dato real que se mandaría, tal cual
                                        Text {
                                            width: parent.width; text: sb.shown; wrapMode: Text.Wrap
                                            color: sb.on ? Theme.dim : Theme.alpha(Theme.dim, 0.55)
                                            font { family: Theme.mono; pixelSize: Theme.px(11.5) }
                                        }
                                    }
                                    MouseArea { anchors { left: sbTexts.left; right: sbTexts.right; top: parent.top; bottom: parent.bottom } cursorShape: Qt.PointingHandCursor; onClicked: win.surveySetPick(sb.modelData.key, !sb.on) }
                                }
                            }
                            // enviar (si ya hay dónde) o copiar el JSON para mandarlo a mano
                            Item {
                                visible: win.surveyData !== null
                                width: parent.width; height: surveyActs.height + surveyMsg.height + 32
                                Divider {}
                                Row {
                                    id: surveyActs
                                    x: 16; y: 16; spacing: 8
                                    Button { text: surveySend.running ? "Enviando…" : "Enviar"; primary: true; enabled: win.surveyCan && win.surveyCount > 0 && !surveySend.running; onClicked: win.surveySubmit() }
                                    Button { text: "Copiar"; enabled: win.surveyCount > 0; onClicked: win.surveyCopy() }
                                }
                                Text {
                                    id: surveyMsg
                                    anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16; top: surveyActs.bottom; topMargin: text ? 10 : 0 }
                                    height: text ? implicitHeight : 0
                                    wrapMode: Text.WordWrap
                                    text: win.surveyNote || (win.surveyCount === 0 ? "Marca al menos un dato." : !win.surveyCan ? "Todavía no se pueden recibir encuestas: puedes copiarla." : "")
                                    color: /^No se pudo/.test(win.surveyNote) ? win.bad : Theme.dim
                                    font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                                }
                            }
                        }
                        Setting {
                            visible: Prefs.data.surveyLast > 0 && !win.surveyOpen
                            title: "Enviado. Gracias."
                            subtitle: "El " + win.longDate(Prefs.data.surveyLast) + "."
                        }
                        Setting {
                            visible: Prefs.data.surveyLast > 0
                            title: "Recordármela"
                            subtitle: "Un aviso para volver a enviarla, por si cambias algo del equipo."
                            Segmented {
                                options: [{ label: "Nunca", value: false }, { label: "Cada 6 meses", value: true }]
                                current: Prefs.data.surveyRemind
                                onPicked: value => Prefs.data.surveyRemind = value
                            }
                        }
                    }

                }
            }
        }

        WinChrome {
            id: chrome
            window: win
            strip: 52
            onCloseRequested: Ui.settingsOpen = false
        }
    }
}
