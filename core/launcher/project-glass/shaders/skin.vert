// SPDX-License-Identifier: GPL-3.0-only
// The player of SkinView.cpp: placed already, light worked out for each side.
#version 440
layout(location = 0) in vec3 position;
layout(location = 1) in vec3 texture_light;
layout(location = 0) out vec3 place;
layout(std140, binding = 0) uniform buf { mat4 matrix; };
void main() {
    place = texture_light;
    gl_Position = matrix * vec4(position, 1.0);
}
