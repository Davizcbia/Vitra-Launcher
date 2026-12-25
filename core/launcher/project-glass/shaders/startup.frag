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
//           1. Open and colour (0 .. T_ICON). A drop of clear glass swells on
//              the desktop into the icon's shape, the letters seen through it.
//              Towards its rim the glass draws them out along the edge with
//              the colours apart, more and more, while the plate behind them
//              fills in: which is what the application icon is a picture of.
//              At T_ICON the picture is the application icon and nothing else.
//              The lens, its numbers and its timing are the opening of the
//              same author's AM Player (app/shaders/intro.frag, firstDrop, and
//              Intro.qml: its frames 4 to 30), with the letters of this icon.
//              The clear glass is the Control Center module of DockOver's
//              Animation Lab (dockover/dock/animation-lab, lg_glass.hlsl).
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
layout(binding = 3) uniform sampler2D field;      // distance to the letters' outline (tools/logo_field.py)
layout(binding = 4) uniform sampler2D backdrop;   // the desktop behind the block
layout(binding = 5) uniform sampler2D tints;      // the interface's background, 4 x 4

// Keep T_ONE and T_TWO equal to phaseOne and phaseTwo in StartupScene.qml.
const float T_ICON = 0.70;   // the icon is complete
const float T_ONE = 0.72;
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
const float LEAN_REACH = 116.0; // the lean ends here: the backdrop is 240 wide
// The logo inside the icon artwork (measured on app-icon-*-256.png): edge of
// the logo's 1024-unit box and its offset, both in icon edges.
const float MARK_BOX = 1.022;
const vec2 MARK_OFFSET = vec2(-0.0156, 0.0137);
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

// ---- The drop (AM Player, intro.frag) ----------------------------------------
// Lengths in half icon edges, from the middle.
float bell(float x) { return exp(-x * x); }
float part(float f, float a, float b) { return clamp((f - a) / (b - a), 0.0, 1.0); }
float norm(vec2 v, float n) { v = max(v, vec2(1e-5)); return pow(pow(v.x, n) + pow(v.y, n), 1.0 / n); }
// How far p is outside a rounded box b whose corners are continuous curves. All corner: a circle.
float continuousBox(vec2 p, vec2 b, float r) {
    float R = min(r * 1.6, min(b.x, b.y)), n = -1.0 / log2(1.0 - 0.29289 * min(r / R, 1.0));
    vec2 q = abs(p) - b + R;
    if (max(q.x, q.y) <= 0.0) return max(q.x, q.y) - R;
    float l = norm(max(q, 0.0), n);
    vec2 g = pow(max(q, 0.0) / l, vec2(n - 1.0));
    return (l - R) / max(length(g), 0.5);
}
// x where it is above 0, else 0, the bend between them drawn out.
float bent(float x) { const float k = 0.28; if (x >= k) return x; float u = max(x + k, 0.0) / (2.0 * k); return 2.0 * k * u * u * u * (1.0 - 0.5 * u); }
// The letters at q (in halves of the logo's box), softened by t.
float letters(vec2 q, float t) {
    vec3 d = texture(field, q * 0.25 + 0.5).rgb * 2.0 - 1.0;
    float far = max(max(abs(q.x), abs(q.y)) - 2.0, 0.0);
    float e = (abs(d.b) < 0.9 ? d.b * 0.02 : abs(d.r) < 0.97 ? d.r * 0.1 : d.g) - far;
    return 1.0 / (1.0 + exp(-clamp(e / t, -30.0, 30.0)));
}
// The size of the drop at frame f (1: the icon's), and of the letters in it.
float dropSize(float f) {
    return 0.4255 + 0.1241 * part(f, 3.0, 5.0) + 0.0709 * part(f, 5.0, 6.0) + 0.0674 * part(f, 6.0, 7.0) + 0.0638 * part(f, 7.0, 8.0)
         + 0.0496 * part(f, 8.0, 9.0) + 0.0177 * part(f, 9.0, 10.0) + 0.0248 * part(f, 10.0, 11.0) + 0.0320 * part(f, 11.0, 12.0)
         + 0.0142 * part(f, 12.0, 14.0) + 0.0071 * part(f, 14.0, 16.0) + 0.0390 * part(f, 16.0, 20.0) + 0.0284 * part(f, 20.0, 24.0) + 0.0355 * part(f, 24.0, 30.0);
}
float letterSize(float f) {
    return 1.470 - 0.092 * part(f, 4.0, 5.0) - 0.062 * part(f, 5.0, 6.0) - 0.059 * part(f, 6.0, 7.0) - 0.051 * part(f, 7.0, 8.0) - 0.036 * part(f, 8.0, 9.0)
         - 0.030 * part(f, 9.0, 10.0) - 0.068 * part(f, 10.0, 12.0) - 0.046 * part(f, 12.0, 14.0) - 0.023 * part(f, 14.0, 16.0) - 0.045 * part(f, 16.0, 20.0)
         - 0.045 * part(f, 20.0, 24.0) - 0.031 * part(f, 24.0, 30.0);
}
// How much of the letters is seen at c through a drop of half size w, for red, green and blue;
// d: distance to its edge, px: a device pixel.
vec3 throughDrop(vec2 c, float w, float d, float f, float px, bool night) {
    vec2 ab = max(abs(c) / w, vec2(1e-4)), way = sign(c);
    float square = smoothstep(9.0, 13.0, f), ball = 1.0 - smoothstep(8.8, 11.2, f);
    // [how far it draws in at the middle of a side, how deep, how steeply], the same in the
    // corners [, how it goes from one to the other], [how square the directions and the depth
    // are, how far the colours part at the edge and deep down], and how much of all of it.
    vec3 mids = night ? vec3(0.430, 0.443, 1.794) : vec3(0.343, 0.305, 1.065);
    vec4 corners = night ? vec4(0.560, 0.312, 1.963, 1.225) : vec4(0.467, 0.259, 1.315, 2.960);
    vec4 shape = night ? vec4(3.73, 3.05, 0.15, 1.08) : vec4(2.09, 3.35, 0.10, 1.70);
    float much = night ? 0.66 + 0.050 * part(f, 10.0, 14.0) + 0.080 * part(f, 14.0, 18.0) + 0.097 * part(f, 18.0, 22.0) + 0.085 * part(f, 22.0, 26.0) + 0.033 * part(f, 26.0, 30.0)
                       : 0.56 + 0.054 * part(f, 10.0, 13.4) + 0.235 * part(f, 13.4, 17.6) + 0.091 * part(f, 17.6, 20.0) + 0.107 * part(f, 20.0, 24.0) + 0.102 * part(f, 24.0, 32.4);
    // The last frames turn it into the glass the icon was drawn with (fitted to the artwork,
    // tools/icon_lens.py), so the icon is where this ends and not something laid over it.
    float end = smoothstep(14.0, 27.0, f);
    mids = vec3(mids.x * much, mids.yz);
    corners.x *= much;
    float edge = (night ? 0.13 : 0.11) * much * square;
    if (end > 0.0) {
        mids = mix(mids, night ? vec3(1.0803, 0.3362, 1.7325) : vec3(1.4694, 0.2999, 1.2189), end);
        corners = mix(corners, night ? vec4(0.6926, 0.1276, 0.3001, 4.4468) : vec4(0.6883, 0.1843, 0.3000, 2.7329), end);
        shape = mix(shape, night ? vec4(2.1009, 3.6044, 0.7604, 0.7542) : vec4(2.1074, 3.3393, -1.0302, -0.3494), end);
        edge = mix(edge, night ? -0.2385 : -0.2136, end);
    }
    float deep = clamp(1.0 - norm(ab, shape.y), 0.0, 1.0);
    float cn = 2.0 * ab.x * ab.y / dot(ab, ab), corner = pow(cn, corners.w) * cn * 1.25 / (cn + 0.25);
    vec2 n = normalize(way * pow(ab, vec2(shape.x - 1.0)));
    float pull = mix(mids.x * pow(bent(1.0 - deep / mids.y), mids.z) + edge * exp(-deep / 0.032),
                     corners.x * pow(bent(1.0 - deep / corners.y), corners.z), corner);
    float apart = pull * mix(shape.z, shape.w, min(deep / 0.3, 1.0)) * mix(1.0, smoothstep(0.03, 0.22, deep), corner);
    vec2 drawn = n * pull, split = n * apart;
    if (ball > 0.0) {   // seen from the middle outwards, then back again
        float r = length(c) / w;
        float where = 0.50 + 0.04 * part(f, 4.0, 5.0) + 0.03 * part(f, 5.0, 6.0) + 0.03 * part(f, 6.0, 7.0) + 0.02 * part(f, 7.0, 8.0) + 0.02 * part(f, 8.0, 9.0) + 0.07 * part(f, 9.0, 10.0);
        float most = w * (0.40 + 0.065 * part(f, 4.0, 5.0) + 0.035 * part(f, 5.0, 6.0) + 0.015 * part(f, 6.0, 7.0) + 0.045 * part(f, 7.0, 8.0) + 0.075 * part(f, 8.0, 9.0) + 0.12 * part(f, 9.0, 10.0));
        float last = w * (night ? 0.07 + 0.27 * part(f, 5.0, 6.0) + 0.05 * part(f, 6.0, 9.0) + 0.21 * part(f, 9.0, 10.0) : 0.06 + 0.18 * part(f, 5.0, 8.0) + 0.11 * part(f, 8.0, 9.0) + 0.25 * part(f, 9.0, 10.0));
        float u = r / where;
        float seen = u < 1.0 ? most * u * (1.5 - 0.5 * u * u) : mix(most, last, smoothstep(0.0, 1.0, (r - where) / (0.86 - where)));
        vec2 o = c / max(length(c), 1e-5);
        drawn = mix(drawn, c - o * seen, ball);
        split = mix(split, o * w * 0.085 * smoothstep(0.1, 0.8, r), ball);
    }
    float size_ = mix(letterSize(f) * MARK_BOX / 0.882, night ? 1.0209 : 1.0399, end);
    vec2 middle = mix(MARK_OFFSET * 2.0, night ? vec2(-0.0082, 0.0243) : vec2(0.0175, 0.0457), end);
    float noise = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    float t = max(px * 0.45, length(split) / 28.0 * 0.8) / size_;
    vec3 seenAt = vec3(0.0), sum = vec3(0.0);
    for (int i = 0; i < 28; ++i) {
        float x = (float(i) + 0.5 + noise * 0.8) / 28.0;
        vec3 colour = exp(-pow((vec3(x) - vec3(0.14, night ? mix(0.5, 0.36, ball) : 0.62, 0.86)) / 0.10, vec3(2.0)));
        seenAt += colour * letters((c - drawn - split * (x - 0.5) * (night ? 1.0 : -1.0) - middle) / size_, t);
        sum += colour;
    }
    vec3 m = seenAt / sum;
    // At the very edge the colours leave one after the other.
    float de = -d / w;
    square *= 1.0 - end;
    if (night) m *= mix(vec3(1.0), smoothstep(vec3(-0.006, 0.004, 0.012), vec3(0.008, 0.042, 0.080), vec3(de)) + vec3(0.0, 0.10, 0.30) * smoothstep(0.030, 0.004, de), square);
    else m *= 1.0 - square * bell((de - 0.050) / 0.026) * vec3(0.92, 0.12, 0.30) - square * smoothstep(0.018, 0.0, de) * vec3(0.95, 0.55, 0.1);
    return clamp(m, 0.0, 1.0);
}
// The glass's own light: hairlines along the edge and, while it is a ball, rings.
float dropLight(vec2 c, float w, float d, float corner, float f, float px, float inked, float inside) {
    float turn = atan(-c.y, c.x), ball = 1.0 - smoothstep(8.8, 11.2, f), line = max(0.0045, px * 0.8), r = length(c) / w;
    float tl = pow(max(cos(turn - 2.45), 0.0), 3.0), br = pow(max(cos(turn + 0.75), 0.0), 3.0), tr = max(cos(turn - 0.9), 0.0);
    float light = bell((d - 0.014) / line) * (0.30 + 0.6 * tl + 0.45 * br) + bell((d - 0.002) / line) * (0.10 + 0.35 * tl + 0.2 * tr);
    float inner = continuousBox(c, vec2(max(w - 0.125, 0.1)), max(corner - 0.125, 0.14));
    light += smoothstep(10.0, 13.0, f) * (1.0 - inked * 0.8) * bell(inner / (line * 1.5)) * (0.10 + 0.9 * pow(max(cos(turn - 2.35), 0.0), 12.0) + 1.1 * pow(max(cos(turn + 0.75), 0.0), 16.0));
    light += ball * (1.0 - inked * 0.7) * inside * (bell((r - 0.965) / 0.012) * (0.12 + 0.50 * br + 0.42 * tr) + bell((r - 0.905) / 0.026) * (0.04 + 0.38 * tr + 0.46 * br) + bell((r - 0.850) / 0.012) * 0.16 * tr);
    return light;
}

// ---- Distortion Waves (model.ts, renderer.ts) -------------------------------
// CSS cubic-bezier(x1, y1, x2, y2), solved by Newton's method: four steps are exact for the two
// curves used here, and every pixel takes them.
float bez(float t, float a, float c) { float r = 1.0 - t; return 3.0 * r * r * t * a + 3.0 * r * t * t * c + t * t * t; }
float bezSlope(float t, float a, float c) { float r = 1.0 - t; return 3.0 * r * r * a + 6.0 * r * t * (c - a) + 3.0 * t * t * (1.0 - c); }
float ease(float x, float x1, float y1, float x2, float y2) {
    if (x <= 0.0) return 0.0;
    if (x >= 1.0) return 1.0;
    float t = x;
    for (int i = 0; i < 4; i++) t -= (bez(t, x1, x2) - x) / bezSlope(t, x1, x2);
    return bez(t, y1, y2);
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

    // ---- Part 1: the drop --------------------------------------------------
    float open = clamp(spring(t), 0.0, 1.0);
    // Its frame of the AM Player's opening, and how much of the icon is there.
    float frame = 4.0 + 26.0 * clamp(t / T_ICON, 0.0, 1.0);
    float fill = clamp((t - 0.14) / (T_ICON - 0.14), 0.0, 1.0);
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
    vec2 scale = vec2(1.0 + 0.010 * breath - 0.06 * (1.0 - plate));
    vec2 q = rel / (iconSize * scale);            // -0.5 .. 0.5 across the block
    vec2 at = 2.0 * q;                            // in half edges
    float px = max(fwidth(at.x), 1e-4);
    // The drop, only where it can be: the sweep draws the whole window.
    float grown = 0.0, round_ = 0.0, outside = 1e3, d = 1e3;
    vec2 n = vec2(0.0);
    if (dist < iconSize) {
        grown = dropSize(frame);
        round_ = grown * (1.0 - 0.05 * part(frame, 8.0, 9.0) - 0.10 * part(frame, 9.0, 10.0) - 0.11 * part(frame, 10.0, 11.0) - 0.08 * part(frame, 11.0, 12.0) - 0.06 * part(frame, 12.0, 13.0));
        outside = continuousBox(at, vec2(grown), round_);
        vec2 halfBlock = 0.5 * iconSize * scale * grown;
        float corner = 0.5 * iconSize * scale.x * round_;
        d = roundedBox(rel, halfBlock, corner);
        n = boxNormal(rel, halfBlock, corner);
    }
    // The last of it settles into the artwork, whose outline is its own.
    float settled = smoothstep(0.80, 1.0, fill);
    vec4 art = abs(q.x) < 0.5 && abs(q.y) < 0.5 ? texture(icon, q + 0.5) : vec4(0.0);
    float inDrop = smoothstep(0.5 * px, -0.5 * px, outside);
    float body = mix(inDrop, art.a, settled);

    vec4 block = vec4(0.0);
    if (body > 0.0 && plate > 0.0) {
        bool night = dark > 0.5;
        vec3 looks = vec3(0.0);
        if (settled < 1.0) {
            // Clear glass over the desktop: refraction, face tone, highlight.
            float depth = max(-d, 0.0);
            float shift = open * refractProfile(depth / max(open, 1e-4));
            vec3 seen = desktop(p - n * shift);
            float y = dot(seen, LUMA);
            vec3 toned = clamp(vec3(0.114 + y * (0.74 - 0.114)) + 1.2 * (seen - y), 0.0, 1.0);
            looks = mix(seen, toned, open);
            float tone = 1.0 + 0.42 * clamp(1.0 - pow((dot(looks, LUMA) - 0.46) / 0.34, 2.0), 0.0, 1.0);
            looks += open * highlightProfile(depth) * smoothstep(0.83, 0.94, abs(n.y)) * tone * (1.0 - smoothstep(0.1, 0.5, fill));
            // The icon's plate comes in behind the letters, and the letters take its ink.
            float filled = smoothstep(0.05, 0.50, fill);
            looks = mix(looks, night ? vec3(0.0) : vec3(0.871, 0.882, 0.902), filled);
            vec3 written = mix(ink.rgb, night ? vec3(0.894, 0.914, 0.945) : vec3(0.004), filled);
            vec3 m = throughDrop(at, grown, outside, frame, px, night);
            float light = dropLight(at, grown, outside, round_, frame, px, max(m.r, max(m.g, m.b)), inDrop);
            looks = mix(looks, written, m) + light * (1.0 - smoothstep(0.55, 0.85, fill)) * (night ? vec3(0.80, 0.90, 1.0) * 0.8 : vec3(0.16));
        }
        block = vec4(clamp(mix(looks, art.rgb / max(art.a, 0.001), settled), 0.0, 1.0), 1.0) * body;
    }
    block *= plate;
    // The dimming around the glass: 10 % black over the resting block padded
    // 40 pt, blurred with sigma 50 pt. Gone once the block is the icon.
    float halo = 0.0;
    if (fill < 0.95) {
        float pad = 0.5 * iconSize + 40.0;
        float haloX = normalCdf((rel.x + pad) / 50.0) - normalCdf((rel.x - pad) / 50.0);
        float haloY = normalCdf((rel.y + pad) / 50.0) - normalCdf((rel.y - pad) / 50.0);
        halo = 0.10 * haloX * haloY * smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.35, 0.95, fill));
    }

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
            float aa = max(length(vec2(dFdx(cd), dFdy(cd))), 0.0001);
            clip = clamp(0.5 - cd / aa, 0.0, 1.0);
            if (rimWidth > 0.0) rim = clamp(0.5 + (cd + rimWidth) / aa, 0.0, 1.0);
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

    result = over(result, leaning);
    result = over(vec4(0.0, 0.0, 0.0, halo), result);
    result = over(block, result);
    fragColor = result * (qt_Opacity * shown);
}
