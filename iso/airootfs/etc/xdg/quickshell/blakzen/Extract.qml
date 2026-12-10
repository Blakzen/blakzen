import Quickshell
import Quickshell.Io
import QtQuick

// Descomprimir (.zip, .7z, .rar, .tar...): lo hace bzn-extraer junto al archivo y al terminar
// abre lo que ha salido. La ventana solo aparece si tarda o si algo falla.
// qs -c blakzen ipc call archive open RUTA
Scope {
    id: root
    property var queue: []
    property string current: ""
    property int total: 0
    property int done: 0
    property string error: ""
    property bool shown: false
    property bool cancelled: false

    function open(path) {
        if (!path) return;
        if (current === "") start(path); else queue = queue.concat([path]);
    }
    function start(path) {
        current = path; total = 0; done = 0; error = "";
        job.command = ["bzn-extraer", "--run", path];
        job.running = true;
        showLater.restart();
    }
    function next() {
        current = "";
        if (queue.length) { const p = queue[0]; queue = queue.slice(1); start(p); }
        else shown = false;
    }
    function name(p) { return p.split("/").pop(); }

    Timer { id: showLater; interval: 500; onTriggered: if (root.current !== "") root.shown = true }

    Process {
        id: job
        property string result: ""
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("N ")) root.done = parseInt(line.slice(2)) || 0;
                else if (line.startsWith("TOTAL ")) root.total = parseInt(line.slice(6)) || 0;
                else if (line.startsWith("HECHO ")) job.result = line.slice(6);
                else if (line.startsWith("ERROR ")) root.error = line.slice(6);
            }
        }
        onExited: code => {
            if (root.cancelled) { root.cancelled = false; return; }
            if (code === 0 && job.result) {
                // una carpeta se abre; un archivo suelto se enseña en su carpeta
                Quickshell.execDetached(["sh", "-c", "if [ -d \"$1\" ]; then xdg-open \"$1\"; else nautilus --select \"$1\"; fi", "sh", job.result]);
                job.result = "";
                root.next();
            } else {
                if (root.error === "") root.error = "No se pudo descomprimir.";
                root.shown = true;      // queda abierta con el aviso hasta que se cierre
            }
        }
    }

    FloatingWindow {
        id: win
        title: "Descomprimir"
        visible: root.shown
        implicitWidth: 420
        implicitHeight: 190
        minimumSize: Qt.size(420, 190)
        maximumSize: Qt.size(420, 190)
        color: Theme.window
        onVisibleChanged: if (!visible && root.shown) close()

        function close() {
            if (job.running) { root.cancelled = true; job.signal(15); }   // bzn-extraer borra lo que llevaba
            root.shown = false;
            root.error = "";
            root.queue = [];
            root.current = "";
        }

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: win.close()

            Row {
                x: 24; y: 48
                spacing: 16
                Image {
                    source: Quickshell.iconPath("blakzen-archive")
                    width: 52; height: 52; sourceSize { width: 104; height: 104 }
                }
                Column {
                    width: 300
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        width: parent.width; elide: Text.ElideMiddle
                        text: root.name(root.current)
                        color: Theme.text
                        font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.DemiBold }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap
                        text: root.error !== "" ? root.error
                            : root.total > 0 ? "Descomprimiendo… " + Math.min(root.done, root.total) + " de " + root.total
                            : "Abriendo…"
                        color: root.error !== "" ? "#ff8a8a" : Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12) }
                    }
                    Rectangle {
                        visible: root.error === ""
                        width: parent.width; height: 6; radius: 3
                        color: Theme.line
                        Rectangle {
                            height: parent.height; radius: 3
                            width: parent.width * (root.total > 0 ? Math.min(1, root.done / root.total) : 0)
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: Theme.dur(120) } }
                        }
                    }
                }
            }

            Rectangle {
                anchors { right: parent.right; bottom: parent.bottom; margins: 18 }
                width: btnText.implicitWidth + 30; height: 34; radius: 10
                color: btnArea.containsMouse ? Theme.alpha(Theme.text, 0.14) : Theme.alpha(Theme.text, 0.07)
                Text { id: btnText; anchors.centerIn: parent; text: root.error !== "" ? "Cerrar" : "Cancelar"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
                MouseArea { id: btnArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.close() }
            }

            WinChrome {
                window: win
                maximizable: false
                onCloseRequested: win.close()
            }
        }
    }
}
