// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What the lens of a switch or slider looks through: the glass that is really there, the nearest one under
// the control. On the iPad nothing changes at the lens' edge (a white panel is 254 outside it and in its
// lower half); a guess from the blurred wallpaper came out a seventh too dark in light. And the children,
// copies of the control's track at matching positions. The control makes it when it is first touched.
Item {
    id: thumbBackdrop
    property bool active: false
    default property alias track: backdropScene.data
    readonly property alias scene: backdropScene
    readonly property alias texture: backdropTexture
    readonly property bool inMenu: appRoot.insideMenuPanel(thumbBackdrop)
    readonly property bool solid: appRoot.insidePopup(thumbBackdrop)
    property Item under: null
    function glassIn(item, depth) {
        if (!item.visible) return null
        if (item.objectName === "liquidGlassShader" || item.measuredLuma !== undefined) return item
        for (var i = 0; depth > 0 && i < item.children.length; ++i) { var found = glassIn(item.children[i], depth - 1); if (found) return found }
        return null
    }
    function look() {
        var from = thumbBackdrop, item = parent
        while (item) {
            // Not what the control itself is made of: that begins where a glass is as large as it.
            for (var i = 0; i < item.children.length; ++i) {
                if (item.children[i] === from) continue
                var found = glassIn(item.children[i], 3)
                if (found && holds(found)) return found.objectName === "liquidGlassShader" ? found.parent : found
            }
            from = item; item = item.parent
        }
        return null
    }
    function region(item) {
        var a = mapToItem(item, 0, 0), b = mapToItem(item, width, height)
        return Qt.rect(a.x, a.y, b.x - a.x, b.y - a.y)
    }
    function holds(item) {
        var a = mapToItem(item, 24, 20), b = mapToItem(item, width - 24, height - 20)
        return a.x >= 0 && a.y >= 0 && b.x <= item.width && b.y <= item.height
    }
    onActiveChanged: if (active && !inMenu && !solid) under = look()
    Item {
        id: backdropScene
        anchors.fill: parent
        visible: false
        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: thumbBackdrop.active ? backgroundLayer : null
            // As large as the control is drawn: the demo's switches are nearly twice their size.
            sourceRect: thumbBackdrop.active ? thumbBackdrop.region(backgroundLayer) : Qt.rect(0, 0, 1, 1)
            live: thumbBackdrop.active; hideSource: false; smooth: true
        }
        ShaderEffectSource {
            anchors.fill: parent
            opacity: thumbBackdrop.under !== null ? 1 : 0
            sourceItem: thumbBackdrop.active ? thumbBackdrop.under : null
            sourceRect: thumbBackdrop.active && thumbBackdrop.under ? thumbBackdrop.region(thumbBackdrop.under) : Qt.rect(0, 0, 1, 1)
            live: thumbBackdrop.active; hideSource: false; smooth: true
        }
        Rectangle {
            anchors.fill: parent
            visible: thumbBackdrop.under === null
            color: thumbBackdrop.inMenu ? (appRoot.darkMode ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.4))
                 : thumbBackdrop.solid ? appRoot.popupSurface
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
