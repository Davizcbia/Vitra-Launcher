// SPDX-License-Identifier: GPL-3.0-only
#version 440
// A select menu on its way out of its field (Main.qml, GlassSelect, after
// glisse's Menu): the layer of its glass, items or field label, cut to the
// drop it is while it morphs: a rounded rectangle whose corners are ellipses,
// all `cornerX` across, `headY` tall at the top and `footY` at the bottom; and
// blurred by up to `blur` pixels as it comes into focus.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;   // the layer's size in pixels
    vec4 shapeRect;  // the drop in the layer: x, y, width, height
    float cornerX;
    float headY;
    float footY;
    float blur;      // pixels
    float rim;       // alpha of the drop's own lit edge
    float masked;    // 0: no cut, only the blur
};
layout(binding = 1) uniform sampler2D source;

float dropDistance(vec2 p) {
    vec2 size = shapeRect.zw;
    vec2 q = p - shapeRect.xy;
    float rx = clamp(cornerX, 0.5, size.x * 0.5);
    float head = clamp(headY, 0.5, size.y);
    float foot = clamp(footY, 0.5, size.y);
    vec2 c = vec2(clamp(q.x, rx, size.x - rx), clamp(q.y, head, max(head, size.y - foot)));
    vec2 d = q - c;
    vec2 r = vec2(rx, q.y < c.y ? head : foot);
    if (dot(d, d) < 1e-6) {
        // Inside the straight part: the distance to the nearest edge, negative.
        return -min(min(q.x, size.x - q.x), min(q.y, size.y - q.y));
    }
    float k = length(d / r);
    float g = length(d / (r * r));
    return (k - 1.0) * k / max(g, 1e-4);
}

vec4 blurred(vec2 uv) {
    if (blur < 0.25)
        return texture(source, uv);
    vec2 px = blur / max(itemSize, vec2(1.0));
    vec4 sum = texture(source, uv) * 2.0;
    float weight = 2.0;
    // Two rings of taps: a cheap disc.
    for (int i = 0; i < 8; ++i) {
        float a = float(i) * 0.785398 + 0.39;
        vec2 o = vec2(cos(a), sin(a));
        sum += texture(source, uv + o * px * 0.5) * 1.5;
        sum += texture(source, uv + o * px);
        weight += 2.5;
    }
    return sum / weight;
}

void main() {
    vec4 c = blurred(qt_TexCoord0);
    if (masked > 0.5) {
        float dist = dropDistance(qt_TexCoord0 * itemSize);
        float edge = clamp(1.0 - abs(dist + 0.6), 0.0, 1.0) * rim;
        c = c * (1.0 - edge) + vec4(edge);
        c *= clamp(0.5 - dist, 0.0, 1.0);
    }
    fragColor = c * qt_Opacity;
}
