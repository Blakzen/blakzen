import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick

// Lo común de una app de Blakzen en su propio proceso (tienda.qml, ajustes.qml…): se abre al arrancar,
// atiende «app open» (traerla delante, con lo que se pida) y «app close», y el proceso termina cuando
// se cierra su ventana. Lo lanza scripts/app.sh.
Scope {
    id: app

    // título de la ventana (para traerla delante)
    required property string title
    // si la ventana está abierta: el proceso sale cuando pasa a false
    required property bool shown
    // abrirla y cerrarla (cada app tiene su propiedad en Ui)
    signal openRequested(string arg)
    signal closeRequested()
    // se puede terminar ya: con la ventana cerrada, el proceso sigue mientras haya algo a medias (una
    // instalación, una copia, un cambio de pantalla por confirmar) y sale al acabar
    property bool canQuit: true
    onCanQuitChanged: if (canQuit && !shown && started) quitLater.restart()

    property bool started: false
    Component.onCompleted: {
        // «start» la deja cargada sin enseñarla (las que esperan a que se las llame)
        if (Quickshell.env("BLAKZEN_START") !== "ping") app.openRequested(Proc.arg);
        started = true;
    }
    onShownChanged: if (!shown && started) quitLater.restart()
    // un momento, por si se vuelve a abrir enseguida (abrir otra sección desde fuera, por ejemplo)
    Timer { id: quitLater; interval: 400; onTriggered: if (!app.shown && app.canQuit) Qt.quit() }

    function raise() {
        const t = ToplevelManager.toplevels.values.find(w => w.appId === "org.quickshell" && w.title === app.title);
        if (t) t.activate();
    }

    IpcHandler {
        target: "app"
        function open(arg: string): void { quitLater.stop(); app.openRequested(arg); raiseLater.restart(); }
        function close(): void { app.closeRequested(); }
        function ping(): bool { return true; }
        function shown(): bool { return app.shown; }
    }
    Timer { id: raiseLater; interval: 60; onTriggered: app.raise() }
}
