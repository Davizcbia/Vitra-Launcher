// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native

// A context menu's glass and its shadow, as macOS 27.2 draws them (shaders/menuglass.frag).
Item {
    id: glass
    property real radius: 12
    property bool resting: false
    SceneRect { id: place; surface: glass; viewport: contentScene }
    ShaderEffect {
        readonly property real room: 68
        x: -room; y: -room; width: glass.width + 2 * room; height: glass.height + 2 * room
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d panelSize: Qt.vector2d(glass.width, glass.height)
        property vector2d viewportSize: Qt.vector2d(contentScene.width, contentScene.height)
        property vector4d panelRect: place.rect
        property real cornerRadius: glass.radius
        property real dark: appRoot.darkMode ? 1 : 0
        property real amount: Math.max(0, Math.min(1, glassTuning.glassLevel))
        property real resting: glass.resting ? 1 : 0
        property vector3d widths: Qt.vector3d(sceneWide.first, sceneWide.sigma, sceneWide.bleedWidth)
        property var sharpSource: sceneSharpTexture
        property var nearSource: sceneWide.near
        property var wideSource: sceneWide.texture
        property var bleedSource: sceneWide.bleed
        fragmentShader: "qrc:/pgshaders/menuglass.frag.qsb"
    }
}
