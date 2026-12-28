// SPDX-License-Identifier: GPL-3.0-only
// Merged from the Glass Lab (2026-12-09): the "control lens" mode (flatBevel < 0),
// measured from the iOS switch / slider recordings, and the "tab bar lens" mode
// (capsuleTwo.w > 0.5 while no capsule row is in use), from the iOS tab bar recording.
// Project Glass: original rounded lens, local geometry / window-space sampling.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 viewportSize;
    vec2 surfaceSize;
    vec2 sharpTextureSize;
    vec2 blurredTextureSize;
    vec4 panelRect;
    float cornerRadius;
    float circularShape;
    vec4 shapeA;
    vec4 shapeB;
    vec4 fusionConfig;
    float darkAppearance;
    float blurStrength;
    float reduceTransparency;
    vec4 tintColor;
    vec4 strokeColor;
    float strokeWidth;
    float materialDensity;
    float refractionStrength;
    float glareStrength;
    vec4 interaction;
    vec4 optics; // index, bevel width, dispersion, magnification
    vec4 lighting; // Fresnel, specular, edge, light angle (radians)
    vec4 appearance; // saturation, brightness, shadow, bar tone (1 = the tab bar's own grey over dark content)
    vec2 touch; // strength, radius
    float refractionDirection;
    vec4 capsuleConfig;
    vec4 capsuleOne;
    vec4 capsuleTwo;
    vec4 capsuleThree;
    vec4 capsuleFour;
    vec4 capsuleFive;
    vec4 capsuleSix;
    float flatBevel; // 1 = pressed lens: squeezed backdrop, drawn rim
    float foregroundAmount; // 1 = foregroundSource is seen through the lens
    float foregroundBevel; // width of the band that bends foregroundSource
    float staticReflection; // 1 = fixed reflection: no pointer-following light, even macOS rim
    vec4 macStyle; // fixed reflection top line, bottom line, bottom glow; dark glass lift (1 = default)
    // Large glass (instance cards, Settings panes, sidebar); all 0 elsewhere:
    // minimum frost of the centre (the rim stays clear), adaptive dimming over
    // bright backdrops, caption contrast at the bottom; w > 0: the frost comes
    // from softSource, a much softer blur of the same backdrop. z < 0: glass
    // with labels on it (playbackGlass, heldForText); -2: the launch bar, with the
    // playback bar's edge and full brightness; -3: a button on it.
    vec4 cardStyle;
    vec2 softTextureSize;
};
layout(binding = 1) uniform sampler2D sharpSource;
layout(binding = 2) uniform sampler2D blurredSource;
layout(binding = 3) uniform sampler2D foregroundSource;
layout(binding = 4) uniform sampler2D softSource;
// Highlights roll off instead of clipping: linear up to 0.8, then easing
// toward 1.0, so bright backdrops (white, flames) keep their gradation
// under the glass instead of turning into flat, overexposed patches.
vec3 softHighlights(vec3 c) {
    vec3 over = max(c - 0.8, vec3(0.0));
    return min(c, vec3(0.8)) + over / (1.0 + over / 0.2);
}
// Saturation boost without leaving the colour range: a colour pushed past 1
// in some channel is pulled back toward its grey, keeping its hue.
// Glass with labels on it that the pages scroll under (cardStyle.z < 0: the launch bar, the
// navigation bar, the Download toolbar): the iPad's playback bar, fitted to one recording in
// each appearance (2026-12-12; 250 000 samples each of the page behind the bar, rebuilt from
// the frames before and after; rms of 255: dark 3.9, light 4.5). Each channel comes from a
// table of the nearly sharp backdrop (down, 0..255 in eighths) and the backdrop blurred by
// ~13 pt (across, in quarters), plus a small table of their brightness. Dark: black gives 29, a white
// field 175, white text on black only ~100. Light: white 253, a black field 90, black text on
// white ~200. What is behind keeps its shapes and colours without competing with the labels.
const vec3 kW = vec3(0.2126, 0.7152, 0.0722);
const float darkTone[45] = float[45](
    -12.8,  -9.4,  -6.8,  -3.4,   0.6,
     10.6,  26.9,  29.5,  34.3,  39.5,
     19.7,  56.6,  67.3,  72.3,  78.4,
     26.3,  74.0, 103.3, 109.4, 117.2,
     37.4,  85.4, 127.2, 143.7, 156.3,
     47.6,  95.7, 142.1, 174.6, 194.2,
     58.7, 106.7, 152.9, 197.5, 225.9,
     69.9, 118.3, 164.0, 208.6, 246.8,
     81.2, 129.4, 176.3, 219.2, 255.2);
const float darkLevel[15] = float[15](
    42.1,  34.2,  23.8,   33.7,  21.1,   2.0,   22.8,   3.1, -27.7,
    20.5, -17.3, -60.9,   15.7, -32.2, -80.9);
const float lightTone[45] = float[45](
     37.7,  89.7, 124.7, 172.5, 219.9,
     66.5, 110.8, 148.5, 186.4, 225.6,
     94.9, 124.3, 159.8, 195.5, 230.8,
    127.6, 145.4, 169.8, 203.5, 235.8,
    159.1, 171.1, 186.1, 211.3, 241.2,
    186.5, 194.0, 200.4, 217.2, 247.2,
    209.9, 218.8, 228.6, 235.6, 251.9,
    230.6, 237.5, 244.0, 247.7, 254.9,
    250.4, 254.8, 259.7, 262.9, 261.3);
const float lightLevel[15] = float[15](
    52.5,  14.8, -17.6,   23.0,   2.6, -14.9,    9.5,  -6.6, -11.0,
     1.3, -10.6, -17.0,   -5.8, -10.0, -10.2);
float tone(bool dark, float near, float wide) {
    float y = clamp(near, 0.0, 1.0) * 8.0, x = clamp(wide, 0.0, 1.0) * 4.0;
    int r = int(min(floor(y), 7.0)), c = int(min(floor(x), 3.0)), k = r * 5 + c;
    vec4 v = dark ? vec4(darkTone[k], darkTone[k + 1], darkTone[k + 5], darkTone[k + 6])
                  : vec4(lightTone[k], lightTone[k + 1], lightTone[k + 5], lightTone[k + 6]);
    vec2 h = mix(v.xz, v.yw, x - float(c));
    return mix(h.x, h.y, y - float(r));
}
float toneLevel(bool dark, float near, float wide) {
    float y = clamp(near, 0.0, 1.0) * 4.0, x = clamp(wide, 0.0, 1.0) * 2.0;
    int r = int(min(floor(y), 3.0)), c = int(min(floor(x), 1.0)), k = r * 3 + c;
    vec4 v = dark ? vec4(darkLevel[k], darkLevel[k + 1], darkLevel[k + 3], darkLevel[k + 4])
                  : vec4(lightLevel[k], lightLevel[k + 1], lightLevel[k + 3], lightLevel[k + 4]);
    vec2 h = mix(v.xz, v.yw, x - float(c));
    return mix(h.x, h.y, y - float(r));
}
vec3 playbackGlass(vec3 near, vec3 wide, bool dark) {
    float ln = dot(near, kW), lw = dot(wide, kW);
    vec3 n = dark ? near : vec3(ln) + (near - vec3(ln)) * 1.5;
    return clamp((vec3(tone(dark, n.r, wide.r), tone(dark, n.g, wide.g), tone(dark, n.b, wide.b))
                  + vec3(toneLevel(dark, ln, lw))) / 255.0, 0.0, 1.0);
}
// The toolbar's and the navigation bar's small, dimmer labels need more than the playback
// bar gives them over bright pictures: never over 0.36, eased in from 0.22, hue kept.
vec3 heldForSmallText(vec3 c) {
    float l = max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 0.0001);
    return l <= 0.22 ? c : c * ((0.22 + 0.14 * (1.0 - exp(-(l - 0.22) / 0.14))) / l);
}
// The same in light, with dark labels: never under 0.78; the dark part is lifted toward
// white, eased in from 0.88, so a plain page behind it changes nothing.
vec3 heldForText(vec3 c, float amount) {
    float l = max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 0.0001);
    float lifted = l >= 0.88 ? l : 0.88 - 0.10 * (1.0 - exp(-(0.88 - l) / 0.10));
    return mix(c, vec3(1.0), clamp((lifted - l) / max(1.0 - l, 0.0001), 0.0, 1.0) * amount);
}
vec3 gamutSafe(vec3 c, float luma) {
    float top = max(max(c.r, c.g), c.b);
    if (top <= 1.0 || top - luma < 0.0001) return c;
    return vec3(luma) + (c - vec3(luma)) * ((max(1.0, luma) - luma) / (top - luma));
}
// Lab only (tab bar, its selection pill and its lens): where the flat side of
// the reference capsules meets the round end, the outline does not switch from
// straight to circular at one point. It starts to bend ~0.3 radii before that
// point and rejoins the circle ~0.5 radii (30 degrees) after it, lying inside an
// exact capsule by up to 1.6 % of the radius just past it. Measured along the
// outline of all three in the 3x recording (px inside a capsule of the same
// box, every 8 px from 32 px before the point):
//   pill (r 81)   0.1 0.3 0.7 0.9 1.3 1.4 1.2 0.7 0.4 0.1
//   bar  (r 93)   0.1 0.2 0.4 1.0 1.1 1.4 1.1 0.7 0.3 0.0
//   lens (r 110)  0.2 0.4 0.9 1.3 1.5 1.8 1.7 1.6 1.0 0.9, 0 from 64 px
// The sides are exact circles. The bar's own junction is a quarter deeper and
// rejoins the circle later (its top edge, px below the flat top at 56..112 px
// from the end: 7.9 5.2 3.4 2.2 1.3 1.1 0.4 0.3; a capsule: 7.0 4.5 2.4 0.9 0.1 0).
// shape = depth as a share of the radius, squared width after the deepest point.
// Returned in points, to add to the distance.
float capsuleJunction(vec2 p, vec2 halfSize, vec2 shape) {
    bool wide = halfSize.x >= halfSize.y;
    vec2 hs = wide ? halfSize : halfSize.yx;
    vec2 ap = wide ? abs(p) : abs(p.yx);
    float r = max(hs.y, 0.01);
    float flatHalf = hs.x - r;
    float along = ap.x - flatHalf;
    // Deepest 0.14 radii past the point; half depth 0.25 radii before it and 0.19 after.
    float s = (along <= 0.0 ? along : r * atan(along, max(ap.y, 0.0001))) / r - 0.14;
    // A circle has no flat side to join.
    return shape.x * r * exp(-s * s / (s < 0.0 ? 0.09 : shape.y)) * clamp(flatHalf / (0.4 * r), 0.0, 1.0);
}
float roundedDistance(vec2 p, vec2 halfSize, float radius) {
    float r = clamp(radius, 0.0, min(halfSize.x, halfSize.y));
    if (r < 0.01) { vec2 q=abs(p)-halfSize; return length(max(q,vec2(0)))+min(max(q.x,q.y),0.0); }
    float capsule = smoothstep(0.85, 1.0, r / max(min(halfSize.x,halfSize.y),0.01));
    float extent = min(r * mix(1.5,1.0,capsule), min(halfSize.x,halfSize.y));
    // Continuous corners for rounded rectangles; a true capsule / circle (the
    // radius is half the short side) has exact semicircular ends, as in Apple's
    // capsule controls. 2.2 left them visibly squarish.
    float power = mix(3.0,2.0,capsule);
    // Lab only (control lens and thumbs, flatBevel < 0): like the tab bar's shapes,
    // the reference thumbs are capsules with exact circular ends and a continuous
    // junction to the flat sides (px inside a capsule of the same box along the
    // outline, every 8 px from 24 px before the junction; ends 0):
    //   slider thumb (r 36)  0.0 0.1 0.2 0.6 0.4 0.1     switch thumb (r 35)  0.0 0.0 0.2 0.6 0.5 0.2
    //   slider lens  (r 56)  0.3 0.7 1.0 1.7 1.1 0.7 0.3
    // The superellipse used before (2.15 / 1.05) bulged 0.5..1.1 px outward on the
    // ends instead and had no junction.
    if (flatBevel < 0.0 && capsule > 0.5) {
        vec2 q = abs(p) - halfSize + r;
        float exact = length(max(q, vec2(0))) + min(max(q.x, q.y), 0.0) - r;
        return exact + capsuleJunction(p, halfSize, vec2(mix(0.0165, 0.019, clamp(-flatBevel, 0.0, 1.0)), 0.06));
    }
    vec2 q = abs(p) - halfSize + extent;
    vec2 v = max(q,vec2(0)) / extent;
    float norm = pow(pow(v.x,power)+pow(v.y,power),1.0/power);
    return (norm-1.0)*extent + min(max(q.x,q.y),0.0);
}
// How far the bevel bends the view at `inside` points from the outline (the same optics as in main).
vec2 bevelBend(float inside, float bevel, vec2 normal, vec2 slope, float depth) {
    float t = clamp(inside / max(bevel, 1.0), 0.0, 1.0);
    float lateral = 1.0 - t * t * (3.0 - 2.0 * t);
    vec3 n = normalize(vec3(normal * lateral + slope, max(sqrt(max(0.0, 1.0 - lateral * lateral)), 0.03)));
    vec3 ray = refract(vec3(0.0, 0.0, -1.0), n, 1.0 / optics.x);
    return ray.xy / max(-ray.z, 0.15) * depth;
}
// The second of two fused shapes: a circle, or lying a capsule (a label turning into a drop).
// Or a row of up to four circles (the lab's PadSearch.qml): capsuleOne = where they are, capsuleThree = the height of
// their middle, the radius, how they join, how many.
float secondDistance(vec2 local) {
    if (capsuleThree.w > 0.5) {
        float row = 10000.0;
        for (int i = 0; i < 4; ++i) {
            if (float(i) >= capsuleThree.w) break;
            float one = length(local - vec2(capsuleOne[i], capsuleThree.x)) - capsuleThree.y;
            float h = max(capsuleThree.z - abs(row - one), 0.0) / capsuleThree.z;
            row = min(row, one) - h * h * capsuleThree.z * 0.25;
        }
        return row;
    }
    float r = shapeB.w * 0.5;
    if (shapeB.z <= shapeB.w) return length(local - shapeB.xy - shapeB.zw * 0.5) - shapeB.z * 0.5;
    vec2 q = local - shapeB.xy - shapeB.zw * 0.5;
    q.x = max(abs(q.x) - (shapeB.z * 0.5 - r), 0.0);
    return length(q) - r;
}
float distanceToPanel(vec2 p, vec2 halfSize, float radius) {
    if (capsuleConfig.x > 0.5) {
        vec4 shapes[6] = vec4[6](capsuleOne, capsuleTwo, capsuleThree, capsuleFour, capsuleFive, capsuleSix);
        vec2 local = p + halfSize;
        float d = 10000.0;
        // z = -2: a chain (the download search field and its buttons): every
        // shape joins the ones before it, the first two by y, the rest by w.
        bool chain = capsuleConfig.z < -1.5;
        for (int i=0; i<6; ++i) {
            if (float(i) >= capsuleConfig.x) break;
            vec4 s = shapes[i];
            // An empty capsule is a point at the origin; fusing with it grows a horn.
            if (s.z < 0.01 || s.w < 0.01) continue;
            float b = roundedDistance(local-s.xy-s.zw*0.5, s.zw*0.5, s.w*0.5);
            // The launcher's tab bar (capsuleFour (-1, ·, ·, 1), at most two
            // shapes): the lab tab bar's continuous junction of the circular
            // ends to the flat sides, from the recording (a circle gets none).
            if (capsuleConfig.x < 2.5 && capsuleFour.x < -0.5 && capsuleFour.w > 0.5)
                b += capsuleJunction(local-s.xy-s.zw*0.5, s.zw*0.5, vec2(0.0205, 0.11));
            bool neighbour = abs(float(i)-capsuleConfig.z)<0.1 || abs(float(i-1)-capsuleConfig.z)<0.1;
            float k = chain ? (i == 1 ? capsuleConfig.y : capsuleConfig.w)
                            : neighbour ? capsuleConfig.y*capsuleConfig.w : 0.0;
            if (i>0 && k>0.001) {
                float h = max(k-abs(d-b),0.0)/k;
                d = min(d,b)-h*h*k*0.25;
            } else d = min(d,b);
        }
        // A chain never grows past its first shape's height: smooth unions of
        // shapes lying on top of each other add up, and bulged out of the field.
        if (chain) d = max(d, abs(local.y - capsuleOne.y - capsuleOne.w * 0.5) - capsuleOne.w * 0.5);
        return d;
    }
    if (fusionConfig.x > 0.5) {
        vec2 local = p + halfSize;
        float a = roundedDistance(local-shapeA.xy-shapeA.zw*0.5,shapeA.zw*0.5,fusionConfig.z);
        float b = secondDistance(local);
        float k = fusionConfig.y;
        float h = max(k-abs(a-b),0.0)/k;
        float both = min(a,b)-h*h*k*0.25;
        // A row never grows past the height of the field it comes out of.
        return capsuleThree.w > 0.5 ? max(both, abs(local.y - shapeA.y - shapeA.w * 0.5) - shapeA.w * 0.5) : both;
    }
    if (circularShape > 0.5) return length(p)-min(halfSize.x,halfSize.y);
    float shape = roundedDistance(p,halfSize,radius);
    // Only in the lab's tab bar modes (no capsule row): launcher glass passes real
    // shapes in capsuleTwo / capsuleFour and must keep its plain outline.
    if (capsuleConfig.x < 0.5 && capsuleFour.w > 0.5) shape += capsuleJunction(p, halfSize, vec2(0.0205, 0.11));
    else if (capsuleConfig.x < 0.5 && capsuleTwo.w > 0.5) shape += capsuleJunction(p, halfSize, vec2(0.0165, 0.06));
    return shape;
}
// The outline the iPad's glass bends along: its corners reach 2 radii along the sides, those of the
// shape itself 1.5 (fitted: 5.6 of 255 off over a photo, 7.6 with the shape's own outline).
float padRounded(vec2 p, vec2 halfSize, float radius) {
    float shortHalf = min(halfSize.x, halfSize.y);
    float r = clamp(radius, 0.01, shortHalf);
    float capsule = smoothstep(0.85, 1.0, r / max(shortHalf, 0.01));
    float extent = min(r * mix(2.0, 1.0, capsule), shortHalf);
    float power = mix(3.0, 2.0, capsule);
    vec2 q = abs(p) - halfSize + extent;
    vec2 v = max(q, vec2(0)) / extent;
    return (pow(pow(v.x, power) + pow(v.y, power), 1.0 / power) - 1.0) * extent + min(max(q.x, q.y), 0.0);
}
float padDistance(vec2 p, vec2 halfSize, float radius) {
    if (fusionConfig.x > 0.5) {
        vec2 local = p + halfSize;
        float a = padRounded(local - shapeA.xy - shapeA.zw * 0.5, shapeA.zw * 0.5, fusionConfig.z);
        float b = secondDistance(local);
        float k = fusionConfig.y;
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }
    // Not through distanceToPanel: four more copies of its loop, and the Direct3D compiler dies (qsb does not notice).
    if (circularShape > 0.5) return length(p) - min(halfSize.x, halfSize.y);
    return padRounded(p, halfSize, radius);
}
void main() {
    vec2 size = max(surfaceSize, vec2(1));
    vec2 localPixel = qt_TexCoord0 * (size + vec2(24.0)) - vec2(12.0);
    vec2 screenScale = panelRect.zw / size;
    vec2 screenUV = (panelRect.xy + localPixel * screenScale) / max(viewportSize, vec2(1.0));
    vec2 p = localPixel - size * 0.5;
    float radius = min(cornerRadius, min(size.x,size.y)*0.5);
    float d = distanceToPanel(p,size*0.5,radius);
    // The way out of the shape, over one point. Once for all: every call is a copy of the whole outline to the
    // Direct3D compiler, and twenty of them took it half a minute (the first start after each change).
    vec2 outward = vec2(distanceToPanel(p + vec2(0.5, 0.0), size * 0.5, radius) - distanceToPanel(p - vec2(0.5, 0.0), size * 0.5, radius),
                        distanceToPanel(p + vec2(0.0, 0.5), size * 0.5, radius) - distanceToPanel(p - vec2(0.0, 0.5), size * 0.5, radius));
    float aa = max(fwidth(d),0.65);
    // The launch bar takes the iPad playback bar's edge whole: outline, refraction, light, shadow.
    bool playbackBar = cardStyle.z < -1.5 && cardStyle.z > -2.5 && flatBevel > -0.001;
    // Light: sharper still, or the bright edge covers the dark hairline outside it.
    if (playbackBar) aa = max(fwidth(d) * mix(0.5, 0.75, darkAppearance), 0.12);
    // Lab only: the tab bar itself (capsuleFour.w = 1, .z = strength). Its edge
    // is as sharp as the display allows, with a dark hairline just outside the
    // left and right ends (5..15 of 255 over a 21 backdrop in the 3x recording).
    // The launcher's bar is a capsule row (fused with its search button) and asks
    // for the same edge with capsuleFour = (-1, 0, strength, 1).
    bool tabBar = (capsuleConfig.x < 0.5 || capsuleFour.x < -0.5) && capsuleFour.w > 0.5;
    float barHair = 0.0;
    // iPad glass (capsuleSix.w = -1 while no capsule row is in use; controls/TabletGlass.qml): a dark
    // hairline half a point wide just outside, on the sides more than above and below.
    bool pad = capsuleConfig.x < 0.5 && capsuleSix.w < -0.5;
    if (pad && d > -1.0) {
        float gx = outward.x;
        // One pixel of the screen, as strong on a 1x monitor as on the iPad (a line half a point wide
        // spread over a whole point is hardly there). Over Settings' plain grey: 27..30 % on the sides,
        // 9..11 % above and below.
        float onePixel = clamp(fwidth(d), 0.4, 1.0);
        barHair = mix(mix(0.11, 0.05, darkAppearance), mix(0.31, 0.45, darkAppearance), min(gx * gx, 1.0))
                * exp(-pow((d - 0.5 * onePixel) / (0.6 * onePixel), 2.0)) * capsuleSix.z;
    }
    if (tabBar) {
        aa = max(fwidth(d) * 0.75, 0.12);
        float gx = outward.x;
        float gy = outward.y;
        float sideways = gx * gx / max(gx * gx + gy * gy, 0.0001);
        // The reference bar's ends go straight from the hairline (5) to the bar (42) in one
        // 3x pixel and lie 0.7 px further out than a 388 pt capsule drawn here did.
        d -= 0.2 * sideways * sideways;
        barHair = 0.75 * exp(-pow((d - 0.2) / 0.25, 2.0)) * sideways * sideways * step(0.0, d);
    }
    // The playback bar, light: a dark hairline half a point wide just outside, 11 % along the
    // sides, 24 % at the ends.
    float barShadow = 0.0;
    if (playbackBar && d > -1.0) {
        float gx = outward.x;
        float gy = outward.y;
        // At least a pixel wide (and as much fainter), or it breaks into dashes round the ends.
        float hairWidth = max(0.3, 0.5 * fwidth(d));
        barHair = mix(0.11, 0.24, min(gx * gx, 1.0)) * 0.3 / hairWidth * exp(-pow((d - 0.25) / hairWidth, 2.0)) * (1.0 - darkAppearance);
        // Its shadow: 2 of 255 on white, only below, gone 12 pt away.
        barShadow = 0.009 * (1.0 - smoothstep(4.0, 11.5, max(d, 0.0))) * clamp(gy, 0.0, 1.0);
        // Over a white page the glass is white on white and only these two show it. At the
        // recording's strength they are lost on a desktop display (user, 2026-12-12): there
        // the line is two to three times as dark and the shadow goes all round.
        float overWhite = (1.0 - darkAppearance)
            * smoothstep(0.80, 0.96, dot(textureLod(blurredSource, clamp(screenUV, vec2(0.001), vec2(0.999)), 0.0).rgb, vec3(0.2126, 0.7152, 0.0722)));
        float whiteHair = mix(0.17, 0.25, min(gx * gx, 1.0)) * sqrt(0.5 / hairWidth) * exp(-pow((d - 0.25) / hairWidth, 2.0));
        barHair = mix(barHair, max(barHair, whiteHair), overWhite);
        float whiteShadow = 0.042 * exp(-max(d, 0.0) / 4.5) * (1.0 - smoothstep(6.0, 11.5, max(d, 0.0))) * (0.65 + 0.35 * gy);
        barShadow = mix(barShadow, whiteShadow, overWhite);
    }
    // Lab only (control lens): a dark hairline right outside the lifted lens, on its round
    // ends only (reference switch lens, of 255 over a backdrop of 28, going round the end from
    // the flat side: 27 19 13 8 7; the same above and below; nothing along the flat sides).
    // Right under the flat underside the cast shadow is lighter (-1 at the edge, -4 at 4 pt,
    // -6 from 8 pt on), which the lens-shaped shadow item cannot do: add that light back here.
    float lensLift = 0.0, lensContact = 0.0;
    if (flatBevel < 0.0 && d > -1.0 && d < 12.0) {
        float gx = outward.x;
        float gy = outward.y;
        float len = max(length(vec2(gx, gy)), 0.0001);
        float endward = smoothstep(0.15, 0.8, abs(gx) / len), under = max(gy, 0.0) / len;
        float lensAmount = clamp(-flatBevel, 0.0, 1.0);
        // Light-mode recording: the line is a light grey on white (178..206 of 255), not near-black.
        barHair = mix(0.30, 0.6, darkAppearance) * lensAmount * exp(-pow((d - 0.3) / 0.35, 2.0)) * endward * step(0.0, d);
        lensLift = 0.018 * lensAmount * exp(-max(d, 0.0) / 3.0) * under * under * under * under;
        // The switch (it shrinks its picture, optics.w < 1): as light an edge as the slider's (user, 2026-12-26),
        // one pixel of the screen however large the switch is drawn. The iPad's line, over its near-black
        // panel, is a point wide and 45 to 78 % darker: over a bright picture that was a black frame.
        if (optics.w < 0.95) {
            float px = clamp(fwidth(d), 0.4, 1.0);
            barHair = mix(mix(0.0, 0.10, darkAppearance), mix(0.08, 0.14, darkAppearance), endward) * lensAmount
                    * exp(-pow((d - 0.5 * px) / (0.6 * px), 2.0)) * step(-0.2, d);
        }
        // Light, iPad 2026-12-26 (the slider's lens over a white panel): a grey line all round, 24 % darker,
        // half a point above, a whole one below; as wide as a pixel here.
        if (darkAppearance < 0.5) {
            float px = clamp(fwidth(d), 0.4, 1.0);
            barHair = mix(0.20, 0.17, endward) * lensAmount * exp(-pow((d - 0.5 * px) / (0.6 * px), 2.0)) * step(-0.2, d);
        }
        // Its shadow, dark, iPad 2026-12-26: it sets in within 2 pt of the lens.
        if (optics.w < 0.95 && darkAppearance > 0.5) {
            lensLift = 0.009 * lensAmount * exp(-max(d, 0.0) / 1.2) * under * under;
            // On the track beside it: 8 % at 1 pt, 3 at 3, 1 at 5.
            lensContact = 0.13 * lensAmount * exp(-max(d, 0.0) / 2.1) * endward;
        }
    }
    float coverage = 1.0-smoothstep(-aa,aa,d);
    // Separate contact and diffuse shadows give the thin material some lift.
    float shadowDistance = distanceToPanel(p - vec2(0.0, 2.0), size * 0.5, radius);
    float shadow = (0.045 * exp(-max(shadowDistance, 0.0) / 2.0)
                  + 0.018 * exp(-max(shadowDistance, 0.0) / 3.0));
    shadow *= 1.0 - smoothstep(7.0, 11.0, max(d, 0.0));
    shadow *= appearance.z;
    // The lifted control lens has no contact shadow of its own (the lab draws its cast shadow).
    shadow *= 1.0 - clamp(-flatBevel, 0.0, 1.0);
    if (playbackBar) shadow = barShadow * appearance.z;
    shadow += lensContact;
    float outsideShadow = shadow * (1.0 - coverage);
    if (coverage <= 0.0) {
        fragColor = vec4(vec3(lensLift * (1.0 - barHair)), outsideShadow + barHair * (1.0 - outsideShadow)) * qt_Opacity;
        return;
    }
    if (reduceTransparency > 0.5) {
        vec3 solid = mix(vec3(0.94), vec3(0.12), darkAppearance);
        float edge = strokeWidth > 0.0 ? smoothstep(-strokeWidth-aa, -strokeWidth+aa, d) : 0.0;
        solid = strokeColor.rgb * edge + solid * (1.0 - strokeColor.a * edge);
        fragColor = vec4(solid * coverage, coverage + outsideShadow) * qt_Opacity;
        return;
    }
    // Lab only: the tab bar's selection (dark pill at rest, clear lens when
    // pressed). The capsule-row uniforms are free when no row is drawn:
    //   capsuleOne   = lens amount 0..1, pill shade, refraction zone pt, the rim's look-in pt
    //   capsuleTwo   = centre lift, rim light, edge shade, 1 (the mode switch)
    //   capsuleThree = the bar's rectangle in the viewport; capsuleFour.x = its radius
    // sharpSource is the scene without the bar, blurredSource the bar alone.
    bool tabLens = capsuleConfig.x < 0.5 && capsuleTwo.w > 0.5;
    if (tabLens) {
        vec2 n = normalize(vec2(
            outward.x,
            outward.y) + vec2(0.00001));
        float inner = max(-d, 0.0);
        float amount = clamp(capsuleOne.x, 0.0, 1.0);
        // Measured on the held lens (3x recording; in the lens's own points here,
        // 3.114 px each as the pressed bar is 1.038 times enlarged). A point `depth`
        // inside the outline shows what lies `seen` inside the outline, along the
        // normal. Two branches, the larger of the two (rounded where they meet):
        //  - the rim: 0.9 pt in, every colour sees what lies capsuleOne.w (4.15 pt)
        //    in - the bar's edge under the flat top - nearer the outline up to 1 pt
        //    more, deeper in less. How fast it falls depends on the colour: green
        //    2.2 pt per pt, the colour that leads 0.33, the other end of the
        //    spectrum 15 (a cliff). What it shows there is the bar's body, not the
        //    bar's bright edge line (46..70 of 255, not 100+).
        //    Which end leads turns with the outline, in point symmetry: red at the
        //    top left and bottom right, blue at the other two corners; on the flat
        //    top and bottom no colour leads.
        //  - the body: what lies further out, 2.4 pt at 3.3 pt in, 3.2 at 5.5,
        //    3.5 at 8 (the bar's edge shows 7.9 pt in, and stays a straight line
        //    almost to the band's end, with the backdrop above it: the dark bands),
        //    up to 4.2 at 11 pt and back to nothing by 14 pt: labels are not
        //    displaced. The trailing colour up to 0.35 pt less around 4.5 pt in.
        // Read off columns through the top left band end, where the bar's edge is
        // D inside the outline (depths between which each colour is dark):
        //   D 4.15 (flat top)  all colours 0.95 .. 7.9 (blue .. 7.0, faintly)
        //   D 3.2              green 1.0 .. 6.7, red 2.7 .. 6.7
        //   D 1.9              green 2 .. 4.6 (half dark from 1.2), blue 1.2 .. 4.0, red never
        //   D 0.7              only blue, at 1.2
        // so a band does not end bluntly: toward its end a bar-coloured layer under
        // the rim thickens (bar colour, then olive where only blue is dark, then red
        // where only red still sees the bar) and the band closes to a point where
        // the bar's edge line, bent up, meets it.
        float zoneScale = max(capsuleOne.z, 1.0) / 14.0;
        float depth = inner / zoneScale;
        float outward = min(3.6 * (1.0 - exp(-(depth - 1.0) / 1.6)),
                            (3.5 + 0.7 * smoothstep(8.0, 11.0, depth)) * (1.0 - smoothstep(11.0, 14.0, depth)));
        float trailing = 0.35 * smoothstep(1.5, 4.0, depth) * (1.0 - smoothstep(5.0, 8.0, depth));
        float seenBody = depth - outward;
        float leading = clamp(n.x * sign(n.y) * 8.0, -1.0, 1.0);
        // Deeper in only the blue end of the spectrum is displaced less (up to ~1 pt):
        // the bar's edge inside the lens has a dim navy line, 3 px wide and +15 of 255
        // in blue, on its band side, and hardly any red on the other.
        vec2 split = n * 0.2 * max(outward, 0.0) * zoneScale * amount;
        vec2 view = max(viewportSize, vec2(1.0));
        vec2 lo = 0.5 / max(sharpTextureSize, vec2(1));
        vec2 at = panelRect.xy + localPixel * screenScale;
        // Eleven taps across the split, weighted as a spectrum (blue .. red): the
        // fringes are soft gradients, not three displaced copies.
        vec3 c = vec3(0.0);
        vec3 fa = vec3(0.0);
        vec3 fc = vec3(0.0);
        vec3 total = vec3(0.0);
        for (int k = 0; k < 11; ++k) {
            float t = float(k - 5) / 5.0;
            vec3 w = max(vec3(0.0), vec3(1.0) - abs(vec3(t) - vec3(0.7, 0.0, -0.7)) / 0.7);
            float lead = clamp(t * leading / 0.7, -1.0, 1.0);
            float seenRim = capsuleOne.w + min(1.05, 0.33 * exp(1.9 * (1.0 - lead)) * (0.9 - depth));
            float seenDeep = seenBody + trailing * max(-lead, 0.0);
            float seen = 0.5 * (seenRim + seenDeep + sqrt((seenRim - seenDeep) * (seenRim - seenDeep) + 0.64));
            float byRim = smoothstep(-0.4, 0.4, seenRim - seenDeep);
            vec2 shift = n * (depth - seen) * zoneScale * amount;
            vec2 q = at + (shift + split * t * t * t * t * t * (t < 0.0 ? 1.0 : 0.25)) * screenScale;
            vec2 uv = clamp(q / view, lo, vec2(1.0) - lo);
            // The bar is composed here with a crisp edge of its own: its soft
            // antialiased edge would be smeared over the enlarging zone.
            float barD = roundedDistance(q - capsuleThree.xy - capsuleThree.zw * 0.5, capsuleThree.zw * 0.5, capsuleFour.x);
            float barEdge = max(fwidth(barD) * 0.75, 0.04);
            float barCover = 1.0 - smoothstep(-barEdge, barEdge, barD);
            vec4 bar = texture(blurredSource, clamp((q - n * 1.5 * byRim * zoneScale * amount * screenScale) / view, lo, vec2(1.0) - lo));
            // Launcher: inside the bar the lens shows the bar's body (not its bright
            // edge line, which would read as a second shell); where it reaches past
            // the bar (taller when held or flying, past an end when pulled) it shows
            // what lies behind the bar, as the iPad's does: black over a black page.
            vec2 inset = vec2(8.0);
            vec2 bodyAt = clamp(q, capsuleThree.xy + inset, capsuleThree.xy + capsuleThree.zw - inset);
            vec4 body = texture(blurredSource, clamp(bodyAt / view, lo, vec2(1.0) - lo));
            vec3 barColor = body.a > 0.05 ? body.rgb / max(body.a, 0.2) : bar.rgb / max(bar.a, 0.2);
            vec3 seenColor = mix(texture(sharpSource, uv).rgb, barColor, barCover);
            // What the rim shows of the bar is a little dimmer than the bar (red layer 49..57 over a bar of 63).
            seenColor *= 1.0 - 0.15 * byRim * amount;
            vec4 label = texture(foregroundSource, uv);
            c += w * seenColor;
            fa += w * label.a;
            fc += w * label.rgb;
            total += w;
        }
        c /= total;
        fa /= total;
        fc /= total;
        // Resting pill: the bar seen darker (26 over 46 of 255), no outline; over
        // black the iPad's is 12 in a 29 bar, a step down rather than a ratio.
        vec3 pill = max(min(c * (1.0 - capsuleOne.y), c - vec3(capsuleOne.y * 0.153)), vec3(0.0));
        // Light (iPad Music over green, glass -> pill): (35,206,131) -> (0,183,97) and
        // (37,199,127) -> (0,174,93): 29 of 255 darker and the colour 1.14 times as strong.
        float glassAt = dot(c, vec3(0.2126, 0.7152, 0.0722));
        vec3 lightPill = clamp(c + (capsuleOne.y / 0.10) * ((c - vec3(glassAt)) * 0.14 - vec3(0.114)), 0.0, 1.0);
        c = mix(lightPill, pill, darkAppearance);
        float pillLuma = dot(c, vec3(0.2126, 0.7152, 0.0722));
        // Held lens: the same colour as the bar, lighter toward the middle
        // (+12 of 255 at the centre, -4 at the left and right ends), rising a
        // little faster than a parabola from the ends; from the top and bottom edges it is
        // complete ~20 pt in, so the dark bands stay dark.
        float relX = p.x / max(size.x * 0.5, 1.0);
        float body = smoothstep(0.0, 20.0, size.y * 0.5 - abs(p.y));
        c += vec3((capsuleTwo.x * (1.0 - pow(abs(relX), 2.5)) - capsuleTwo.z) * body * amount);
        // The selected (bold, enlarged) labels live inside the lens only.
        // Light: over a darker pill the accent is darker too, (0,69,174) for the accent
        // (0,122,255) on a pill of luma 0.54; unchanged on a white one.
        fc *= mix(mix(1.0, 0.64, smoothstep(0.88, 0.54, pillLuma)), 1.0, darkAppearance);
        if (foregroundAmount > 0.001)
            c = c * (1.0 - fa * foregroundAmount) + fc * foregroundAmount;
        // Outline. On the top and bottom edges a bright line 0.4 pt inside
        // (about +50 of 255) with a short red tail under it; nothing bright on
        // the sides, where the glass is slightly yellow near the edge instead.
        float topBottom = n.y * n.y;
        float lineAt = inner - 0.55;
        float line = lineAt < 0.0 ? exp(-pow(lineAt / 0.2, 2.0)) : exp(-lineAt / 0.42);
        // Reference rows from the edge: 103/112/97, 75/72/60, 47/44/32, 38/32/32 over 22.
        vec3 lineTint = mix(vec3(1.0, 0.95, 0.76), vec3(1.0, 0.70, 0.62), clamp(lineAt / 0.9, 0.0, 1.0));
        // Only where the edge is level: 103..112 on the flat top, 75 where the outline has
        // turned 7 degrees, 49..70 (no line left) at 18 degrees.
        float level = exp(-max(abs(n.x) - 0.04, 0.0) / 0.1);
        c += lineTint * 0.19 * line * level * topBottom * topBottom * capsuleTwo.y * amount;
        // Where the line has gone the outermost layer is green (43/63/45, 49/70/48).
        c.rb *= 1.0 - 0.2 * exp(-inner / 0.9) * (1.0 - level) * smoothstep(0.2, 0.6, topBottom) * amount;
        // A faint green flank right inside the top and bottom rim (reference: G +10..20 over R, B).
        c.g += 0.065 * exp(-inner / 0.9) * smoothstep(0.2, 0.6, topBottom) * capsuleTwo.y * amount;
        // Sides (reference columns inward from the edge: 39/35/36, 53/49/50, 61/53/47,
        // 63/55/49, 62/61/49 over 63): reddish right at the edge, then orange, then yellow.
        c.b *= 1.0 - 0.20 * amount * exp(-inner / 1.6) * (1.0 - topBottom);
        c.g *= 1.0 - 0.12 * amount * exp(-inner / 1.0) * (1.0 - topBottom);
        // A dark hairline all round, right on the edge, darkening what is outside as well.
        float crisp = max(fwidth(d) * 0.75, 0.12);
        float cover = 1.0 - smoothstep(-crisp, crisp, d);
        float hair = (0.52 + 0.10 * topBottom) * amount * exp(-pow((d + 0.05 - 0.1 * topBottom) / (0.22 + 0.14 * topBottom), 2.0));
        c *= 1.0 - hair;
        fragColor = vec4(clamp(c, 0.0, 1.0) * cover, cover + hair * (1.0 - cover)) * qt_Opacity;
        return;
    }
    vec2 normal = normalize(vec2(
        outward.x,
        outward.y) + vec2(0.00001));
    float inside = max(-d,0.0);
    float bevel = min(optics.y, min(size.x, size.y) * 0.30);
    float t = clamp(inside / max(bevel, 1.0), 0.0, 1.0);
    float rim = 1.0 - smoothstep(0.0, 1.0, t);
    // Circular bevel normal. Flat centres have zero lateral refraction.
    // Ease the join into the flat centre; avoid a visible ring at the bevel end.
    float lateral = 1.0 - t * t * (3.0 - 2.0 * t);
    float vertical = sqrt(max(0.0, 1.0 - lateral * lateral));
    // Press increases lens depth near the pointer, without moving the label
    // or changing the control's hit region. No idle/time-driven animation.
    vec2 pointerDelta = localPixel - interaction.xy;
    float pointerFalloff = exp(-dot(pointerDelta, pointerDelta) / (2.0 * touch.y * touch.y)) * touch.x;
    float pressure = interaction.w * pointerFalloff;
    // A local depression changes the optical normal, including the flat face.
    // Pointer easing supplies the viscous lag; no continuously ticking shader.
    // Fixed reflection: hovering no longer moves light or tilts the surface;
    // pressing still deforms it (that is touch feedback, not a reflection).
    float followPointer = 1.0 - step(0.5, staticReflection);
    vec2 touchSlope = pointerDelta / touch.y * pointerFalloff
                    * (0.045 * interaction.z * followPointer + 0.16 * interaction.w);
    vec3 surfaceNormal = normalize(vec3(normal * lateral + touchSlope, max(vertical, 0.03)));
    vec3 ray = refract(vec3(0.0, 0.0, -1.0), surfaceNormal, 1.0 / optics.x);
    // Thick glass (a bevel over 21 pt) bends further than the usual 26 pt.
    float lensDepth = min(bevel * 1.8, max(26.0, bevel * 1.25)) * refractionStrength;
    vec2 displacement = ray.xy / max(-ray.z, 0.15) * lensDepth * (1.0 + 0.25 * pressure) * refractionDirection;
    // The playback bar: what is seen 1.25 2.25 3.25 4.25 5.25 7.25 10.25 pt inside the edge lies
    // 19 15.5 12.5 10 8 5 2 pt further in, the same in both recordings.
    if (playbackBar) {
        float lift = 23.2 * pow(max(1.0 - inside / 16.0, 0.0), 2.6) * refractionStrength;
        displacement = -normal * min(lift, min(size.x, size.y) * 0.5) * refractionDirection
                     + touchSlope * -lensDepth * 0.3;
    }
    vec2 halfTexel = 0.5 / max(sharpTextureSize, vec2(1));
    vec2 zoomOffset = (localPixel-size*0.5) * (1.0/optics.w-1.0);
    // A pressed lens squeezes what is behind it vertically and enlarges it
    // sideways: the bar looks lower inside the lens, its contents bigger.
    zoomOffset.x *= 1.0 - 1.36 * max(flatBevel, 0.0);
    // Control lens (flatBevel < 0; its magnitude fades the mode in). Measured
    // on the reference at native resolution:
    //  - the picture is continuous across the outline: nothing jumps at the rim;
    //  - in the last ~8 % of the half height the glass samples far inward
    //    (up to ~0.55 of the half height at the ends): a track crossing the rim flares
    //    like a trumpet bell, and the rim takes the colour of what is inside;
    //  - optics.w < 1 shrinks the picture toward the capsule's medial axis
    //    (not toward its centre point): 0.75 on the switch, none on the slider.
    float lensMode = clamp(-flatBevel, 0.0, 1.0);
    if (lensMode > 0.001) {
        float halfShort = min(size.x, size.y) * 0.5;
        float fromAxis = max(halfShort - inside, 0.0);
        vec2 shrink = normal * fromAxis * (1.0 / optics.w - 1.0) * smoothstep(0.0, 0.45 * halfShort, inside);
        // Slider recording: the fill is 1.65x as tall 3 px inside the rim it crosses,
        // 1.24x at 7 px, back to 1 by 15 px (half height 56 px). Switch recording: the
        // top and bottom rims stay neutral, so they do not reach the track 0.3 in.
        float sideways = normal.x * normal.x;
        vec2 rimBend = -normal * mix(0.22, 0.55, sideways) * halfShort * refractionStrength * exp(-inside / max(0.08 * halfShort, 1.6));
        // The lab's "press deformation" setting still dents the lens under the pointer.
        vec3 touchRay = refract(vec3(0.0, 0.0, -1.0), normalize(vec3(touchSlope, 1.0)), 1.0 / optics.x);
        vec2 touchBend = touchRay.xy / max(-touchRay.z, 0.15) * lensDepth * (1.0 + 0.25 * pressure) * refractionDirection;
        displacement = mix(displacement, rimBend + touchBend, lensMode);
        zoomOffset = shrink * lensMode;
    }
    vec2 uv = clamp(screenUV + (displacement+zoomOffset) * screenScale / max(viewportSize, vec2(1)), halfTexel, vec2(1.0) - halfTexel);
    vec2 dispersion = displacement * optics.z * screenScale / max(viewportSize, vec2(1));
    vec3 clearColor = vec3(
        texture(sharpSource, clamp(uv + dispersion, halfTexel, vec2(1.0) - halfTexel)).r,
        texture(sharpSource, uv).g,
        texture(sharpSource, clamp(uv - dispersion, halfTexel, vec2(1.0) - halfTexel)).b);
    vec2 blurHalfTexel = 0.5 / max(blurredTextureSize, vec2(1));
    vec3 frost = texture(blurredSource, clamp(uv, blurHalfTexel, vec2(1)-blurHalfTexel)).rgb;
    // Large glass: a real wide blur (a separate, heavily blurred texture),
    // so bright, busy backdrops become smooth colour. Sparse taps around
    // a lightly blurred texture left streaks and grain.
    if (cardStyle.w > 0.5) {
        vec2 softHalfTexel = 0.5 / max(softTextureSize, vec2(1));
        frost = texture(softSource, clamp(uv, softHalfTexel, vec2(1) - softHalfTexel)).rgb;
    }
    // Refracted first, then blurred (user, 2026-12-26). The texture is blurred already, and the
    // bevel squeezes it: right at the edge several points of it fall on one, so what was soft came
    // out sharp there. The squeeze is along the normal only, so the blur is made good along it,
    // after the refraction: each tap is bent by the bevel at its own place. Only near the edge;
    // the flat face does not bend. Not for the bars (cardStyle.z < 0), fitted as they are.
    float frostAmount = max(blurStrength, cardStyle.x);
    float softness = cardStyle.w > 0.5 ? clamp(cardStyle.w * 0.6, 6.0, 16.0) : mix(4.0, 15.0, clamp(blurStrength, 0.0, 1.0));
    float band = 1.0 - smoothstep(bevel, bevel + 1.5 * softness, inside);
    if (frostAmount > 0.001 && band > 0.001 && cardStyle.z > -0.5 && lensDepth > 0.01 && flatBevel > -0.001) {
        vec3 sum = vec3(0.0);
        float weight = 0.0, sigma = 0.75 * softness * band, turn = lensDepth * (1.0 + 0.25 * pressure) * refractionDirection;
        for (int i = -13; i <= 13; ++i) {   // close together: the bevel is steep at the edge
            float out_ = float(i) * 0.2 * sigma;   // towards the outline
            if (out_ > inside) break;               // beyond it there is no glass
            float w = exp(-0.5 * out_ * out_ / max(sigma * sigma, 0.0001));
            vec2 at = clamp(screenUV + (normal * out_ + bevelBend(inside - out_, bevel, normal, touchSlope, turn) + zoomOffset) * screenScale / max(viewportSize, vec2(1)),
                            blurHalfTexel, vec2(1.0) - blurHalfTexel);
            sum += w * (cardStyle.w > 0.5 ? texture(softSource, at).rgb : texture(blurredSource, at).rgb);
            weight += w;
        }
        frost = sum / max(weight, 0.0001);
    }
    // As frosted at the edge as in the middle; with no frost it is clear glass all over.
    float frostMix = 1.0 - pow(1.0 - clamp(frostAmount, 0.0, 1.0), 2.0);
    vec3 col = mix(clearColor, frost, frostMix);
    bool textGlass = cardStyle.z < 0.0 && lensMode < 0.001;
    vec3 nearBackdrop = clearColor;
    if (textGlass) {
        // The recordings: a blur of ~0.5 pt, no colour fringes. The launch bar keeps it all
        // over, as the iPad; under the small labels of the navigation bar and the toolbar the
        // middle takes the light frost, or card titles read as a second line of text.
        // Settings › frost above its default blurs more.
        float smallText = cardStyle.z > -1.5 ? smoothstep(0.15, 0.7, t) : 0.0;
        vec2 tap = 0.75 * screenScale / max(viewportSize, vec2(1));
        nearBackdrop = 0.2 * (texture(sharpSource, uv).rgb
                     + texture(sharpSource, clamp(uv + vec2(tap.x, 0.0), halfTexel, vec2(1.0) - halfTexel)).rgb
                     + texture(sharpSource, clamp(uv - vec2(tap.x, 0.0), halfTexel, vec2(1.0) - halfTexel)).rgb
                     + texture(sharpSource, clamp(uv + vec2(0.0, tap.y), halfTexel, vec2(1.0) - halfTexel)).rgb
                     + texture(sharpSource, clamp(uv - vec2(0.0, tap.y), halfTexel, vec2(1.0) - halfTexel)).rgb);
        nearBackdrop = mix(nearBackdrop, texture(blurredSource, clamp(uv, blurHalfTexel, vec2(1) - blurHalfTexel)).rgb,
                           max(smoothstep(0.3, 1.0, blurStrength), 0.9 * smallText));
        nearBackdrop = mix(nearBackdrop, frost, 0.35 * smallText);
        col = mix(nearBackdrop, frost, 0.6);
    }
    float backdropLuma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 lensBackdrop = col;
    col = gamutSafe(mix(vec3(backdropLuma), col, appearance.x), backdropLuma) * appearance.y;
    // Neutral dark glass remains distinct over black, while retaining colour
    // from the content behind it instead of adding a blue wash.
    vec3 tint = mix(vec3(0.98), vec3(0.12), darkAppearance);
    float density = clamp(materialDensity, 0.0, 1.0);
    // Dark glass follows macOS's NSGlassEffectView: over dark content it lifts
    // the blurred backdrop a little toward white and keeps its hue (measured on
    // the macOS build: about +25 of 255 over the wallpaper). Over bright content
    // it still shades toward grey, so white labels stay legible.
    vec3 preTint = col;
    vec3 lightGlass = mix(col, tint, 0.24 + 0.26 * density);
    float glassLuma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 liftedGlass = mix(col, vec3(1.0), clamp((0.02 + 0.04 * density) * macStyle.w, 0.0, 1.0));
    vec3 shadedGlass = mix(col, tint, 0.40 + 0.28 * density);
    vec3 darkGlass = mix(liftedGlass, shadedGlass, smoothstep(0.35, 0.75, glassLuma));
    // Large glass: bright backdrops are dimmed in proportion (hue and
    // saturation kept) instead of mixed toward grey, which read as a milky veil.
    if (cardStyle.y > 0.0)
        darkGlass = mix(liftedGlass, col * (1.0 - cardStyle.y), smoothstep(0.30, 0.90, glassLuma));
    col = mix(lightGlass, darkGlass, darkAppearance);
    if (textGlass) {
        // Settings › density works from its default (0.2); saturation and brightness from theirs
        // (1.1, 0.81), but not on the launch bar and its button: they stay as recorded.
        bool dark = darkAppearance > 0.5;
        vec3 bar = playbackGlass(nearBackdrop, frost, dark);
        float barLuma = dot(bar, vec3(0.2126, 0.7152, 0.0722));
        if (cardStyle.z > -1.5) bar = gamutSafe(mix(vec3(barLuma), bar, appearance.x / 1.1), barLuma) * (appearance.y / 0.81);
        bar = mix(bar, tint, 0.35 * smoothstep(0.2, 1.0, density));
        if (dark && cardStyle.z > -1.5) bar = heldForSmallText(bar);
        // The Liquid Glass slider on the bars (fusionConfig.w = 1 + its place, LiquidGlass.level;
        // foregroundSource = the page blurred by 15.7 pt): the clear bar above fades into that blur, not bent.
        // Music's playback bar, tinted (2026-12-26): lightness * 0.35 + 34 in dark, + 163 in light, half the colour.
        if (fusionConfig.w > 0.5) {
            float share = 1.0 - pow(1.0 - clamp(fusionConfig.w - 1.0, 0.0, 1.0), dark ? 1.1 : 1.4);
            vec3 wide = texture(foregroundSource, clamp(screenUV, vec2(0.001), vec2(0.999))).rgb;
            float level = dot(wide, kW), lit = level * 0.35 + (dark ? 0.133 : 0.639);
            bar = mix(bar, clamp(gamutSafe(vec3(lit) + 0.5 * (wide - vec3(level)), lit), 0.0, 1.0), share);
        }
        col = bar;
    }
    // The tinted end of the Liquid Glass slider (GlassTuning.effectiveDensity above 1): all but
    // opaque, a little of the blurred backdrop's colour left. Light stays under 235 of 255.
    float solid = textGlass && fusionConfig.w > 0.5 ? 0.0 : clamp(materialDensity - 1.0, 0.0, 1.0);
    col = mix(col, mix(vec3(0.90), vec3(0.15), darkAppearance), 0.78 * solid);
    // iPad glass, 2026-12-26: two home screens over a wallpaper we have as a file (every point behind
    // the glass known, 2.6 of 255 apart outside it), and Settings' Liquid Glass slider drawn from end
    // to end, dark and light. Rebuilt from this the folders are 5 of 255 off clear and 1.5 frosted.
    //  - bend: `inside` points from the edge it shows what lies depth * (1 - sqrt(1 - u * u)) further
    //    in, u = 1 - inside / band: the arc of a circle. The same for all three colours: no fringes.
    //  - the slider does not blur more and more: it fades the clear, bent picture (blurred by 0.6 pt)
    //    into one blurred by 15.7 pt that is not bent at all.
    //  - then lightness * gain + offset, colour * chroma.
    //   capsuleFive = gain, offset, chroma, share of the blurred picture; capsuleSix = band, depth, edge, -1 (-2: with labels on it)
    if (pad) {
        vec2 along = normalize(vec2(padDistance(p + vec2(0.5, 0.0), size * 0.5, radius) - padDistance(p - vec2(0.5, 0.0), size * 0.5, radius),
                                    padDistance(p + vec2(0.0, 0.5), size * 0.5, radius) - padDistance(p - vec2(0.0, 0.5), size * 0.5, radius)) + vec2(0.00001));
        // An open panel: how deep a point lies goes by the shape's own outline. By the rounder one there was a
        // crescent in each corner, between the two, with a seam along it.
        float deep = mix(max(-padDistance(p, size * 0.5, radius), 0.0), inside, clamp(capsuleFour.y, 0.0, 1.0));
        float u = clamp(1.0 - deep / max(capsuleSix.x, 0.01), 0.0, 1.0);
        vec2 perPoint = screenScale / max(viewportSize, vec2(1));
        vec2 at = screenUV + (-along * capsuleSix.y * (1.0 - sqrt(max(0.0, 1.0 - u * u))) + zoomOffset
                              + touchSlope * -10.0 * interaction.w) * perPoint;
        vec2 tap = 0.8 * perPoint, low = halfTexel, high = vec2(1.0) - halfTexel;
        vec3 bent = 0.36 * texture(sharpSource, clamp(at, low, high)).rgb
                  + 0.16 * (texture(sharpSource, clamp(at + vec2(tap.x, 0.0), low, high)).rgb + texture(sharpSource, clamp(at - vec2(tap.x, 0.0), low, high)).rgb
                          + texture(sharpSource, clamp(at + vec2(0.0, tap.y), low, high)).rgb + texture(sharpSource, clamp(at - vec2(0.0, tap.y), low, high)).rgb);
        vec3 seen = mix(bent, texture(softSource, clamp(screenUV, vec2(0.001), vec2(0.999))).rgb, capsuleFive.w);
        // An open question or sheet (capsuleFour.y; iOS 26's "Delete app?" on the user's phone): a thick lens. Its
        // middle is blurred so little (about 5 pt, blurredSource) that an icon behind it can still be told,
        // and its edge shows bent, in slightly stronger colours, what lies some 50 pt further in. The closer to the edge
        // the more of the page is squeezed into a point there, and its blur with it: made up for by a wider one, or
        // the side of a card behind draws a sharp arc into the corner.
        float thick = clamp(capsuleFour.y, 0.0, 1.0), rim = thick * smoothstep(0.0, 1.0, u);
        if (thick > 0.001) {
            vec2 there = clamp(at, vec2(0.001), vec2(0.999));
            vec3 near = texture(blurredSource, there).rgb;
            float squeezed = 1.0 + capsuleSix.y / max(capsuleSix.x, 0.01) * u / sqrt(max(1.0 - u * u, 0.0025));
            float wide = mix(0.5, clamp((3.5 * squeezed - 5.0) / 10.7, 0.0, 1.0), smoothstep(0.0, 0.5, u));
            seen = mix(seen, mix(near, texture(softSource, there).rgb, wide), thick);
        }
        float level = dot(seen, kW);
        float lit = level * capsuleFive.x * (1.0 + 0.2 * rim) + capsuleFive.y;
        // Light, with labels (capsuleSix.w = -2), over a light page (Settings: its search field over 225, the round button over 240 of 255):
        // 231 and 239 clear and half way, 240 and 244 tinted. Never darker than the page, as the line
        // fitted to photos would be.
        lit = mix(lit, mix(0.533 * level + 0.435, 0.30 * level + 0.676, smoothstep(0.62, 1.0, capsuleFive.w)),
                  smoothstep(0.70, 0.86, level) * (1.0 - darkAppearance) * clamp(-capsuleSix.w - 1.0, 0.0, 1.0));
        lit = clamp(lit, 0.0, 1.0);
        // A colour too strong for the screen gives up strength, not hue: cut off, pink and cyan went neon in light.
        col = clamp(gamutSafe(vec3(lit) + capsuleFive.z * (1.0 + 0.12 * rim) * (seen - vec3(level)), lit), 0.0, 1.0);
    }
    // Control lens: clear glass in either appearance. Measured on the HDR
    // recordings converted to sRGB (slider: panel 28 -> 50, track 50 -> 71, fill
    // (0,147,255) -> (20,156,255); switch: off track 89 -> 106): a ~10 % white
    // veil, a little more right at the rim, and a soft shade of up to 20 % in a
    // band above the middle (panel 41 instead of 50, off track 85 instead of 106).
    if (lensMode > 0.001) {
        float across = p.y / max(size.y * 0.5, 1.0);
        float veil = 0.10 + 0.03 * exp(-max(-d, 0.0) / max(0.12 * size.y, 1.0));
        float band = smoothstep(-0.82, -0.5, across) * (1.0 - smoothstep(-0.36, -0.02, across));
        // The control keeps its own colours: no global saturation / brightness here.
        // Round each end, in a crescent that follows the outline, what is seen through the lens is
        // a fifth darker, hue kept. Reference, mid-lens -> at the end: green (64,217,97) ->
        // (51,177,79), switch track 107 -> 84, slider track 71 -> 56, blue 143 -> 117, panel 50 -> 39..45.
        // Along the axis (slider track, in from the end): 60 56 58 63 67 69 71 over 17 pt.
        // Only in the lower two thirds (the upper part of each end stays as bright as the middle, or
        // brighter: slider top row 47 at the ends, 42 mid), and narrower over the dark panel
        // (50 50 48 45 39 to the edge) than over the lit track.
        float endReach = mix(0.30, 0.70, smoothstep(0.10, 0.18, backdropLuma));
        float endShade = (1.0 - smoothstep(0.08, endReach, inside / max(size.y * 0.5, 1.0))) * smoothstep(0.3, 0.9, abs(normal.x))
                         * smoothstep(-0.55, 0.10, p.y / max(size.y * 0.5, 1.0));
        vec3 clearLens = mix(lensBackdrop, vec3(1.0), veil * (1.0 - 0.4 * clamp(backdropLuma, 0.0, 1.0)))
                         * (1.0 - mix(0.10, 0.20, darkAppearance) * endShade);
        // Light-mode recording (white panel, held off, down the middle): white 246 242 238 234 above the
        // track, the track 186 188 193 199 203 from its top edge, pure white below: 8 %, not the 20 %
        // of the dark recording; the ends 8..10 % (track 203 -> 186, green 123 -> 110).
        vec3 shaded = clearLens * (1.0 - mix(0.08, 0.20, darkAppearance) * band);
        // The switch, same recording: what darkens the picture is one soft ring, the outline moved down by
        // 0.29 of the half height, 0.2 inside it: 21 % at its middle. Along the top that is a band, round the
        // ends a crescent, below nothing. Down the middle 80 79 79 84 89 95 98 100 % from 0.4 to 0.95 of the
        // half height, in from the end 76 77 82 89 94 98 from 0.15 to 0.7.
        if (optics.w < 0.95) {
            float unit = 0.5 * min(size.x, size.y);
            float ring = -roundedDistance(p - vec2(0.0, 0.29 * unit), size * 0.5, radius) / unit;
            float dark = exp(-pow((ring - 0.20) / 0.30, 2.0)) * (1.0 - smoothstep(0.15, 0.75, p.y / unit));
            shaded = mix(lensBackdrop, vec3(1.0), 0.8 * veil * (1.0 - 0.4 * clamp(backdropLuma, 0.0, 1.0)))
                   * (1.0 - mix(0.09, 0.22, darkAppearance) * dark);
        }
        col = mix(col, shaded, lensMode);
    }
    vec3 controlTint = tintColor.a > 0.001 ? tintColor.rgb / tintColor.a : tint;
    col = mix(col, controlTint, tintColor.a * 0.22);
    // Large glass: the caption area keeps its contrast, more over bright
    // backdrops (dark appearance, light text) or dark ones (light, dark text).
    if (cardStyle.z > 0.0) {
        float captionArea = smoothstep(0.50, 1.0, clamp(localPixel.y / size.y, 0.0, 1.0));
        float captionLuma = dot(col, vec3(0.2126, 0.7152, 0.0722));
        float darken = cardStyle.z * captionArea * mix(0.35, 1.0, smoothstep(0.25, 0.80, captionLuma));
        float lighten = cardStyle.z * captionArea * mix(0.35, 1.0, 1.0 - smoothstep(0.30, 0.85, captionLuma));
        col = mix(mix(col, vec3(1.0), lighten * 0.6), col * (1.0 - darken), darkAppearance);
    }
    if (textGlass && (cardStyle.z > -1.5 || cardStyle.z < -2.5))
        col = mix(heldForText(col, smoothstep(0.0, 0.6, t)), col, darkAppearance);
    // Labels under the lens: not tinted or scaled, so the flat centre stays
    // 1:1 sharp, while the bevel bends them and splits their colours.
    if (foregroundAmount > 0.001) {
        // Its own band: wider than the bevel, which stays clear of the bar's
        // edges. Under half the height, or labels on the centre line would tear.
        float labelBevel = min(foregroundBevel, min(size.x, size.y) * 0.45);
        float labelT = clamp(inside / max(labelBevel, 1.0), 0.0, 1.0);
        float labelLateral = 1.0 - labelT * labelT * (3.0 - 2.0 * labelT);
        vec3 labelNormal = normalize(vec3(normal * labelLateral, max(sqrt(max(0.0, 1.0 - labelLateral * labelLateral)), 0.03)));
        vec3 labelRay = refract(vec3(0.0, 0.0, -1.0), labelNormal, 1.0 / optics.x);
        vec2 labelShift = labelRay.xy / max(-labelRay.z, 0.15) * min(labelBevel * 1.8, 26.0) * refractionStrength * refractionDirection;
        vec2 bend = labelShift * screenScale / max(viewportSize, vec2(1));
        // Wider than a glyph's stroke, the channels part into colour blocks;
        // the limit follows the dispersion setting so that it stays adjustable.
        vec2 labelFringe = labelShift * optics.z * 3.0;
        labelFringe *= min(1.0, (0.8 + 16.0 * optics.z) / max(length(labelFringe), 0.001));
        vec2 fringe = labelFringe * screenScale / max(viewportSize, vec2(1));
        vec4 fgR = texture(foregroundSource, clamp(screenUV + bend + fringe, halfTexel, vec2(1.0) - halfTexel));
        vec4 fgG = texture(foregroundSource, clamp(screenUV + bend, halfTexel, vec2(1.0) - halfTexel));
        vec4 fgB = texture(foregroundSource, clamp(screenUV + bend - fringe, halfTexel, vec2(1.0) - halfTexel));
        vec3 fgAlpha = vec3(fgR.a, fgG.a, fgB.a) * foregroundAmount;
        col = col * (1.0 - fgAlpha) + vec3(fgR.r, fgG.g, fgB.b) * foregroundAmount;
    }
    vec2 pointerDirection = normalize((interaction.xy - size * 0.5) / max(size, vec2(1)) + vec2(0.00001, -0.25));
    vec2 baseLight = vec2(cos(lighting.w), sin(lighting.w));
    vec2 lightDirection = normalize(mix(baseLight, pointerDirection, clamp(interaction.z * touch.x * 0.55,0.0,0.95) * followPointer));
    float light = pow(max(dot(normal, lightDirection), 0.0), 3.0);
    float counter = pow(max(dot(normal, -baseLight), 0.0), 4.0);
    float fresnel = 0.034 + 0.966 * pow(1.0 - vertical, 5.0);
    float luminance = dot(col, vec3(0.2126, 0.7152, 0.0722));
    // Background-aware contrast: bright edges over dark images, a restrained
    // inner shade over bright images. No theme-coloured wash over the material.
    float highlightRoom = mix(1.0, 0.48, smoothstep(0.25, 0.9, luminance));
    // Reading panels use a quieter rim than floating buttons and navigation.
    highlightRoom *= mix(1.0, 0.5, density);
    // Keep illumination at the silhouette. A specular band across the bevel,
    // followed by an inset shade/shoulder, reads as a second nested glass shell.
    float edgeLight = exp(-inside / 1.1);
    // Stroke (Settings › Stroke width) before the reflections: on macOS the
    // hairline shows on the left and right edges, the top and bottom lights
    // cover it.
    float stroke = strokeWidth > 0.0 ? smoothstep(-strokeWidth-aa, -strokeWidth+aa, d) : 0.0;
    // Fixed reflection: like macOS, no hairline where the top and bottom
    // lights are; it fades out toward them along the corners.
    if (staticReflection > 0.5) stroke *= 1.0 - normal.y * normal.y;
    col = strokeColor.rgb * stroke + col * (1.0 - strokeColor.a * stroke);
    vec3 beforeLights = col;
    if (staticReflection > 0.5) {
        // Fixed reflection, as measured on the macOS build: a 1 pt bright
        // line on the top and bottom edges only (+41 / +45 of 255), the bottom
        // one with a few points of glow inside it; none on the sides.
        // Settings › Fixed reflection scales each part (1 = the macOS match).
        float topBottom = normal.y * normal.y;
        float rimLine = exp(-abs(d + 0.5) * 1.8) * topBottom * (normal.y < 0.0 ? macStyle.x : macStyle.y);
        float bottomGlow = exp(-inside / 3.0) * pow(max(normal.y, 0.0), 2.0) * macStyle.z;
        float topGlow = exp(-inside / 1.5) * pow(max(-normal.y, 0.0), 2.0) * macStyle.x;
        col += vec3((0.60 * rimLine + 0.12 * bottomGlow + 0.05 * topGlow) * glareStrength * highlightRoom * lighting.z);
    } else {
        col += vec3(fresnel * rim * (0.44 * light + 0.10 * counter) * highlightRoom * glareStrength * lighting.x);
        // Two broad light sources produce moving specular lobes on the bevel.
        // Keep the centre clear and highlights neutral after tinting.
        vec3 keyHalf = normalize(normalize(vec3(lightDirection * 0.9, 0.7)) + vec3(0,0,1));
        vec3 fillHalf = normalize(normalize(vec3(-lightDirection * 0.65, 0.9)) + vec3(0,0,1));
        float specular = pow(max(dot(surfaceNormal, keyHalf), 0.0), 38.0)
                       + 0.28 * pow(max(dot(surfaceNormal, fillHalf), 0.0), 22.0);
        col += vec3(specular * edgeLight * glareStrength * 0.16 * highlightRoom * lighting.y);
        float outline = exp(-abs(d + 0.35) * 2.8);
        col += vec3(outline * (0.014 + glareStrength * (0.18 * light + 0.04 * counter)) * highlightRoom * lighting.z);
    }
    // The playback bar's edge light, the same in both recordings and over any colour (25 000
    // places where the page behind is flat): from the top or bottom edge in, at half points,
    // 62 35 12 9 7 5 4 4 3 2 of 255 on top of the glass, whose own colour gets 1.27 1.27 1.12
    // 1.12 1.05 times as strong. None at the ends.
    if (playbackBar) {
        float level = normal.y * normal.y * (glareStrength / 0.35) * lighting.z;
        float line = exp(-pow(inside / 0.87, 3.0));
        float glassLevel = dot(beforeLights, kW);
        col = vec3(glassLevel + level * (0.172 * line + 0.080 * exp(-inside / 1.9)))
            + (beforeLights - vec3(glassLevel)) * (1.0 + level * (0.17 * line + 0.18 * exp(-inside / 1.8)));
        // Light, over white: 5 of 255 darker from 3 to 14 pt inside the top and the ends.
        float shade = exp(-pow((inside - 8.0) / 5.0, 2.0)) * clamp(1.0 - normal.y, 0.0, 1.0);
        col *= 1.0 - 0.022 * shade * smoothstep(0.85, 0.98, dot(beforeLights, kW)) * (1.0 - darkAppearance);
    }
    // The iPad's edge light: along the top and the bottom only, 66 48 34 19 15 11 8 4 of 255 at
    // 0 0.3 0.6 0.9 1.2 1.8 2.4 3.6 pt inside, the same clear or frosted, dark or light.
    // Round an open panel the line goes all the way, a third as strong on its sides. In light weaker: white on
    // near-white, a screen with HDR shows it as one broad white band.
    if (pad) col = beforeLights + vec3((0.196 * exp(-inside / 0.55) + 0.067 * exp(-inside / 2.7)) * mix(normal.y * normal.y, (0.5 + 1.1 * normal.y * normal.y) * mix(0.5, 1.0, darkAppearance), clamp(capsuleFour.y, 0.0, 1.0)) * capsuleSix.z);
    // A soft, directional reflection across the glass body keeps the centre
    // translucent while giving the surface depth on flat backgrounds.
    float topReflection = pow(1.0 - clamp(localPixel.y / size.y, 0.0, 1.0), 2.0);
    if (!playbackBar && !pad) col += vec3(topReflection * mix(0.012, 0.006, darkAppearance) * highlightRoom);
    col += vec3(pointerFalloff * interaction.z * followPointer * (0.008 + 0.025 * edgeLight) * highlightRoom);
    col += vec3(pressure * edgeLight * 0.018 * highlightRoom);
    // Control lens rim (sRGB-converted recordings): a light line right inside
    // the edge along the top and the bottom, hardly any on the sides, and a dark
    // hairline just outside it. The line is the brighter the lighter the inside
    // of the lens is: +55 of 255 on the slider (dark panel inside), +85 on the
    // switch when off, +135 when on. No broad specular lobes.
    if (lensMode > 0.001) {
        vec3 lensCol = beforeLights;
        float upward = max(-normal.y, 0.0), downward = max(normal.y, 0.0);
        float toAxis = max(min(size.x, size.y) * 0.5 - inside, 0.0);
        // What lights the rim is what the lens shows straight below / above that point of the
        // edge (not along its normal), in the lens' own 0.75x picture: on the switch held "on"
        // the edge is +150 over the flat side but only +20 a little way round the end, where
        // the shrunk track no longer reaches; held "off", with the track running on, +74 there.
        vec2 toward = vec2(0.0, -sign(normal.y)) * toAxis;
        vec2 uvPerPoint = screenScale / max(viewportSize, vec2(1));
        vec3 insideCol = (texture(sharpSource, clamp(screenUV + ((p + toward * 0.50) / 0.75 - p) * uvPerPoint, halfTexel, vec2(1.0) - halfTexel)).rgb
                        + texture(sharpSource, clamp(screenUV + ((p + toward * 0.70) / 0.75 - p) * uvPerPoint, halfTexel, vec2(1.0) - halfTexel)).rgb
                        + texture(sharpSource, clamp(screenUV + ((p + toward * 0.85) / 0.75 - p) * uvPerPoint, halfTexel, vec2(1.0) - halfTexel)).rgb) / 3.0;
        float insideLuma = dot(insideCol, vec3(0.2126, 0.7152, 0.0722));
        float facing = upward + 0.97 * downward, facing2 = facing * facing;
        float rimLight = 0.125 * facing2 + 1.3 * insideLuma * facing2 * facing2 * facing + 0.015;
        // Nearly white, with a quarter of the inside's hue (greenish on the switch when on).
        vec3 rimHue = mix(vec3(1.0), insideCol / max(insideLuma, 0.05), 0.25);
        if (optics.w < 0.95 && darkAppearance > 0.5) {
            // The switch, same recording: half a point wide (+90 +27 +7 of 255 at 0.25 0.75 1.25 pt), no
            // brighter over the lit track, only greener.
            rimLight = 0.125 * facing2 + 1.3 * min(insideLuma, 0.36) * facing2 * facing2 * facing + 0.015;
            lensCol += mix(vec3(1.0), insideCol / max(insideLuma, 0.05), 0.3) * 1.25 * rimLight * exp(-inside / 0.42);
        } else {
        // In the screen's pixels on the switch, or drawn large its edge is twice the slider's.
        float at = optics.w < 0.95 ? d / clamp(fwidth(d), 0.5, 1.0) : d;
        // Light: next to that line hardly any light, not the broad white edge there was.
        lensCol += rimHue * rimLight * mix(0.35, 1.0, darkAppearance) * exp(-abs(at + 0.6) * mix(2.6, 1.8, darkAppearance));
        lensCol *= 1.0 - 0.30 * exp(-abs(at + 0.1) * 5.0);
        }
        col = mix(col, lensCol, lensMode);
    }
    // Pressed rim: a thin spectral fringe, a dark contour and a light inner line.
    if (flatBevel > 0.001) {
        vec3 spectrum = 0.5 + 0.5 * cos(6.2832 * (p.x / size.x * 3.2 + p.y / size.y * 1.4 + vec3(0.0, 0.33, 0.67)));
        col += spectrum * exp(-abs(d + 3.0) * 0.9) * 0.07 * flatBevel;
        col *= 1.0 - flatBevel * 0.7 * exp(-abs(d + 0.6) * 1.5);
        col += vec3(flatBevel * 0.09 * exp(-abs(d + 2.2) * 1.1));
    }
    float alpha = coverage + outsideShadow + barHair * (1.0 - coverage);
    // Dark glass only: light glass is meant to stay near white over white.
    // Not the iPad's glass: white comes through it at 246, words in it as white as they are.
    if (!pad) col = mix(col, softHighlights(col), darkAppearance);
    // Tab bar: the light line sits on the very edge, top (+60 of 255 on the
    // first third of a point, gone by one point) and, broader and weaker, bottom.
    // The controls in the row under the bar (appearance.w = 1, the Download toolbar)
    // take the bar's base, so they read as the same material: the grey and the
    // glow, not the bar's edge lines.
    if (tabBar || appearance.w > 0.5) {
        // Dark, over dark content (iPad Music on black, recording 9305c228): the bar is
        // a grey of its own, 29 of 255, a soft glow 3 pt inside the top and bottom edges
        // (36, 33, 31) and the light line as bright at the bottom (83) as at the top.
        float overDark = darkAppearance * (1.0 - smoothstep(0.05, 0.30, glassLuma));
        // (playbackGlass already has that grey.)
        if (!textGlass) col = mix(col, col + (1.0 - col) * 0.092, overDark);
        col += vec3(0.048 * exp(-inside / 1.34) * normal.y * normal.y * overDark);
    }
    if (tabBar) {
        float overDark = darkAppearance * (1.0 - smoothstep(0.05, 0.30, glassLuma));
        float bottomLine = mix(0.05 * exp(-inside / 0.6), 0.33 * exp(-inside / 0.18), overDark);
        float edgeLine = normal.y < 0.0 ? 0.33 * exp(-inside / 0.18) : bottomLine;
        col += vec3(edgeLine * normal.y * normal.y * capsuleFour.z);
    }
    fragColor = vec4(clamp(col, 0.0, 1.0) * coverage, alpha) * qt_Opacity;
}
