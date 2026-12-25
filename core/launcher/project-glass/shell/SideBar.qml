// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

Item {
    id: sidebar
    // Used from outside.
    property alias sidebarFrame: sidebarFrame
    readonly property bool hovered: sidebarContents.item !== null && sidebarContents.item.hovered
    readonly property Item sidebarScroll: sidebarContents.item ? sidebarContents.item.scroll : null
    // Where they begin, also before they are made.
    readonly property real contentTop: 28
    readonly property Item sidebarCloseButton: sidebarContents.item ? sidebarContents.item.closeButton : null
    readonly property Item instanceRows: sidebarContents.item ? sidebarContents.item.rows : null
    objectName: "sidebar"
    z: 60
    // Sidebar mode is a full-height, edge-to-edge navigation rail.
    readonly property bool morphs: !macWindowMetrics.nativeSidebar
    visible: morphs ? appRoot.sidebarMorphX > 0.001 || appRoot.sidebarMorphY > 0.001 : appRoot.sidebarProgress > 0.001
    x: morphs ? 0 : -width * (1.0 - appRoot.sidebarProgress)
    opacity: morphs ? 1 : Math.min(1, appRoot.sidebarProgress * 1.7)
    enabled: appRoot.sidebarProgress > 0.85 && (!morphs || appRoot.sidebarMorphY > 0.85)
    y: 0
    width: Math.max(240, Math.min(appRoot.sidebarMaximumWidth, appRoot.sidebarPreferredWidth))
    onWidthChanged: appRoot.syncNativeNavigation()
    height: appRoot.height
    // The full-height navigation rail never needs a rounded floating frame.
    // Morphing, the glass starts as the bar, beyond the rail's width: sidebarClip
    // clips the contents instead.
    clip: !morphs
    readonly property bool opaqueMaterial: appRoot.customWindowChrome
                                           && (glassTuning.reducedTransparency || glassTuning.increaseContrast)
    // Windows: the iPadOS sidebar's own glass (SidebarMaterial, fitted to a recording)
    // instead of the cards' Liquid Glass with an edge glow, a hairline and a shadow.
    readonly property bool padMaterial: appRoot.customWindowChrome && morphs && appRoot.liquidGlass
                                        && glassTuning.materialVisible && !opaqueMaterial
    // The toggle (appRoot.sidebarMorphX/Y): the rail's glass starts as the tab bar's
    // and cross-fades with it while sliding across; the contents, laid out where they
    // rest, show through the glass as it grows and fade in late (out early, closing).
    readonly property real glassOpacity: morphs ? Math.min(1, appRoot.sidebarMorphX * 4 + appRoot.sidebarMorphY) : 1
    // Recording: opening, faint at 41 % of the height, ~70 % at 58 %, full by 73 %;
    // closing, half gone at 80 %, gone by ~55 %.
    readonly property real contentOpacity: morphs
        ? Math.max(0, Math.min(1, appRoot.sidebarMorphOpening ? (appRoot.sidebarMorphY - 0.3) / 0.4
                                                               : (appRoot.sidebarMorphY - 0.55) / 0.45)) : 1
    Item {
        id: sidebarFrame
        readonly property real mx: sidebar.morphs ? appRoot.sidebarMorphX : 1
        readonly property real my: sidebar.morphs ? appRoot.sidebarMorphY : 1
        // topBar.x already travels to the rail's left edge (0) with sidebarMorphX.
        x: sidebar.morphs ? topBar.x - sidebar.x : 0
        y: topBar.y * (1 - my)
        // The bar's width until its glass has faded (sidebarBarFade, X < 0.25), so the
        // two never show two edges side by side; then on to the rail's width.
        width: topBar.width + (sidebar.width - topBar.width) * Math.max(0, (mx - 0.25) / 0.75)
        height: topBar.height + (sidebar.height - topBar.height) * my
        property real radius: topBar.height / 2 * (1 - my)
    Rectangle {
        anchors.fill: parent
        radius: sidebarFrame.radius
        visible: sidebar.opaqueMaterial
        opacity: sidebar.glassOpacity
        color: appRoot.popupSurface
    }
    GlassSurface {
        anchors.fill: parent
        radius: sidebarFrame.radius
        visible: !macWindowMetrics.nativeSidebar && !sidebar.opaqueMaterial && !sidebar.padMaterial
        opacity: sidebar.glassOpacity
        color: appRoot.materialTint
        liquidGlass: true
        surfaceLift: 0.03
        // The cards' blur, frost and dimming (Settings › Layout › Card glass).
        cardStyle: appRoot.panelGlassStyle
    }
    // The numbers measured from the iPad recording. Of the Sidebar sliders in Settings only
    // "Sidebar glow" acts on this material: it scales the strength of the two wide layers
    // (50% is the iPad as measured). The others belong to the older glow (SidebarGlow below).
    Loader {
        anchors.fill: parent; active: !appRoot.ultra
        sourceComponent: SidebarMaterial {
            bufferFormat: appRoot.bufferFormat
            active: sidebar.padMaterial && sidebar.visible
            opacity: sidebar.glassOpacity
            scene: sceneSharpTexture
            sceneSize: Qt.size(contentScene.width, contentScene.height)
            sceneRect: Qt.rect(sidebar.x + sidebarFrame.x - contentScene.x, sidebar.y + sidebarFrame.y - contentScene.y,
                               sidebarFrame.width, sidebarFrame.height)
            radius: sidebarFrame.radius
            rail: sidebarFrame.my
            dark: appRoot.darkMode
            // Light: always the recording's strength; it is already the slider's clear end there,
            // so only the tinted half of the slider acts.
            readonly property real glowTrim: dark ? glassTuning.sidebarGlow / 0.5 : 1
            // The Liquid Glass slider (Settings, macOS 27's Appearance slider); the middle
            // notch is the iPad as measured. Clearer: more of the sharp layer, and
            // sharper, so the content under the rail shows; less haze. Tinted: the narrow
            // layers give way to the haze, so the rail evens out towards one colour.
            readonly property real clearer: dark ? glassTuning.levelClear : 0
            readonly property real tinted: glassTuning.levelTint
            readonly property real sharpLevel: (1 + 1.5 * clearer) * (1 - 0.85 * tinted)
            sharpSigma: 6 * (1 - 0.5 * clearer) * (1 + tinted)
            softSigma: 18 * (1 + 0.5 * tinted)
            // A more neutral grey than the iPad (user, 2026-12-10: 'a bit blue'): the base has
            // no blue cast (dark: SidebarMaterial.neutral) and the colour taken from behind
            // the rail is three quarters of the measured.
            neutral: true
            // Light: the recording's own numbers.
            readonly property real hue: dark ? 0.75 : 1
            readonly property vector4d l: measuredLuma
            readonly property vector4d c: measuredChroma
            bow: dark ? 0 : -0.253 * Math.min(1, sharpLevel)
            lumaGain: Qt.vector4d(l.x * sharpLevel, l.y * (1 - 0.5 * tinted), l.z * glowTrim,
                                  l.w * glowTrim * (1 - 0.6 * clearer) + 0.183 * tinted)
            chromaGain: Qt.vector4d(c.x * sharpLevel * hue, c.y * (1 - 0.5 * tinted) * hue,
                                    c.z * glowTrim * (1 - 0.4 * clearer) * (1 - 0.35 * tinted) * hue, c.w * glowTrim * hue)
        }
    }
    // The full rail stays liquid glass; a restrained colour reflection lives only
    // along its right edge, at the same vertical position as the artwork.
    Loader {
        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        width: parent.width * glassTuning.sidebarGlowCoverage
        active: !appRoot.ultra
        sourceComponent: SidebarGlow {
            // The scene capture, not contentScene itself: a strip of contentScene
            // drew the whole scene again every frame of a slide (~1.6 ms, 2026-12-10).
            scene: sceneSharpTexture; sceneLeft: appRoot.contentLeft
            // Its blur at a quarter size: as soft, ~1.1 ms less per frame of a slide.
            blurScale: 0.25
            sampleWidth: glassTuning.sidebarGlowWidth
            softness: glassTuning.sidebarGlowBlur
            saturation: glassTuning.sidebarGlowSaturation
            dark: appRoot.darkMode
            // DockOver parity at the default 50 %; the slider doubles it at 100 %.
            opacity: glassTuning.sidebarGlow * 2 * sidebar.contentOpacity
            active: appRoot.liquidGlass && glassTuning.materialVisible && !glassTuning.reducedTransparency
                    && glassTuning.sidebarGlow > 0.001 && appRoot.sidebarProgress > 0.001
                    && !sidebar.opaqueMaterial && !sidebar.padMaterial
        }
    }
    Rectangle {
        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
        width: 1 / appRoot.glassPixelRatio
        visible: appRoot.customWindowChrome && (appRoot.liquidGlass || sidebar.opaqueMaterial) && !sidebar.padMaterial
        opacity: sidebarFrame.my * sidebarFrame.my
        color: glassTuning.increaseContrast ? appRoot.darkMode ? "#A6FFFFFF" : "#8A000000"
                                             : appRoot.darkMode ? "#44FFFFFF" : "#300D1720"
    }
    }
    Item {
        id: sidebarClip
        x: sidebarFrame.x; y: sidebarFrame.y; width: sidebarFrame.width; height: sidebarFrame.height
        clip: sidebar.morphs
        opacity: sidebar.contentOpacity
        visible: opacity > 0.001
        PageLoader {
            id: sidebarContents
            x: -sidebarClip.x; y: -sidebarClip.y; width: sidebar.width; height: sidebar.height
            // (Not `visible`: that is still true while the sidebar itself is being made.)
            wanted: appRoot.sidebarMode || appRoot.sidebarProgress > 0.001 || appRoot.sidebarMorphX > 0.001 || appRoot.sidebarMorphY > 0.001
            sourceComponent: SideBarContents { }
        }
    } // sidebarClip
}
