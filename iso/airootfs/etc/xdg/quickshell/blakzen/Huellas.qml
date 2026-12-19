pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// El lector de huellas: si lo hay y es compatible, qué dedos tiene registrados este usuario, y registrar
// o borrar huellas (fprintd). Lo usan Ajustes › Cuenta › Huellas, la pantalla de bloqueo y el agente de
// permisos (Auth.qml). El estado lo da bzn-huellas; los textos de fprintd se piden en inglés (LC_ALL=C)
// para entenderlos aquí y se dicen en español.
Singleton {
    id: hu

    property bool loaded: false
    property bool usb: false            // hay conectado un lector de una marca conocida
    property bool fprintd: false        // está instalado el servicio de huellas
    property string reader: ""          // nombre del lector, si fprintd lo reconoce
    property int stages: 5              // veces que hay que apoyar el dedo para registrarlo
    property bool swipe: false          // lector de deslizar el dedo (si no, de apoyarlo)
    readonly property string placeText: swipe ? "Desliza el dedo por el lector" : "Apoya el dedo en el lector"
    property var fingers: []            // dedos registrados: right-index-finger…
    property bool perms: false          // la huella vale para los permisos de administrador y sudo

    readonly property bool available: reader !== ""
    // hay algo que enseñar en Ajustes: un lector, aunque no funcione
    readonly property bool present: usb || available
    readonly property bool unlockReady: available && fingers.length > 0 && Prefs.data.fingerUnlock

    readonly property var fingerKeys: ["right-index-finger", "left-index-finger", "right-thumb", "left-thumb",
        "right-middle-finger", "left-middle-finger", "right-ring-finger", "left-ring-finger", "right-little-finger", "left-little-finger"]
    readonly property var fingerNames: ({
        "right-thumb": "Pulgar derecho", "right-index-finger": "Índice derecho", "right-middle-finger": "Corazón derecho",
        "right-ring-finger": "Anular derecho", "right-little-finger": "Meñique derecho",
        "left-thumb": "Pulgar izquierdo", "left-index-finger": "Índice izquierdo", "left-middle-finger": "Corazón izquierdo",
        "left-ring-finger": "Anular izquierdo", "left-little-finger": "Meñique izquierdo"
    })
    function fingerName(k) { return fingerNames[k] || k; }
    // el primer dedo sin registrar, para «Añadir huella»
    readonly property string nextFinger: fingerKeys.find(k => fingers.indexOf(k) < 0) || ""

    // lo que dice pam_fprintd (en inglés o en español, según el programa), dicho como lo decimos aquí
    function say(msg) {
        if (!msg) return "";
        if (/match|coincide/i.test(msg)) return "La huella no coincide. Prueba otra vez.";
        if (/timed out|tiempo/i.test(msg)) return "";
        if (/finger|dedo|swipe|desliz/i.test(msg)) return placeText;
        return msg;
    }
    function isFinger(msg) { return /finger|dedo|swipe|desliz|huella|match|coincide/i.test(msg || ""); }

    function refresh() { if (!state.running) state.running = true; }
    Process {
        id: state
        command: ["bzn-huellas", "estado"]
        stdout: StdioCollector {
            onStreamFinished: {
                let usb = false, fp = false, reader = "", stages = 5, perms = false, swipe = false;
                const f = [];
                for (const l of text.split("\n")) {
                    const p = l.split("|"), v = p.slice(1).join("|");
                    if (p[0] === "USB") usb = true;
                    else if (p[0] === "FPRINTD") fp = true;
                    else if (p[0] === "LECTOR") reader = v;
                    else if (p[0] === "ETAPAS") stages = parseInt(v) || 5;
                    else if (p[0] === "DEDO" && f.indexOf(v) < 0) f.push(v);
                    else if (p[0] === "PERMISOS") perms = true;
                    else if (p[0] === "DESLIZAR") swipe = true;
                }
                hu.usb = usb; hu.fprintd = fp; hu.reader = reader; hu.stages = stages; hu.perms = perms; hu.swipe = swipe;
                hu.fingers = hu.fingerKeys.filter(k => f.indexOf(k) >= 0);
                hu.loaded = true;
            }
        }
    }
    Component.onCompleted: refresh()

    // ── registrar una huella ──
    property string enrolling: ""       // dedo que se está registrando
    property int done: 0                // veces que ya ha leído bien el dedo
    property string hint: ""            // qué hacer ahora («Levanta el dedo y vuelve a apoyarlo»…)
    property string error: ""
    property bool ok: false             // acaba de terminar bien
    property bool waiting: false        // esperando a que el lector esté listo (o a la contraseña)

    // Por dónde apoyar el dedo en cada pasada, como en el Mac: las primeras en el centro de la yema y el
    // resto por los bordes. El driver fija cuántas pasadas son; así cubren más dedo y luego lo reconoce
    // aunque no se apoye siempre igual. En los lectores de deslizar no hay zonas.
    readonly property int centerStages: Math.ceil(stages * 0.4)
    function zoneFor(i) {
        if (swipe) return "";
        return i < centerStages ? "centro" : ["punta", "izquierda", "derecha"][(i - centerStages) % 3];
    }
    readonly property string zone: zoneFor(done)
    function zoneText(z) {
        return ({ centro: "Apoya el centro de la yema", punta: "Apoya la punta del dedo",
                  izquierda: "Apoya el borde izquierdo del dedo", derecha: "Apoya el borde derecho del dedo" })[z] || placeText;
    }

    function enroll(finger) {
        if (enroller.running || !finger) return;
        enrolling = finger; done = 0; error = ""; ok = false; waiting = true;
        hint = zoneText(zone);
        enroller.command = ["fprintd-enroll", "-f", finger];
        enroller.running = true;
    }
    function cancel() {
        if (enroller.running) { enroller.cancelled = true; enroller.signal(15); }
        else enrolling = "";
    }
    function result(r) {
        waiting = false;
        switch (r) {
        case "enroll-stage-passed": {
            const before = zone;
            done = Math.min(done + 1, stages - 1);
            if (swipe) hint = "Bien. Vuelve a deslizarlo";
            else if (zone === before) hint = "Bien. Levanta el dedo y vuelve a apoyarlo";
            else if (before === "centro") hint = "Ahora los bordes. " + zoneText(zone);
            else hint = "Bien. " + zoneText(zone);
            break;
        }
        case "enroll-completed": done = stages; ok = true; hint = ""; break;
        case "enroll-retry-scan": hint = swipe ? "No se ha leído bien. Vuelve a deslizarlo" : "No se ha leído bien. " + zoneText(zone); break;
        case "enroll-swipe-too-short": hint = "Desliza el dedo más despacio"; break;
        case "enroll-finger-not-centered": hint = "Pon el dedo en el centro del lector"; break;
        case "enroll-remove-and-retry": hint = "Levanta el dedo y vuelve a probar"; break;
        case "enroll-duplicate": error = "Esa huella ya está registrada"; break;
        case "enroll-data-full": error = "El lector no tiene sitio para más huellas"; break;
        case "enroll-disconnected": error = "Se ha desconectado el lector"; break;
        case "enroll-failed": error = "No se pudo registrar. Prueba otra vez"; break;
        default: if (/^enroll-/.test(r)) hint = swipe ? "Vuelve a deslizar el dedo" : zoneText(zone);
        }
    }
    Process {
        id: enroller
        property bool cancelled: false
        environment: ({ LC_ALL: "C" })
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/Enroll result:\s*(\S+)/);
                if (m) hu.result(m[1]);
                else if (/Enrolling .* finger/.test(line)) hu.waiting = false;
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (/PermissionDenied|Not Authorized/i.test(line)) hu.error = "Hace falta tu contraseña para registrar huellas";
                else if (/AlreadyInUse|busy/i.test(line)) hu.error = "El lector está ocupado. Prueba en un momento";
                else if (/NoSuchDevice|No devices/i.test(line)) hu.error = "No encuentro el lector";
                else if (/failed/i.test(line) && !hu.error) hu.error = "No se pudo registrar. Prueba otra vez";
            }
        }
        onExited: code => {
            if (cancelled) { hu.enrolling = ""; hu.error = ""; }
            else if (!hu.ok && !hu.error) hu.error = "No se pudo registrar. Prueba otra vez";
            cancelled = false; hu.waiting = false;
            hu.refresh();
        }
    }

    // ── borrar huellas ──
    property bool removing: false
    function remove(finger) {           // sin dedo: todas
        if (remover.running) return;
        remover.command = finger ? ["fprintd-delete", Quickshell.env("USER"), "-f", finger] : ["fprintd-delete", Quickshell.env("USER")];
        removing = true;
        remover.running = true;
    }
    Process {
        id: remover
        environment: ({ LC_ALL: "C" })
        onExited: { hu.removing = false; hu.refresh(); }
    }
}
