// SPDX-License-Identifier: GPL-3.0-only
// Variable (progressive) blur, one direction per pass (Main.qml, VariableBlur):
// the blur radius changes continuously across the item, from maxSigma where
// the mask is 1 down to nothing where it is 0, like iOS's variableBlur filter
// (nikstar/VariableBlur) rather than a cross-fade between fixed blur levels.
// Pass 1 (direction (1, 0)) reads the scene, pass 2 (direction (0, 1)) reads
// pass 1 and writes the result, faded out where the radius reaches nothing.
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 sourceRect;   // this item in the source texture, in uv (x, y, width, height)
    vec2 itemSize;     // this item, in pt
    vec2 direction;    // (1, 0) or (0, 1)
    float maxSigma;    // pt
    vec3 mask;         // x: full blur up to here (pt from the blurred end), y: fade length (pt), z: 1 = blurred end at the bottom
    vec4 tintColor;    // premultiplied, strongest at the blurred end (pass 2 only)
    float finalPass;   // 1: pass 2
    vec2 sourceTexels; // the source texture's size in texels
    vec4 underRect;    // this item in `under`, in uv (pass 1, layered only)
    float layered;     // 1: source is a transparent layer (premultiplied) drawn over `under` (pass 1);
                       // 2: a transparent layer blurred as it is, alpha kept (both passes): for a
                       //    list inside a glass pane, laid over the pane where the sharp list is masked out
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D under;

// The scene at a source uv. Layered (the blur sits inside the captured scene,
// so it cannot read that capture): the page composited over the wallpaper.
// The page may be its own layer, read whole (sourceRect picks the strip): past
// its edges (above the page's top) there is only the wallpaper.
vec4 sceneAt(vec2 q) {
    // Level 0 (no mipmaps here): no derivatives, so the tap loop below stays a
    // loop (fxc timed out unrolling 96 taps with texture() in it).
    vec4 top = textureLod(source, clamp(q, vec2(0.0005), vec2(0.9995)), 0.0);
    if (layered > 1.5) return top;
    if (layered < 0.5) return vec4(top.rgb, 1.0);
    if (q.x < 0.0 || q.x > 1.0 || q.y < 0.0 || q.y > 1.0) top = vec4(0.0);
    vec2 u = underRect.xy + (q - sourceRect.xy) / sourceRect.zw * underRect.zw;
    return vec4(textureLod(under, clamp(u, vec2(0.0005), vec2(0.9995)), 0.0).rgb * (1.0 - top.a) + top.rgb, 1.0);
}

float amountAt(float y) {
    float fromEnd = mask.z > 0.5 ? itemSize.y - y : y;
    // One smoothstep: no kink where the full radius ends or where it reaches
    // nothing (smoothstep of a smoothstep fell too steeply in the middle).
    return 1.0 - smoothstep(mask.x, mask.x + max(mask.y, 1.0), fromEnd);
}

void main() {
    vec2 uv = sourceRect.xy + qt_TexCoord0 * sourceRect.zw;
    float y = qt_TexCoord0.y * itemSize.y;
    float amount = amountAt(y);
    if (finalPass < 0.5) {
        // Pass 2 reaches up to 2.6 sigma toward the sharp end: rows it reads
        // there must already be as blurred across, or sharp strokes smear
        // into vertical streaks. So pass 1 takes the radius of the row that
        // far toward the blurred end (one fixed-point step).
        float toEnd = mask.z > 0.5 ? 1.0 : -1.0;
        float a0 = amountAt(y + toEnd * 2.6 * maxSigma);
        amount = max(amount, amountAt(y + toEnd * 2.6 * maxSigma * a0));
    }
    float sigma = maxSigma * amount;
    vec4 col;
    if (sigma < 0.35) {
        col = sceneAt(uv);
    } else {
        // Taps over +-2.6 sigma, at most 1 texel apart, so every texel is
        // weighed whatever the pixel's phase (3 texel steps left stripes, 2
        // texel steps a checker where taps fell on texel centres).
        vec2 ptToUv = sourceRect.zw / max(itemSize, vec2(1.0));
        vec2 texel = 1.0 / max(sourceTexels, vec2(1.0));
        float reach = 2.6 * sigma;
        float reachTexels = reach * dot(direction, ptToUv) / dot(direction, texel);
        // Up to 96 a side: 24 pt at 3x stays at most 1 texel apart (64 left
        // gaps past ~2x, the stripes again).
        int n = int(clamp(ceil(reachTexels), 1.0, 96.0));
        float stride = reach / float(n);
        float k = -0.5 / (sigma * sigma);
        vec2 stepUv = direction * stride * ptToUv;
        vec4 sum = sceneAt(uv);
        float total = 1.0;
        float along = dot(uv, direction), across = float(n) * dot(stepUv, direction);
        // A wide blur of one texture: every texel once, two with one fetch between them,
        // half the reads. The weights are those of the taps below to within 1/255 of any
        // picture from 24 texels on (a narrower one would show the difference). Not near the
        // texture's ends (pass 1 repeats a mix of the last texels there, pass 2 leaves taps
        // out), nor for two textures composited tap by tap.
        bool pairs = reachTexels >= 24.0 && reachTexels <= 96.0 && (layered < 0.5 || layered > 1.5)
                     && along - across >= 0.0 && along + across <= 1.0;
        if (pairs) {
            float at = dot(uv * sourceTexels, direction) - 0.5;   // whole at texel centres
            float off = at - floor(at + 0.5);
            vec2 unit = direction * texel;
            vec2 centre = uv - off * unit;
            float kt = k * (reach * reach) / (reachTexels * reachTexels);
            total = exp(kt * off * off);
            sum = sceneAt(centre) * total;
            for (int i = 1; i <= 49; ++i) {
                float x = 2.0 * float(i) - 1.0;
                if (x > reachTexels + 1.5) break;
                vec4 d = vec4(x - off, x + 1.0 - off, x + off, x + 1.0 + off);
                vec4 w = exp(kt * d * d) * clamp(vec4(reachTexels + 1.0) - d, 0.0, 1.0);
                vec2 two = vec2(w.x + w.y, w.z + w.w);
                vec2 mid = vec2(x) + vec2(w.y, w.w) / max(two, vec2(1e-6));
                sum += sceneAt(centre + mid.x * unit) * two.x + sceneAt(centre - mid.y * unit) * two.y;
                total += two.x + two.y;
            }
            n = 0;
        }
        // The same taps as -n..n, in pairs out from the centre: the loop ends
        // at n instead of running all 193 (a constant bound, for GLSL ES 100).
        for (int i = 1; i <= 96; ++i) {
            if (i > n) break;
            float x = float(i) * stride;
            float w = exp(k * x * x);
            vec2 qa = uv + float(i) * stepUv;
            vec2 qb = uv - float(i) * stepUv;
            // Pass 2 reads only this strip: a tap past its end would repeat
            // the last row and draw streaks, so it is left out instead.
            if (finalPass > 0.5) {
                if (qa.y >= 0.0 && qa.y <= 1.0) { sum += sceneAt(qa) * w; total += w; }
                if (qb.y >= 0.0 && qb.y <= 1.0) { sum += sceneAt(qb) * w; total += w; }
            } else {
                sum += (sceneAt(qa) + sceneAt(qb)) * w;
                total += 2.0 * w;
            }
        }
        col = sum / total;
    }
    if (finalPass < 0.5) {
        fragColor = col;
        return;
    }
    if (layered > 1.5) {
        // No cross-fade: where the radius reaches nothing this is the sharp
        // layer itself, and the sharp list below continues it.
        fragColor = col * qt_Opacity;
        return;
    }
    // The page below takes over only where the radius is under ~1 pt: a wider
    // cross-fade laid a soft copy over the sharp page, a visible band. (In
    // performance mode the capture is at half resolution; the last pt hides it.)
    float alpha = smoothstep(0.0, 0.08, amount);
    col.rgb = mix(col.rgb, tintColor.a > 0.001 ? tintColor.rgb / tintColor.a : col.rgb, tintColor.a * amount);
    fragColor = vec4(col.rgb * alpha, alpha) * qt_Opacity;
}
