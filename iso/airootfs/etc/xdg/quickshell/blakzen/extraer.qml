//@ pragma IconTheme Blakzen

import Quickshell
import QtQuick

// Descomprimir en su propio proceso (Proc): scripts/app.sh open extraer RUTA (lo usa bzn-extraer).
// Sigue abierto mientras quede algo por descomprimir o un aviso de error a la vista.
ShellRoot {
    AppProc {
        title: "Descomprimir"
        shown: extract.current !== "" || extract.shown || extract.queue.length > 0
        onOpenRequested: arg => extract.open(arg)
        onCloseRequested: if (!extract.current) extract.shown = false
    }
    Extract { id: extract }
}
