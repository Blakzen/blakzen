//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// El instalador en su propio proceso (Proc): scripts/app.sh open instalador [idioma]
// (el idioma del sistema que se va a instalar, si se eligió antes en la bienvenida)
ShellRoot {
    AppProc {
        title: "Instalar Blakzen"
        shown: Ui.installerOpen
        onOpenRequested: arg => {
            if (Ui.installLangs.some(l => l.code === arg)) Ui.installLang = arg;
            Ui.installerOpen = true;
        }
        onCloseRequested: Ui.installerOpen = false
    }
    Installer {}
}
