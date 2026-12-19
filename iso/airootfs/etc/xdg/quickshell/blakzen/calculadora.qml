//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// La Calculadora en su propio proceso (Proc): scripts/app.sh open calculadora
ShellRoot {
    AppProc {
        title: "Calculadora"
        shown: Ui.calcOpen
        onOpenRequested: arg => Ui.calcOpen = true
        onCloseRequested: Ui.calcOpen = false
    }
    Calculator {}
}
