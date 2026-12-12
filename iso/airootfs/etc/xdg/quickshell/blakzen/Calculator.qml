import Quickshell
import QtQuick
import QtQuick.Effects

// Calculadora de Blakzen: la de siempre, con el aspecto del resto del sistema. Se usa con el ratón o
// con el teclado (números, + − × ÷, Intro, Retroceso, Esc; Ctrl+C o el botón de copiar copian el resultado).
FloatingWindow {
    id: win
    title: "Calculadora"
    visible: Ui.calcOpen
    // tamaño fijo: Hyprland la deja flotando (no ocupa media pantalla en el mosaico)
    implicitWidth: 320
    implicitHeight: 520
    minimumSize: Qt.size(320, 520)
    maximumSize: Qt.size(320, 520)
    color: Theme.window
    onVisibleChanged: if (!visible) Ui.calcOpen = false; else keys.forceActiveFocus()

    // lo escrito, con operadores de máquina (+ - * / y % detrás de un número)
    property string expr: ""
    property string above: ""      // la operación anterior («12 × 3 =»)
    property bool fresh: false     // tras «=»: un número nuevo empieza de cero
    property string err: ""

    // ── cálculo ──────────────────────────────────────────────
    function evaluate(e) {
        let s = e.replace(/[+\-*/]+$/, "");
        if (!s) return NaN;
        s = s.replace(/(\d+(\.\d+)?(e[+-]?\d+)?)%/g, "($1/100)");
        if (!/^[0-9e+\-*/().]+$/.test(s)) return NaN;
        try {
            const r = Function("\"use strict\"; return (" + s + ");")();
            return typeof r === "number" ? r : NaN;
        } catch (x) { return NaN; }
    }
    function machine(r) { return String(Number(r.toPrecision(12))); }

    // número de máquina → como se escribe en español (1.234.567,89)
    function num(t) {
        const m = t.match(/^(\d*)(\.(\d*))?(e[+-]?\d+)?$/);
        if (!m) return t;
        let i = m[1];
        if (i.length > 4) i = i.replace(/\B(?=(\d{3})+(?!\d))/g, ".");
        return i + (m[2] !== undefined ? "," + m[3] : "") + (m[4] ? " × 10^" + m[4].slice(1).replace("+", "") : "");
    }
    function pretty(e) {
        const toks = e.match(/\d*\.?\d+(e[+-]?\d+)?\.?|\d+\.|[+\-*/%]/g) || [];
        let out = "", prev = "";
        for (const t of toks) {
            if (t === "*") out += " × ";
            else if (t === "/") out += " ÷ ";
            else if (t === "+") out += " + ";
            else if (t === "-") out += (/[\d.%]$/.test(prev) ? " − " : "−");
            else if (t === "%") out += "%";
            else out += num(t);
            prev = t;
        }
        return out;
    }

    readonly property string display: err !== "" ? err : expr === "" ? "0" : pretty(expr)
    // resultado provisional mientras se escribe una operación
    readonly property string preview: {
        if (fresh || err !== "" || !/\d[%]?[+\-*/]+-?\d/.test(expr)) return "";
        const r = evaluate(expr);
        return isFinite(r) ? "= " + num(machine(r)) : "";
    }

    function digit(d) {
        if (fresh || err !== "") { expr = ""; fresh = false; err = ""; }
        if (/(^|[+\-*/])0$/.test(expr)) expr = expr.slice(0, -1);
        if (/%$/.test(expr)) expr += "*";
        expr += d;
    }
    function dot() {
        if (fresh || err !== "") { expr = ""; fresh = false; err = ""; }
        if (/\d*\.\d*$/.test(expr) && /\./.test(expr.match(/[\d.]*$/)[0])) return;
        expr += /\d$/.test(expr) ? "." : (/%$/.test(expr) ? "*0." : "0.");
    }
    function op(o) {
        if (err !== "") { expr = ""; err = ""; }
        fresh = false;
        if (expr === "" || expr === "-") { if (o === "-") expr = "-"; return; }
        if (/[+\-*/]$/.test(expr)) {
            if (o === "-" && /[*/]$/.test(expr)) { expr += "-"; return; }
            expr = expr.replace(/[+\-*/]+$/, "") + o;
            return;
        }
        expr += o;
    }
    function percent() { if (!fresh && err === "" && /\d$/.test(expr)) expr += "%"; }
    function negate() {
        if (err !== "") return;
        fresh = false;
        const m = expr.match(/(^|[+\-*/])(-?)([\d.]+(e[+-]?\d+)?%?)$/);
        if (!m) return;
        const at = expr.length - m[2].length - m[3].length;
        expr = expr.slice(0, at) + (m[2] ? "" : "-") + m[3];
    }
    function back() {
        if (fresh || err !== "") { clear(); return; }
        expr = expr.replace(/e[+-]?\d+$/, "").slice(0, -1);
    }
    function clear() { expr = ""; above = ""; fresh = false; err = ""; }
    function equals() {
        if (expr === "" || err !== "") return;
        const r = evaluate(expr);
        above = pretty(expr.replace(/[+\-*/]+$/, "")) + " =";
        if (!isFinite(r)) { err = /\/0(?![.\d])/.test(expr) ? "No se puede dividir entre cero" : "Operación no válida"; expr = ""; return; }
        expr = machine(r);
        fresh = true;
    }
    function copy() {
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", num(expr || "0").replace(/ × 10\^.*/, "")]);
        copied.restart();
    }

    // ── ventana ──────────────────────────────────────────────
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const t = event.text;
            if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) win.copy();
            else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Delete) win.clear();
            else if (event.key === Qt.Key_Backspace) win.back();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || t === "=") win.equals();
            else if (/^[0-9]$/.test(t)) win.digit(t);
            else if (t === "," || t === ".") win.dot();
            else if (t === "+") win.op("+");
            else if (t === "-") win.op("-");
            else if (t === "*" || t === "x" || t === "X" || t === "×") win.op("*");
            else if (t === "/" || t === "÷" || t === ":") win.op("/");
            else if (t === "%") win.percent();
            else return;
            event.accepted = true;
        }

        // pantalla: la cuenta y el resultado, justo encima del teclado
        Column {
            anchors { left: parent.left; right: parent.right; bottom: pad.top; leftMargin: 22; rightMargin: 22; bottomMargin: 12 }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignRight
                text: win.preview !== "" ? win.preview : win.above
                color: Theme.dim; elide: Text.ElideLeft
                font { family: Theme.ui; pixelSize: Theme.px(15); features: ({ "tnum": 1 }) }
            }
            Item {
                width: parent.width; height: 60
                Rectangle {
                    id: copyButton
                    anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 12 }
                    width: 30; height: 30; radius: 15
                    visible: win.err === ""
                    color: Theme.alpha(Theme.text, copyArea.pressed ? 0.2 : copyArea.containsMouse ? 0.14 : 0.08)
                    Accessible.role: Accessible.Button
                    Accessible.name: "Copiar el resultado"
                    Accessible.onPressAction: win.copy()
                    Image {
                        anchors.centerIn: parent
                        // al copiar, una marca durante un momento
                        source: Qt.resolvedUrl(copied.running ? "icons/check.svg" : "icons/copy.svg")
                        sourceSize { width: 30; height: 30 }
                        width: 15; height: 15
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: copied.running ? Theme.accent : Theme.contrast ? Theme.text : Theme.light ? "#3b404c" : "#c9cdd6"
                        }
                    }
                    MouseArea {
                        id: copyArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { win.copy(); keys.forceActiveFocus(); }
                    }
                    Timer { id: copied; interval: 1200 }
                }
                Text {
                    id: big
                    anchors { left: copyButton.visible ? copyButton.right : parent.left; leftMargin: copyButton.visible ? 10 : 0; right: parent.right; top: parent.top; bottom: parent.bottom }
                    horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignBottom
                    text: win.display
                    color: win.err !== "" ? (Theme.light ? "#c8323c" : "#ff8a8a") : Theme.text
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 18
                    font { family: Theme.ui; pixelSize: win.err !== "" ? 22 : 52; weight: Font.Light; features: ({ "tnum": 1 }) }
                }
            }
        }

        // teclado: solo «=» lleva el acento; los operadores, neutros pero más marcados que las cifras
        Grid {
            id: pad
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            columns: 4
            spacing: 8
            readonly property real cell: (width - 3 * spacing) / 4
            Repeater {
                model: [
                    { t: "C", k: "fn", n: "Borrar todo", a: () => win.clear() },
                    { t: "", k: "fn", icon: "backspace", n: "Borrar la última cifra", a: () => win.back() },
                    { t: "%", k: "fn", n: "Porcentaje", a: () => win.percent() }, { t: "÷", k: "op", n: "Dividir", a: () => win.op("/") },
                    { t: "7", a: () => win.digit("7") }, { t: "8", a: () => win.digit("8") }, { t: "9", a: () => win.digit("9") },
                    { t: "×", k: "op", n: "Multiplicar", a: () => win.op("*") },
                    { t: "4", a: () => win.digit("4") }, { t: "5", a: () => win.digit("5") }, { t: "6", a: () => win.digit("6") },
                    { t: "−", k: "op", n: "Restar", a: () => win.op("-") },
                    { t: "1", a: () => win.digit("1") }, { t: "2", a: () => win.digit("2") }, { t: "3", a: () => win.digit("3") },
                    { t: "+", k: "op", n: "Sumar", a: () => win.op("+") },
                    { t: "±", k: "fn", n: "Cambiar el signo", a: () => win.negate() }, { t: "0", a: () => win.digit("0") },
                    { t: ",", n: "Coma decimal", a: () => win.dot() },
                    { t: "=", k: "eq", n: "Igual", a: () => win.equals() }
                ]
                Rectangle {
                    id: keyCap
                    required property var modelData
                    readonly property string kind: modelData.k || "num"
                    readonly property real base: kind === "op" ? 0.14 : kind === "fn" ? 0.09 : 0.05
                    width: pad.cell; height: Math.round(pad.cell * 0.78); radius: 14
                    color: kind === "eq" ? (keyArea.pressed ? Qt.darker(Theme.accent, 1.15) : keyArea.containsMouse ? Qt.lighter(Theme.accent, 1.06) : Theme.accent)
                         : Theme.alpha(Theme.text, base + (keyArea.pressed ? 0.1 : keyArea.containsMouse ? 0.05 : 0))
                    border { width: Theme.contrast ? 1 : 0; color: Theme.border }
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.n || modelData.t
                    Accessible.onPressAction: modelData.a()
                    Text {
                        anchors.centerIn: parent
                        visible: !keyCap.modelData.icon
                        text: keyCap.modelData.t
                        color: keyCap.kind === "eq" ? Theme.onAccent : Theme.text
                        font { family: Theme.ui; pixelSize: keyCap.kind === "num" ? 22 : 20; weight: keyCap.kind === "num" ? Font.Normal : Font.Medium }
                    }
                    Image {
                        anchors.centerIn: parent
                        visible: !!keyCap.modelData.icon
                        source: keyCap.modelData.icon ? Qt.resolvedUrl("icons/" + keyCap.modelData.icon + ".svg") : ""
                        sourceSize { width: 44; height: 44 }
                        width: 22; height: 22
                        layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                    }
                    MouseArea {
                        id: keyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { keyCap.modelData.a(); keys.forceActiveFocus(); }
                    }
                }
            }
        }

        WinChrome {
            window: win
            title: "Calculadora"
            maximizable: false
            onCloseRequested: Ui.calcOpen = false
        }
    }
}
