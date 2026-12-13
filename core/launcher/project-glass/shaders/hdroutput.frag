// SPDX-License-Identifier: GPL-3.0-only
#version 440
// Final pass of the main window on a HDR display (HdrOutput.h). Qt Quick draws
// the interface as usual, with sRGB-encoded colours, into a 16-bit float
// layer; this pass turns it into the scRGB values of the FP16 swap chain:
// linear light, 1.0 = 80 nits, so SDR white lands on Windows' "SDR content
// brightness". Nothing is quantised to 8 bits on the way to the display.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float whiteScale; // HdrOutput::whiteNits / 80 nits
    float gamma22;    // 1: pure 2.2 power curve (SDR monitor look), 0: piecewise sRGB (Windows' own SDR mapping)
};
layout(binding = 1) uniform sampler2D source;

vec3 srgbToLinear(vec3 c) {
    vec3 lo = c / 12.92;
    vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
    return mix(lo, hi, step(vec3(0.04045), c));
}

void main() {
    vec4 c = texture(source, qt_TexCoord0);
    // The layer holds premultiplied colour; the curve applies to the straight value.
    vec3 straight = c.a > 0.0 ? clamp(c.rgb / c.a, 0.0, 1.0) : vec3(0.0);
    vec3 lin = gamma22 > 0.5 ? pow(straight, vec3(2.2)) : srgbToLinear(straight);
    fragColor = vec4(lin * whiteScale * c.a, c.a) * qt_Opacity;
}
