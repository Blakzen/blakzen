import Quickshell
import Quickshell.Io
import QtQuick

// Paso del asistente del primer inicio (FirstRun.qml): busca actualizaciones y mira si el equipo
// necesita algún controlador aparte (orbe-dispositivos). Todo se puede dejar para luego: está en
// Ajustes → Actualizaciones y Ajustes → Dispositivos.
Column {
    id: step
    property bool active: false
    spacing: 26

    property var drivers: []           // [{ key, name, why }] los que faltan
    property bool looked: false
    property string installing: ""
    property var done: []              // claves instaladas aquí
    property string message: ""

    onActiveChanged: if (active && !looked) {
        looked = true;
        if (Net.online && Updates.state !== "checking") Updates.check();
        devs.running = true;
    }
    Process {
        id: devs
        command: ["orbe-dispositivos", "lista"]
        stdout: StdioCollector {
            onStreamFinished: step.drivers = text.split("\n").filter(l => l.startsWith("EXTRA|")).map(l => {
                const p = l.split("|");
                return { key: p[1], name: p[2], why: p[4], installed: p[5] === "1" };
            }).filter(d => !d.installed)
        }
    }
    Process {
        id: inst
        onExited: code => {
            if (code === 0) { step.done = step.done.concat([step.installing]); step.message = "Instalado. Se usará al reiniciar."; }
            else step.message = code === 126 ? "No se autorizó." : "No se pudo instalar. Prueba luego en Ajustes → Dispositivos.";
            step.installing = "";
        }
    }
    function install(key) {
        if (installing) return;
        installing = key; message = "";
        Ui.authHint = "Para instalar el controlador.";
        inst.command = ["pkexec", "/usr/local/bin/orbe-dispositivos", "instalar", key];
        inst.running = true;
    }

    component Row2: Rectangle {
        id: r
        property string title
        property string text
        property string button: ""
        property bool busy: false
        signal clicked()
        width: 640; height: Math.max(72, col.implicitHeight + 28); radius: 16
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        color: Theme.alpha(Theme.text, 0.05)
        border { width: 1; color: Theme.border }
        Column {
            id: col
            anchors { left: parent.left; leftMargin: 20; right: btn.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 4
            Text { width: parent.width; wrapMode: Text.WordWrap; text: r.title; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(15); weight: Font.DemiBold } }
            Text { width: parent.width; wrapMode: Text.WordWrap; visible: text !== ""; text: r.text; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) } }
        }
        Rectangle {
            id: btn
            visible: r.button !== ""
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            width: Math.max(110, bt.implicitWidth + 30); height: 38; radius: 11
            color: Theme.accent
            opacity: r.busy ? 0.6 : 1
            Text { id: bt; anchors.centerIn: parent; text: r.button; color: Theme.onAccent; font { family: Theme.ui; pixelSize: Theme.px(13); weight: Font.DemiBold } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (!r.busy) r.clicked() }
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Actualizaciones y controladores"; color: Theme.text; font { family: Theme.ui; pixelSize: Theme.px(28); weight: Font.DemiBold } }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Puedes dejarlo para luego: está en Ajustes → Actualizaciones y Ajustes → Dispositivos."; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(15) } }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 12
        Row2 {
            title: Updates.job === "reboot" ? "Descargando actualizaciones…"
                 : Updates.pending ? "Se instalarán al reiniciar"
                 : Updates.state === "checking" ? "Buscando actualizaciones…"
                 : Updates.state === "ready" ? (Updates.count === 1 ? "Hay 1 actualización" : "Hay " + Updates.count + " actualizaciones")
                 : Updates.state === "none" ? "El sistema está al día"
                 : Updates.state === "net" || !Net.online ? "Sin conexión: se buscarán más tarde"
                 : "Actualizaciones"
            text: Updates.job ? Updates.line
                : Updates.pending ? "Al reiniciar se instalan antes de entrar. Hazlo cuando acabes."
                : Updates.system.length ? "Se descargan ahora y se instalan al reiniciar, sin nada abierto."
                : Updates.apps.length ? "Solo apps: se actualizan sin reiniciar."
                : ""
            button: Updates.job || Updates.pending ? "" : Updates.system.length ? "Preparar" : Updates.apps.length ? "Actualizar apps" : ""
            busy: Updates.job !== ""
            onClicked: Updates.system.length ? Updates.prepareReboot() : Updates.updateApps()
        }
        Repeater {
            model: step.drivers
            Row2 {
                required property var modelData
                readonly property bool isDone: step.done.indexOf(modelData.key) >= 0
                title: modelData.name + (isDone ? "  ·  instalado" : "")
                text: step.installing === modelData.key ? "Instalando…" : modelData.why
                button: isDone ? "" : step.installing === modelData.key ? "Instalando…" : "Instalar"
                busy: step.installing !== ""
                onClicked: step.install(modelData.key)
            }
        }
        Row2 {
            visible: step.looked && !devs.running && step.drivers.length === 0
            title: "No hace falta ningún controlador"
            text: "Todo lo que tiene este equipo funciona con lo que trae Orbe."
        }
        Text {
            visible: step.message !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            text: step.message; color: Theme.dim; font { family: Theme.ui; pixelSize: Theme.px(13) }
        }
    }
}
