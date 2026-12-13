// SPDX-License-Identifier: GPL-3.0-only
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    vec2 surfaceSize;
    float rimWidth;
    vec4 rimColor;
    float inactive;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 size = max(surfaceSize, vec2(1.0));
    float extent = min(radius * 1.5, min(size.x, size.y) * 0.5);
    float coverage = 1.0;
    float rim = 0.0;
    if (extent > 0.0) {
        vec2 q = max(abs(qt_TexCoord0 * size - size * 0.5) - size * 0.5 + extent, vec2(0.0)) / extent;
        // Cubic superellipse: zero curvature where each corner meets a line.
        float d = (pow(q.x*q.x*q.x + q.y*q.y*q.y, 1.0/3.0) - 1.0) * extent;
        // Edge coverage: a linear ramp one pixel wide across the contour, measured along the
        // gradient (its length, not fwidth's |dx| + |dy|, which widened diagonal edges by up to
        // 1.4x), so straight and curved parts are equally soft and a 1 px rim keeps one width.
        float aa = max(length(vec2(dFdx(d), dFdy(d))), 0.0001);
        coverage = clamp(0.5 - d / aa, 0.0, 1.0);
        if (rimWidth > 0.0) rim = clamp(0.5 + (d + rimWidth) / aa, 0.0, 1.0);
    }
    vec4 color = texture(source, qt_TexCoord0);
    if (inactive > 0.0) {
        // Inactive window: partly desaturated and pulled toward a mid grey.
        float luma = dot(color.rgb, vec3(0.2126, 0.7152, 0.0722));
        vec3 grey = mix(color.rgb, vec3(luma), 0.28 * inactive);
        color.rgb = mix(grey, vec3(0.5) * color.a, 0.04 * inactive);
    }
    color.rgb = color.rgb * (1.0 - rimColor.a * rim) + rimColor.rgb * rim * color.a;
    fragColor = color * (coverage * qt_Opacity);
}
