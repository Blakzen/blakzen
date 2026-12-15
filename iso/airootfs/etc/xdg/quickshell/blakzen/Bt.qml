pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import QtQuick

// Bluetooth (BlueZ): adaptador, dispositivos y búsqueda mientras se mira la lista.
Singleton {
    id: bt

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property var devices: adapter ? adapter.devices.values : []
    // conectados primero, después los emparejados y al final los que están cerca; dentro, por nombre
    // sin nombre propio BlueZ les pone la dirección (AA-BB-…): con muchos cerca (móviles, relojes)
    // llenaban la lista y empujaban fuera los que sí se pueden reconocer
    function named(d) { return !!d.deviceName && d.deviceName.replace(/[-:]/g, "").toUpperCase() !== d.address.replace(/:/g, "").toUpperCase(); }
    readonly property var sorted: devices.filter(d => d.paired || d.connected || named(d)).slice().sort((a, b) =>
        (b.connected - a.connected) || (b.paired - a.paired) || label(a).localeCompare(label(b)))
    readonly property var paired: sorted.filter(d => d.paired)
    readonly property var nearby: sorted.filter(d => !d.paired)
    // los que no dicen su nombre (cerca, sin emparejar): Ajustes los enseña aparte si se pide
    readonly property var unnamed: devices.filter(d => !d.paired && !d.connected && !named(d)).slice().sort((a, b) => a.address.localeCompare(b.address))
    readonly property var connected: devices.filter(d => d.connected)

    // la barra lo muestra solo encendido; con algo conectado, en el color del texto
    readonly property string icon: !on ? "" : connected.length ? "bluetooth-connected" : "bluetooth"
    readonly property string summary: !available ? "sin adaptador" : !on ? "apagado"
                                    : connected.length === 1 ? withBattery(connected[0])
                                    : connected.length > 1 ? connected.length + " conectados" + (isLow(lowestPercent) ? " · " + label(lowest) + " " + lowestPercent + " %" : "")
                                    : "encendido"

    function setOn(v) { if (adapter) adapter.enabled = v; }
    function label(d) { return !d.paired && !d.connected && !named(d) ? d.address : d.name || d.deviceName || d.address; }

    // ── batería de los dispositivos (la dan los que la saben: BLE y, con BlueZ experimental, auriculares) ──
    readonly property int lowAt: 20
    // carga en %, o -1 si el dispositivo no la da
    function battery(d) { return d && d.connected && d.batteryAvailable ? Math.round(d.battery * 100) : -1; }
    function batteryIcon(p) { return p < 0 ? "" : "battery-" + Math.min(4, Math.floor((p + 12) / 25)); }
    function isLow(p) { return p >= 0 && p <= lowAt; }
    // el conectado con menos carga (para la barra y el panel), o null
    readonly property var lowest: {
        let best = null;
        for (const d of connected) {
            const p = battery(d);
            if (p >= 0 && (best === null || p < battery(best))) best = d;
        }
        return best;
    }
    readonly property int lowestPercent: battery(lowest)
    // texto corto: «Auriculares · 80 %»
    function withBattery(d) { const p = battery(d); return label(d) + (p >= 0 ? " · " + p + " %" : ""); }

    // aviso de poca batería: una vez al 20 % y otra al 10 %, por dispositivo; se rearma al cargarlo
    property var warned: ({})
    readonly property string levels: connected.map(d => d.address + "=" + battery(d)).join(",")
    onLevelsChanged: checkBatteries()
    function checkBatteries() {
        const w = Object.assign({}, warned);
        for (const d of connected) {
            const p = battery(d);
            if (p < 0) continue;
            const last = w[d.address] ?? 100;
            if (p > lowAt + 5) { delete w[d.address]; continue; }
            if (!Prefs.data.btBatteryWarn) continue;
            if (p <= 10 && last > 10) {
                w[d.address] = 10;
                notifyLow("critical", label(d) + " casi sin batería", "Le queda un " + p + " %. Cárgalo pronto o se desconectará.");
            } else if (p <= lowAt && last > lowAt) {
                w[d.address] = lowAt;
                notifyLow("normal", label(d) + " con poca batería", "Le queda un " + p + " %.");
            }
        }
        warned = w;
    }
    function notifyLow(urgency, title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Bluetooth", "-u", urgency, "-i", "battery-caution", title, body]);
    }

    // tipo de dispositivo a partir del icono que da BlueZ
    function kind(d) {
        const i = d.icon || "";
        if (i.startsWith("audio-head")) return "headphones";
        if (i.startsWith("audio")) return "speaker";
        if (i === "input-mouse" || i === "input-tablet") return "mouse";
        if (i === "input-keyboard") return "keyboard";
        if (i === "input-gaming") return "gamepad";
        if (i === "phone") return "phone";
        if (i === "computer") return "laptop";
        return "bluetooth";
    }

    // buscar dispositivos solo con el panel rápido o Ajustes → Bluetooth abiertos
    readonly property bool wantScan: on && (Ui.panelOpen || Ui.settingsOpen && Ui.settingsSection === "bluetooth")
    onWantScanChanged: if (adapter) adapter.discovering = wantScan

    // Agente de emparejamiento: sin uno, BlueZ rechaza los emparejamientos que piden confirmación.
    // «NoInputNoOutput» acepta los normales (auriculares, ratones, móviles); un teclado que pida
    // teclear un código no se puede emparejar todavía.
    Process {
        running: bt.available
        command: ["sh", "-c", "{ echo 'agent NoInputNoOutput'; echo 'default-agent'; exec sleep infinity; } | bluetoothctl >/dev/null"]
    }

    // emparejar, confiar (para que se reconecte solo) y conectar
    function pair(d) {
        if (d.paired) { d.connect(); return; }
        d.trusted = true;
        d.pair();
    }
}
