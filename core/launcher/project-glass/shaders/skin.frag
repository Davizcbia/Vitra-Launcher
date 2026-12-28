// SPDX-License-Identifier: GPL-3.0-only
#version 440
layout(location = 0) in vec3 place;
layout(location = 0) out vec4 fragColor;
layout(binding = 1) uniform sampler2D picture;
void main() {
    vec4 c = texture(picture, place.xy); // premultiplied
    // Nothing there hides nothing behind it.
    if (c.a < 0.02) discard;
    fragColor = vec4(c.rgb * place.z, c.a);
}
