//@ pragma IconTheme Blakzen

import Quickshell
import Quickshell.Io
import QtQuick

// Primeros pasos en su propio proceso (Proc): scripts/app.sh open primeros [página].
// Lo abre el escritorio en el primer inicio de sesión (shell.qml).
ShellRoot {
    AppProc {
        title: "Primeros pasos"
        shown: firstRun.open
        onOpenRequested: arg => {
            if (!firstRun.open) firstRun.page = Math.max(0, Math.min(firstRun.pages - 1, parseInt(arg) || 0));
            firstRun.open = true;
        }
        onCloseRequested: firstRun.open = false
        canQuit: firstRun.browserProgress < 0
    }
    FirstRun { id: firstRun }
    // qs -p …/primeros.qml ipc call firstrun go 2
    IpcHandler {
        target: "firstrun"
        function go(page: int): void { firstRun.page = Math.max(0, Math.min(firstRun.pages - 1, page)) }
    }
}
