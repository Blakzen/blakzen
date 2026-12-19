//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// La Tienda en su propio proceso (Proc): scripts/app.sh open tienda
ShellRoot {
    AppProc {
        title: "Tienda"
        shown: Ui.storeOpen
        onOpenRequested: arg => Ui.storeOpen = true
        onCloseRequested: Ui.storeOpen = false
        // lo que esté instalando o quitando termina aunque se cierre la ventana
        canQuit: store.current === null && store.queue.length === 0
    }
    Store { id: store }
}
