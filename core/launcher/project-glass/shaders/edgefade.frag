// SPDX-License-Identifier: GPL-3.0-only
// A list between a heading and buttons fades where it is cut off (EdgeFade.qml).
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float itemHeight;
    float above;   // points that fade at the top, and at the bottom
    float below;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    float y = qt_TexCoord0.y * itemHeight;
    float shown = smoothstep(0.0, max(above, 0.001), y) * smoothstep(0.0, max(below, 0.001), itemHeight - y);
    fragColor = texture(source, qt_TexCoord0) * (shown * qt_Opacity);
}
