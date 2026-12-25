// SPDX-License-Identifier: GPL-3.0-only
#version 440
// The wallpaper behind the Liquid Glass preview (pages/PreviewWallpaper.qml): wide bands of
// light in one family of blue, a lot of empty space. Each band is soft on one side and has a
// clear edge on the other, so that what the glass does to an edge can be seen.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float dark;
    vec2 size;
};
// How far below the curve a point is, measured across it; positive is below.
float below(vec2 p, vec3 wave, float slope) {   // height, amplitude, phase
    float x = p.x * 2.1 + wave.z;
    float y = wave.x + slope * p.x + wave.y * sin(x);
    float lean = slope + wave.y * 2.1 * cos(x);
    return (p.y - y) / sqrt(1.0 + lean * lean);
}
// A band under the curve: from its clear upper edge it fades out over `fade`.
vec2 band(float d, float fade, float px) {
    float lit = smoothstep(-px, px, d) * exp(-max(d, 0.0) / fade);
    return vec2(lit, smoothstep(-px, px, d) * exp(-max(d, 0.0) / (0.035 + 0.02 * fade)));   // the light along its edge
}
void main() {
    vec2 p = vec2(qt_TexCoord0.x * size.x / max(size.y, 1.0), qt_TexCoord0.y);
    float px = 0.75 / max(size.y, 1.0);
    vec2 a = band(below(p, vec3(0.02, 0.16, 0.35), 0.10), 0.26, px);
    vec2 b = band(below(p, vec3(0.62, -0.20, 1.30), -0.12), 0.34, px);
    vec2 c = band(below(p, vec3(0.98, 0.13, 2.60), -0.10), 0.20, px);
    vec3 colour;
    if (dark > 0.5) {
        colour = mix(vec3(0.024, 0.039, 0.078), vec3(0.030, 0.062, 0.130), qt_TexCoord0.y);
        colour += vec3(0.043, 0.165, 0.357) * a.x * 1.10 + vec3(0.122, 0.435, 0.922) * b.x * 0.92 + vec3(0.050, 0.260, 0.620) * c.x;
        colour += vec3(0.486, 0.769, 1.0) * (a.y * 0.30 + b.y * 0.55 + c.y * 0.35);
    } else {
        colour = mix(vec3(0.945, 0.957, 0.976), vec3(0.905, 0.930, 0.968), qt_TexCoord0.y);
        colour -= (1.0 - vec3(0.560, 0.757, 1.0)) * (a.x * 0.70 + b.x * 1.05 + c.x * 0.80) * 0.92;
        colour += vec3(0.20, 0.13, 0.05) * (a.y * 0.6 + b.y + c.y * 0.6);
        colour = min(colour, vec3(0.945, 0.957, 0.976));   // as light as its ground at most (HDR)
    }
    // No steps in the long fades.
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    fragColor = vec4(clamp(colour + noise / 255.0, 0.0, 1.0), 1.0) * qt_Opacity;
}
