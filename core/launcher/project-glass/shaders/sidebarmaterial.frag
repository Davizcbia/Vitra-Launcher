// SPDX-License-Identifier: GPL-3.0-only
// The iPadOS 26 sidebar's glass, fitted to a screen recording of Music
// (2026-12-10, 2420x1668, dark): see SidebarMaterial.qml for the numbers.
//
//   colour = base + sum over four blurs of what is behind and beside the rail of
//            lumaGain * luma(blur) + chromaGain * (blur - luma(blur))
//
// in display (sRGB-encoded) values, clamped to a floor. The two narrow blurs are
// the content under the rail, still recognisable (cards keep soft edges); the
// two wide ones are the glow, almost pure colour at 84 pt and a grey haze at
// 168 pt, which reach the rail from content that is only next to it.
// Towards its outline the glass bends the sharpest layer: a point d pt inside
// the edge shows the content pull * exp(-d / falloff) pt further in, so the last
// ~12 pt are a mirrored, squeezed strip of the 50 pt before them. The softer
// layers stay where they are.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;    // pt
    vec4 sceneRect;   // this item in the scene: uv (x, y, width, height)
    float radius;     // pt; the bar the rail grows from is a capsule, the rail itself 0
    vec4 base;        // the glass over black content
    vec4 lumaGain;    // sharp, soft, glow, haze
    vec4 chromaGain;
    vec2 limits;      // lowest and highest output value
    float bow;        // light: part of the narrow layers' gain taken back as their square
    vec4 edge;        // pull at the side edges (pt), falloff (pt), pull at top and bottom (pt)
};
layout(binding = 1) uniform sampler2D sharp;
layout(binding = 2) uniform sampler2D soft;
layout(binding = 3) uniform sampler2D glow;
layout(binding = 4) uniform sampler2D haze;
const vec3 kLuma = vec3(0.2126, 0.7152, 0.0722);
vec3 term(vec3 c, float lumaK, float chromaK) {
    float l = dot(c, kLuma);
    return vec3(l * lumaK) + (c - vec3(l)) * chromaK;
}
void main() {
    vec2 p = qt_TexCoord0 * itemSize;
    // Rounded outline while it is still the bar.
    vec2 q = abs(p - itemSize * 0.5) - itemSize * 0.5 + radius;
    float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float cover = clamp(0.5 - outside / max(fwidth(outside), 1e-4), 0.0, 1.0);

    // Edge refraction: the glass shows content from further in.
    vec2 near0 = exp(-p / edge.y);                 // left, top
    vec2 near1 = exp(-(itemSize - p) / edge.y);    // right, bottom
    vec2 bent = p + (near0 - near1) * edge.xz;

    vec2 here = sceneRect.xy + qt_TexCoord0 * sceneRect.zw;
    vec3 sharpC = texture(sharp, sceneRect.xy + bent / itemSize * sceneRect.zw).rgb;
    vec3 softC = texture(soft, here).rgb;
    vec3 narrow = 0.7 * sharpC + 0.3 * softC;
    vec3 colour = base.rgb + bow * narrow * narrow
                + term(sharpC, lumaGain.x, chromaGain.x)
                + term(softC, lumaGain.y, chromaGain.y)
                + term(texture(glow, here).rgb, lumaGain.z, chromaGain.z)
                + term(texture(haze, here).rgb, lumaGain.w, chromaGain.w);
    colour = clamp(colour, vec3(limits.x), vec3(limits.y));
    // Sub-LSB dithering: the glow is a very slow gradient.
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    colour += noise / 255.0;
    fragColor = vec4(colour, 1.0) * cover * qt_Opacity;
}
