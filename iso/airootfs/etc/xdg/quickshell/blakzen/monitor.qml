//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// El Monitor del sistema en su propio proceso (Proc): scripts/app.sh open monitor [pestaña/sección]
ShellRoot {
    AppProc {
        title: "Monitor del sistema"
        shown: Ui.monitorOpen
        onOpenRequested: arg => {
            const [tab, section] = (arg || "").split("/");
            if (tab) Ui.monitorTab = tab;
            if (section) Ui.monitorSection = section;
            Ui.monitorOpen = true;
        }
        onCloseRequested: Ui.monitorOpen = false
    }
    Monitor {}
}
