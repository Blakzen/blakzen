pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Accesibilidad: lleva al resto del sistema lo que se elige en Ajustes › Accesibilidad (tamaño del
// texto, alto contraste, menos animaciones: GTK por gsettings y Hyprland por hypr.lua), y lleva la
// lupa (zoom de Hyprland alrededor del puntero) y el lector de pantalla (Orca).
//
// Atajos: Super + Alt + 8 lupa · Super + Alt + «+» / «−» acercar y alejar · Super + Alt + S lector
Singleton {
    id: a11y

    // la lupa no se guarda: cada sesión empieza sin aumento; sí se recuerda el último aumento usado
    property real zoom: 1
    readonly property bool zoomOn: zoom > 1.001
    readonly property real zoomLevel: Math.max(1.5, Prefs.data.zoomLevel || 2)
    readonly property bool reader: Prefs.data.screenReader

    signal notice(string icon, real value, string label)

    // la lupa la lleva el escritorio (sus avisos salen en su OSD); en otro proceso se le pide a él
    function setZoom(z) {
        z = Math.max(1, Math.min(6, Math.round(z * 4) / 4));
        zoom = z;
        if (!Proc.core) { Proc.call("a11y", "setZoom", [z]); return; }
        if (z > 1) Prefs.data.zoomLevel = z;
        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ cursor = { zoom_factor = " + z.toFixed(2) + " } })"]);
        notice("zoom", (z - 1) / 5, z > 1 ? "Lupa " + Math.round(z * 100) + " %" : "Lupa apagada");
    }
    function toggleZoom() { setZoom(zoomOn ? 1 : zoomLevel); }
    function zoomIn() { setZoom(zoomOn ? zoom + 0.5 : 1.5); }
    function zoomOut() { setZoom(zoom - 0.5); }

    function setReader(on) { Prefs.data.screenReader = on; }
    function toggleReader() { setReader(!reader); }

    // lo de GTK (y Firefox, que lo lee de GTK)
    function apply() {
        if (!Proc.core) return;
        const d = Prefs.data;
        const g = "gsettings set org.gnome.desktop.";
        Quickshell.execDetached(["sh", "-c",
            g + "interface text-scaling-factor " + Number(d.textScale || 1).toFixed(2) + " 2>/dev/null; " +
            g + "a11y.interface high-contrast " + (d.highContrast ? "true" : "false") + " 2>/dev/null; " +
            g + "interface enable-animations " + (d.reduceMotion ? "false" : "true") + " 2>/dev/null; " +
            g + "interface toolkit-accessibility " + (d.screenReader ? "true" : "false") + " 2>/dev/null; " +
            g + "a11y.applications screen-reader-enabled " + (d.screenReader ? "true" : "false") + " 2>/dev/null; true"]);
    }
    Timer { id: applyLater; interval: 150; onTriggered: a11y.apply() }
    // lo que se aplica al sistema y Orca solo desde el escritorio
    Connections {
        target: Proc.core ? Prefs.data : null
        function onTextScaleChanged() { applyLater.restart(); }
        function onHighContrastChanged() { applyLater.restart(); }
        function onReduceMotionChanged() { applyLater.restart(); Prefs.commit(); }
        // se mira Prefs.data y no a11y.reader: este aviso puede llegar antes de que se actualice
        function onScreenReaderChanged() {
            const on = Prefs.data.screenReader;
            applyLater.restart();
            orca.running = on;
            if (!on) Quickshell.execDetached(["sh", "-c", "pkill -u \"$(id -u)\" -x orca"]);
            a11y.notice("accessibility", on ? 1 : 0, on ? "Lector de pantalla activado" : "Lector de pantalla desactivado");
        }
    }

    // Orca; si se cae estando activado, se vuelve a lanzar. Si ya hay uno (la barra se ha reiniciado),
    // se adopta: no se corta la voz; solo se lanza otro cuando ese termine.
    Process {
        id: orca
        command: ["sh", "-c", "p=$(pgrep -u \"$(id -u)\" -x orca | head -1); if [ -n \"$p\" ]; then exec tail --pid=\"$p\" -f /dev/null; else exec orca; fi"]
        onExited: if (Prefs.data.screenReader) relaunch.restart()
    }
    Timer { id: relaunch; interval: 2000; onTriggered: if (Prefs.data.screenReader) orca.running = true }

    Component.onCompleted: {
        if (Proc.core) { apply(); orca.running = reader; }
        else zoomRead.running = true;
    }
    // en otro proceso: el aumento que tiene puesto Hyprland
    Process {
        id: zoomRead
        command: ["hyprctl", "getoption", "cursor:zoom_factor", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { const z = JSON.parse(text).float; if (z >= 1) a11y.zoom = z; } catch (e) {} } }
    }
}
