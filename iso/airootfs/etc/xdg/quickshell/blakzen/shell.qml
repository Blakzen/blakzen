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
    // y la pantalla de bloqueo vuelve si el shell se reabre con la sesión bloqueada (Lock.qml)
    readonly property bool locked: Lock.locked
    // El vigilante (bzn-escritorio) vuelve a abrir el shell si se cierra o se cuelga. Normalmente es él
    // quien lo abre; si no (recién actualizado, o abierto a mano) se lanza aquí y vigila a este. Si ya
    // hay uno, el nuevo sale solo.
    Component.onCompleted: {
        Updates.readHistory();
        Quickshell.execDetached(["sh", "-c", "command -v bzn-escritorio >/dev/null && exec bzn-escritorio"]);
    }
    Connections { target: A11y; function onNotice(icon, value, label) { osd.show(icon, value, label); } }
    Launcher { id: launcher }
    Monitor {}
    Installer {}
    Settings {}
    Store {}
    Calculator {}
    Extract { id: extract }
    Auth {}
    NotifPopups {}
    Conexiones {}
    Osd { id: osd }
    PowerMenu {}
    Welcome {}
    FirstRun { id: firstRun }
    // qs -c blakzen ipc call firstrun open  (vuelve a enseñar la bienvenida del primer inicio)
    IpcHandler {
        target: "firstrun"
        function open(): void { firstRun.page = 0; firstRun.open = true }
        function close(): void { firstRun.open = false }
        function go(page: int): void { firstRun.page = Math.max(0, Math.min(firstRun.pages - 1, page)) }
    }
    Idle {}
    // la energía vigila el bloqueo antes de dormir desde el arranque
    property var power: Power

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
    // avisos y calendario: qs -c blakzen ipc call agenda toggle
    IpcHandler {
        target: "agenda"
        function toggle(): void { Ui.toggleAgenda("") }
    }
    IpcHandler {
        target: "theme"
        function accent(index: int): void { Theme.accentIndex = Math.max(0, Math.min(Theme.accentsDark.length - 1, index)) }
        function mode(name: string): void { if (name === "light" || name === "dark") Theme.setMode(name); else if (name === "auto") Theme.setAuto() }
        function toggleMode(): void { Theme.setMode(Theme.light ? "dark" : "light") }
    }
    IpcHandler {
        target: "monitor"
        function toggle(): void { Ui.monitorOpen = !Ui.monitorOpen }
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
        function close(): void { Ui.welcomeOpen = false }
    }
    IpcHandler {
        target: "installer"
        function open(): void { Ui.installerOpen = true }
        function close(): void { Ui.installerOpen = false }
    }
    IpcHandler {
        target: "calculator"
        function open(): void { Ui.calcOpen = true }
        function toggle(): void { Ui.calcOpen = !Ui.calcOpen }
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
        function close(): void { Capture.close() }
    }
    IpcHandler {
        target: "nightlight"
        function toggle(): void { NightLight.setEnabled(!NightLight.enabled) }
    }
    IpcHandler {
        target: "archive"
        function open(path: string): void { extract.open(path) }
    }
    IpcHandler {
        target: "store"
        function open(): void { Ui.storeOpen = true }
    }
    IpcHandler {
        target: "settings"
        function open(): void { Ui.settingsOpen = true }
        // qs -c blakzen ipc call settings view pantalla
        function view(section: string): void { if (section) Ui.settingsSection = section; Ui.settingsOpen = true }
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
    }
    IpcHandler {
        target: "notifs"
        function toggleDnd(): void { Notifs.setDnd(!Notifs.dnd) }
        function clear(): void { Notifs.clear() }
    }
    // Super + Alt + 8 / + / − / S
    IpcHandler {
        target: "a11y"
        function zoomToggle(): void { A11y.toggleZoom() }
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
            Agenda { screen: perScreen.modelData; bar: bar }
            SnapOverlay { screen: perScreen.modelData }
            FadeIn { screen: perScreen.modelData }
            Dim { screen: perScreen.modelData }
        }
    }
}
