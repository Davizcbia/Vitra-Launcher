// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The material of a pop-up (iOS 26's alert): the page behind it blurred until only its colours
// are left, a grey over that, and a thin bright edge. Stronger than the menus' panel
// (MenuPanel.qml): whole sentences are read on it.
Item {
    id: frostPanel
    property real radius: 30
    // While it can be seen: the page is blurred for it only then.
    property bool shown: visible
    readonly property bool glass: appRoot.liquidGlass && glassTuning.materialVisible && !glassTuning.reducedTransparency && !glassTuning.increaseContrast
    // Counted once, also when it goes away while it is open.
    property bool counted: false
    function count(on) { if (on !== counted && appRoot) { counted = on; appRoot.openFrostPanels += on ? 1 : -1 } }
    readonly property bool wanted: shown && glass
    onWantedChanged: count(wanted)
    Component.onCompleted: count(wanted)
    Component.onDestruction: count(false)
    Loader {
        anchors.fill: parent
        active: !frostPanel.glass
        sourceComponent: RoundedPanel { radius: frostPanel.radius; color: appRoot.popupSurface; rimWidth: 1; rimColor: appRoot.darkMode ? "#1FFFFFFF" : "#14000000" }
    }
    Loader {
        anchors.fill: parent
        active: frostPanel.wanted
        sourceComponent: Item {
            TunedLiquidGlass {
                anchors.fill: parent
                surface: frostPanel
                viewport: contentScene
                sharpTexture: sceneSharpTexture
                blurredTexture: sheetFrostTexture
                radius: frostPanel.radius
                frost: 1; density: 0; refraction: 0; glare: 0; dispersion: 0; magnification: 1
                // The bevel thins the frost, which would leave the rim legible.
                bevelWidth: 1
                fresnelAmount: 0; specularAmount: 0; edgeAmount: 0; strokeWidth: 0
                interactionStrength: 0; staticReflection: true
                // As under the dimmed page: white behind it must not reach the white text.
                saturation: appRoot.darkMode ? 1.9 : 1.7; brightness: appRoot.darkMode ? 0.66 : 1
                shadowAmount: 3
            }
            RoundedPanel { anchors.fill: parent; radius: frostPanel.radius; color: appRoot.darkMode ? "#8C3A3A3C" : "#B8F7F7F8" }
            // Bright where the light falls on it, above, and a little below.
            ShaderEffect {
                anchors.fill: parent
                property real radius: frostPanel.radius
                property vector2d surfaceSize: Qt.vector2d(width, height)
                property real ringWidth: 1
                property color ringColor: appRoot.darkMode ? "#59FFFFFF" : "#CCFFFFFF"
                fragmentShader: "qrc:/pgshaders/continuousring.frag.qsb"
            }
        }
    }
}
