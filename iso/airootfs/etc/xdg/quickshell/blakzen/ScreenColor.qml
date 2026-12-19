pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Color de la pantalla por software: la intensidad del color (vibrance) y, si la pantalla no deja
// cambiar su brillo ni su contraste (ni portátil ni DDC/CI), también esos dos. Es un shader de Hyprland
// (decoration.screen_shader) que se escribe con los valores de Ajustes; con todo en su punto no hay
// shader y no cuesta nada. Va a todas las pantallas a la vez.
//
// La intensidad aviva sobre todo los colores apagados y apenas toca los que ya son vivos (los tonos de
// piel quedan naturales); por debajo de cero quita color por igual, hasta el blanco y negro.
Singleton {
    id: col

    readonly property real defaultVibrance: 0.10
    readonly property real vibrance: Prefs.data.colorVibrance       // -1 … 0,5
    readonly property real brightness: Prefs.data.colorBrightness   // 0,3 … 1 (por software)
    readonly property real contrast: Prefs.data.colorContrast       // 0,6 … 1,4 (por software)
    readonly property bool neutral: Math.abs(vibrance) < 0.005 && brightness > 0.995 && Math.abs(contrast - 1) < 0.005
    readonly property bool isDefault: Math.abs(vibrance - defaultVibrance) < 0.005 && brightness > 0.995 && Math.abs(contrast - 1) < 0.005

    // Hyprland no vuelve a leer el archivo si el nombre no cambia: se alternan dos
    property int turn: 0
    readonly property string shader: neutral ? "" : Prefs.dir + "/color-" + (turn ? "b" : "a") + ".frag"

    function f(x) { return Number(x).toFixed(3); }
    function source() {
        return "#version 300 es\n"
            + "// Generado por Ajustes de Blakzen (Pantalla › Brillo y color): no se edita a mano.\n"
            + "precision highp float;\n"
            + "in vec2 v_texcoord;\n"
            + "uniform sampler2D tex;\n"
            + "out vec4 fragColor;\n"
            + "const float VIB = " + f(vibrance) + ";\n"
            + "const float BRI = " + f(brightness) + ";\n"
            + "const float CON = " + f(contrast) + ";\n"
            + "void main() {\n"
            + "    vec4 c = texture(tex, v_texcoord);\n"
            + "    vec3 rgb = c.rgb;\n"
            + "    float l = dot(rgb, vec3(0.2126, 0.7152, 0.0722));\n"
            + "    float sat = max(rgb.r, max(rgb.g, rgb.b)) - min(rgb.r, min(rgb.g, rgb.b));\n"
            + "    float k = VIB >= 0.0 ? 1.0 + 2.0 * VIB * (1.0 - sat) : 1.0 + VIB;\n"
            + "    rgb = mix(vec3(l), rgb, k);\n"
            + "    rgb = (rgb - 0.5) * CON + 0.5;\n"
            + "    rgb *= BRI;\n"
            + "    fragColor = vec4(clamp(rgb, 0.0, 1.0), c.a);\n"
            + "}\n";
    }

    FileView { id: fileA; path: Prefs.dir + "/color-a.frag"; printErrors: false }
    FileView { id: fileB; path: Prefs.dir + "/color-b.frag"; printErrors: false }

    // el shader lo escribe y lo aplica el escritorio (los cambios le llegan por Prefs)
    function apply() {
        if (!Proc.core) return;
        if (!neutral) {
            turn = turn ? 0 : 1;
            (turn ? fileB : fileA).setText(source());
        }
        commit.restart();
    }
    // guarda hypr.lua (que lleva el shader para el próximo inicio) y lo aplica ya
    Timer { id: commit; interval: 60; onTriggered: Prefs.commit() }
    Timer { id: later; interval: 120; onTriggered: col.apply() }
    onVibranceChanged: later.restart()
    onBrightnessChanged: later.restart()
    onContrastChanged: later.restart()
    Component.onCompleted: apply()

    function reset() {
        Prefs.data.colorVibrance = defaultVibrance;
        Prefs.data.colorBrightness = 1;
        Prefs.data.colorContrast = 1;
    }
}
