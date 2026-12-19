pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// La pantalla de bloqueo vista desde fuera: va en su propio proceso (bloqueo.qml, LockScreen), siempre
// abierto, para que la sesión siga bloqueada aunque falle el escritorio. Aquí: bloquear y saber si lo está.
Singleton {
    id: lk

    // lo escribe LockScreen («1» bloqueada, «0» no)
    readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/blakzen-bloqueo"
    property bool locked: false
    FileView {
        id: stateFile
        path: lk.statePath
        printErrors: false
        watchChanges: Proc.name !== "bloqueo"
        onFileChanged: reload()
        onLoaded: lk.locked = text().trim() === "1"
        onLoadFailed: lk.locked = false
    }
    readonly property bool here: Proc.name === "bloqueo"
    onLockedChanged: if (locked && Proc.core) { Ui.panelOpen = false; Ui.agendaOpen = false; Ui.powerMenuOpen = false; }

    // si el proceso del bloqueo no está (se ha caído), app.sh lo abre y bloquea al arrancar
    function lock() {
        if (here) LockScreen.lock();
        else Proc.app("open", "bloqueo");
    }

    // nombre visible del usuario (campo GECOS) o su login
    property string userName: Quickshell.env("USER") ?? ""
    Process {
        running: true
        command: ["sh", "-c", "getent passwd \"$USER\" | cut -d: -f5 | cut -d, -f1"]
        stdout: StdioCollector { onStreamFinished: if (text.trim()) lk.userName = text.trim() }
    }
}
