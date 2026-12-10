import Quickshell
import QtQuick

// Calculadora de Blakzen: la de siempre, con el aspecto del resto del sistema. Se usa con el ratón o
// con el teclado (números, + − × ÷, Intro, Retroceso, Esc; Ctrl+C copia el resultado).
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

        // pantalla
        Column {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22; topMargin: 50 }
            spacing: 4
            Text {
                width: parent.width; height: 22
                horizontalAlignment: Text.AlignRight
                text: win.preview !== "" ? win.preview : win.above
                color: Theme.dim; elide: Text.ElideLeft
                font { family: Theme.ui; pixelSize: Theme.px(16) }
            }
            Text {
                id: big
                width: parent.width; height: 64
                horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignBottom
                text: win.display
                color: win.err !== "" ? "#ff8a8a" : Theme.text
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 18
                font { family: Theme.ui; pixelSize: win.err !== "" ? 22 : 52; weight: Font.Light }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.copy() }
                Text {
                    anchors { right: parent.right; top: parent.bottom; topMargin: 2 }
                    text: "Copiado"
                    color: Theme.accent
                    opacity: copied.running ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(150) } }
                    font { family: Theme.ui; pixelSize: Theme.px(12) }
                    Timer { id: copied; interval: 1200 }
                }
            }
        }

        // teclado
        Grid {
            id: pad
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
            columns: 4
            spacing: 8
            readonly property real cell: (width - 3 * spacing) / 4
            Repeater {
                model: [
                    { t: "C", k: "fn", a: () => win.clear() }, { t: "⌫", k: "fn", a: () => win.back() },
                    { t: "%", k: "fn", a: () => win.percent() }, { t: "÷", k: "op", a: () => win.op("/") },
                    { t: "7", a: () => win.digit("7") }, { t: "8", a: () => win.digit("8") }, { t: "9", a: () => win.digit("9") },
                    { t: "×", k: "op", a: () => win.op("*") },
                    { t: "4", a: () => win.digit("4") }, { t: "5", a: () => win.digit("5") }, { t: "6", a: () => win.digit("6") },
                    { t: "−", k: "op", a: () => win.op("-") },
                    { t: "1", a: () => win.digit("1") }, { t: "2", a: () => win.digit("2") }, { t: "3", a: () => win.digit("3") },
                    { t: "+", k: "op", a: () => win.op("+") },
                    { t: "±", k: "fn", a: () => win.negate() }, { t: "0", a: () => win.digit("0") }, { t: ",", a: () => win.dot() },
                    { t: "=", k: "eq", a: () => win.equals() }
                ]
                Rectangle {
                    required property var modelData
                    readonly property string kind: modelData.k || "num"
                    width: pad.cell; height: pad.cell * 0.78; radius: 14
                    color: kind === "eq" ? (keyArea.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent)
                         : kind === "op" ? Theme.alpha(Theme.accent, keyArea.pressed ? 0.28 : keyArea.containsMouse ? 0.2 : 0.13)
                         : kind === "fn" ? Theme.alpha(Theme.text, keyArea.pressed ? 0.16 : keyArea.containsMouse ? 0.12 : 0.08)
                         : Theme.alpha(Theme.text, keyArea.pressed ? 0.12 : keyArea.containsMouse ? 0.08 : 0.045)
                    Text {
                        anchors.centerIn: parent
                        text: modelData.t
                        color: parent.kind === "eq" ? Theme.onAccent : parent.kind === "op" ? Theme.accent : Theme.text
                        font { family: Theme.ui; pixelSize: parent.kind === "num" ? 22 : 20; weight: parent.kind === "num" ? Font.Normal : Font.Medium }
                    }
                    MouseArea {
                        id: keyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: { modelData.a(); keys.forceActiveFocus(); }
                    }
                }
            }
        }

        WinChrome {
            window: win
            maximizable: false
            onCloseRequested: Ui.calcOpen = false
        }
    }
}
