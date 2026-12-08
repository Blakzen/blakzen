pragma Singleton

import Quickshell
import Quickshell.Networking
import QtQuick

// Estado de la red (NetworkManager), compartido por la barra y el panel rápido.
Singleton {
    id: net

    readonly property var devices: Networking.devices.values
    // la radio que gestiona NetworkManager (puede haber otras sin gestionar)
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi && d.nmManaged)
        ?? devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wired: devices.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property bool wifiOn: Networking.wifiEnabled && Networking.wifiHardwareEnabled

    // redes wifi: la conectada primero, después por intensidad; sin nombre fuera, sin repetidos
    readonly property var networks: {
        if (!wifi || !wifiOn) return [];
        const seen = {};
        return wifi.networks.values
            .filter(n => n.name && !seen[n.name] && (seen[n.name] = true))
            .sort((a, b) => (b.connected - a.connected) || (b.signalStrength - a.signalStrength));
    }
    readonly property var active: networks.find(n => n.connected) ?? null

    // icono de la barra: cable, wifi por intensidad, o apagado
    readonly property string icon: wired ? "ethernet"
        : active ? "wifi-" + bars(active.signalStrength)
        : wifi && wifiOn ? "wifi-0"
        : wifi ? "wifi-off" : "ethernet"
    readonly property bool online: !!wired || !!active

    readonly property string summary: wired ? "Cable"
        : active ? active.name
        : !wifi ? "Sin conexión"
        : wifiOn ? "Sin conectar" : "Apagada"

    function bars(s) { return s >= 0.66 ? 3 : s >= 0.4 ? 2 : s > 0.15 ? 1 : 0; }
    function secured(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe; }
    function setWifi(on) { Networking.wifiEnabled = on; }

    // buscar redes solo mientras alguien las está mirando (panel rápido o Ajustes › Red)
    Binding { when: net.wifi !== null; target: net.wifi; property: "scannerEnabled"; value: Ui.panelOpen || Ui.settingsOpen && Ui.settingsSection === "red" }
}
