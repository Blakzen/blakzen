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
            Ui.settingsOpen = true;
        }
        onCloseRequested: Ui.settingsOpen = false
        // con la ventana cerrada sigue lo que haya a medias: actualizar (pacman), una copia, la prueba de
        // rendimiento, registrar una huella, una orden con contraseña o un cambio de pantalla sin confirmar
        // (se deshace solo si no se confirma)
        canQuit: !Updates.job && !Backup.running && !Bench.running && !Huellas.enrolling && !settings.busy && !settings.pending
    }
    Settings { id: settings }
}
