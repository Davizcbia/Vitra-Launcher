// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Scroll edge under a floating toolbar (iOS 26): the page scrolled under
// it blurs progressively toward the window's top edge and fades into the
// sharp page below. It is part of the captured scene (parent contentScene,
// above the pages, z 45), so the toolbar and navigation glass refract the
// blurred page, as on iOS: the blur does not make way for glass. pageItem /
// pageRect: the page under it (see VariableBlur.layerItem). Without
// Liquid Glass: a plain fade of the window colour.
Item {
    id: edge
    property Item pageItem: null
    property rect pageRect: Qt.rect(0, 0, 0, 0)
    // Optional: a ShaderEffectSource the page is already drawn through (VariableBlur.layerTexture).
    property Item pageTexture: null
    // Fully blurred down to here (in this item), then fading out over fadeHeight.
    property real solidHeight: 0
    // Long enough that the radius falls off with no visible boundary (28 showed one).
    property real fadeHeight: 64
    z: 45
    readonly property bool glassy: appRoot.liquidGlass && glassTuning.materialVisible && !glassTuning.reducedTransparency
                                  && sceneFrostTexture.active && Window.window === appRoot
    // A true progressive blur: the radius falls continuously from the top
    // to nothing, instead of two fixed blur levels faded over the page.
    VariableBlur {
        anchors.fill: parent
        visible: edge.glassy && edge.height > 0
        layerItem: edge.pageItem
        layerRect: edge.pageRect
        layerTexture: edge.pageTexture
        solidHeight: edge.solidHeight
        fadeHeight: edge.fadeHeight
        // Dims toward the edge with the blur (iOS: the bar area darkens over the page).
        tintColor: appRoot.darkMode ? Qt.rgba(0.07, 0.07, 0.08, 0.40) : Qt.rgba(0.97, 0.97, 0.98, 0.36)
    }
    Rectangle {
        anchors.fill: parent
        visible: !edge.glassy && edge.height > 0
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(appRoot.backgroundColor.r, appRoot.backgroundColor.g, appRoot.backgroundColor.b, 0.92) }
            GradientStop { position: edge.solidHeight / Math.max(1, edge.height); color: Qt.rgba(appRoot.backgroundColor.r, appRoot.backgroundColor.g, appRoot.backgroundColor.b, 0.78) }
            GradientStop { position: 1; color: Qt.rgba(appRoot.backgroundColor.r, appRoot.backgroundColor.g, appRoot.backgroundColor.b, 0) }
        }
    }
}
