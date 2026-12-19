pragma Singleton

import Quickshell
import QtQuick

// Lleva a la pantalla de inicio el aspecto de este usuario: fondo, modo, acento, tamaño del texto,
// contraste y teclado. La pantalla de inicio corre como «greeter» y no puede leer la carpeta personal,
// así que al arrancar el shell y cada vez que cambia algo de eso, bzn-aspecto deja una copia legible por
// todos (solo de eso) en /var/lib/blakzen/aspecto/USUARIO, que greeter.qml lee.
Singleton {
    id: aspecto

    // shell.qml lo nombra para que exista desde el arranque
    readonly property bool ready: Theme.loaded

    function publish() {
        if (Theme.greeter || !Theme.loaded || !Proc.core) return;
        const d = Prefs.data, b = v => v ? "1" : "0";
        Quickshell.execDetached(["bzn-aspecto", Theme.mode, String(Theme.accentIndex), Fondos.resolve(d.wallpaper),
            String(d.textScale || 1), b(d.highContrast), b(d.reduceMotion), b(d.themeAuto && d.themeWhen !== "horario"), d.kbLayout || "es", d.kbVariant || ""]);
    }
    // varios cambios seguidos (arrastrar el acento, cargar ajustes.json) hacen una sola copia
    Timer { id: later; interval: 500; onTriggered: aspecto.publish() }

    Connections {
        target: Theme
        function onLoadedChanged() { later.restart() }
        function onModeChanged() { later.restart() }
        function onAccentIndexChanged() { later.restart() }
    }
    Connections {
        target: Prefs.data
        function onWallpaperChanged() { later.restart() }
        function onTextScaleChanged() { later.restart() }
        function onHighContrastChanged() { later.restart() }
        function onReduceMotionChanged() { later.restart() }
        function onThemeAutoChanged() { later.restart() }
        function onThemeWhenChanged() { later.restart() }
        function onKbLayoutChanged() { later.restart() }
        function onKbVariantChanged() { later.restart() }
    }
    Component.onCompleted: later.restart()
}
