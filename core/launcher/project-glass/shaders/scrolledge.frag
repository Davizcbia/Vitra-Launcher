// SPDX-License-Identifier: GPL-3.0-only
// Scroll edge (Main.qml, ScrollEdgeBlur): the page scrolled under a floating
// toolbar turns progressively blurrier toward the window's top edge, as macOS
// 26 does under a toolbar. Two blur levels of the page capture (light and
// heavy) are mixed by height, and the whole strip fades out at its bottom into
// the sharp page below it.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 viewportSize;
    vec4 panelRect;    // the strip in the viewport (the captured scene)
    vec2 surfaceSize;
    vec2 fade;         // x: fully blurred height from the top; y: fade height below it
    vec4 tintColor;    // premultiplied; strongest at the top
    float heavyAmount; // how far the heavy blur takes over toward the top
};
layout(binding = 1) uniform sampler2D blurredSource;
layout(binding = 2) uniform sampler2D softSource;

void main() {
    vec2 uv = (panelRect.xy + qt_TexCoord0 * panelRect.zw) / max(viewportSize, vec2(1.0));
    uv = clamp(uv, vec2(0.0005), vec2(0.9995));
    float y = qt_TexCoord0.y * surfaceSize.y;
    // 1 over the toolbar, easing to 0 across the fade band below it.
    float t = 1.0 - smoothstep(fade.x, fade.x + max(fade.y, 1.0), y);
    float strength = t * t * (3.0 - 2.0 * t);
    // Heavier blur higher up: the light blur at the bottom of the band, the
    // heavy one taking over toward the top edge.
    float top = 1.0 - clamp(y / max(fade.x + fade.y, 1.0), 0.0, 1.0);
    vec3 light = texture(blurredSource, uv).rgb;
    vec3 heavy = texture(softSource, uv).rgb;
    vec3 col = mix(light, heavy, heavyAmount * smoothstep(0.15, 0.85, top));
    col = mix(col, tintColor.a > 0.001 ? tintColor.rgb / tintColor.a : col, tintColor.a * top);
    fragColor = vec4(col * strength, strength) * qt_Opacity;
}
