// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The light along the top and bottom of a flat button (Glisse). In light
// mode a dark hairline: white edges glare on HDR screens.
ShaderEffect {
    property bool primary: false
    property real radius: height / 2
    property vector2d surfaceSize: Qt.vector2d(width, height)
    property color endColor: primary ? "#47FFFFFF" : appRoot.darkMode ? "#33FFFFFF" : "#14000000"
    property color sideColor: primary ? "#0DFFFFFF" : appRoot.darkMode ? "#0DFFFFFF" : "#0F000000"
    anchors.fill: parent
    fragmentShader: "qrc:/pgshaders/buttonrim.frag.qsb"
}
