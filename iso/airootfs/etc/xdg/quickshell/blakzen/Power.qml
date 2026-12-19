pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import QtQuick

// Energía: batería, perfiles de energía, inactividad (apagar la pantalla, bloquear, suspender)
// y bloqueo antes de dormir.
Singleton {
    id: power

    // ── batería ──
    readonly property var battery: UPower.devices.values.find(d => d.isLaptopBattery && d.isPresent) ?? null
    readonly property bool hasBattery: battery !== null
    readonly property bool unplugged: UPower.onBattery      // con batería, sin cargador
    readonly property int percent: battery ? Math.round(battery.percentage * 100) : 0
    readonly property bool charging: battery !== null && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.PendingCharge)
    readonly property bool full: battery !== null && battery.state === UPowerDeviceState.FullyCharged
    // icono: battery-0..4 según la carga, o battery-charging enchufado
    readonly property string icon: !battery ? "" : charging || full && !unplugged ? "battery-charging"
                                 : "battery-" + Math.min(4, Math.floor((percent + 12) / 25))

    function duration(secs) {
        if (!secs || secs <= 0) return "";
        const h = Math.floor(secs / 3600), m = Math.round((secs % 3600) / 60);
        return h > 0 ? h + " h " + (m > 0 ? m + " min" : "") : m + " min";
    }
    readonly property string status: {
        if (!battery) return "";
        if (full || percent >= 100 && !unplugged) return "Cargada";
        if (charging) { const t = duration(battery.timeToFull); return t ? "Cargando · llena en " + t : "Cargando"; }
        if (!unplugged) return "Enchufado, sin cargar";
        const t = duration(battery.timeToEmpty);
        return t ? "Quedan " + t : "Con batería";
    }

    // avisos de batería baja (al 15 % uno normal, al 5 % uno urgente); se rearman al enchufar
    property int warned: 100
    onPercentChanged: check()
    onUnpluggedChanged: { if (!unplugged) warned = 100; check(); }
    function check() {
        if (!Proc.core || !battery || !unplugged) return;
        if (percent <= 5 && warned > 5) {
            warned = 5;
            notify("critical", "Batería casi agotada", "Queda un " + percent + " %. Conecta el cargador o el equipo se suspenderá.");
        } else if (percent <= 15 && warned > 15) {
            warned = 15;
            notify("normal", "Batería baja", "Queda un " + percent + " %" + (battery.timeToEmpty > 0 ? " (" + duration(battery.timeToEmpty) + ")" : "") + ".");
        }
    }
    function notify(urgency, title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Energía", "-u", urgency, "-i", "battery-caution", title, body]);
    }

    // ── perfiles de energía (power-profiles-daemon) ──
    property bool profilesAvailable: false
    Process {
        running: true
        command: ["busctl", "status", "org.freedesktop.UPower.PowerProfiles"]
        onExited: code => power.profilesAvailable = code === 0
        stdout: StdioCollector {}
        stderr: StdioCollector {}
    }
    readonly property int profile: PowerProfiles.profile
    function setProfile(p) { PowerProfiles.profile = p; }

    // ── inactividad ──
    // minutos (0 = nunca); la suspensión depende de si va con batería o enchufado
    readonly property int screenOff: Prefs.data.screenOff
    readonly property int suspendAfter: unplugged ? Prefs.data.suspendBattery : Prefs.data.suspendAC
    readonly property bool lockOnIdle: Prefs.data.lockOnIdle

    function dpms(on) {
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.dpms({ action = \"" + (on ? "on" : "off") + "\" }))"]);
    }

    // los vigilantes de inactividad están en Idle.qml (tienen que vivir en el árbol del shell)

    // ── tapa y botón de encendido ──
    // El shell los atiende (Hyprland le pasa los eventos) en lugar de logind cuando la opción no es
    // la de logind: para eso toma un bloqueo «block» que dura lo que el shell.
    readonly property string lidAction: Prefs.data.lidAction          // suspend | lock | nothing
    readonly property string powerAction: Prefs.data.powerAction      // ask | suspend | poweroff
    // (los bloqueos «block», solo el escritorio, que es quien atiende la tapa y el botón)
    Process {
        running: Proc.core && power.lidAction !== "suspend"
        command: ["sh", "-c", "exec systemd-inhibit --what=handle-lid-switch --mode=block --who=Blakzen --why='Ajustes → Energía' tail --pid=$PPID -f /dev/null"]
    }
    Process {
        running: Proc.core
        command: ["sh", "-c", "exec systemd-inhibit --what=handle-power-key --mode=block --who=Blakzen --why='Menú de apagado' tail --pid=$PPID -f /dev/null"]
    }
    function lidClosed() {
        if (lidAction === "lock") { Lock.lock(); dpms(false); }
        // «suspend» lo hace logind; «nothing», nada
    }
    function powerKey() {
        if (powerAction === "suspend") suspend();
        else if (powerAction === "poweroff") poweroff();
        else Ui.powerMenuOpen = true;
    }

    // ── acciones ──
    function suspend() { Lock.lock(); Quickshell.execDetached(["systemctl", "suspend"]); }
    function poweroff() { Quickshell.execDetached(["systemctl", "poweroff"]); }
    // hibernar: guarda la sesión en el disco y apaga (solo si hay intercambio suficiente; ver bzn-install)
    function hibernate() { Lock.lock(); Quickshell.execDetached(["systemctl", "hibernate"]); }
    property bool canHibernate: false
    // estado de bzn-hibernar: si el intercambio es nuestro (Ajustes lo puede quitar) y cuánto ocupa
    property var hibernation: ({ can: "na", ours: false, size: 0, need: 0, free: 0 })
    function checkHibernate() { hibCheck.running = true; }
    Process {
        id: hibCheck
        running: true
        command: ["/usr/local/bin/bzn-hibernar", "estado"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { power.hibernation = JSON.parse(text); } catch (e) { return; }
                // «challenge»: se puede, con contraseña (logind la pide si hay otra sesión abierta)
                power.canHibernate = power.hibernation.can === "yes" || power.hibernation.can === "challenge";
            }
        }
    }
    function reboot() { Quickshell.execDetached(["systemctl", "reboot"]); }
    function logout() { Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.exit()"]); }

    // ── al volver de dormir ──
    // Bloquear antes de dormir (y con «loginctl lock-session») lo hace la propia pantalla de bloqueo
    // (LockScreen, en su proceso): así funciona aunque el escritorio esté caído. Aquí, solo encender la
    // pantalla al despertar.
    Process {
        running: Proc.core
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => { if (line.indexOf("Manager.PrepareForSleep (false") >= 0) power.dpms(true); }
        }
    }
}
