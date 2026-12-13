// SPDX-License-Identifier: GPL-3.0-only AND MIT
#version 440
// The sweep (part 3) is derived from two MIT-licensed works:
//
// Distortion Waves 0.1.0. MIT License. Copyright (c) 2026 Jakub Antalik.
// Liquid Glass UI (glass-sweep.ts). MIT License. Copyright (c) 2026 Bilal Abdullah Gürşen.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction,
// including without limitation the rights to use, copy, modify, merge, publish, distribute,
// sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions: The above copyright notice and this
// permission notice shall be included in all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
//
// Cold start animation (StartupScene.qml). One pass, driven by two clocks.
//
//   time    seconds since the animation started.
//           1. Open (0 .. T_GLASS). A block of clear liquid glass pops open on
//              the desktop, where the middle of the window will be, with the
//              logo on it. Material and motion are the Control Center module
//              of DockOver's Animation Lab (dockover/dock/animation-lab,
//              lg_glass.hlsl: the same author's measurements of macOS): one
//              progress on its spring drives refraction, face tone, highlight
//              and the logo's opacity, the desktop around it dims, and the
//              block settles from OPEN_SCALE to 1.
//           2. Colour (T_GLASS .. T_ICON). The glass fills with the application
//              icon's artwork: a liquid front runs outwards from the middle,
//              split by colour at its edge, and the block wobbles and settles.
//              At T_ICON the picture is the application icon and nothing else.
//           From T_ICON on the desktop "leans in": it is drawn pulled towards
//           the icon and light gathers around the icon, more the longer the
//           interface takes to load. This is the wait.
//   reveal  seconds. 3. Sweep: the lean is struck further in, then a wave
//           opens as a ring from under the icon and runs out past the window's
//           edges. The interface (source) is behind its front, bent and blurred
//           where the wave is passing; colour rides on the front and is left
//           on the window's edges for a while. The icon stays in front until
//           the ring has left it behind, then goes. At T_TWO the output is the
//           interface under the window's clip, exactly what ContinuousClip
//           draws.
//
//           The wave is Distortion Waves 0.1.0 by Jakub Antalik
//           (libraries.dev/waves), as Liquid Glass UI's Sweep uses it
//           (liquidglass.onemorethink.dev/docs/sweep, glass-sweep.ts, a ring
//           "from the centre" with four colours of the caller's): its timeline
//           (model.ts: waveFront, rimLumps, the "center" style) and its shader
//           (renderer.ts: the lens, the progressive blur, the colour on the
//           front and on the edges) are ported here line for line, with their
//           numbers. See the notices below. What differs, and why:
//             - it plays WAVE_SECONDS of the wave's own time in T_TWO seconds
//               (about 2.4 times its speed), and the hairline on the edges
//               clears sooner (W_HAIR_LINGER, W_HAIR_FADE), so that all of it
//               has gone by T_TWO;
//             - ahead of the front is the desktop, of which there is no
//               picture: it is not bent or blurred, the interface comes in
//               behind the front and the colour is laid over both;
//             - the two blurred copies of the page are taken with a few reads
//               around each pixel, not made beforehand;
//             - its particles (a second pass) are left out;
//             - the colour on the edges has no step on the corners' diagonals
//               (sideAt);
//             - no dither on the interface: the last frame must equal
//               ContinuousClip's.
//
// Nothing is drawn outside the block, what surrounds it and (in part 3) the
// swept part of the window: the rest of the window is the desktop.
// Lengths are logical pixels. Output is premultiplied.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float reveal;
    float iconSize;      // edge of the block and of the icon
    float dark;          // 1: dark interface (light logo), 0: light interface
    float backdropSize;  // edge of the square of desktop in "backdrop", centred on "center"
    float interfaceOn;   // 1: "source" is the interface (main window), 0: there is none (splash)
    float radius;        // window corner radius (ContinuousClip)
    float rimWidth;      // line just inside the window edge (ContinuousClip)
    float shown;         // 0: draw nothing at all
    float covered;       // 1: the splash is still above this window: it draws the lean
    vec2 size;           // item size
    vec2 center;         // where the block opens
    vec4 ink;            // logo colour
    vec4 rimColor;
    vec4 accent;         // the wave's colour where the background has none
};
layout(binding = 1) uniform sampler2D source;     // the interface, premultiplied
layout(binding = 2) uniform sampler2D icon;       // application icon, premultiplied
layout(binding = 3) uniform sampler2D mark;       // logo letters, alpha
layout(binding = 4) uniform sampler2D backdrop;   // the desktop behind the block
layout(binding = 5) uniform sampler2D tints;      // the interface's background, 4 x 4

// Keep T_ONE and T_TWO equal to phaseOne and phaseTwo in StartupScene.qml.
const float T_GLASS = 0.46;  // the glass has opened and rested
const float T_ICON = 1.06;   // the icon is complete
const float T_ONE = 1.08;
const float T_TWO = 0.90;
// ---- Distortion Waves: the "center" style (model.ts, defaultStyle), in points
// and seconds. A point is PHONE-relative: see k in main().
const float WAVE_SECONDS = 2.2;    // of the wave's time, played in T_TWO
const float PHONE = 393.0 * 852.0;
const float COVER_ZONE = 60.0;
const float OVERSHOOT = 100.0;
const float W_TRAVEL = 3.43;
const float W_LINGER = -0.35;
const float W_RIM_FADE = 2.51;
const float W_HAIR_LINGER = 0.30;  // 0.96 there
const float W_HAIR_FADE = 1.90;    // 3 there
const float W_AMPLITUDE = 20.4;
const float W_LENS = 90.0;
const float W_SWELL = 13.2;
const float W_BLUR = 10.8;
const float W_BLUR_AHEAD = 54.0;
const float W_BLUR_BEHIND = 144.0;
const float W_NEAR = 7.0;
const float W_LEAD = 78.0;
const float W_TAIL = 180.0;
const float W_STRENGTH = 0.6;
const float W_RIM_WIDTH = 14.0;
const float W_RIM_UNEVEN = 1.0;
const float W_RIM_STRENGTH = 0.6;
const float W_RIM_SOFT = 205.8;
const float W_RIM_PULSE = 0.6;
const float W_HAIR_WIDTH = 1.5;
const float W_HAIR_OPACITY = 0.9;
const float W_HAIR_WHITE = 0.95;
const float PI = 3.14159265;
const float OPEN_SCALE = 1.10;  // the Lab's default; macOS itself uses 1.01
const float LEAN_REACH = 116.0; // the lean ends here: the backdrop is 240 wide
// The logo inside the icon artwork (measured on app-icon-*-256.png): edge of
// the logo's 1024-unit box and its offset, both in icon edges; and the centre
// of the letters inside that box.
const float MARK_BOX = 1.022;
const vec2 MARK_OFFSET = vec2(-0.0156, 0.0137);
const vec2 MARK_CENTRE = vec2(0.5135, 0.4942);
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

float roundedBox(vec2 p, vec2 halfSize, float corner) {
    vec2 q = abs(p) - halfSize + corner;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}
// Outward normal of the rounded box: towards the nearest edge.
vec2 boxNormal(vec2 p, vec2 halfSize, float corner) {
    vec2 sg = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
    vec2 q = abs(p) - (halfSize - corner);
    if (q.x > 0.0 && q.y > 0.0) return normalize(q) * sg;
    return q.x > q.y ? vec2(sg.x, 0.0) : vec2(0.0, sg.y);
}
// The Lab's spring (m 1, k 631.65, c 51.66: slightly over-damped), 0 -> 1.
float spring(float t) {
    const float r1 = -19.868, r2 = -31.792;
    return t <= 0.0 ? 0.0 : 1.0 - (r2 * exp(r1 * t) - r1 * exp(r2 * t)) / (r2 - r1);
}
// Inner refraction of a large shape: depth inside the rim -> shift, both pt.
float refractProfile(float s) {
    if (s <= 0.5) return 59.5;
    if (s <= 2.0) return mix(59.5, 46.5, (s - 0.5) / 1.5);
    if (s <= 4.0) return mix(46.5, 33.0, (s - 2.0) / 2.0);
    if (s <= 6.0) return mix(33.0, 27.5, (s - 4.0) / 2.0);
    if (s <= 8.0) return mix(27.5, 21.5, (s - 6.0) / 2.0);
    if (s <= 10.0) return mix(21.5, 16.0, (s - 8.0) / 2.0);
    if (s <= 15.0) return mix(16.0, 7.0, (s - 10.0) / 5.0);
    if (s <= 20.0) return mix(7.0, 0.0, (s - 15.0) / 5.0);
    return 0.0;
}
// Top and bottom highlight: depth pt -> added value.
float highlightProfile(float s) {
    float h = s < 0.75 ? mix(103.0, 59.0, clamp((s - 0.25) / 0.5, 0.0, 1.0))
            : s < 1.25 ? mix(59.0, 21.0, (s - 0.75) / 0.5)
            : 21.0 * exp(-(s - 1.25) / 1.8);
    return h / 255.0;
}
// Clamped: tanh of a large argument is not a number on some drivers.
float normalCdf(float x) {
    x = clamp(x, -5.0, 5.0);
    return 0.5 * (1.0 + tanh(0.7978845608 * (x + 0.044715 * x * x * x)));
}
vec3 desktop(vec2 p) {
    return texture(backdrop, clamp((p - center) / backdropSize + 0.5, vec2(0.002), vec2(0.998))).rgb;
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }
float chroma(vec3 c) { return max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)); }
// The colour's hue at a given lightness and strength.
vec3 shade(vec3 c, float light, float strength) {
    float y = dot(c, LUMA);
    return clamp(vec3(light) + (c - y) / max(chroma(c), 0.04) * strength, 0.0, 1.0);
}

// ---- Distortion Waves (model.ts, renderer.ts) -------------------------------
// CSS cubic-bezier(x1, y1, x2, y2), solved by halving.
float bez(float t, float a, float c) { float r = 1.0 - t; return 3.0 * r * r * t * a + 3.0 * r * t * t * c + t * t * t; }
float ease(float x, float x1, float y1, float x2, float y2) {
    if (x <= 0.0) return 0.0;
    if (x >= 1.0) return 1.0;
    float lo = 0.0, hi = 1.0;
    for (int i = 0; i < 16; i++) {
        float m = 0.5 * (lo + hi);
        if (bez(m, x1, x2) < x) lo = m; else hi = m;
    }
    return bez(0.5 * (lo + hi), y1, y2);
}
float edgeSDF(vec2 p, vec2 halfSize, float corner) {
    float r = min(corner, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - (halfSize - r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
// Where along the area's edge a point is, and the edge's whole length.
vec2 perimeterAt(vec2 p, vec2 halfSize, float r) {
    float ex = max(halfSize.x - r, 0.0);
    float ey = max(halfSize.y - r, 0.0);
    float arc = 0.5 * PI * r;
    float P = 4.0 * (ex + ey + arc);
    float ax = abs(p.x), ay = abs(p.y);
    if (ax > ex && ay > ey) {
        vec2 v = p - vec2(sign(p.x) * ex, sign(p.y) * ey);
        float a, base;
        if (p.x >= 0.0 && p.y < 0.0) { a = atan(v.x, -v.y); base = ex; }
        else if (p.x >= 0.0) { a = atan(v.y, v.x); base = ex + arc + 2.0 * ey; }
        else if (p.y >= 0.0) { a = atan(-v.x, v.y); base = 3.0 * ex + 2.0 * arc + 2.0 * ey; }
        else { a = atan(-v.y, -v.x); base = 3.0 * ex + 3.0 * arc + 4.0 * ey; }
        return vec2(base + r * clamp(a, 0.0, 0.5 * PI), P);
    }
    bool sideHit = ax > ex ? true : (ay > ey ? false : (halfSize.x - ax) < (halfSize.y - ay));
    if (sideHit) return vec2(p.x >= 0.0 ? ex + arc + (p.y + ey) : 3.0 * ex + 3.0 * arc + 2.0 * ey + (ey - p.y), P);
    return vec2(p.y < 0.0 ? (p.x >= 0.0 ? p.x : P + p.x) : ex + 2.0 * arc + 2.0 * ey + (ex - p.x), P);
}
// The same measure along one given side (the left and right ones, or the top
// and bottom ones), for a point that may be nearer the other. Ours: see where
// it is used.
float sideAt(vec2 p, vec2 halfSize, float r, bool upright) {
    float ex = max(halfSize.x - r, 0.0);
    float ey = max(halfSize.y - r, 0.0);
    float arc = 0.5 * PI * r;
    float P = 4.0 * (ex + ey + arc);
    float x = clamp(p.x, -ex, ex), y = clamp(p.y, -ey, ey);
    if (upright) return p.x >= 0.0 ? ex + arc + (y + ey) : 3.0 * ex + 3.0 * arc + 2.0 * ey + (ey - y);
    return p.y < 0.0 ? (x >= 0.0 ? x : P + x) : ex + 2.0 * arc + 2.0 * ey + (ex - x);
}
float lumpHash(float i, float a, float b) { return fract(sin(i * a + b) * 43758.5453); }
// The lumps on the edges (rimLumps) and how thick the colour is there (rimThickness).
float rimThickness(float along, float P, float time) {
    float t = 0.08;
    for (int n = 0; n < 7; n++) {
        float i = float(n);
        float a = lumpHash(i, 12.9898, 1.3);
        float b = lumpHash(i, 78.233, 4.1);
        float c = lumpHash(i, 39.425, 2.7);
        float centre = P * (i + 0.35 * a) / 7.0 + time * (-22.0 + 44.0 * b) * (1.0 + 2.0 * W_RIM_PULSE);
        float len = P / 7.0 * (0.2 + 0.25 * c);
        float breath = (0.25 + 0.3 * W_RIM_PULSE) * sin(time * (1.1 + 1.2 * a) * (1.0 + W_RIM_PULSE) + i * 2.4);
        float depth = (0.2 + 2.6 * b) * (1.0 + breath);
        float ds = along - centre;
        ds -= P * floor(ds / P + 0.5);
        float k = ds / len;
        t += depth * exp(-k * k);
    }
    return t / 1.0498;
}
float dither(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))) - 0.5; }
vec3 toOklab(vec3 c) {
    vec3 lin = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
    float l = pow(0.4122214708 * lin.r + 0.5363325363 * lin.g + 0.0514459929 * lin.b, 1.0 / 3.0);
    float m = pow(0.2119034982 * lin.r + 0.6806995451 * lin.g + 0.1073969566 * lin.b, 1.0 / 3.0);
    float s = pow(0.0883024619 * lin.r + 0.2817188376 * lin.g + 0.6299787005 * lin.b, 1.0 / 3.0);
    return vec3(0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s);
}
vec3 oklabToSRGB(vec3 c) {
    float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    l = l * l * l; m = m * m * m; s = s * s * s;
    vec3 lin = clamp(vec3(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s), 0.0, 1.0);
    return mix(12.92 * lin, 1.055 * pow(lin, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), lin));
}
// Sweep's palette of four colours of the caller's (glass-sweep.ts, paletteOf):
// vivid, light, deep, pale, vivid, light-pale, vivid-deep, read around a ring.
vec3 paletteAt(float u, vec3 deep, vec3 vivid, vec3 light, vec3 pale) {
    float x = fract(u) * 7.0;
    float i = min(floor(x), 6.0);
    float m = fract(x);
    m = m * m * (3.0 - 2.0 * m);
    vec3 a = i < 0.5 ? vivid : i < 1.5 ? light : i < 2.5 ? deep : i < 3.5 ? pale : i < 4.5 ? vivid : i < 5.5 ? mix(light, pale, 0.5) : mix(vivid, deep, 0.5);
    vec3 b = i < 0.5 ? light : i < 1.5 ? deep : i < 2.5 ? pale : i < 3.5 ? vivid : i < 4.5 ? mix(light, pale, 0.5) : i < 5.5 ? mix(vivid, deep, 0.5) : vivid;
    return mix(toOklab(a), toOklab(b), m);
}
// A blurred copy of the interface at one place: Gaussian, sigma in pixels.
vec4 blurredUi(vec2 uv, float sigma) {
    vec4 sum = texture(source, uv);
    float weight = 1.0;
    // Turned by a different angle at every pixel: a fixed pattern of reads
    // shows as dots on small sharp shapes.
    float turned = 6.2831853 * (dither(gl_FragCoord.xy) + 0.5);
    for (int ring = 1; ring <= 4; ring++) {
        float r = sigma * (0.05 + 0.5 * float(ring));
        float w = exp(-0.5 * r * r / (sigma * sigma));
        for (int n = 0; n < 8; n++) {
            float a = turned + (float(n) + 0.5 * float(ring)) * 0.7853982;
            sum += w * texture(source, uv + r * vec2(cos(a), sin(a)) / size);
            weight += w;
        }
    }
    return sum / weight;
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float t = min(time, T_ONE);
    vec2 rel = p - center;
    float dist = length(rel);
    vec2 dir = dist > 0.001 ? rel / dist : vec2(0.0, -1.0);
    float u2 = clamp(reveal / T_TWO, 0.0, 1.0);

    // ---- Parts 1 and 2: the block -----------------------------------------
    float open = clamp(spring(t), 0.0, 1.0);
    // Colouring, 0 .. 1; and the liquid's unrest, which is gone at T_ICON.
    float fill = clamp((t - T_GLASS) / (T_ICON - T_GLASS), 0.0, 1.0);
    float unrest = sin(3.1415927 * fill) * (1.0 - fill);
    // ---- The wave's front at this moment (model.ts, waveFront; a ring) ------
    // A point is as many pixels as the window is larger than the phone the
    // wave was tuned on (glass-sweep.ts).
    float k = clamp(sqrt(size.x * size.y / PHONE), 0.6, 2.2);
    vec2 area = size / k;
    vec2 pp = p / k;
    vec2 origin = center / k;
    float hold = 0.5 * iconSize / k;                   // startRadius: half the icon
    float wt = u2 * WAVE_SECONDS;
    float wx = clamp(wt / W_TRAVEL, 0.0, 1.0);
    float moved = ease(wx, 0.22, 1.0, 0.36, 1.0);
    float reach = length(max(origin, area - origin));
    float crossed = reach + W_SWELL + COVER_ZONE;
    float waveRadius = hold + (crossed + OVERSHOOT - hold) * moved;
    // The icon stays in front until the ring has left it behind, then goes.
    float plate = 1.0 - smoothstep(2.2 * hold, 4.5 * hold, waveRadius);
    // The lean: grows for as long as the interface is awaited (fast at first),
    // swells and falls slowly, is struck further in when the sweep starts and
    // let go as the ring leaves.
    float waited = max(time - (T_ICON - 0.10), 0.0);
    float held = max(time - T_ONE, 0.0);
    float breath = 0.5 - 0.5 * cos(6.2831853 * held / 1.9);
    float lean = (1.0 - exp(-waited / 0.35)) * (0.62 + 0.20 * (1.0 - exp(-held / 1.2)) + 0.18 * breath * smoothstep(0.0, 0.4, held));
    lean = (lean + 0.75 * smoothstep(0.0, 0.07, u2)) * (1.0 - smoothstep(0.07, 0.30, u2));
    breath *= (1.0 - smoothstep(0.0, 0.2, u2)) * step(0.0001, held);
    // The block's scale: the open scale, a wobble while it fills, the breath.
    float squash = 0.045 * unrest * sin(21.0 * fill);
    vec2 scale = (1.0 + (OPEN_SCALE - 1.0) * (1.0 - open) + 0.010 * breath - 0.06 * (1.0 - plate)) * vec2(1.0 + squash, 1.0 - squash);
    vec2 q = rel / (iconSize * scale);            // -0.5 .. 0.5 across the block
    vec2 halfBlock = 0.5 * iconSize * scale;
    float corner = 0.30 * iconSize * min(scale.x, scale.y);
    float d = roundedBox(rel, halfBlock, corner);
    vec2 n = boxNormal(rel, halfBlock, corner);
    // The block's outline is the icon artwork's own.
    float body = abs(q.x) < 0.5 && abs(q.y) < 0.5 ? texture(icon, q + 0.5).a : 0.0;

    vec4 block = vec4(0.0);
    if (body > 0.0 && open > 0.0 && plate > 0.0) {
        // Clear glass over the desktop: refraction, face tone, highlight.
        float depth = max(-d, 0.0);
        float shift = open * refractProfile(depth / max(open, 1e-4));
        vec3 seen = desktop(p - n * shift);
        float y = dot(seen, LUMA);
        vec3 toned = clamp(vec3(0.114 + y * (0.74 - 0.114)) + 1.2 * (seen - y), 0.0, 1.0);
        vec3 glass = mix(seen, toned, open);
        float tone = 1.0 + 0.42 * clamp(1.0 - pow((dot(glass, LUMA) - 0.46) / 0.34, 2.0), 0.0, 1.0);
        glass += open * highlightProfile(depth) * smoothstep(0.83, 0.94, abs(n.y)) * tone;

        // The artwork flows in from the middle. rho is 1 on the block's edge;
        // the front is uneven and each colour's front lies a little apart.
        float rho = pow(pow(abs(q.x) * 2.0, 3.0) + pow(abs(q.y) * 2.0, 3.0), 1.0 / 3.0);
        float angle = atan(q.y, q.x);
        float ragged = 0.55 * sin(3.0 * angle + 9.0 * fill) + 0.30 * sin(5.0 * angle - 13.0 * fill + 1.3)
                     + 0.15 * sin(8.0 * angle + 6.0 * fill + 4.0);
        float front = rho - 1.45 * fill * fill * (3.0 - 2.0 * fill) - 0.16 * unrest * ragged;
        vec3 split = vec3(-0.07, 0.0, 0.07) * (0.35 + unrest);
        vec3 inked = 1.0 - smoothstep(-0.07, 0.07, vec3(front) + split);
        // The letters and the liquid at the rim stir while it fills.
        vec2 stir = 0.030 * unrest * vec2(sin(17.0 * q.y + 23.0 * fill), cos(15.0 * q.x - 19.0 * fill));
        vec4 art = texture(icon, clamp(q + 0.5 + stir, 0.0, 1.0));
        vec3 artwork = art.rgb / max(art.a, 0.001);
        // A bright bead of liquid rides on the front.
        float bead = exp(-front * front / 0.006) * unrest;
        block = vec4(mix(glass, artwork, inked) + 0.55 * bead, 1.0) * body;
    }
    // The 1 px dark line just outside the left and right edges of the clear glass.
    if (d > 0.0 && d <= 1.0) {
        float line = 0.30 * open * (1.0 - smoothstep(0.55, 1.0, fill)) * smoothstep(0.83, 0.94, abs(n.x));
        block = over(block, vec4(0.0, 0.0, 0.0, line));
    }
    block *= plate;
    // The dimming around the glass: 10 % black over the resting block padded
    // 40 pt, blurred with sigma 50 pt. There at once on the open, gone once
    // the block is the icon.
    float pad = 0.5 * iconSize + 40.0;
    float haloX = normalCdf((rel.x + pad) / 50.0) - normalCdf((rel.x - pad) / 50.0);
    float haloY = normalCdf((rel.y + pad) / 50.0) - normalCdf((rel.y - pad) / 50.0);
    float halo = 0.10 * haloX * haloY * smoothstep(0.0, 0.02, t) * (1.0 - smoothstep(0.35, 0.95, fill));

    // The lean, around the icon: the desktop pulled towards it, and light.
    // Both end at LEAN_REACH, where the picture of the desktop ends.
    vec4 leaning = vec4(0.0);
    if (lean > 0.0 && covered < 0.5 && d > -2.0 && dist < LEAN_REACH) {
        float outer = 1.0 - smoothstep(0.62 * LEAN_REACH, LEAN_REACH, dist);
        float near = exp(-max(d, 0.0) / 16.0);
        float pull = 13.0 * lean * near * outer;
        float cover = min(lean * 4.0, 1.0) * outer * smoothstep(0.0, 6.0, pull);
        vec3 glow = dark > 0.5 ? vec3(0.86, 0.93, 1.0) : vec3(1.0);
        float light = 0.46 * lean * exp(-max(d, 0.0) / 14.0) * outer;
        leaning = over(vec4(glow * light, light), vec4(desktop(p + dir * pull), 1.0) * cover);
    }

    // ---- Part 3: the sweep (renderer.ts, MAIN_FRAG) ------------------------
    vec4 result = vec4(0.0);
    if (reveal > 0.0) {
        // The window's clip and the line inside its edge, as ContinuousClip.
        float clip = 1.0;
        float rim = 0.0;
        float extent = min(radius * 1.5, min(size.x, size.y) * 0.5);
        if (extent > 0.0) {
            vec2 c = max(abs(p - size * 0.5) - size * 0.5 + extent, vec2(0.0)) / extent;
            float cd = (pow(c.x * c.x * c.x + c.y * c.y * c.y, 1.0 / 3.0) - 1.0) * extent;
            float aa = max(fwidth(cd), 0.0001);
            clip = 1.0 - smoothstep(-0.5 * aa, 0.5 * aa, cd);
            if (rimWidth > 0.0) rim = smoothstep(-rimWidth - 0.5 * aa, -rimWidth + 0.5 * aa, cd);
        }
        // The rest of the front.
        float settling = 1.0 - smoothstep(0.2, 0.55, wx);
        float energy = smoothstep(0.0, 0.05, wx) * settling;
        float swell = W_SWELL * smoothstep(0.0, 0.3, moved);
        float glow = smoothstep(0.0, 0.07, wx) * settling;
        float clearStart = hold - W_RIM_SOFT;
        float clearEnd = reach + W_RIM_SOFT + W_SWELL;
        float clearRadius = clearStart + (clearEnd - clearStart) * ease((wt - W_LINGER) / W_RIM_FADE, 0.42, 0.0, 0.58, 1.0);
        float hairClearRadius = clearStart + (clearEnd - clearStart) * ease((wt - W_LINGER - W_HAIR_LINGER) / W_HAIR_FADE, 0.42, 0.0, 0.58, 1.0);
        float rimK = W_RIM_STRENGTH * smoothstep(0.0, 0.1, wx) * (1.0 - smoothstep(0.9, 1.0, wt / WAVE_SECONDS));
        bool cleared = waveRadius > crossed;

        // The field (fieldAt, a ring): distance to the front, negative behind it.
        vec2 raw = pp - origin;
        float l = max(length(raw), 1e-3);
        vec2 n2 = raw / l;
        float turn = atan(raw.y, raw.x);
        float bend = 0.62 * sin(2.0 * turn + wt * 1.1) + 0.38 * sin(3.0 * turn - wt * 1.5 + 1.7);
        float wd = (l - waveRadius) + swell * bend;
        // What the ring comes out from under is left alone (heldAt).
        float kept = smoothstep(hold * 0.9, hold * 1.8, l);

        // The interface through the swell (waveLens), with the progressive blur
        // (waveBlurMask): the near copy over the sharp one, the far one over that.
        float lu = wd / (W_LENS * (wd > 0.0 ? 0.85 : 1.5));
        vec2 swollen = n2 * energy * W_AMPLITUDE * exp(-lu * lu) * kept;
        float bu = wd / (wd > 0.0 ? W_BLUR_AHEAD : W_BLUR_BEHIND);
        float blur = energy * W_BLUR * exp(-bu * bu) * kept;
        float tn = clamp(blur / W_NEAR, 0.0, 1.0);
        tn = tn * tn * (3.0 - 2.0 * tn);
        float tf = clamp((blur - W_NEAR) / (W_BLUR - W_NEAR), 0.0, 1.0);
        tf = tf * tf * (3.0 - 2.0 * tf);
        // Ahead of the front is the desktop; the interface is behind it. (Its
        // first moment is ours: the interface comes in around the icon over a
        // few frames instead of at once.)
        float cover = cleared ? 0.0 : smoothstep(-COVER_ZONE, COVER_ZONE, wd);
        cover = mix(1.0, cover, smoothstep(0.0, 0.05, wx));
        if (interfaceOn > 0.5 && cover < 1.0) {
            vec2 uv = clamp((pp - swollen) * k, vec2(0.5), size - 0.5) / size;
            vec4 ui = texture(source, uv);
            if (tn > 0.0 && tf < 1.0) ui = mix(ui, blurredUi(uv, W_NEAR * k), tn);
            if (tf > 0.0) ui = mix(ui, blurredUi(uv, W_BLUR * k), tf);
            ui.rgb = ui.rgb * (1.0 - rimColor.a * rim) + rimColor.rgb * rim * ui.a;
            result = ui * (clip * (1.0 - cover));
        }

        // The colour (waveBand): on the front, and left on the window's edges.
        vec2 c = pp - area * 0.5;
        float cornerPt = radius / k;
        float hairW = W_HAIR_WIDTH / sqrt(k);
        float inset = max(-edgeSDF(c, area * 0.5, cornerPt), 0.0);
        bool nearEdge = rimK > 0.0 && inset < max(W_RIM_WIDTH * 2.2 * (1.0 + 1.9 * W_RIM_UNEVEN), hairW * 0.5 + 0.75);
        if (glow > 0.0 || nearEdge) {
            float lobes = 0.5 + 0.5 * sin(2.0 * turn + wt * 1.4) * cos(turn - wt * 0.7 + 1.2);
            float bandA = 0.0;
            if (glow > 0.0 && wd < W_LEAD) {
                if (wd >= 0.0) {
                    float kk = 1.0 - wd / W_LEAD;
                    bandA = kk * kk * kk * (kk * (kk * 6.0 - 15.0) + 10.0);
                } else {
                    bandA = pow(1.0 - clamp(-wd / (W_TAIL * mix(0.6, 1.3, lobes)), 0.0, 1.0), 2.3);
                }
                bandA *= glow * W_STRENGTH * mix(0.6, 1.0, exp(-inset / 140.0)) * kept;
            }
            float aroundA = atan(c.y / area.y, c.x / area.x);
            float rimA = 0.0;
            float hairA = 0.0;
            float shimmer = 0.5;
            if (nearEdge) {
                vec2 edge = perimeterAt(c, area * 0.5, cornerPt);
                // Ours: the package measures the thickness along the nearer
                // side alone, so it jumps on the diagonal of every corner and
                // a triangle shows there. Near a diagonal the two sides'
                // thicknesses are run into one another.
                float nearer = (area.y * 0.5 - abs(c.y)) - (area.x * 0.5 - abs(c.x));
                float upright = smoothstep(-36.0, 36.0, nearer);
                float lumped = rimThickness(edge.x, edge.y, wt);
                if (upright > 0.0 && upright < 1.0)
                    lumped = mix(rimThickness(sideAt(c, area * 0.5, cornerPt, false), edge.y, wt),
                                 rimThickness(sideAt(c, area * 0.5, cornerPt, true), edge.y, wt), upright);
                float thickness = max(1.0 + (lumped - 1.0) * W_RIM_UNEVEN, 0.04);
                float hk = inset / (W_RIM_WIDTH * thickness);
                float hug = exp(-hk * hk);
                float reached = 1.0 - smoothstep(-W_LEAD * 0.7, W_LEAD * 0.5, wd);
                float left = smoothstep(-W_RIM_SOFT, W_RIM_SOFT, wd + (waveRadius - clearRadius));
                shimmer = 0.5 + 0.5 * sin(wt * 3.4 - edge.x / edge.y * 4.0 * PI);
                rimA = hug * reached * left * rimK * mix(1.0, 0.7 + 0.3 * shimmer, W_RIM_PULSE);
                float line = 1.0 - smoothstep(hairW * 0.5, hairW * 0.5 + 0.75, inset);
                float hairLeft = smoothstep(-W_RIM_SOFT, W_RIM_SOFT, wd + (waveRadius - hairClearRadius));
                hairA = line * reached * hairLeft * rimK * W_HAIR_OPACITY
                      * mix(0.5, 1.0, smoothstep(0.1, 1.5, thickness))
                      * mix(1.0, 0.55 + 0.45 * shimmer, W_RIM_PULSE);
            }
            float a = 1.0 - (1.0 - bandA) * (1.0 - rimA);
            float total = 1.0 - (1.0 - a) * (1.0 - hairA);
            if (total > 0.0005) {
                // The four colours come from the interface's background (four
                // places on it); where that has no colour of its own (grey,
                // white, black) they are shades of the accent. From the back
                // of the wave to its front: deep, vivid, light, pale.
                vec3 c0 = texture(tints, vec2(0.125, 0.125)).rgb;
                vec3 c1 = texture(tints, vec2(0.875, 0.375)).rgb;
                vec3 c2 = texture(tints, vec2(0.125, 0.625)).rgb;
                vec3 c3 = texture(tints, vec2(0.875, 0.875)).rgb;
                float most = max(max(chroma(c0), chroma(c1)), max(chroma(c2), chroma(c3)));
                if (most < 0.10) {
                    c1 = accent.rgb;
                    c0 = mix(c1, c1.brg, 0.30);
                    c2 = mix(c1, c1.gbr, 0.25);
                    c3 = c2;
                } else {
                    // A place without colour takes its neighbour's.
                    vec3 best = chroma(c0) >= most ? c0 : chroma(c1) >= most ? c1 : chroma(c2) >= most ? c2 : c3;
                    c0 = mix(best, c0, smoothstep(0.15, 0.45, chroma(c0) / most));
                    c1 = mix(best, c1, smoothstep(0.15, 0.45, chroma(c1) / most));
                    c2 = mix(best, c2, smoothstep(0.15, 0.45, chroma(c2) / most));
                    c3 = mix(best, c3, smoothstep(0.15, 0.45, chroma(c3) / most));
                }
                vec3 deep = shade(c0, 0.26, 0.50);
                vec3 vivid = shade(c1, 0.44, 0.74);
                vec3 light = shade(c2, 0.68, 0.52);
                vec3 pale = shade(c3, 0.90, 0.18);

                float flow = 0.62 + turn / (2.0 * PI) + wt * 0.13 + wd * 0.0015;
                vec3 lab = paletteAt(flow, deep, vivid, light, pale);
                lab = mix(lab, toOklab(pale), 0.5 * exp(-pow(abs((wd - 30.0) / 50.0), 2.0)));
                lab = mix(lab, toOklab(deep), 0.5 * exp(-pow(abs((wd + 84.0) / 72.0), 2.0)));
                lab.yz *= 1.22;
                lab = mix(lab, vec3(0.99, 0.0, 0.0), 0.7 * exp(-pow(abs((wd + 8.0) / 26.0), 2.0)));
                vec3 rimLab = paletteAt(aroundA / (2.0 * PI) + wt * (0.12 + 0.25 * W_RIM_PULSE) + inset * 0.0012, deep, vivid, light, pale);
                rimLab.yz *= 1.1;
                lab = mix(lab, rimLab, rimA / (rimA + bandA + 1e-4));
                vec3 rgb = oklabToSRGB(lab);
                if (hairA > 0.0) {
                    vec3 hair = mix(oklabToSRGB(rimLab), vec3(1.0), W_HAIR_WHITE * (0.5 + 0.5 * shimmer));
                    rgb = (rgb * a * (1.0 - hairA) + hair * hairA) / total;
                }
                float noise = dither(gl_FragCoord.xy) * 2.0 / 255.0;
                float over_ = clamp(total + noise, 0.0, 1.0) * clip;
                result = result * (1.0 - over_) + vec4(clamp(rgb + noise, 0.0, 1.0), 1.0) * over_;
            }
        }
    }

    // ---- The logo on the clear glass; the artwork has its own letters -----
    float box = MARK_BOX * iconSize;
    vec2 rest = center + ((MARK_OFFSET - 0.5) * iconSize + MARK_CENTRE * box) * scale;
    vec2 uv = MARK_CENTRE + (p - rest) / (box * scale);
    float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
    float markAlpha = texture(mark, uv).a * inside * open * (1.0 - smoothstep(0.10, 0.70, fill)) * plate;

    result = over(result, leaning);
    result = over(vec4(0.0, 0.0, 0.0, halo), result);
    result = over(block, result);
    result = over(vec4(ink.rgb, 1.0) * markAlpha, result);
    fragColor = result * (qt_Opacity * shown);
}
