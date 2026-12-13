// SPDX-License-Identifier: GPL-3.0-only
// Download card (Cards style): the icon on the left runs into the text side without a seam.
// Until 2026-12-10 this was a port of dockover's music wallpaper (five layers: extension, side,
// seam mirror, edge streak, feathered sharp icon); the icon ended in a 7.5 % feather right next
// to a strongly blurred, stretched and lifted strip, which read as a cut and a bright band.
// Now one picture and one fade, every ramp with zero slope at both ends (W the card width, H its
// height, edge the icon's width):
//   1. the picture: the icon, continued past its right edge by its mirror image, blurred by a
//      radius that grows from nothing at 72 % of the edge to 34 % H at edge + 16 % W
//      (smoothstep, then squared: the blur starts imperceptibly), saturation 1 -> 1.25 with it;
//   2. the side: the cover field (the icon's palette as soft radial pools over a dim base, as
//      dockover's CoverFieldImage at the music clock's start) faded in from edge - 10 % W to
//      edge + 30 % W, quintic;
//   3. readability: where the result is brighter than luma .30 it is darkened toward that, at
//      most 65 %; none at the edge, full 13 % W past it. Dark and mid-tone sides stay.
// The blur is read from the icon's own mipmaps (5 x 5 binomial taps, a LOD bias: the icon is
// drawn about 1:1, so the level whose texel is the tap spacing), not from separate blur passes:
// four MultiEffects per card took ~200 ms of the render thread each time a row scrolled in.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 cardSize;  // W, H
    float edge;     // the icon's width (its right edge), px
    vec4 tint;      // the seam mirror's veil (SideTint)
    vec4 pal0; vec4 pal1; vec4 pal2; vec4 pal3; vec4 pal4; vec4 pal5;  // rgb, share
    float palCount;
    float texScale; // icon texture pixels per card pixel (the device pixel ratio)
    float radius;   // the card's continuous corners (ContinuousClip); no outline (user, 2026-12-12)
};
layout(binding = 1) uniform sampler2D iconTex;    // edge x H: the sharp icon on its plate, mipmapped

vec3 saturate125(vec3 c) {
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    return clamp(mix(vec3(l), c, 1.25), 0.0, 1.0);
}
// CoverFieldImage at flowTime 0, kick 0: pools i < 2 at .92, the rest .75, times the share
// of the icon that is not black; each a radial gradient c*.66 @0, c*.55 x.59 @.48, c*.42 x0 @1.
vec3 coverField(vec2 uv) {
    vec4 pal[6] = vec4[6](pal0, pal1, pal2, pal3, pal4, pal5);
    int count = int(palCount + 0.5);
    if (count <= 0) return tint.rgb;
    float black = 0.0, total = 0.0;
    for (int i = 0; i < count; ++i) {
        float a = max(0.02, pal[i].a);
        total += a;
        if (max(pal[i].r, max(pal[i].g, pal[i].b)) < 0.06) black += a;
    }
    float colour = total > 0.0 ? 1.0 - black / total : 1.0;
    vec3 c0 = pal[0].rgb;
    float lift = clamp(max(c0.r, max(c0.g, c0.b)) / 0.1, 0.0, 1.0);
    vec3 c = vec3(0.025 * lift, 0.025 * lift, 0.03 * lift) + c0 * 0.18;
    for (int i = 0; i < count; ++i) {
        float direction = (i % 2 == 1) ? -1.0 : 1.0;
        float phase = float(i) * 2.39996;
        float reach = 0.31;
        vec2 centre = vec2(0.48 + reach * cos(phase), 0.50 + reach * sin(phase * 0.91));
        vec2 radius = vec2(0.65 + 0.12 * sin(phase * 0.73), 0.72 + 0.11 * cos(phase));
        float d = length((uv - centre) / radius);
        float a = (i < 2 ? 0.92 : 0.75) * colour;
        vec3 col; float al;
        if (d < 0.48) { float s = d / 0.48; col = pal[i].rgb * mix(0.66, 0.55, s); al = a * mix(1.0, 0.59, s); }
        else { float s = clamp((d - 0.48) / 0.52, 0.0, 1.0); col = pal[i].rgb * mix(0.55, 0.42, s); al = a * mix(0.59, 0.0, s); }
        c = mix(c, col, al);
    }
    return c;
}
vec3 unpremul(vec4 c) { return c.a > 0.0001 ? c.rgb / c.a : vec3(0.0); }
// The icon mirrored past its right edge (and back again): card x -> texture u.
float mirrorU(float x) {
    float t = x / max(edge, 1.0);
    float m = mod(t, 2.0);
    return clamp(m <= 1.0 ? m : 2.0 - m, 0.0, 1.0);
}
// The picture (icon and its mirror image past the edge) blurred by radius r (card px) around
// card point (x, y): 5 x 5 binomial taps r / 3 apart, each from the mip level of that spacing.
vec3 pictureBlur(float x, float y, float r) {
    float H = max(cardSize.y, 1.0);
    float gap = r / 3.0;
    // lod is a bias on the level the hardware would pick (about 0 here:
    // the icon is drawn 1:1), so the sharp part must get none. The extra half level (the
    // taps overlap, no ghost copies) comes in only once the taps are a pixel or more apart:
    // a flat +0.5 mixed the next mip level into the icon itself (user, 2026-12-11: not sharp).
    float spacing = gap * texScale;
    float lod = log2(max(spacing, 1.0)) + 0.5 * smoothstep(0.5, 1.5, spacing);
    // The mip level from the card's own coordinates, worked out before the branch: texture()
    // inside it has no valid derivatives along the line where the blur begins, and AMD GPUs
    // drew a line there from a far too small level, down the whole card (2026-12-12).
    vec2 at = vec2(x / max(edge, 1.0), y / H);
    vec2 gx = dFdx(at), gy = dFdy(at);
    if (spacing < 0.01) return unpremul(textureGrad(iconTex, vec2(mirrorU(x), clamp(y / H, 0.0, 1.0)), gx, gy));
    float wider = exp2(lod);
    gx *= wider; gy *= wider;
    const float k[5] = float[5](1.0, 4.0, 6.0, 4.0, 1.0);
    vec3 s = vec3(0.0);
    for (int j = 0; j < 5; ++j)
        for (int i = 0; i < 5; ++i) {
            vec2 q = vec2(mirrorU(x + float(i - 2) * gap), clamp((y + float(j - 2) * gap) / H, 0.0, 1.0));
            s += k[i] * k[j] * unpremul(textureGrad(iconTex, q, gx, gy));
        }
    return s / 256.0;
}
float smooth01(float x, float a, float b) { float t = clamp((x - a) / max(b - a, 0.0001), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }
float smoother01(float x, float a, float b) { float t = clamp((x - a) / max(b - a, 0.0001), 0.0, 1.0); return t * t * t * (t * (t * 6.0 - 15.0) + 10.0); }

void main() {
    vec2 uv = qt_TexCoord0;
    float W = max(cardSize.x, 1.0), H = max(cardSize.y, 1.0), x = uv.x * W, y = uv.y * H;

    // 1. the picture, sharper to the left, blurred more and more to the right
    float soft = smooth01(x, 0.72 * edge, edge + 0.16 * W);
    vec3 c = pictureBlur(x, y, 0.34 * H * soft * soft);
    c = mix(c, saturate125(c), soft);

    // 2. the side
    c = mix(c, coverField(uv), smoother01(x, edge - 0.10 * W, edge + 0.30 * W));

    // 3. readability (white icons)
    float L = dot(c, vec3(0.2126, 0.7152, 0.0722));
    c *= 1.0 - clamp(1.0 - 0.30 / max(L, 0.01), 0.0, 0.65) * smooth01(x, edge, edge + 0.13 * W);

    // The card's contour (ContinuousClip): cubic superellipse corners.
    float coverage = 1.0;
    float extent = min(radius * 1.5, min(W, H) * 0.5);
    if (extent > 0.0) {
        vec2 sz = vec2(W, H);
        vec2 q = max(abs(uv * sz - sz * 0.5) - sz * 0.5 + extent, vec2(0.0)) / extent;
        float d = (pow(q.x * q.x * q.x + q.y * q.y * q.y, 1.0 / 3.0) - 1.0) * extent;
        // Edge coverage: a linear ramp one pixel wide across the contour, measured along the
        // gradient (its length, not fwidth's |dx| + |dy|, which widened diagonal edges by up to
        // 1.4x), so straight and curved parts are equally soft.
        float aa = max(length(vec2(dFdx(d), dFdy(d))), 0.0001);
        coverage = clamp(0.5 - d / aa, 0.0, 1.0);
    }
    fragColor = vec4(c, 1.0) * (coverage * qt_Opacity);
}
