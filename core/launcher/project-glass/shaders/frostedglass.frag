// SPDX-License-Identifier: GPL-3.0-only
// Project Glass, performance mode: plain frosted glass for everything but the
// navigation bar and the launch bar. Same inputs and tone as liquidglass.frag
// (LiquidGlass.qml sets both), without the lens: the shape is evaluated once
// (the lens needs it six times, for its normal and its shadow) and the blurred
// backdrop is sampled once, unrefracted; no rim lights, dispersion or pointer
// response.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 viewportSize;
    vec2 surfaceSize;
    vec2 blurredTextureSize;
    vec4 panelRect;
    float cornerRadius;
    float circularShape;
    float darkAppearance;
    float reduceTransparency;
    vec4 tintColor;
    vec4 strokeColor;
    float strokeWidth;
    float materialDensity;
    vec4 appearance; // saturation, brightness, shadow, reserved
    vec4 capsuleConfig;
    vec4 capsuleOne;
    vec4 capsuleTwo;
    vec4 capsuleThree;
    vec4 capsuleFour;
    vec4 capsuleFive;
    vec4 capsuleSix;
    vec4 macStyle;
    vec4 cardStyle;
    vec2 softTextureSize;
};
layout(binding = 2) uniform sampler2D blurredSource;
layout(binding = 4) uniform sampler2D softSource;

vec3 softHighlights(vec3 c) {
    vec3 over = max(c - 0.8, vec3(0.0));
    return min(c, vec3(0.8)) + over / (1.0 + over / 0.2);
}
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
// As liquidglass.frag: continuous corners, exact capsule ends.
float roundedDistance(vec2 p, vec2 halfSize, float radius) {
    float r = clamp(radius, 0.0, min(halfSize.x, halfSize.y));
    if (r < 0.01) { vec2 q = abs(p) - halfSize; return length(max(q, vec2(0))) + min(max(q.x, q.y), 0.0); }
    float capsule = smoothstep(0.85, 1.0, r / max(min(halfSize.x, halfSize.y), 0.01));
    float extent = min(r * mix(1.5, 1.0, capsule), min(halfSize.x, halfSize.y));
    float power = mix(3.0, 2.0, capsule);
    vec2 q = abs(p) - halfSize + extent;
    vec2 v = max(q, vec2(0)) / extent;
    float norm = pow(pow(v.x, power) + pow(v.y, power), 1.0 / power);
    return (norm - 1.0) * extent + min(max(q.x, q.y), 0.0);
}
float distanceToPanel(vec2 p, vec2 halfSize, float radius) {
    if (capsuleConfig.x > 0.5) {
        vec4 shapes[6] = vec4[6](capsuleOne, capsuleTwo, capsuleThree, capsuleFour, capsuleFive, capsuleSix);
        vec2 local = p + halfSize;
        float d = 10000.0;
        bool chain = capsuleConfig.z < -1.5;
        for (int i = 0; i < 6; ++i) {
            if (float(i) >= capsuleConfig.x) break;
            vec4 s = shapes[i];
            if (s.z < 0.01 || s.w < 0.01) continue;
            float b = roundedDistance(local - s.xy - s.zw * 0.5, s.zw * 0.5, s.w * 0.5);
            bool neighbour = abs(float(i) - capsuleConfig.z) < 0.1 || abs(float(i - 1) - capsuleConfig.z) < 0.1;
            float k = chain ? (i == 1 ? capsuleConfig.y : capsuleConfig.w)
                            : neighbour ? capsuleConfig.y * capsuleConfig.w : 0.0;
            if (i > 0 && k > 0.001) {
                float h = max(k - abs(d - b), 0.0) / k;
                d = min(d, b) - h * h * k * 0.25;
            } else d = min(d, b);
        }
        if (chain) d = max(d, abs(local.y - capsuleOne.y - capsuleOne.w * 0.5) - capsuleOne.w * 0.5);
        return d;
    }
    if (circularShape > 0.5) return length(p) - min(halfSize.x, halfSize.y);
    return roundedDistance(p, halfSize, radius);
}
void main() {
    vec2 size = max(surfaceSize, vec2(1));
    vec2 localPixel = qt_TexCoord0 * (size + vec2(24.0)) - vec2(12.0);
    vec2 screenScale = panelRect.zw / size;
    vec2 screenUV = (panelRect.xy + localPixel * screenScale) / max(viewportSize, vec2(1.0));
    vec2 p = localPixel - size * 0.5;
    float radius = min(cornerRadius, min(size.x, size.y) * 0.5);
    float d = distanceToPanel(p, size * 0.5, radius);
    float aa = max(fwidth(d), 0.65);
    float coverage = 1.0 - smoothstep(-aa, aa, d);
    // The lens's contact shadow, from the same distance (no second shape).
    float shadow = 0.05 * exp(-max(d, 0.0) / 2.5) * (1.0 - smoothstep(7.0, 11.0, max(d, 0.0))) * appearance.z;
    float outsideShadow = shadow * (1.0 - coverage);
    if (coverage <= 0.0) {
        fragColor = vec4(0.0, 0.0, 0.0, outsideShadow * qt_Opacity);
        return;
    }
    float stroke = strokeWidth > 0.0 ? smoothstep(-strokeWidth - aa, -strokeWidth + aa, d) : 0.0;
    if (reduceTransparency > 0.5) {
        vec3 solid = mix(vec3(0.94), vec3(0.12), darkAppearance);
        solid = strokeColor.rgb * stroke + solid * (1.0 - strokeColor.a * stroke);
        fragColor = vec4(solid * coverage, coverage + outsideShadow) * qt_Opacity;
        return;
    }
    vec3 col;
    vec2 nearHalf = 0.5 / max(blurredTextureSize, vec2(1));
    vec3 nearBackdrop = texture(blurredSource, clamp(screenUV, nearHalf, vec2(1) - nearHalf)).rgb;
    if (cardStyle.w > 0.5) {
        vec2 h = 0.5 / max(softTextureSize, vec2(1));
        col = texture(softSource, clamp(screenUV, h, vec2(1) - h)).rgb;
    } else {
        vec2 h = 0.5 / max(blurredTextureSize, vec2(1));
        col = texture(blurredSource, clamp(screenUV, h, vec2(1) - h)).rgb;
    }
    vec3 wideBackdrop = col;
    // Tone as liquidglass.frag.
    float backdropLuma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = gamutSafe(mix(vec3(backdropLuma), col, appearance.x), backdropLuma) * appearance.y;
    vec3 tint = mix(vec3(0.98), vec3(0.12), darkAppearance);
    float density = clamp(materialDensity, 0.0, 1.0);
    vec3 lightGlass = mix(col, tint, 0.24 + 0.26 * density);
    float glassLuma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 liftedGlass = mix(col, vec3(1.0), clamp((0.02 + 0.04 * density) * macStyle.w, 0.0, 1.0));
    vec3 shadedGlass = mix(col, tint, 0.40 + 0.28 * density);
    vec3 darkGlass = mix(liftedGlass, shadedGlass, smoothstep(0.35, 0.75, glassLuma));
    if (cardStyle.y > 0.0)
        darkGlass = mix(liftedGlass, col * (1.0 - cardStyle.y), smoothstep(0.30, 0.90, glassLuma));
    col = mix(lightGlass, darkGlass, darkAppearance);
    // The tinted end of the Liquid Glass slider (GlassTuning.effectiveDensity above 1): all but
    // opaque, a little of the blurred backdrop's colour left. Light stays under 235 of 255.
    float solid = clamp(materialDensity - 1.0, 0.0, 1.0);
    col = mix(col, mix(vec3(0.90), vec3(0.15), darkAppearance), 0.78 * solid);
    vec3 controlTint = tintColor.a > 0.001 ? tintColor.rgb / tintColor.a : tint;
    col = mix(col, controlTint, tintColor.a * 0.22);
    if (cardStyle.z > 0.0) {
        float captionArea = smoothstep(0.50, 1.0, clamp(localPixel.y / size.y, 0.0, 1.0));
        float captionLuma = dot(col, vec3(0.2126, 0.7152, 0.0722));
        float darken = cardStyle.z * captionArea * mix(0.35, 1.0, smoothstep(0.25, 0.80, captionLuma));
        float lighten = cardStyle.z * captionArea * mix(0.35, 1.0, 1.0 - smoothstep(0.30, 0.85, captionLuma));
        col = mix(mix(col, vec3(1.0), lighten * 0.6), col * (1.0 - darken), darkAppearance);
    }
    if (cardStyle.z < 0.0) {
        bool dark = darkAppearance > 0.5;
        vec3 bar = playbackGlass(nearBackdrop, wideBackdrop, dark);
        col = dark ? (cardStyle.z > -1.5 ? heldForSmallText(bar) : bar) : heldForText(bar, 1.0);
    }
    col = strokeColor.rgb * stroke + col * (1.0 - strokeColor.a * stroke);
    // A faint edge line keeps the pane's outline without the lens's rim lights.
    col += vec3(exp(-abs(d + 0.5) * 1.8) * 0.06);
    col = mix(col, softHighlights(col), darkAppearance);
    fragColor = vec4(clamp(col, 0.0, 1.0) * coverage, coverage + outsideShadow) * qt_Opacity;
}
