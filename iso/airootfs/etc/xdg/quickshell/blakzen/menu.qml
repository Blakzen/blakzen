//@ pragma IconTheme Blakzen

import Quickshell
import Quickshell.Io
import QtQuick

// El menú de inicio («Buscar o abrir») en su propio proceso (Proc, Launcher), siempre abierto para que
// salga al momento: lo arranca el escritorio (scripts/app.sh start menu) y lo vigila bzn-escritorio.
//   qs -p …/menu.qml ipc call launcher toggle | clipboard | emoji | search TEXTO | hide
ShellRoot {
    Launcher { id: launcher }
    Component.onCompleted: {
        if (Quickshell.env("BLAKZEN_START") === "open") launcher.show(["clip", "emoji"].includes(Proc.arg) ? Proc.arg : "apps");
        else Ui.launcherOpen = false;
    }
    // se cierra al bloquear la pantalla
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) Ui.launcherOpen = false; } }
    IpcHandler {
        target: "app"
        function open(arg: string): void { launcher.show(["clip", "emoji"].includes(arg) ? arg : "apps") }
        function close(): void { Ui.launcherOpen = false }
        function shown(): bool { return Ui.launcherOpen }
        function ping(): bool { return true }
    }
}
