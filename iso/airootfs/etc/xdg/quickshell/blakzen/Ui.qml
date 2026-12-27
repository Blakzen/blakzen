pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Estado compartido del shell.
Singleton {
    id: ui
    // se guarda en ajustes.json: si no, al volver a iniciar sesión la barra reaparecía
    property bool barHidden: Prefs.data.barHidden
    onBarHiddenChanged: if (Prefs.data.barHidden !== barHidden) Prefs.data.barHidden = barHidden
    // y al revés (lo cambia Ajustes en su proceso): asignar barHidden rompe el enlace de arriba
    Connections { target: Prefs.data; function onBarHiddenChanged() { if (ui.barHidden !== Prefs.data.barHidden) ui.barHidden = Prefs.data.barHidden; } }
    // clic en el fondo de pantalla: cierra los menús y paneles abiertos (HyprlandFocusGrab no se
    // entera de los clics en la capa del fondo, solo de los que van a otra ventana o a la barra)
    signal desktopClicked()
    property bool panelOpen: false
    // pantalla en la que está abierto: con varias, solo se abre en una (cada panel lleva su
    // HyprlandFocusGrab y Hyprland solo admite uno; con dos se anulaban y el panel se cerraba al abrirse)
    property string panelScreen: ""
    // desde la barra de una pantalla, o sin pantalla (atajo, ipc): la que tiene el foco
    function togglePanel(screenName) {
        const s = screenName || Hyprland.focusedMonitor?.name || "";
        if (panelOpen && panelScreen === s) { panelOpen = false; return; }
        panelScreen = s;
        panelOpen = true;
    }
    // la pantalla en cuya barra hay un menú abierto (iconos de segundo plano, clic derecho…), o "": solo uno
    // a la vez, y mientras tanto ClickAway recoge los clics de fuera
    property string barMenuScreen: ""
    // abrir el menú de Tailscale de la barra (desde la Tienda): en la pantalla con el foco, en cuanto
    // su botón se vea (recién instalado tarda un momento)
    property string tailscaleWanted: ""
    function tailscaleMenu() {
        if (!Proc.core) { Proc.call("tailscale", "menu"); return; }
        Prefs.data.barTailscale = true;
        Tailscale.refresh();
        tailscaleWanted = Hyprland.focusedMonitor?.name || "";
    }
    // El menú de inicio va en su proceso (menu.qml) y deja en un archivo si está abierto. En los demás
    // procesos launcherOpen lo sigue; ponerlo a true o false desde aquí se lo pide al menú
    property bool launcherOpen: false
    property bool launcherFromFile: false
    onLauncherOpenChanged: {
        if (Proc.name === "menu") launcherFile.setText(launcherOpen ? "1\n" : "0\n");
        else if (!launcherFromFile) {
            if (launcherOpen) Proc.app("open", "menu", "apps");
            else Proc.send("menu", "launcher", "hide");
        }
    }
    // el menú de inicio con el estilo elegido (botón de la barra); el buscador es launcherOpen = true
    function toggleStart() {
        if (launcherOpen) launcherOpen = false;
        else if (Proc.name === "menu") Proc.send("menu", "launcher", "start");
        else Proc.app("open", "menu", "inicio");
    }
    // el menú, al arrancar, dice que está cerrado (por si el anterior se cayó abierto)
    Component.onCompleted: if (Proc.name === "menu") launcherFile.setText("0\n")
    FileView {
        id: launcherFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-menu"
        printErrors: false
        blockWrites: true
        watchChanges: Proc.name !== "menu"
        onFileChanged: reload()
        onLoaded: {
            if (Proc.name === "menu") return;
            ui.launcherFromFile = true;
            ui.launcherOpen = text().trim() === "1";
            ui.launcherFromFile = false;
        }
    }

    // ── apps en su propio proceso (Proc, scripts/app.sh) ──────────
    // Cada app tiene aquí su «…Open». En su propio proceso es su ventana; en los demás, ponerlo a true la
    // abre (con la sección o pestaña elegida antes) y vuelve a false enseguida. Para cerrarla, closeApp.
    readonly property var appFlags: ({ settingsOpen: "ajustes", storeOpen: "tienda", monitorOpen: "monitor",
                                       calcOpen: "calculadora", installerOpen: "instalador", welcomeOpen: "bienvenida" })
    // nombre del proceso → clave de la app en Dock (que reconoce sus ventanas por el título)
    readonly property var appKeys: ({ ajustes: "blakzen-settings", tienda: "blakzen-store", monitor: "blakzen-monitor",
                                      calculadora: "blakzen-calculator", instalador: "blakzen-installer", extraer: "bzn-extraer" })
    function pulse(flag) {
        const name = appFlags[flag];
        if (name === Proc.name || !ui[flag]) return;
        const arg = flag === "settingsOpen" ? settingsSection : flag === "monitorOpen" ? monitorTab + "/" + monitorSection
                  : flag === "installerOpen" ? installLang : "";
        Proc.app("open", name, arg);
        // lo pedido vale para esta vez: si no, al traerla delante después volvería a esa página
        if (flag === "settingsOpen") settingsSection = "";
        else if (flag === "monitorOpen") { monitorTab = ""; monitorSection = ""; }
        ui[flag] = false;
    }
    onSettingsOpenChanged: pulse("settingsOpen")
    onStoreOpenChanged: pulse("storeOpen")
    onMonitorOpenChanged: pulse("monitorOpen")
    onCalcOpenChanged: pulse("calcOpen")
    onInstallerOpenChanged: pulse("installerOpen")
    onWelcomeOpenChanged: pulse("welcomeOpen")
    function openApp(name, arg) { Proc.app("open", name, arg || ""); }
    function closeApp(name) { Proc.app("close", name); }
    // si su ventana está abierta (la de la bienvenida no sale en la barra: no se puede saber así)
    function appShown(name) { return (Dock.windows[appKeys[name]] || []).length > 0; }
    function toggleApp(name, arg) { if (appShown(name)) closeApp(name); else openApp(name, arg); }

    property bool monitorOpen: false
    // (la página de Ajustes y la del Monitor las sabe su proceso; en los demás, vacías salvo para pedir una)
    property string monitorTab: Proc.name === "monitor" ? "perf" : ""       // perf | procs
    property string monitorSection: Proc.name === "monitor" ? "cpu" : ""    // cpu | gpu | mem | disk | net | bat | power
    property bool installerOpen: false
    property bool settingsOpen: false
    property bool storeOpen: false
    property bool calcOpen: false
    property bool welcomeOpen: false
    // idioma del sistema que se va a instalar: se elige en la bienvenida del USB o en el instalador
    // (los generados en la imagen, /etc/locale.gen); el sistema en vivo sigue en español
    property string installLang: "es_ES"
    readonly property var installLangs: [
        { code: "es_ES", name: "Español (España)" }, { code: "ca_ES", name: "Català" }, { code: "gl_ES", name: "Galego" },
        { code: "eu_ES", name: "Euskara" }, { code: "en_US", name: "English (US)" }, { code: "en_GB", name: "English (UK)" },
        { code: "fr_FR", name: "Français" }, { code: "de_DE", name: "Deutsch" }, { code: "it_IT", name: "Italiano" },
        { code: "pt_PT", name: "Português (Portugal)" }, { code: "pt_BR", name: "Português (Brasil)" }
    ]
    // sistema en vivo (arrancado desde el USB): ofrece instalar
    property bool live: false
    Process {
        running: true
        command: ["test", "-d", "/run/archiso"]
        onExited: code => ui.live = code === 0
    }
    // «Mantener despierto» del panel: la pantalla no se apaga ni el equipo se suspende
    property bool keepAwake: false
    property bool powerMenuOpen: false
    // abierto con el ratón desde el pie del panel rápido: sale como lista junto a ese botón.
    // Con la tecla de encendido (o el atajo) queda en false y sale centrado. Se apaga al cerrarse
    property bool powerMenuFromPanel: false
    property bool dimmed: false             // a punto de apagarse la pantalla por inactividad
    // motivo que muestra el diálogo de contraseña cuando una orden va por pkexec (polkit solo dice «ejecutar un programa»)
    property string authHint: ""
    // quién lo pide, si es una app de Blakzen en otro proceso («La Tienda»): lo deja en authFile
    property string authWho: ""
    // El diálogo de contraseña (Auth) está en el escritorio: las apps en otro proceso le dejan el motivo
    // en este archivo justo antes de lanzar pkexec (se escribe de inmediato, antes de que pregunte polkit)
    readonly property var appWho: ({ ajustes: "Ajustes", tienda: "La Tienda", monitor: "El Monitor del sistema",
                                     instalador: "El instalador", bienvenida: "Blakzen" })
    property bool authFromFile: false
    onAuthHintChanged: {
        if (!Proc.core) {
            authFile.setText(JSON.stringify({ hint: authHint, who: appWho[Proc.name] || "Blakzen", t: Date.now() }));
        } else if (!authFromFile) {
            authWho = "";
        }
    }
    FileView {
        id: authFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-auth.json"
        printErrors: false
        blockWrites: true
        watchChanges: Proc.core
        onFileChanged: reload()
        onLoaded: {
            if (!Proc.core) return;
            try {
                const j = JSON.parse(text());
                if (Date.now() - (j.t || 0) > 120000) return;     // de antes (otra sesión)
                ui.authFromFile = true;
                ui.authWho = j.who || "";
                ui.authHint = j.hint || "";
                ui.authFromFile = false;
            } catch (e) {}
        }
    }
    property string settingsSection: Proc.name === "ajustes" ? "red" : ""   // red | pantalla | sonido | apariencia | ventanas | teclado | fecha | acerca

    // arrastre de ventanas (lo alimenta /usr/share/blakzen/hypr/windows.lua)
    property bool snapActive: false
    property string snapZone: "none"
    property rect snapRect: Qt.rect(0, 0, 0, 0)
    property bool snapAlt: false

    // mosaico automático (apagado = «Ordenar ventanas» desactivado, todas libres)
    property bool tiling: true
    function setTiling(on) {
        tiling = on;
        Quickshell.execDetached(["hyprctl", "eval", "blakzen.set_tiling(" + (on ? "true" : "false") + ")"]);
    }
    // lo escribe windows.lua (set_tiling); se sigue por si lo cambia otro proceso (Ajustes, el panel)
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/blakzen/tiling"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: ui.tiling = text().trim() !== "off"
    }
}
