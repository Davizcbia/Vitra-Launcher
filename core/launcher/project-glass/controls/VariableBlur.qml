// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass.Native
import ProjectGlass

// Variable (progressive) blur of the page under this item, as iOS's
// variableBlur filter (github.com/nikstar/VariableBlur): the blur radius
// goes continuously from maxRadius at the top down to nothing, so the page
// below joins it without a seam. Full radius over solidHeight from the top,
// then falling over fadeHeight.
// Two separable Gaussian passes over the scene capture (variableblur.frag).
// Only over the window's own content (sceneSharpTexture): not in popups.
// With layerItem it can sit inside the captured scene, so the glass above
// refracts the blurred page: it then reads the wallpaper and layerItem's
// strip (layerRect, in layerItem's coordinates) instead of the scene capture.
Item {
    id: vblur
    property Item layerItem: null
    property rect layerRect: Qt.rect(0, 0, 0, 0)
    // The layer alone, its transparency kept (a list inside a glass pane): laid
    // over the pane, with the sharp list masked out under this item.
    property bool transparentLayer: false
    readonly property bool layered: layerItem !== null
    // layerItem already drawn through a texture (the Download page): a
    // ShaderEffectSource of it, read directly, so the page is not drawn a
    // second time for the strip.
    property Item layerTexture: null
    readonly property bool directLayer: layered && layerTexture !== null && layerTexture.sourceItem === layerItem && !transparentLayer
    // That texture's rectangle in layerItem.
    readonly property rect directBounds: directLayer ? layerTexture.sourceRect : Qt.rect(0, 0, 1, 1)
    readonly property vector4d directRect: Qt.vector4d((layerRect.x - directBounds.x) / Math.max(1, directBounds.width),
                                                       (layerRect.y - directBounds.y) / Math.max(1, directBounds.height),
                                                       layerRect.width / Math.max(1, directBounds.width), layerRect.height / Math.max(1, directBounds.height))
    SceneRect { id: vblurWallRect; surface: vblur; viewport: backgroundLayer }
    ShaderEffectSource {
        id: vblurLayer
        format: appRoot.bufferFormat
        sourceItem: vblur.layered && !vblur.directLayer && vblur.visible ? vblur.layerItem : null
        sourceRect: vblur.layerRect
        textureSize: Qt.size(Math.max(1, Math.ceil(vblur.width * appRoot.glassPixelRatio)), Math.max(1, Math.ceil(vblur.height * appRoot.glassPixelRatio)))
        live: vblur.visible && !vblur.directLayer && vblur.width > 0 && vblur.height > 0; hideSource: false; visible: false; smooth: true
    }
    property real maxRadius: 24
    property real solidHeight: 0
    property real fadeHeight: 40
    property color tintColor: "transparent"
    SceneRect { id: vblurRect; surface: vblur; viewport: contentScene }
    readonly property vector4d sceneUv: Qt.vector4d(vblurRect.rect.x / Math.max(1, contentScene.width), vblurRect.rect.y / Math.max(1, contentScene.height),
                                                    vblurRect.rect.z / Math.max(1, contentScene.width), vblurRect.rect.w / Math.max(1, contentScene.height))
    // The shader's third value would turn the blur upside down.
    readonly property vector3d maskShape: Qt.vector3d(solidHeight, fadeHeight, 0)
    // Performance mode: the Download page's blur at half size (the page is first drawn
    // to half size, then blurred there), an eighth of the work. It fades into the sharp
    // page where the radius is under ~1 pt, so the smaller size does not show.
    readonly property bool half: appRoot.performanceMode && directLayer
    readonly property size passSize: {
        var scale = half ? Math.max(1, Screen.devicePixelRatio) / 2 : appRoot.glassPixelRatio
        return Qt.size(Math.max(1, Math.ceil(width * scale)), Math.max(1, Math.ceil(height * scale)))
    }
    Loader {
        id: vblurHalf
        anchors.fill: parent
        active: vblur.half
        visible: false
        readonly property var texture: item ? item.texture : null
        sourceComponent: Item {
            readonly property alias texture: vblurHalfTexture
            ShaderEffect {
                id: vblurHalfPage
                anchors.fill: parent
                visible: false
                property var source: vblur.layerTexture
                property vector4d sourceRect: vblur.directRect
                property var under: wallpaperSharpTexture
                property vector4d underRect: vblurAcross.wallRect
                property real layered: 1
                property vector2d itemSize: Qt.vector2d(vblur.width, vblur.height)
                property vector2d direction: Qt.vector2d(1, 0)
                property real maxSigma: 0
                property vector3d mask: vblur.maskShape
                property color tintColor: "transparent"
                property real finalPass: 0
                property size sourceTexels: vblur.passSize
                fragmentShader: "qrc:/pgshaders/variableblur.frag.qsb"
            }
            ShaderEffectSource {
                id: vblurHalfTexture
                format: appRoot.bufferFormat
                sourceItem: vblurHalfPage
                textureSize: vblur.passSize
                live: vblur.visible && vblur.width > 0 && vblur.height > 0; hideSource: true; visible: false; smooth: true
            }
        }
    }
    ShaderEffect {
        id: vblurAcross
        anchors.fill: parent
        visible: false
        readonly property bool fromHalf: vblur.half && vblurHalf.texture !== null
        property var source: fromHalf ? vblurHalf.texture : vblur.directLayer ? vblur.layerTexture : vblur.layered ? vblurLayer : sceneSharpTexture
        property vector4d sourceRect: fromHalf ? Qt.vector4d(0, 0, 1, 1) : vblur.directLayer ? vblur.directRect : vblur.layered ? Qt.vector4d(0, 0, 1, 1) : vblur.sceneUv
        property var under: vblur.layered ? wallpaperSharpTexture : sceneSharpTexture
        readonly property vector4d wallRect: Qt.vector4d(vblurWallRect.rect.x / Math.max(1, backgroundLayer.width), vblurWallRect.rect.y / Math.max(1, backgroundLayer.height),
                                                         vblurWallRect.rect.z / Math.max(1, backgroundLayer.width), vblurWallRect.rect.w / Math.max(1, backgroundLayer.height))
        property vector4d underRect: wallRect
        property real layered: fromHalf ? 0 : vblur.layered ? (vblur.transparentLayer ? 2 : 1) : 0
        property vector2d itemSize: Qt.vector2d(vblur.width, vblur.height)
        property vector2d direction: Qt.vector2d(1, 0)
        property real maxSigma: vblur.maxRadius / 2
        property vector3d mask: vblur.maskShape
        property color tintColor: "transparent"
        property real finalPass: 0
        property size sourceTexels: fromHalf ? vblur.passSize : vblur.directLayer ? vblur.layerTexture.textureSize
                                  : vblur.layered ? vblurLayer.textureSize : sceneSharpTexture.textureSize
        fragmentShader: "qrc:/pgshaders/variableblur.frag.qsb"
    }
    ShaderEffectSource {
        id: vblurAcrossTexture
        format: appRoot.bufferFormat
        // Always the first pass (a null source the frame the blur fades in left
        // pass 2 without a texture: "Texture t1 is not assigned"); updated only while shown.
        sourceItem: vblurAcross
        textureSize: vblur.passSize
        live: vblur.visible && vblur.width > 0 && vblur.height > 0; hideSource: true; visible: false; smooth: true
    }
    ShaderEffect {
        id: vblurDown
        anchors.fill: parent
        visible: !vblur.half
        property var source: vblurAcrossTexture
        property var under: vblurAcrossTexture
        property vector4d underRect: Qt.vector4d(0, 0, 1, 1)
        property real layered: vblur.layered && vblur.transparentLayer ? 2 : 0
        property vector4d sourceRect: Qt.vector4d(0, 0, 1, 1)
        property vector2d itemSize: Qt.vector2d(vblur.width, vblur.height)
        property vector2d direction: Qt.vector2d(0, 1)
        property real maxSigma: vblur.maxRadius / 2
        property vector3d mask: vblur.maskShape
        property color tintColor: vblur.tintColor
        property real finalPass: 1
        property size sourceTexels: vblurAcrossTexture.textureSize
        fragmentShader: "qrc:/pgshaders/variableblur.frag.qsb"
    }
    // At half size: the second pass, shown enlarged (also drawn twice a frame, to the
    // window and to the glass's capture).
    ShaderEffectSource {
        anchors.fill: parent
        format: appRoot.bufferFormat
        sourceItem: vblur.half ? vblurDown : null
        textureSize: vblur.passSize
        live: vblur.half && vblur.visible && vblur.width > 0 && vblur.height > 0
        hideSource: vblur.half; visible: vblur.half; smooth: true
    }
}
