// SPDX-License-Identifier: GPL-3.0-only
// The bottom of a Launch page card, under its name and version: the card's own picture,
// blurred more and more towards the bottom the way the Download cards blur theirs
// (cardseam.frag: 5 x 5 binomial taps from the picture's mipmaps, the radius growing from
// nothing with zero slope, a little more saturated), then darkened only where it is bright,
// so white text reads on a white picture and a dark picture stays as it is.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 cardSize;  // the whole card, px
    float startY;   // where this item starts in the card, px
    float shade;    // Settings > Layout > Caption shade (0 off, 1 default)
    float texScale; // picture texture pixels per card pixel
};
layout(binding = 1) uniform sampler2D picture; // the whole card's picture, mipmapped, premultiplied

float smooth01(float x, float a, float b) { float t = clamp((x - a) / max(b - a, 0.0001), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }
// Mirrored at the edges: a clamped edge would streak.
float mirror(float t) { t = abs(t); return t > 1.0 ? max(0.0, 2.0 - t) : t; }
vec4 blurred(vec2 p, float r) {
    float gap = r / 3.0, spacing = gap * texScale;
    // The mip level is worked out before the branch, as in cardseam.frag: texture() inside it has no
    // valid derivatives where the blur begins, and AMD GPUs drew a line across the card (2026-12-25).
    vec2 at = p / cardSize, gx = dFdx(at), gy = dFdy(at);
    if (spacing < 0.01) return textureGrad(picture, at, gx, gy);
    float lod = log2(max(spacing, 1.0)) + 0.5 * smoothstep(0.5, 1.5, spacing);
    float wider = exp2(lod);
    gx *= wider; gy *= wider;
    const float k[5] = float[5](1.0, 4.0, 6.0, 4.0, 1.0);
    vec4 s = vec4(0.0);
    for (int j = 0; j < 5; ++j)
        for (int i = 0; i < 5; ++i) {
            vec2 q = (p + vec2(float(i - 2), float(j - 2)) * gap) / cardSize;
            s += k[i] * k[j] * textureGrad(picture, vec2(mirror(q.x), mirror(q.y)), gx, gy);
        }
    return s / 256.0;
}
void main() {
    float t = qt_TexCoord0.y, H = max(cardSize.y, 1.0);
    vec2 p = vec2(qt_TexCoord0.x * cardSize.x, startY + t * (H - startY));
    float soft = smooth01(t, 0.0, 0.62);
    vec4 c = blurred(p, 0.2 * min(cardSize.x, H) * soft * soft);
    float l = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
    c.rgb = clamp(mix(c.rgb, mix(vec3(l), c.rgb, 1.25), soft), 0.0, c.a);
    // Readability: brighter than luma .30 goes towards that, at most 65 %; a light shade on top.
    float on = min(shade, 1.0), ramp = smooth01(t, 0.02, 0.46);
    float bright = l / max(c.a, 0.0001);
    c.rgb *= 1.0 - clamp(1.0 - 0.30 / max(bright, 0.01), 0.0, 0.65) * ramp * on;
    c.rgb *= 1.0 - 0.22 * shade * smooth01(t, 0.1, 1.0);
    // A see-through card (glass behind the picture): black over the glass instead.
    c.a += (1.0 - c.a) * min(0.6, 0.5 * shade) * ramp;
    fragColor = c * qt_Opacity;
}
