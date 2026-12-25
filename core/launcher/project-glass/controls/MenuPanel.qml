// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The macOS 27 menu material. A menu floats directly over the page, so it
// samples it, unless its host is inside a popup: that hides the page.
Item {
    id: menuPanel
    property bool open: false
    property Item host: null
    property real radius: 13
    // A select menu on its way out of its field is clearer (Glass Lab picker).
    property real glassFrost: 1
    property real glassRefraction: 0
    property bool overArtwork: false
    implicitWidth: 250
    // The window blurs the page for menus while any is open. Counted once, also when an
    // open menu goes away with its row.
    property bool counted: false
    function count(on) { if (on !== counted && appRoot) { counted = on; appRoot.openGlassMenus += on ? 1 : -1 } }
    onOpenChanged: count(open)
    Component.onDestruction: count(false)
    readonly property bool blurred: appRoot.liquidGlass && glassTuning.materialVisible && !glassTuning.reducedTransparency && !appRoot.insidePopup(host)
    Loader {
        anchors.fill: parent
        active: !menuPanel.blurred
        sourceComponent: GlassPane {
            radius: menuPanel.radius
            color: appRoot.glassStrong
            border.width: 1
            border.color: appRoot.darkMode ? "#33FFFFFF" : "#26000000"
            edgeGlow: false
            GlassTint { radius: menuPanel.radius; visible: !appRoot.ultra }
        }
    }
    Loader {
        anchors.fill: parent
        active: menuPanel.blurred && menuPanel.open
        sourceComponent: TunedLiquidGlass {
            surface: menuPanel
            viewport: contentScene
            sharpTexture: sceneSharpTexture
            blurredTexture: menuFrostTexture
            radius: menuPanel.radius
            frost: menuPanel.glassFrost; density: 0; refraction: menuPanel.glassRefraction; glare: 0
            // The bevel thins the frost, which would leave the rim legible.
            bevelWidth: 1
            fresnelAmount: 0; specularAmount: 0; edgeAmount: 0; strokeWidth: 0
            saturation: 1.5; brightness: appRoot.darkMode ? 1.1 : 1
            shadowAmount: 3
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: menuPanel.blurred
        radius: menuPanel.radius
        color: menuPanel.overArtwork ? (appRoot.darkMode ? "#8C1C1C1E" : "#99FFFFFF") : appRoot.darkMode ? "#1AFFFFFF" : "#40FFFFFF"
        // The glass edge comes from Settings › Liquid Glass, not a fixed border.
        border.width: 0
    }
}
