// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass.Native
import ProjectGlass

// Shared glass pane. macOS 26+ replaces these with AppKit glass; Windows
// uses the GlassSurface LiquidGlass path; elsewhere the QML fallback stays.
GlassSurface {
    id: glassPane
    property bool emphasized: false
    property bool subtle: false
    property bool edgeGlow: true
    // Only overlays OUTSIDE sceneLayer may capture it: this prevents
    // feedback loops and keeps instance cards efficient.
    property bool backdropBlur: false
    readonly property bool legacyBlur: backdropBlur && !liquidActive && !appRoot.ultra
    surfaceLift: subtle ? 0.03 : 0
    rimColor: subtle ? appRoot.hairline : "transparent"
    liquidGlass: materialRole !== "content" && materialRole.indexOf("scrollEdge") !== 0
    radius: appRoot.panelRadius
    clip: legacyBlur
    color: backdropBlur ? (appRoot.darkMode ? "#66324661" : "#99F4FAFF")
                        : (subtle ? appRoot.glassSoft : (emphasized ? appRoot.glassStrong : appRoot.glass))
    border.width: selectedGlass ? 1.6 : 1
    border.color: selectedGlass ? appRoot.accent : appRoot.outline
    // Real-time Qt Quick backdrop blur. The captured source consists of
    // the canvas and background only, never this overlay or its text.
    // Loaded only when used: every pane (list rows included) would
    // otherwise build a MultiEffect and two texture sources, which made
    // rebuilding a list noticeably slow.
    Loader {
        anchors.fill: parent
        z: 0
        active: glassPane.legacyBlur
        sourceComponent: Item {
            // Follows the pane (mapToItem in a binding would not).
            SceneRect { id: panelSceneRect; surface: glassPane; viewport: sceneLayer }
            ShaderEffectSource {
                id: panelBackdropSource
                anchors.fill: parent
                sourceItem: sceneLayer
                sourceRect: Qt.rect(panelSceneRect.rect.x, panelSceneRect.rect.y, panelSceneRect.rect.z, panelSceneRect.rect.w)
                live: true
                hideSource: false
                visible: false
            }
            // Rounded alpha mask: clip:true only clips a rectangular QQuickItem.
            // Without this mask, the blurred image forms a visible square behind
            // rounded panels (particularly the bottom launch dock).
            Rectangle {
                id: panelBlurMaskShape
                width: parent.width
                height: parent.height
                radius: glassPane.radius
                color: "white"
                visible: false
            }
            ShaderEffectSource {
                id: panelBlurMaskTexture
                sourceItem: panelBlurMaskShape
                hideSource: true
                live: true
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: panelBackdropSource
                maskEnabled: true
                maskSource: panelBlurMaskTexture
                blurEnabled: true
                blur: 0.85
                blurMax: 42
                autoPaddingEnabled: false
                opacity: appRoot.darkMode ? 0.84 : 0.90
            }
        }
    }
    Behavior on color { ColorAnimation { duration: appRoot.motionMs } }
    Behavior on border.color { ColorAnimation { duration: appRoot.motionMs } }
    // The painted light of a pane that is not Liquid Glass: a sheen along the edge, and a broad,
    // low-contrast one over the face. Hundreds of panes never show it.
    Loader {
        anchors.fill: parent; z: -1
        active: glassPane.edgeGlow && !appRoot.ultra && !(appRoot.liquidGlass && glassPane.liquidGlass && !glassPane.insidePopup)
        sourceComponent: Item {
            Rectangle {
                anchors.fill: parent; anchors.margins: 1
                radius: Math.max(0, glassPane.radius - 1)
                color: "transparent"
                border.width: 1
                border.color: appRoot.darkMode ? "#23FFFFFF" : "#78FFFFFF"
            }
            Rectangle {
                anchors.fill: parent; anchors.margins: 2
                radius: Math.max(0, glassPane.radius - 2)
                gradient: Gradient { GradientStop { position: 0.0; color: appRoot.darkMode ? "#1CFFFFFF" : "#50FFFFFF" } GradientStop { position: 0.22; color: "#08FFFFFF" } GradientStop { position: 0.85; color: "#00FFFFFF" } GradientStop { position: 1.0; color: appRoot.darkMode ? "#0DFFFFFF" : "#15FFFFFF" } }
                opacity: 0.65
            }
        }
    }
}
