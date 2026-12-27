//@ pragma IconTheme Blakzen

import Quickshell
import Quickshell.Io
import QtQuick

ShellRoot {
    // la luz nocturna se enciende sola a su hora aunque no se abra ni Ajustes ni el panel
    readonly property bool nightLight: NightLight.active
    // el color de la pantalla (intensidad +10 % de serie) también desde el arranque
    readonly property bool colorShader: ScreenColor.neutral
    // y las copias se hacen solas con el disco conectado
    readonly property bool backups: Backup.configured
    // y la accesibilidad se aplica desde el arranque (lector de pantalla incluido)
    readonly property bool reader: A11y.reader
    // las actualizaciones buscan solas: el singleton tiene que existir desde el principio
    readonly property int updatesCount: Updates.count
    // y la pantalla de inicio recibe el aspecto elegido (fondo, modo, acento)
    readonly property bool aspecto: Aspecto.ready
    // el historial de batería se apunta desde el arranque, se abra o no Ajustes
    readonly property bool batteryLog: BatteryLog.loaded
    // y la barra de captura enseña la cuenta atrás de las grabaciones, también las del atajo
    readonly property bool capture: Capture.open
    // y se sabe si la sesión está bloqueada (la pantalla de bloqueo va en su proceso: bloqueo.qml, LockScreen)
    readonly property bool locked: Lock.locked
    // El vigilante (bzn-escritorio) vuelve a abrir el shell si se cierra o se cuelga. Normalmente es él
    // quien lo abre; si no (recién actualizado, o abierto a mano) se lanza aquí y vigila a este. Si ya
    // hay uno, el nuevo sale solo.
    Component.onCompleted: {
        Updates.readHistory();
        // la pantalla de bloqueo y el menú de inicio, cada uno en su proceso (si ya están, los deja)
        Proc.app("start", "bloqueo");
        Proc.app("start", "menu");
        Quickshell.execDetached(["sh", "-c", "command -v bzn-escritorio >/dev/null && exec bzn-escritorio"]);
        // la limpieza automática y el aviso de poco espacio: ya va activada en el paquete, pero tras una
        // actualización empezaría solo al volver a entrar
        Quickshell.execDetached(["systemctl", "--user", "start", "bzn-limpieza.timer"]);
    }
    Connections { target: A11y; function onNotice(icon, value, label) { osd.show(icon, value, label); } }
    Auth {}
    NotifPopups {}
    Conexiones {}
    Osd { id: osd }
    PowerMenu {}
    // qs -c blakzen ipc call firstrun open  (vuelve a enseñar la bienvenida del primer inicio)
    IpcHandler {
        target: "firstrun"
        function open(): void { Ui.openApp("primeros", "0") }
        function close(): void { Ui.closeApp("primeros") }
        function go(page: int): void { Ui.openApp("primeros", String(page)) }
    }
    // Primeros pasos (instalado) o la bienvenida (sistema en vivo), cada una en su proceso: la primera vez
    // que se entra en la cuenta (hasta que se termina o se pide no volver a verla) y una vez por arranque
    Timer {
        running: Quickshell.env("BLAKZEN_GREETER") !== "1"; interval: 1500
        onTriggered: firstSeen.running = true
    }
    Process {
        id: firstSeen
        command: ["sh", "-c", 'if [ -d /run/archiso ]; then m="$XDG_RUNTIME_DIR/blakzen-bienvenida"; [ -e "$m" ] && exit 0; touch "$m"; echo bienvenida; '
                            + 'else [ -e "${XDG_CONFIG_HOME:-$HOME/.config}/blakzen/bienvenida-hecha" ] || echo primeros; fi']
        stdout: StdioCollector { onStreamFinished: { const a = text.trim(); if (a) Ui.openApp(a, ""); } }
    }
    Idle {}
    // encuesta de hardware (Ajustes › Sistema): si se pidió, un recordatorio discreto cada 6 meses desde el
    // último envío (o desde la última vez que se recordó)
    Timer {
        interval: 3600000; repeat: true; running: Prefs.data.surveyRemind && Prefs.data.surveyLast > 0
        triggeredOnStart: true
        onTriggered: {
            const since = Math.max(Prefs.data.surveyLast, Prefs.data.surveyAsked);
            if (Date.now() - since < 182 * 86400000 || surveyAsk.running) return;
            Prefs.data.surveyAsked = Date.now();
            surveyAsk.running = true;
        }
    }
    Process {
        id: surveyAsk
        command: ["notify-send", "-a", "Ajustes", "-i", "blakzen-settings", "--action=abrir=Ver la encuesta",
                  "¿Enviar otra vez la encuesta de hardware?", "Han pasado 6 meses. Antes de enviarla puedes ver qué datos lleva."]
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "abrir") Ui.openApp("ajustes", "acerca/encuesta") }
    }
    // la energía vigila el bloqueo antes de dormir desde el arranque
    property var power: Power

    // ajustes.json lo escribe solo el escritorio: las apps en otro proceso le mandan aquí lo que cambian
    // (Prefs.send). merge '{"clave": valor…}' true|false (true: aplicarlo también a Hyprland)
    IpcHandler {
        target: "prefs"
        function merge(json: string, commit: bool): void { Prefs.merge(json, commit) }
    }
    // el menú de inicio va en su proceso (menu.qml): lo que llegue aquí (un hyprland.lua de antes) se le pasa
    IpcHandler {
        target: "launcher"
        function toggle(): void { Ui.launcherOpen = !Ui.launcherOpen }
        function start(): void { Ui.toggleStart() }
        function superKey(): void { Proc.send("menu", "launcher", "superKey") }
        function clipboard(): void { Proc.app("open", "menu", "clip") }
        function emoji(): void { Proc.app("open", "menu", "emoji") }
        function search(text: string): void { Proc.send("menu", "launcher", "search", [text]) }
    }
    // órdenes externas: qs -c blakzen ipc call panel toggle
    IpcHandler {
        target: "panel"
        function toggle(): void { Ui.togglePanel("") }
    }
    // el menú de Tailscale de la barra: qs -c blakzen ipc call tailscale menu
    IpcHandler {
        target: "tailscale"
        function menu(): void { Ui.tailscaleMenu() }
    }
    // avisos y calendario: van en el mismo panel (qs -c blakzen ipc call agenda toggle)
    IpcHandler {
        target: "agenda"
        function toggle(): void { Ui.togglePanel("") }
    }
    IpcHandler {
        target: "theme"
        function accent(index: int): void { Theme.accentIndex = Math.max(0, Math.min(Theme.accentsDark.length - 1, index)) }
        function mode(name: string): void { if (name === "light" || name === "dark") Theme.setMode(name); else if (name === "auto") Theme.setAuto() }
        function toggleMode(): void { Theme.setMode(Theme.light ? "dark" : "light") }
    }
    IpcHandler {
        target: "monitor"
        function toggle(): void { Ui.toggleApp("monitor", Ui.monitorTab + "/" + Ui.monitorSection) }
        function open(): void { Ui.monitorOpen = true }
        // qs -c blakzen ipc call monitor view procs ""  ·  monitor view perf mem
        function view(tab: string, section: string): void {
            if (tab) Ui.monitorTab = tab;
            if (section) Ui.monitorSection = section;
            Ui.monitorOpen = true;
        }
    }
    IpcHandler {
        target: "snap"
        function update(active: bool, zone: string, x: int, y: int, w: int, h: int, alt: bool): void {
            if (w > 0) Ui.snapRect = Qt.rect(x, y, w, h);
            Ui.snapZone = zone;
            Ui.snapAlt = alt;
            Ui.snapActive = active;
        }
    }
    // qs -c blakzen ipc call welcome open  (la bienvenida del USB)
    IpcHandler {
        target: "welcome"
        function open(): void { Ui.welcomeOpen = true }
        function close(): void { Ui.closeApp("bienvenida") }
    }
    IpcHandler {
        target: "installer"
        function open(): void { Ui.installerOpen = true }
        function close(): void { Ui.closeApp("instalador") }
    }
    IpcHandler {
        target: "calculator"
        function open(): void { Ui.calcOpen = true }
        function toggle(): void { Ui.toggleApp("calculadora") }
    }
    // qs -c blakzen ipc call archive open RUTA  (lo usa bzn-extraer)
    IpcHandler {
        target: "record"
        function toggle(): void { Recorder.toggle() }
        function screen(): void { Recorder.screen() }
        function stop(): void { Recorder.stop() }
    }
    // la barra de captura (captura o grabación; área, ventana o pantalla): qs -c blakzen ipc call capture open
    IpcHandler {
        target: "capture"
        function open(): void { Capture.show("") }
        // captura | grabar
        function show(kind: string): void { Capture.show(kind) }
        function close(): void { Capture.close() }
    }
    IpcHandler {
        target: "nightlight"
        function toggle(): void { NightLight.setEnabled(!NightLight.enabled) }
    }
    IpcHandler {
        target: "archive"
        function open(path: string): void { Ui.openApp("extraer", path) }
    }
    IpcHandler {
        target: "store"
        function open(): void { Ui.storeOpen = true }
    }
    IpcHandler {
        target: "settings"
        function open(): void { Ui.settingsOpen = true }
        // qs -c blakzen ipc call settings view pantalla
        function view(section: string): void { Ui.openApp("ajustes", section) }
    }
    // teclas especiales y eventos que manda Hyprland: volume-up, brightness-down, play, power, lid-close…
    IpcHandler {
        target: "keys"
        function press(key: string): void { osd.press(key) }
    }
    // qs -c blakzen ipc call lock lock  (Super + L)
    IpcHandler {
        target: "lock"
        function lock(): void { Lock.lock() }
        function suspend(): void { Power.suspend() }
        // el menú de apagado, centrado (lo pide el pie del menú de inicio, que va en otro proceso)
        function powerMenu(): void { Ui.powerMenuFromPanel = false; Ui.powerMenuOpen = true }
    }
    IpcHandler {
        target: "notifs"
        function toggleDnd(): void { Notifs.setDnd(!Notifs.dnd) }
        function clearApp(app: string): void { Notifs.clearApp(app) }
        function clear(): void { Notifs.clear() }
    }
    // Super + Alt + 8 / + / − / S
    IpcHandler {
        target: "a11y"
        function zoomToggle(): void { A11y.toggleZoom() }
        function setZoom(z: real): void { A11y.setZoom(z) }
        function zoomIn(): void { A11y.zoomIn() }
        function zoomOut(): void { A11y.zoomOut() }
        function reader(): void { A11y.toggleReader() }
    }
    // qs ipc call updates check | count
    IpcHandler {
        target: "updates"
        function check(): void { Updates.check() }
        function count(): int { return Updates.count }
    }
    IpcHandler {
        target: "bar"
        function toggleHidden(): void { Ui.barHidden = !Ui.barHidden }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property var modelData

            Wallpaper { screen: perScreen.modelData }
            Bar { id: bar; screen: perScreen.modelData }
            QuickPanel { screen: perScreen.modelData; bar: bar }
            ClickAway { screen: perScreen.modelData }
            SnapOverlay { screen: perScreen.modelData }
            FadeIn { screen: perScreen.modelData }
            Dim { screen: perScreen.modelData }
        }
    }
}
