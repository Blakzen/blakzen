import Quickshell
import Quickshell.Io
import QtQuick

// Al conectar o quitar un aparato USB: un sonido (sube al conectar, baja al quitar) y, al conectarlo,
// un aviso con su nombre y «Ver en Ajustes», que abre Ajustes › Dispositivos.
// Los aparatos los vigila bzn-conexiones. Los discos ya los avisa bzn-usb (con «Abrir»): aquí solo suenan.
// Calla con «No molestar» o con el ajuste apagado (Ajustes › Notificaciones).
Scope {
    id: con

    readonly property bool on: Prefs.data.usbNotify && !Notifs.dnd
    readonly property var icons: ({
        huella: "auth-fingerprint-symbolic", camara: "camera-web", impresora: "printer", bluetooth: "bluetooth",
        entrada: "input-keyboard", sonido: "audio-card", almacenamiento: "drive-removable-media", otro: "drive-removable-media"
    })
    readonly property var bodies: ({
        huella: "Mira en Ajustes › Dispositivos si este lector es compatible."
    })

    // lo que llega casi a la vez (un concentrador con varias cosas, un dock) suena y se avisa una sola vez
    property var added: []
    property int removed: 0
    Timer {
        id: batch
        interval: 600
        onTriggered: con.flush()
    }

    function flush() {
        const add = added.filter(a => a.type !== "almacenamiento");
        if (added.length) addSound.running = true;
        else if (removed) removeSound.running = true;
        if (add.length === 1)
            notify(icons[add[0].type] || icons.otro, add[0].name + " conectado", bodies[add[0].type] || "");
        else if (add.length > 1)
            notify("drive-removable-media", "Se han conectado " + add.length + " aparatos", add.map(a => a.name).join(", "));
        added = []; removed = 0;
    }

    function notify(icon, title, body) {
        // «Ver en Ajustes» espera la respuesta: va por su cuenta para no bloquear el escritorio
        Quickshell.execDetached(["sh", "-c",
            '[ "$(notify-send -a Dispositivos -i "$1" -e -h boolean:suppress-sound:true --action=ver="Ver en Ajustes" "$2" "$3")" = ver ] '
            + '&& qs -c blakzen ipc call settings view dispositivos', "sh", icon, title, body]);
    }

    Process {
        id: watch
        running: true
        command: ["bzn-conexiones"]
        stdout: SplitParser {
            onRead: line => {
                const p = line.split("|");
                if (p.length < 3) return;
                if (p[1] === "huella") Huellas.refresh();      // Ajustes › Cuenta › Huellas al día
                if (!con.on) return;
                if (p[0] === "ADD") con.added = con.added.concat([{ type: p[1], name: p.slice(2).join("|") }]);
                else if (p[0] === "REMOVE") con.removed++;
                else return;
                batch.restart();
            }
        }
        // si se cae, vuelve a arrancar al rato
        onExited: restart.start()
    }
    Timer { id: restart; interval: 5000; onTriggered: watch.running = true }

    Process { id: addSound; command: ["pw-play", "--volume", "0.6", Quickshell.shellDir + "/sounds/conectar.wav"] }
    Process { id: removeSound; command: ["pw-play", "--volume", "0.6", Quickshell.shellDir + "/sounds/desconectar.wav"] }
}
