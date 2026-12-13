// SPDX-License-Identifier: GPL-3.0-only
// One direction of a Gaussian blur, 33 taps reaching three sigma (SidebarMaterial.qml).
// The caller sets the tap spacing from the sigma it wants, so the kernel's shape
// is fixed (sigma = 16 / 3 taps) and one shader serves every radius.
// Past the scene's border the picture is mirrored, as on the iPad at the screen's
// edge (clamping there leaves the rail's outer 30 pt too dark). dimRect / dimGain
// weigh down what lies inside a rectangle: the glow takes 0.6 of what is under
// the rail itself, that is of its difference from the page (dimTo: 0 black, 1 white).
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 tapStep;   // one tap, in the source's uv
    vec4 dimRect;   // uv: left, top, right, bottom
    float dimGain;  // 1: no weighting
    float dimTo;
};
layout(binding = 1) uniform sampler2D source;
// Level 0, no derivatives: the loop stays a loop for fxc (see variableblur.frag).
vec3 tap(vec2 uv) {
    uv = 1.0 - abs(1.0 - abs(uv));
    vec3 c = textureLod(source, uv, 0.0).rgb;
    float within = step(dimRect.x, uv.x) * step(uv.x, dimRect.z) * step(dimRect.y, uv.y) * step(uv.y, dimRect.w);
    return vec3(dimTo) + (c - vec3(dimTo)) * mix(1.0, dimGain, within);
}
void main() {
    vec3 sum = tap(qt_TexCoord0);
    float total = 1.0;
    for (int i = 1; i <= 16; ++i) {
        float w = exp(-0.017578125 * float(i * i));   // -0.5 / (16/3)^2
        vec2 o = tapStep * float(i);
        sum += w * (tap(qt_TexCoord0 + o) + tap(qt_TexCoord0 - o));
        total += 2.0 * w;
    }
    fragColor = vec4(sum / total, 1.0) * qt_Opacity;
}
