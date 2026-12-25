// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// A plain wallpaper of our own for the Liquid Glass preview (shaders/previewwall.frag).
// It stands still, so it costs nothing once it has been drawn.
ShaderEffect {
    property bool darkMode: true
    property real dark: darkMode ? 1 : 0
    property vector2d size: Qt.vector2d(width, height)
    fragmentShader: "qrc:/pgshaders/previewwall.frag.qsb"
}
