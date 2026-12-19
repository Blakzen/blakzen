pragma Singleton

import Quickshell
import QtQuick

// En qué proceso estamos. El escritorio (shell.qml: fondo, barra, paneles, avisos…) es el principal;
// la pantalla de bloqueo, el menú de inicio y cada app (Ajustes, Tienda, Monitor…) van en procesos
// aparte (scripts/app.sh), para que si uno falla no se lleve a los demás.
//
// Los singletons que actúan por su cuenta (temporizadores, servidores, procesos que cambian el sistema)
// solo lo hacen en el escritorio: en los demás procesos se leen y las órdenes se le mandan por ipc.
// ajustes.json lo escribe solo el escritorio (Prefs).
Singleton {
    id: proc

    // escritorio · bloqueo · menu · tienda · ajustes · monitor · calculadora · instalador · bienvenida · extraer
    readonly property string name: Quickshell.env("BLAKZEN_PROC") || "escritorio"
    readonly property bool core: name === "escritorio"
    // lo que se pidió al abrirlo (la sección de Ajustes, la pestaña del Monitor, el archivo que descomprimir)
    readonly property string arg: Quickshell.env("BLAKZEN_ARG") || ""

    readonly property string dir: Quickshell.shellDir
    readonly property string appScript: dir + "/scripts/app.sh"

    // una orden al escritorio: Proc.call("theme", "mode", ["dark"])
    function call(target, fn, args) {
        Quickshell.execDetached(["qs", "-c", "blakzen", "ipc", "call", target, fn].concat((args || []).map(String)));
    }
    // abrir o cerrar una app (o el menú, o el bloqueo) en su proceso: Proc.app("open", "ajustes", "red")
    function app(op, name, arg) {
        Quickshell.execDetached([appScript, op, name].concat(arg ? [String(arg)] : []));
    }
    // una orden a otro proceso: Proc.send("bloqueo", "lock", "lock", [])
    function send(name, target, fn, args) {
        Quickshell.execDetached(["qs", "-p", dir + "/" + name + ".qml", "ipc", "call", target, fn].concat((args || []).map(String)));
    }
}
