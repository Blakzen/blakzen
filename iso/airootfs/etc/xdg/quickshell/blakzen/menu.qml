//@ pragma IconTheme Blakzen

import Quickshell
import Quickshell.Io
import QtQuick

// El menú de inicio en su propio proceso (Proc), siempre abierto para que salga al momento: el buscador
// («Buscar o abrir», Launcher) y el menú junto a la barra con el estilo elegido en Ajustes (StartMenu).
// Lo arranca el escritorio (scripts/app.sh start menu) y lo vigila bzn-escritorio.
//   qs -p …/menu.qml ipc call launcher toggle | start | superKey | clipboard | emoji | search TEXTO | hide
ShellRoot {
    id: root
    Launcher { id: launcher }
    StartMenu { launcher: launcher }
    // «inicio»: el menú elegido; «clip» y «emoji», el buscador en ese modo; lo demás, el buscador
    function open(arg) {
        if (arg === "inicio") launcher.showStart();
        else launcher.show(["clip", "emoji"].includes(arg) ? arg : "apps");
    }
    Component.onCompleted: {
        if (Quickshell.env("BLAKZEN_START") === "open") open(Proc.arg);
        else Ui.launcherOpen = false;
    }
    // se cierra al bloquear la pantalla
    Connections { target: Lock; function onLockedChanged() { if (Lock.locked) Ui.launcherOpen = false; } }
    IpcHandler {
        target: "app"
        function open(arg: string): void { root.open(arg) }
        function close(): void { Ui.launcherOpen = false }
        function shown(): bool { return Ui.launcherOpen }
        function ping(): bool { return true }
    }
}
