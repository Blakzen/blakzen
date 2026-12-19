//@ pragma IconTheme Blakzen

import Quickshell
import Quickshell.Io
import QtQuick

// La pantalla de bloqueo en su propio proceso (Proc, LockScreen), siempre abierto: lo arranca el
// escritorio (scripts/app.sh start bloqueo) y lo vigila bzn-escritorio. Si se cae con la sesión
// bloqueada, Hyprland la mantiene bloqueada (allow_session_lock_restore) y al volver se bloquea otra vez.
//   scripts/app.sh open bloqueo   (o qs -p …/bloqueo.qml ipc call lock lock): bloquear
ShellRoot {
    readonly property bool locked: LockScreen.locked
    Component.onCompleted: if (Quickshell.env("BLAKZEN_START") === "open") LockScreen.lock()
    IpcHandler {
        target: "app"
        function open(arg: string): void { LockScreen.lock() }
        function close(): void {}
        function ping(): bool { return true }
    }
    IpcHandler {
        target: "lock"
        function lock(): void { LockScreen.lock() }
        function locked(): bool { return LockScreen.locked }
    }
}
