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
    readonly property var sorted: devices.filter(d => d.name || d.paired).slice().sort((a, b) =>
        (b.connected - a.connected) || (b.paired - a.paired) || label(a).localeCompare(label(b)))
    readonly property var paired: sorted.filter(d => d.paired)
    readonly property var nearby: sorted.filter(d => !d.paired)
    readonly property var connected: devices.filter(d => d.connected)

    // la barra lo muestra solo encendido; con algo conectado, en el color del texto
    readonly property string icon: !on ? "" : connected.length ? "bluetooth-connected" : "bluetooth"
    readonly property string summary: !available ? "sin adaptador" : !on ? "apagado"
                                    : connected.length === 1 ? label(connected[0])
                                    : connected.length > 1 ? connected.length + " conectados" : "encendido"

    function setOn(v) { if (adapter) adapter.enabled = v; }
    function label(d) { return d.name || d.deviceName || d.address; }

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
