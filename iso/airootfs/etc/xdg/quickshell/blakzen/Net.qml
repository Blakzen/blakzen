pragma Singleton

import Quickshell
import Quickshell.Io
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
    // ── modo avión ──
    // La tecla de avión de los portátiles bloquea todas las radios en el kernel (rfkill), unas veces
    // por software (la mayoría, también este ASUS) y otras por el firmware. Es modo avión si la wifi
    // queda bloqueada y el Bluetooth también (o no hay); apagar solo la wifi desde el panel no lo es.
    // «rfkill event» avisa de cada cambio (el usuario de la sesión puede leer /dev/rfkill).
    property bool airplane: false
    signal airplaneToggled()          // por la tecla: wifi y Bluetooth cambian a la vez
    property var radios: ({})         // { wlan: [bloqueada…], bluetooth: […] }
    Process {
        id: rfEvents
        running: true
        command: ["rfkill", "event"]
        stdout: SplitParser { onRead: rfDebounce.restart() }
        onExited: rfRestart.start()   // si se cae, vuelve en un rato
    }
    Timer { id: rfRestart; interval: 5000; onTriggered: rfEvents.running = true }
    Timer { id: rfDebounce; interval: 250; onTriggered: rfRead.running = true }
    Process {
        id: rfRead
        command: ["env", "LC_ALL=C", "rfkill", "-rn", "-o", "TYPE,SOFT,HARD"]   // «blocked», sin traducir
        stdout: StdioCollector {
            onStreamFinished: {
                const r = {};
                for (const l of text.trim().split("\n")) {
                    const p = l.split(/\s+/);
                    if (p.length < 3) continue;
                    (r[p[0]] = r[p[0]] || []).push(p[1] === "blocked" || p[2] === "blocked");
                }
                const all = k => !!r[k] && r[k].length > 0 && r[k].every(b => b);
                const was = net.radios;
                const changed = k => JSON.stringify(r[k] || []) !== JSON.stringify(was[k] || []);
                const air = all("wlan") && (all("bluetooth") || !r.bluetooth);
                net.radios = r;
                if (air !== net.airplane) {
                    net.airplane = air;
                    if (changed("wlan") && (changed("bluetooth") || !r.bluetooth)) net.airplaneToggled();
                }
            }
        }
    }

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
        : airplane ? "airplane"
        : active ? "wifi-" + bars(active.signalStrength)
        : wifi && wifiOn ? "wifi-0"
        : wifi ? "wifi-off" : "ethernet"
    readonly property bool online: !!wired || !!active

    readonly property string summary: wired ? "Cable"
        : active ? active.name
        : airplane ? "Modo avión"
        : !wifi ? "Sin conexión"
        : wifiOn ? "Sin conectar" : "Apagada"

    function bars(s) { return s >= 0.66 ? 3 : s >= 0.4 ? 2 : s > 0.15 ? 1 : 0; }
    function secured(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe; }
    function setWifi(on) { Networking.wifiEnabled = on; }

    // ── VPN ──
    // El módulo de Quickshell no las ve: se leen con nmcli y se refrescan con cada aviso de «nmcli monitor».
    property var vpns: []                    // [{ name, uuid, type: "wireguard" | "vpn", active }]
    readonly property var vpnActive: vpns.find(v => v.active) ?? null
    property string vpnBusy: ""              // uuid de la que está conectándose o desconectándose
    property string vpnError: ""
    property string vpnNeedsLogin: ""        // uuid de una OpenVPN que pide usuario y contraseña

    function fields(line) {                  // nmcli -t separa con «:» y escapa los suyos como «\:»
        return line.replace(/\\:/g, "\u0001").split(":").map(f => f.replace(/\u0001/g, ":"));
    }
    Process {
        id: vpnList
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE,ACTIVE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: net.vpns = text.trim().split("\n").map(net.fields)
                .filter(f => f.length >= 4 && (f[2] === "wireguard" || f[2] === "vpn"))
                .map(f => ({ name: f[0], uuid: f[1], type: f[2], active: f[3] === "yes" }))
        }
    }
    function refreshVpns() { vpnRefresh.restart(); }
    Timer { id: vpnRefresh; interval: 250; onTriggered: vpnList.running = true }
    Process {
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: net.refreshVpns() }
    }
    Component.onCompleted: vpnList.running = true

    // conectar: los secretos (si los hay) van por stdin, nunca en la línea de órdenes
    Process {
        id: vpnCmd
        property string input: ""
        stdinEnabled: true
        onStarted: { write(input); stdinEnabled = false; input = ""; }
        stderr: StdioCollector { id: vpnErr }
        onExited: code => {
            const uuid = net.vpnBusy;
            net.vpnBusy = "";
            if (code !== 0) {
                const e = vpnErr.text;
                if (/secret|password|contraseñ/i.test(e)) { net.vpnNeedsLogin = uuid; net.vpnError = "Hace falta usuario y contraseña."; }
                else net.vpnError = /Timeout|tiempo/i.test(e) ? "El servidor no responde." : "No se pudo conectar.";
            }
            net.refreshVpns();
        }
    }
    function vpnRun(v, args, input) {
        if (vpnCmd.running) return;
        vpnError = ""; vpnBusy = v ? v.uuid : "";
        vpnCmd.input = input || "";
        vpnCmd.stdinEnabled = true;
        vpnCmd.command = ["nmcli"].concat(args);
        vpnCmd.running = true;
    }
    function vpnUp(v) { vpnRun(v, ["connection", "up", "uuid", v.uuid]); }
    function vpnDown(v) { vpnRun(v, ["connection", "down", "uuid", v.uuid]); }
    function vpnLogin(v, user, pass) {
        vpnNeedsLogin = ""; vpnError = ""; vpnBusy = v.uuid;
        // el usuario se guarda en la conexión; luego se conecta con la contraseña por stdin
        userSet.then = () => vpnRun(v, ["connection", "up", "uuid", v.uuid, "passwd-file", "/dev/stdin"],
                                    "vpn.secrets.password:" + pass + "\n");
        userSet.command = ["nmcli", "connection", "modify", "uuid", v.uuid, "+vpn.data", "username=" + user];
        userSet.running = true;
    }
    Process {
        id: userSet
        property var then: null
        onExited: { const f = then; then = null; net.vpnBusy = ""; if (f) f(); }
    }

    // borrar o importar cambian conexiones de todo el sistema: polkit pide la contraseña
    Process {
        id: vpnAdmin
        stderr: StdioCollector { id: adminErr }
        onExited: code => {
            if (code !== 0 && !/dismissed|Not authorized|no autorizado/i.test(adminErr.text))
                net.vpnError = "No se pudo " + (command[2] === "import" ? "importar el archivo." : "quitar la VPN.");
            net.refreshVpns();
        }
    }
    function vpnRemove(v) { vpnError = ""; vpnAdmin.command = ["nmcli", "connection", "delete", "uuid", v.uuid]; vpnAdmin.running = true; }
    function vpnImport(kind, path) { vpnError = ""; vpnAdmin.command = ["nmcli", "connection", "import", "type", kind, "file", path]; vpnAdmin.running = true; }

    // red wifi oculta: conexión del usuario (no pide contraseña de administrador)
    property string hiddenState: ""         // "" | "connecting" | "failed"
    signal hiddenConnected()
    Process {
        id: hiddenCmd
        property string input: ""
        stdinEnabled: true
        onStarted: { write(input); stdinEnabled = false; input = ""; }
        onExited: code => { net.hiddenState = code === 0 ? "" : "failed"; if (code === 0) net.hiddenConnected(); }
    }
    function connectHidden(ssid, pass) {
        if (hiddenCmd.running) return;
        hiddenState = "connecting";
        hiddenCmd.input = ssid + "\n" + pass + "\n";
        hiddenCmd.stdinEnabled = true;
        hiddenCmd.command = ["sh", Quickshell.shellDir + "/scripts/hidden-wifi.sh"];
        hiddenCmd.running = true;
    }

    // buscar redes solo mientras alguien las está mirando: panel rápido, Ajustes › Red o una lista
    // con «scan» (el paso de red del asistente de primer inicio)
    property int scanUsers: 0
    Binding { when: net.wifi !== null; target: net.wifi; property: "scannerEnabled"; value: Ui.panelOpen || Ui.settingsOpen && Ui.settingsSection === "red" || net.scanUsers > 0 }
}
