// SPDX-License-Identifier: GPL-3.0-only
// The light on a button's rim (Glisse): a one pixel ring inside a rounded
// rectangle, brighter along its top and bottom than at its sides.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 surfaceSize;
    vec4 endColor;
    vec4 sideColor;
};
void main() {
    vec2 size = max(surfaceSize, vec2(1.0));
    float r = min(radius, min(size.x, size.y) * 0.5);
    vec2 q = abs(qt_TexCoord0 * size - size * 0.5) - size * 0.5 + r;
    float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
    float aa = max(length(vec2(dFdx(d), dFdy(d))), 0.0001);
    float ring = clamp(0.5 - d / aa, 0.0, 1.0) * clamp(0.5 + (d + 1.0) / aa, 0.0, 1.0);
    float end = abs(qt_TexCoord0.y * 2.0 - 1.0);
    vec4 color = mix(sideColor, endColor, end * end * end);
    fragColor = vec4(color.rgb * color.a, color.a) * (ring * qt_Opacity);
}
