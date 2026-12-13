// SPDX-License-Identifier: GPL-3.0-only
#version 440
// The download search field's glass while its category buttons come out of
// it (Main.qml, SpotlightSearchField; after macOS Tahoe's Spotlight): the
// layer of one glass capsule the size of the whole field, cut to the field
// (`bar`) and up to five circles, joined by smooth minimums (`kBar` to the
// field, `k` between circles) so they pull out of the field and apart like a
// liquid: the drop leaves the field first, then breaks into circles. Outside the field the
// glass is at `tailAlpha` (the circles' glass coming in), and the cuts get a
// lit edge of their own (`rim`); the capsule's own edge keeps its rim.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec4 bar;        // x, y, width, height: a capsule
    vec4 c0;         // circles: centre x, centre y, radius (0: none)
    vec4 c1;
    vec4 c2;
    vec4 c3;
    vec4 c4;
    float k;         // pixels, between the circles
    float kBar;      // pixels, between the field and the circles
    float tailAlpha;
    vec4 rim;        // colour, premultiplied by its alpha
};
layout(binding = 1) uniform sampler2D source;

float capsule(vec2 p, vec4 r) {
    vec2 h = r.zw * 0.5;
    float rad = min(h.x, h.y);
    vec2 q = abs(p - (r.xy + h)) - h + rad;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
}

float smin(float a, float b, float s) {
    if (s <= 0.01) return min(a, b);
    float h = max(s - abs(a - b), 0.0) / s;
    return min(a, b) - h * h * s * 0.25;
}

float circles(vec2 p) {
    float d = 1e5;
    if (c0.z > 0.1) d = smin(d, length(p - c0.xy) - c0.z, k);
    if (c1.z > 0.1) d = smin(d, length(p - c1.xy) - c1.z, k);
    if (c2.z > 0.1) d = smin(d, length(p - c2.xy) - c2.z, k);
    if (c3.z > 0.1) d = smin(d, length(p - c3.xy) - c3.z, k);
    if (c4.z > 0.1) d = smin(d, length(p - c4.xy) - c4.z, k);
    return d;
}

void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    float db = capsule(p, bar);
    float d = smin(db, circles(p), kBar);
    // Never taller than the field: overlapping smooth unions add up.
    d = max(d, abs(p.y - bar.y - bar.w * 0.5) - bar.w * 0.5);
    float cover = clamp(0.5 - d, 0.0, 1.0);
    // The field itself is whole; what has left it is still coming in.
    float alpha = mix(1.0, tailAlpha, smoothstep(-6.0, 0.0, db));
    // A lit edge where the shape is cut, not where it meets the capsule's own.
    float inside = smoothstep(0.75, 2.5, -capsule(p, vec4(0.0, 0.0, itemSize)));
    float edge = clamp(1.0 - abs(d + 0.75), 0.0, 1.0) * inside;
    vec4 c = texture(source, qt_TexCoord0) * alpha;
    c = c * (1.0 - edge * rim.a) + rim * edge;
    fragColor = c * cover * qt_Opacity;
}
