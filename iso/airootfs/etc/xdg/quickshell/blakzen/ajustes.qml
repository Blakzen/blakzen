//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// Ajustes en su propio proceso (Proc): scripts/app.sh open ajustes [sección[/encuesta]]
ShellRoot {
    AppProc {
        title: "Ajustes"
        shown: Ui.settingsOpen
        onOpenRequested: arg => {
            const [section, extra] = (arg || "").split("/");
            if (section) Ui.settingsSection = section;
            if (extra === "encuesta") settings.surveyOpen = true;
            // apps/limpieza, apps/almacenamiento…: la pestaña de Apps y almacenamiento
            else if (section === "apps" && extra) settings.appsTab = extra;
            Ui.settingsOpen = true;
        }
        onCloseRequested: Ui.settingsOpen = false
        // con la ventana cerrada sigue lo que haya a medias: actualizar (pacman), una copia, la prueba de
        // rendimiento o el análisis en uso real, registrar una huella, desinstalar o limpiar (Espacio), una orden con contraseña o un cambio de pantalla sin confirmar
        // (se deshace solo si no se confirma)
        canQuit: !Updates.job && !Espacio.busy && !Backup.running && !Bench.busy && !Huellas.enrolling && !settings.busy && !settings.pending
    }
    Settings { id: settings }
}
