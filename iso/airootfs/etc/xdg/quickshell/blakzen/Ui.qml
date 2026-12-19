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
    // avisos y calendario: el otro panel de la barra (botón de fecha y hora). Nunca los dos a la vez
    property bool agendaOpen: false
    property string agendaScreen: ""
    function toggleAgenda(screenName) {
        const s = screenName || Hyprland.focusedMonitor?.name || "";
        if (agendaOpen && agendaScreen === s) { agendaOpen = false; return; }
        panelOpen = false;
        agendaScreen = s;
        agendaOpen = true;
    }
    onPanelOpenChanged: if (panelOpen) agendaOpen = false
    // abrir el menú de Tailscale de la barra (desde la Tienda): en la pantalla con el foco, en cuanto
    // su botón se vea (recién instalado tarda un momento)
    property string tailscaleWanted: ""
    function tailscaleMenu() {
        Prefs.data.barTailscale = true;
        Tailscale.refresh();
        tailscaleWanted = Hyprland.focusedMonitor?.name || "";
    }
    property bool launcherOpen: false
    property bool monitorOpen: false
    property string monitorTab: "perf"        // perf | procs
    property string monitorSection: "cpu"     // cpu | gpu | mem | disk | net | bat | power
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
    property string settingsSection: "red"   // red | pantalla | sonido | apariencia | ventanas | teclado | fecha | acerca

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
    Process {
        running: true
        command: ["sh", "-c", "cat \"${XDG_CONFIG_HOME:-$HOME/.config}/blakzen/tiling\" 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "off") tiling = false }
    }
}
