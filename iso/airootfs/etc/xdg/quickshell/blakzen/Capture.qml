pragma Singleton

import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick

// Herramienta de captura: una barra flotante abajo, encima de la barra del escritorio, para elegir entre
// «Captura» y «Grabar» y entre «Área», «Ventana» y «Pantalla». Recuerda lo último elegido (Prefs).
// Teclado: ← → cambian lo de la zona con foco, ↑ ↓ cambian entre captura y grabar, Tab salta de zona,
// Intro actúa y Esc cierra. Se oculta antes de que slurp o grim actúen, para no salir en la imagen.
// También enseña la cuenta atrás de las grabaciones (Recorder), vengan de aquí o del atajo.
Singleton {
    id: cap

    property bool open: false
    property bool grabar: false
    property string modo: "area"
    property bool sonido: false
    readonly property var modos: [
        { key: "area", name: "Área", icon: "area" },
        { key: "ventana", name: "Ventana", icon: "window" },
        { key: "pantalla", name: "Pantalla", icon: "display" }
    ]
    // zonas por las que salta Tab; el contorno de foco solo se ve tras usar el teclado
    readonly property var stops: grabar ? ["tipo", "modo", "sonido", "accion", "cerrar"] : ["tipo", "modo", "accion", "cerrar"]
    property string focusStop: "modo"
    property bool kbd: false
    // la pantalla con el foco al abrir
    property var scr: null

    // tipo: "captura", "grabar" o "" (lo último elegido)
    function show(tipo) {
        const c = Prefs.data.capture || {};
        grabar = tipo ? tipo === "grabar" : !!c.grabar;
        modo = modos.some(m => m.key === c.modo) ? c.modo : "area";
        sonido = !!c.sonido;
        focusStop = "modo";
        kbd = false;
        scr = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        Ui.panelOpen = false; Ui.launcherOpen = false;
        open = true;
    }
    function save() { Prefs.data.capture = { grabar: grabar, modo: modo, sonido: sonido }; }
    function close() { save(); open = false; }
    function act() {
        if (grabar && Recorder.recording) { close(); Recorder.stop(); return; }
        if (grabar && Recorder.busy) return;
        close();
        later.restart();
    }
    // un momento para que la barra desaparezca de la pantalla antes de elegir o capturar
    Timer { id: later; interval: 180; onTriggered: cap.run() }
    function run() {
        if (grabar) {
            if (modo === "pantalla") Recorder.screen();
            else if (modo === "ventana") Recorder.window();
            else Recorder.area();
        } else if (modo === "ventana") Recorder.choose(true, g => Quickshell.execDetached(["bzn-captura", "area", g]));
        else Quickshell.execDetached(["bzn-captura", modo]);
    }
    function moveMode(d) { const i = modos.findIndex(m => m.key === modo); modo = modos[(i + d + modos.length) % modos.length].key; }
    function moveStop(d) {
        const i = stops.indexOf(focusStop);
        focusStop = stops[((i < 0 ? 0 : i) + d + stops.length) % stops.length];
    }
    onGrabarChanged: if (stops.indexOf(focusStop) < 0) focusStop = "modo"

    // trozo de una zona: lo elegido va con fondo teñido de acento, sin contorno
    component Seg: Rectangle {
        id: seg
        property string icon
        property string label
        property bool on
        signal picked()
        implicitWidth: segRow.implicitWidth + 24
        implicitHeight: Math.round(36 * Theme.textScale)
        radius: 10
        color: on ? Theme.alpha(Theme.accent, 0.13) : segArea.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
        Row {
            id: segRow
            anchors.centerIn: parent
            spacing: 8
            AccessIcon { anchors.verticalCenter: parent.verticalCenter; name: seg.icon; size: 18; color: seg.on ? Theme.accent : Theme.dim }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: seg.label
                color: seg.on ? Theme.text : Theme.dim
                font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: seg.on ? Font.DemiBold : Font.Medium }
            }
        }
        MouseArea {
            id: segArea
            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: seg.picked()
        }
        Accessible.role: Accessible.RadioButton
        Accessible.name: label
        Accessible.checked: on
    }
    // contorno de foco de teclado alrededor de una zona
    component Ring: Rectangle {
        property bool shown
        anchors { fill: parent; margins: -3 }
        radius: 14
        color: "transparent"
        border { width: 2; color: Theme.accent }
        visible: shown && cap.kbd
    }
    component Sep: Rectangle {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 1; height: Math.round(24 * Theme.textScale)
        color: Theme.line
    }

    // ── la barra ─────────────────────────────────────────────
    PanelWindow {
        id: win
        screen: cap.scr
        visible: cap.open
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "blakzen-captura"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        onVisibleChanged: if (visible) keys.forceActiveFocus()

        // un clic fuera de la barra la cierra
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: cap.close() }

        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                const k = e.key, f = cap.focusStop;
                if (k === Qt.Key_Escape) cap.close();
                else if (k === Qt.Key_Tab || k === Qt.Key_Backtab) { cap.kbd = true; cap.moveStop(k === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier) ? -1 : 1); }
                else if (k === Qt.Key_Up || k === Qt.Key_Down) { cap.kbd = true; cap.grabar = !cap.grabar; }
                else if (k === Qt.Key_Left || k === Qt.Key_Right) {
                    cap.kbd = true;
                    const d = k === Qt.Key_Left ? -1 : 1;
                    if (f === "tipo") cap.grabar = !cap.grabar;
                    else if (f === "modo") cap.moveMode(d);
                    else if (f === "sonido") cap.sonido = !cap.sonido;
                    else cap.moveStop(d);
                }
                else if (k === Qt.Key_Space && f === "sonido") cap.sonido = !cap.sonido;
                else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                    if (e.isAutoRepeat) return;
                    if (f === "cerrar") cap.close(); else cap.act();
                }
                else return;
                e.accepted = true;
            }
        }

        Rectangle {
            id: card
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.barHeight + Theme.gap * 2 }
            width: row.implicitWidth + 16
            height: row.implicitHeight + 16
            radius: 16
            color: Theme.window        // opaca, como las demás superficies flotantes
            border { width: 1; color: Theme.border }
            // sombra corta
            Rectangle {
                z: -1
                anchors { fill: parent; margins: -1; topMargin: 6; bottomMargin: -8 }
                radius: parent.radius + 2
                color: Qt.rgba(0, 0, 0, Theme.light ? 0.12 : 0.35)
            }
            MouseArea { anchors.fill: parent }      // un clic entre los botones no la cierra

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 8

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: tipos.implicitWidth; implicitHeight: tipos.implicitHeight
                    Row {
                        id: tipos
                        spacing: 2
                        Seg { icon: "camera"; label: "Captura"; on: !cap.grabar; onPicked: cap.grabar = false }
                        Seg { icon: "record"; label: "Grabar"; on: cap.grabar; onPicked: cap.grabar = true }
                    }
                    Ring { shown: cap.focusStop === "tipo" }
                }
                Sep {}
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: modoRow.implicitWidth; implicitHeight: modoRow.implicitHeight
                    Ring { shown: cap.focusStop === "modo" }
                    Row {
                        id: modoRow
                        spacing: 2
                        Repeater {
                            model: cap.modos
                            Seg {
                                required property var modelData
                                icon: modelData.icon; label: modelData.name
                                on: cap.modo === modelData.key
                                onPicked: cap.modo = modelData.key
                            }
                        }
                    }
                }
                Sep { visible: cap.grabar }
                // sonido del sistema (no el micrófono): elegido, con fondo teñido
                Seg {
                    visible: cap.grabar
                    anchors.verticalCenter: parent.verticalCenter
                    icon: cap.sonido ? "volume" : "muted"; label: "Con sonido"
                    on: cap.sonido
                    onPicked: cap.sonido = !cap.sonido
                    Accessible.role: Accessible.CheckBox
                    Ring { shown: cap.focusStop === "sonido" }
                }
                Item { width: 4; height: 1 }
                // la única acción de acento
                Rectangle {
                    id: actBtn
                    anchors.verticalCenter: parent.verticalCenter
                    width: actText.implicitWidth + 36
                    height: Math.round(36 * Theme.textScale)
                    radius: 10
                    color: actArea.containsMouse ? Qt.lighter(Theme.accent, Theme.light ? 1.12 : 1.06) : Theme.accent
                    opacity: cap.grabar && Recorder.busy && !Recorder.recording ? 0.5 : 1
                    Text {
                        id: actText
                        anchors.centerIn: parent
                        text: !cap.grabar ? "Capturar" : Recorder.recording ? "Parar la grabación" : "Grabar"
                        color: Theme.onAccent
                        font { family: Theme.ui; pixelSize: Theme.px(13.5); weight: Font.DemiBold }
                    }
                    MouseArea { id: actArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cap.act() }
                    Ring { shown: cap.focusStop === "accion" }
                    Accessible.role: Accessible.Button
                    Accessible.name: actText.text
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.round(36 * Theme.textScale); height: width
                    radius: 10
                    color: closeArea.containsMouse ? Theme.hover : "transparent"
                    AccessIcon { anchors.centerIn: parent; name: "x"; size: 18; color: Theme.dim }
                    MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cap.close() }
                    Ring { shown: cap.focusStop === "cerrar" }
                    Accessible.role: Accessible.Button
                    Accessible.name: "Cerrar"
                }
            }
        }
    }

    // ── cuenta atrás de la grabación ─────────────────────────
    // Centrada sobre lo que se va a grabar; Recorder empieza cuando ya se ha ocultado.
    // La zona: geometría global «x,y anchoxalto» de slurp, o la pantalla entera (output)
    readonly property var zone: {
        if (!Recorder.counting) return null;
        const m = /^(-?\d+),(-?\d+) (\d+)x(\d+)$/.exec(Recorder.geom);
        const all = Quickshell.screens;
        if (!m) {
            const s = all.find(s => s.name === Recorder.output) ?? scr ?? all[0];
            return { screen: s, r: Qt.rect(0, 0, s.width, s.height) };
        }
        const x = +m[1], y = +m[2], w = +m[3], h = +m[4], cx = x + w / 2, cy = y + h / 2;
        const s = all.find(s => cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height) ?? all[0];
        return { screen: s, r: Qt.rect(x - s.x, y - s.y, w, h) };
    }
    PanelWindow {
        id: countWin
        screen: cap.zone?.screen ?? null
        visible: Recorder.counting && cap.zone !== null
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "blakzen-cuenta"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        onVisibleChanged: if (visible) countKeys.forceActiveFocus()

        // un clic en cualquier sitio la cancela
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; cursorShape: Qt.PointingHandCursor; onClicked: Recorder.cancel() }
        Item {
            id: countKeys
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => { if (e.key === Qt.Key_Escape) { Recorder.cancel(); e.accepted = true; } }
        }

        Rectangle {
            id: countCard
            readonly property rect r: cap.zone?.r ?? Qt.rect(0, 0, 0, 0)
            width: Math.round(250 * Theme.textScale)
            height: countCol.implicitHeight + 44
            // en el centro de la zona, sin salirse de la pantalla
            x: Math.max(16, Math.min(countWin.width - width - 16, r.x + (r.width - width) / 2))
            y: Math.max(16, Math.min(countWin.height - height - 16, r.y + (r.height - height) / 2))
            radius: 20
            color: Theme.window
            border { width: 1; color: Theme.border }
            Rectangle {
                z: -1
                anchors { fill: parent; margins: -1; topMargin: 8; bottomMargin: -10 }
                radius: parent.radius + 2
                color: Qt.rgba(0, 0, 0, Theme.light ? 0.14 : 0.4)
            }
            Column {
                id: countCol
                anchors.centerIn: parent
                spacing: 6
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "La grabación empieza en…"
                    color: Theme.dim
                    font { family: Theme.ui; pixelSize: Theme.px(14); weight: Font.Medium }
                }
                Text {
                    id: num
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Recorder.countdown
                    color: Theme.text
                    font { family: Theme.ui; pixelSize: Theme.px(84); weight: Font.DemiBold; features: { "tnum": 1 } }
                    // cada número entra con un pequeño salto
                    onTextChanged: if (Recorder.counting) pop.restart()
                    NumberAnimation { id: pop; target: num; property: "scale"; from: 1.25; to: 1; duration: Theme.dur(260); easing.type: Easing.OutCubic }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    KeyCap { anchors.verticalCenter: parent.verticalCenter; text: "Esc" }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "para cancelar"
                        color: Theme.dim
                        font { family: Theme.ui; pixelSize: Theme.px(12.5) }
                    }
                }
            }
            Accessible.role: Accessible.AlertMessage
            Accessible.name: "La grabación empieza en " + Recorder.countdown + ". Esc para cancelar"
        }
    }
}
