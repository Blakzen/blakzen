#version 300 es
// Color de serie de Blakzen: intensidad +10 % (aviva los colores apagados y apenas toca los vivos).
// Lo carga windows.lua; con otros valores en Ajustes › Pantalla, hypr.lua apunta a ~/.config/blakzen.
// Es la misma cuenta que ScreenColor.qml.
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;
const float VIB = 0.100;
void main() {
    vec4 c = texture(tex, v_texcoord);
    vec3 rgb = c.rgb;
    float l = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
    float sat = max(rgb.r, max(rgb.g, rgb.b)) - min(rgb.r, min(rgb.g, rgb.b));
    rgb = mix(vec3(l), rgb, 1.0 + 2.0 * VIB * (1.0 - sat));
    fragColor = vec4(clamp(rgb, 0.0, 1.0), c.a);
}
