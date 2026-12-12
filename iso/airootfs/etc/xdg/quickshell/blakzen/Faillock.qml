import QtQuick
import Quickshell.Io

// Lo que se puede saber del bloqueo por intentos fallidos (pam_faillock) sin ser root: cuántos fallos
// se han visto aquí y, al llegar al límite, hasta cuándo dura el bloqueo. El registro de verdad
// (/run/faillock/USUARIO) solo lo lee su dueño; el límite y la duración sí son públicos
// (/etc/security/faillock.conf; por defecto, 3 fallos y 10 minutos).
// Lo usan el inicio de sesión y la pantalla de bloqueo. Mientras dura el bloqueo no se deja probar:
// cada intento fallido lo alargaría.
Item {
    id: fl
    property int deny: 3
    property int unlockTime: 600        // segundos; 0 = no se desbloquea sola
    property var fails: ({})            // usuario → fallos seguidos vistos aquí
    property var until: ({})            // usuario → ms en que acaba el bloqueo (0 = sin plazo)
    property var rough: ({})            // usuario → true si el plazo viene de PAM, en minutos enteros
    property real now: Date.now()

    Process {
        running: true
        command: ["sed", "-n", "s/^[[:space:]]*\\(deny\\|unlock_time\\)[[:space:]]*=[[:space:]]*\\([0-9][0-9]*\\).*/\\1 \\2/p", "/etc/security/faillock.conf"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const l of text.split("\n")) {
                    const [k, v] = l.split(" ");
                    if (k === "deny" && parseInt(v) > 0) fl.deny = parseInt(v);
                    else if (k === "unlock_time") fl.unlockTime = parseInt(v);
                }
            }
        }
    }
    Timer {
        interval: 1000; repeat: true
        running: Object.keys(fl.until).length > 0
        onTriggered: {
            fl.now = Date.now();
            // plazo cumplido: la cuenta vuelve a admitir intentos
            for (const u in fl.until) if (fl.until[u] > 0 && fl.until[u] <= fl.now) fl.clear(u);
        }
    }

    function put(prop, user, value) {
        const m = Object.assign({}, fl[prop]);
        if (value === undefined) delete m[user]; else m[user] = value;
        fl[prop] = m;
    }
    function clear(user) { put("fails", user); put("until", user); put("rough", user); }
    function locked(user) { return user in until; }
    // intentos que quedan antes del bloqueo
    function remaining(user) { return Math.max(0, deny - (fails[user] || 0)); }
    // un fallo más; devuelve true si con él la cuenta queda bloqueada
    function failed(user) {
        const n = (fails[user] || 0) + 1;
        put("fails", user, n);
        if (n < deny || locked(user)) return locked(user);
        now = Date.now();
        put("until", user, unlockTime > 0 ? now + unlockTime * 1000 : 0);
        return true;
    }
    // PAM avisa de una cuenta ya bloqueada («… (9 minutes left to unlock)», en el idioma del sistema)
    function pamMessage(user, msg) {
        const m = /(\d+)\s+minut/i.exec(msg);
        if (!m && !/lock|bloque/i.test(msg)) return false;
        // el plazo puede llegar en un segundo mensaje; el que se ha contado aquí al segundo no se pisa
        if (!locked(user) || rough[user] && m) {
            now = Date.now();
            put("until", user, m ? now + parseInt(m[1]) * 60000 : 0);
            put("rough", user, true);
        }
        return true;
    }
    // texto del aviso para un usuario bloqueado
    function text(user) {
        const t = until[user] || 0;
        if (!t) return "Demasiados intentos. La cuenta está bloqueada";
        const s = Math.max(0, Math.ceil((t - now) / 1000));
        if (rough[user]) return "Demasiados intentos. Podrás probar otra vez en unos " + Math.max(1, Math.ceil(s / 60)) + " min";
        return "Demasiados intentos. Podrás probar otra vez en " + Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
}
