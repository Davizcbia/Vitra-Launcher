// SPDX-License-Identifier: GPL-3.0-only
// The controller's focus ring (PadSupport.qml): a line around a shape and a fainter one outside
// it, both of one width all the way round. The corners are those of the shape: a circle or a
// capsule stays one, everything else has the continuous corners of continuousclip.frag; between
// the two it changes over gradually, for the ring moves from one to the other.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;       // of the line's outer edge
    vec2 surfaceSize;   // with the fainter line
    float ringWidth;
    float haloWidth;
    vec4 ringColor;
    vec4 haloColor;
};
void main() {
    vec2 size = max(surfaceSize, vec2(1.0));
    vec2 half_ = size * 0.5 - haloWidth;
    float least = max(min(half_.x, half_.y), 0.001);
    float r = min(radius, least);
    float n = mix(3.0, 2.0, clamp((r / least - 0.667) * 3.0, 0.0, 1.0));
    float e = max(min(r * 1.5, least), 0.001);
    vec2 p = abs(qt_TexCoord0 * size - size * 0.5) - half_;
    vec2 q = max(p + e, vec2(0.0)) / e;
    float norm = max(pow(pow(q.x, n) + pow(q.y, n), 1.0 / n), 0.0001);
    // The distance to the contour: a superellipse's own value, by how fast it grows there.
    float slope = max(length(pow(q / norm, vec2(n - 1.0))), 0.5);
    float d = max((norm - 1.0) * e / slope, max(p.x, p.y));
    float aa = max(fwidth(p.x) , 0.0001) + max(fwidth(p.y), 0.0001);
    aa *= 0.5;
    float line = clamp(0.5 - d / aa, 0.0, 1.0) * clamp(0.5 + (d + ringWidth) / aa, 0.0, 1.0);
    float halo = clamp(0.5 + d / aa, 0.0, 1.0) * clamp(0.5 - (d - haloWidth) / aa, 0.0, 1.0);
    // The colours come premultiplied.
    fragColor = (ringColor * line + haloColor * halo) * qt_Opacity;
}
