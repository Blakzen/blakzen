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
    property bool launcherOpen: false
    property bool monitorOpen: false
    property string monitorTab: "perf"        // perf | procs
    property string monitorSection: "cpu"     // cpu | mem | disk | net | bat
    property bool installerOpen: false
    property bool settingsOpen: false
    property bool storeOpen: false
    property bool calcOpen: false
    property bool welcomeOpen: false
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
