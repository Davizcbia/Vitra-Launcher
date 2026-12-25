// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The layer pass of a select menu while it morphs (shaders/menumorph.frag).
ShaderEffect {
    readonly property size itemSize: Qt.size(width, height)
    property rect shapeRect: Qt.rect(0, 0, width, height)
    property real cornerX: 0
    property real headY: 0
    property real footY: 0
    property real blur: 0
    property real rim: 0
    property real masked: 1
    fragmentShader: "qrc:/pgshaders/menumorph.frag.qsb"
}
