//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// La bienvenida del sistema en vivo en su propio proceso (Proc): scripts/app.sh open bienvenida.
// La abre el escritorio una vez por arranque (shell.qml).
ShellRoot {
    AppProc {
        title: ""
        shown: Ui.welcomeOpen
        onOpenRequested: arg => Ui.welcomeOpen = true
        onCloseRequested: Ui.welcomeOpen = false
    }
    Welcome {}
}
