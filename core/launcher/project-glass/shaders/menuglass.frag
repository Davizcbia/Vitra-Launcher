// SPDX-License-Identifier: GPL-3.0-only
// The glass of a context menu as macOS 27.2 draws it: DockOver's recipe (dockui/src/glass/mac_glass.cpp, "Regular"),
// whose numbers were read from a Mac and compared with its pictures point by point (0.7 to 1.4 of 255 off). By the
// menu's short side, the appearance and the Liquid Glass slider. Distances in points, colours as the screen has them.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;     // with room for the shadow
    vec2 panelSize;
    vec2 viewportSize;
    vec4 panelRect;    // where it is in the page
    float room;
    float cornerRadius;
    float dark;
    float amount;      // the slider: 0 clear, 0.5 as delivered, 1 tinted
    float resting;     // its submenu is open: the glass of a window that is not in use
    vec3 widths;       // the blurs' widths: near, wide, bleed
};
layout(binding = 1) uniform sampler2D sharpSource;
layout(binding = 2) uniform sampler2D nearSource;
layout(binding = 3) uniform sampler2D wideSource;
layout(binding = 4) uniform sampler2D bleedSource;
const vec3 kW = vec3(0.2126, 0.7152, 0.0722);

// The continuous corner of every shape here (continuousclip.frag): superellipses over one and a half radii.
float outline(vec2 p) {
    vec2 h = panelSize * 0.5;
    float r = min(cornerRadius, min(h.x, h.y)), e = min(r * 1.5, min(h.x, h.y));
    vec2 q = abs(p) - h + e, v = max(q, vec2(0.0)) / e;
    return (pow(v.x * v.x * v.x + v.y * v.y * v.y, 1.0 / 3.0) - 1.0) * e + min(max(q.x, q.y), 0.0);
}
vec2 onPage(vec2 at) { return clamp(at / max(viewportSize, vec2(1.0)), vec2(0.0005), vec2(0.9995)); }
// Never less than the near blur: mixed with the sharp page it would show thin lines and text twice.
vec3 blurred(vec2 at, float sigma) {
    vec2 uv = onPage(at);
    vec3 near = textureLod(nearSource, uv, 0.0).rgb;
    return mix(near, textureLod(wideSource, uv, 0.0).rgb, clamp((sigma - widths.x) / (widths.y - widths.x), 0.0, 1.0));
}
vec3 ycc(vec3 c, float black, float white, float chroma) {
    float y = dot(c, kW);
    return vec3(black + (white - black) * y) + chroma * (c - vec3(y));
}
float along(float s, float lo, float hi, float a, float b) { return mix(a, b, clamp((s - lo) / (hi - lo), 0.0, 1.0)); }
float lit(float d, float fw, float h, float curve, float bias, float w) {
    // On a screen without scaling the line is one row, brighter than the mean of the two of a finer one.
    float into = d - 0.13 * max(fw - 0.5, 0.0);
    float p = (1.0 - curve) * (d < h ? 1.0 : 0.0) + curve * (1.0 - clamp(into / h, 0.0, 1.0));
    float a = p * clamp(d / fw + 0.5, 0.0, 1.0) * clamp((h - d) / fw + 0.5, 0.0, 1.0) * w;
    return a / max(1.0 + bias * (1.0 - a), 1e-6);
}
float lobe(float towards, float edge) { return clamp((towards - edge) / max(1.0 - edge, 1e-6), 0.0, 1.0); }

void main() {
    vec2 local = qt_TexCoord0 * itemSize - vec2(room);
    vec2 p = local - panelSize * 0.5;
    float d = outline(p), fw = max(fwidth(d), 1e-4);
    float inside = clamp(0.5 - d / fw, 0.0, 1.0);
    // A window's shadow: black, radius 24, 10 down; of one not in use 16 and 4.
    float below = outline(p - vec2(0.0, mix(10.0, 4.0, resting)));
    float shadow = 0.3 * mix(mix(0.7, 0.8, dark), mix(0.55, 0.65, dark), resting) / (1.0 + exp(clamp(1.702 * below / mix(19.2, 12.8, resting), -30.0, 30.0))) * (1.0 - inside);
    // The dark line down the sides: half a point wide, a pixel at the least, just outside the outline.
    float line = clamp((min(d + 0.5 * fw, max(0.5, fw)) - max(d - 0.5 * fw, 0.0)) / fw, 0.0, 1.0) * (1.0 - inside);
    if (inside <= 0.0 && line <= 0.0) { fragColor = vec4(0.0, 0.0, 0.0, shadow) * qt_Opacity; return; }

    float s = max(min(panelSize.x, panelSize.y), 1.0);
    // On the Mac a menu under 160 is blurred less in its middle, down to not at all: over cards, whose names
    // then stand between its rows, that is hard to read. Here every menu has the blur of a large one.
    float size = 1.0, clearHalf = min(2.0 * amount, 1.0), tintHalf = max(2.0 * amount - 1.0, 0.0);
    vec2 page = panelRect.xy + local * panelRect.zw / max(panelSize, vec2(1.0));
    vec2 normal = normalize(vec2(outline(p + vec2(0.5, 0.0)) - outline(p - vec2(0.5, 0.0)), outline(p + vec2(0.0, 0.5)) - outline(p - vec2(0.0, 0.5))) + vec2(1e-5));
    // The lens leans half way towards an ellipse's outline: no seams run in from the corners.
    vec2 lens = normalize(mix(normal, normalize(p / (panelSize * panelSize) + vec2(1e-9)), 0.5));

    float t = clamp(-d / min(0.25 * s, 20.0), 0.0, 1.0);
    float bend = -min(0.5 * s, 60.0) * (1.0 - sqrt(t * (2.0 - t)));
    // Blurred by how deep the point it shows lies: the middle, one point in, the edge.
    float deep = d + bend, half_ = 0.5 * s;
    float w0 = clamp((deep + half_) / max(half_ - 1.0, 1e-3), 0.0, 1.0), w1 = clamp(deep + 1.0, 0.0, 1.0), w2 = deep >= 0.0 ? 1.0 : 0.0;
    float share = 0.8 * size - 0.4 * size * w0 - (0.4 * size - 0.5) * w1 + 0.5 * w2;
    float sigma = resting > 0.5 ? 21.0 : 2.1 * 5.0 * max(share, 0.0);
    vec3 col = blurred(page + lens * bend, sigma);
    float outer = 0.6 * clamp(d + 1.0, 0.0, 1.0) * (1.0 - resting);
    if (outer > 0.0) {
        float o = clamp(-d / (0.2 * s), 0.0, 1.0);
        col = mix(col, blurred(page + lens * 0.25 * s * (1.0 - sqrt(o * (2.0 - o))), sigma), outer);
    }
    vec3 wide = textureLod(wideSource, onPage(page), 0.0).rgb;
    float fill = mix(0.675, 0.9, clearHalf);
    col = mix(col, dark > 0.5 ? min(col, wide) : max(col, wide), fill);
    col = mix(col, wide, amount);

    // The face.
    float most = dark > 0.5 ? mix(max(0.45, 0.6 - 0.00375 * max(s - 64.0, 0.0)), max(0.35, 0.6 - 0.00625 * max(s - 64.0, 0.0)), clearHalf) : 0.94;
    float y = dot(col, kW), k = clamp(1.0 - (1.0 - most) * y, 0.0, 1.0);
    col = mix(vec3(k * y), k * col, 1.0 + 0.3 * (1.0 - k));
    if (dark > 0.5) {
        col = ycc(col, mix(0.125, 0.15, resting), mix(1.125, 0.3, resting), 1.3);
        col = mix(col, vec3(0.125 * tintHalf), 0.5 * tintHalf * (1.0 - resting));
    } else {
        col = ycc(col, mix(0.4, 0.8, resting), mix(1.03, 0.96, resting), 1.2);
        col = mix(col, vec3(mix(1.0, 0.96, resting)), mix(0.2 * clearHalf + 0.3 * tintHalf, 0.04, resting));
    }
    // What lies round it colours it from the edge.
    float reach = 0.35 * s, tb = clamp(-d / reach, 0.0, 1.0);
    vec2 from = onPage(page + lens * reach * (1.0 - sqrt(tb * (2.0 - tb))));
    vec3 bleed = mix(textureLod(wideSource, from, 0.0).rgb, textureLod(bleedSource, from, 0.0).rgb, clamp((reach - widths.y) / max(widths.z - widths.y, 1.0), 0.0, 1.0));
    bleed = dark > 0.5 ? ycc(bleed, 0.125, 0.5, 1.0) : ycc(bleed, 0.9, 1.0, 1.2);
    float inward = clamp(1.0 - d, 0.0, 1.0), now = clamp(dot(col, kW), 0.0, 1.0);
    col = mix(col, bleed, clamp((1.0 - resting) * mix(0.5, 0.8, dark) * size * inward * inward * pow(dark > 0.5 ? 1.0 - now : now, 4.0), 0.0, 1.0));

    col = clamp(col, vec3(0.0), vec3(1.0));
    // Light along the top and the bottom, a sharp one and a soft one.
    float spread = radians(along(s, 96.0, 192.0, 80.0, 90.0)), c1 = cos(spread), c2 = cos(spread * 0.65), up = -normal.y;
    float key = lit(-d, fw, 1.0, 0.75, 0.0, lobe(up, c1)) + lit(-d, fw, 1.0, 0.75, 0.0, lobe(-up, c1));
    float soft = lit(-d, fw, 8.0, 1.0, 11.333, lobe(up, c2)) + lit(-d, fw, 8.0, 1.0, 11.333, lobe(-up, c2));
    col = mix(col, ycc(col, 0.125, 0.9, 1.0) / 0.85, clamp(key, 0.0, 1.0));
    col = mix(col, ycc(col, 0.125, 0.9, 1.0) / 0.85, clamp(soft, 0.0, 1.0));
    col = clamp(col, vec3(0.0), vec3(1.0));
    // That line: the darker of the glass and what lies there, darkened.
    float side = lobe(abs(normal.x), cos(radians(mix(106.0, 75.0, dark))));
    line *= side / (1.0 + 0.4 * (1.0 - side));
    vec3 drawn = min(textureLod(sharpSource, onPage(page), 0.0).rgb, col);
    float drawnY = dot(drawn, kW);
    drawn *= 0.22 + drawnY * (0.35 + 0.2 * drawnY);
    float covered = inside + shadow;
    fragColor = vec4(col * inside + drawn * line, covered + line * (1.0 - covered)) * qt_Opacity;
}
