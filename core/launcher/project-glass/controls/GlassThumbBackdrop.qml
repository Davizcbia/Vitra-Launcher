// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What a GlassThumb's lens looks through: the wallpaper region beneath the
// control, the pane it stands on, and the children, copies of the control's
// track at matching positions. The control makes it when it is first touched.
Item {
    id: thumbBackdrop
    property bool active: false
    default property alias track: backdropScene.data
    readonly property alias scene: backdropScene
    readonly property alias texture: backdropTexture
    readonly property rect wallpaperRect: {
        if (!active) return Qt.rect(0, 0, 1, 1)
        var p = mapToItem(backgroundLayer, 0, 0)
        return Qt.rect(p.x, p.y, width, height)
    }
    // The pane under the control: a thumb must not cut through it to the
    // wallpaper. A Liquid Glass pane is redrawn as it looks (the frosted
    // wallpaper); a fixed grey showed as a dark ring in the grown lens.
    readonly property bool inMenu: appRoot.insideMenuPanel(thumbBackdrop)
    readonly property bool solid: appRoot.insidePopup(thumbBackdrop)
    readonly property bool glassPane: appRoot.liquidGlass && glassTuning.materialVisible && !inMenu && !solid
    Item {
        id: backdropScene
        anchors.fill: parent
        visible: false
        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: thumbBackdrop.active ? backgroundLayer : null
            sourceRect: thumbBackdrop.wallpaperRect
            live: thumbBackdrop.active
            hideSource: false; smooth: true
        }
        ShaderEffectSource {
            anchors.fill: parent
            visible: thumbBackdrop.glassPane
            opacity: glassTuning.reducedTransparency ? 0 : Math.max(0.35, glassTuning.effectiveFrost)
            sourceItem: thumbBackdrop.active && thumbBackdrop.glassPane ? wallpaperBlur : null
            // wallpaperBlur is half size in performance mode.
            sourceRect: Qt.rect(thumbBackdrop.wallpaperRect.x * appRoot.glassCaptureScale, thumbBackdrop.wallpaperRect.y * appRoot.glassCaptureScale,
                                thumbBackdrop.wallpaperRect.width * appRoot.glassCaptureScale, thumbBackdrop.wallpaperRect.height * appRoot.glassCaptureScale)
            live: thumbBackdrop.active
            hideSource: false; smooth: true
        }
        Rectangle {
            anchors.fill: parent
            color: thumbBackdrop.inMenu ? (appRoot.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.4))
                 : thumbBackdrop.solid ? appRoot.popupSurface
                 // The lens applies the glass brightness again: no extra veil.
                 : thumbBackdrop.glassPane ? (appRoot.darkMode ? "transparent" : Qt.rgba(1, 1, 1, 0.2))
                 : appRoot.darkMode ? Qt.rgba(0.17, 0.17, 0.17, 0.72) : Qt.rgba(0.96, 0.96, 0.96, 0.72)
        }
    }
    ShaderEffectSource {
        id: backdropTexture
        sourceItem: thumbBackdrop.active ? backdropScene : null
        // At least 2x: at 1x a thin track was soft inside the lens.
        textureSize: Qt.size(Math.ceil(thumbBackdrop.width * Math.max(2, appRoot.glassPixelRatio)), Math.ceil(thumbBackdrop.height * Math.max(2, appRoot.glassPixelRatio)))
        live: thumbBackdrop.active; hideSource: false; visible: false; smooth: true
    }
}
