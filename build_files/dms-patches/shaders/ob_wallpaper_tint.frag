#version 450

// Obsidian Bloom: recolours the (purple) video wallpaper to the current accent.
// Per pixel: RGB -> HSV, hue + hueShift, saturation * satScale, back. Brand theme = shift 0, scale 1.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float hueShift;   // 0..1 turns
    float satScale;
} ubuf;

layout(binding = 1) uniform sampler2D source;

vec3 rgb2hsv(vec3 c) {
    vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    float e = 1.0e-10;
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
    vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void main() {
    vec4 t = texture(source, qt_TexCoord0);
    vec3 hsv = rgb2hsv(t.rgb / max(t.a, 1.0e-5));
    hsv.x = fract(hsv.x + ubuf.hueShift);
    hsv.y = clamp(hsv.y * ubuf.satScale, 0.0, 1.0);
    fragColor = vec4(hsv2rgb(hsv) * t.a, t.a) * ubuf.qt_Opacity;
}
