// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// Unified Apple Music-inspired compact navigation.
GlassPane {
    id: topBar
    // Used from outside.
    property alias navHover: navHover
    property alias compactTabs: compactTabs
    objectName: "topBar"
    primaryGlass: true
    // navGlassGroup draws this bar's glass (fused with the search button).
    liquidGlass: !navGlassGroup.active
    color: navGlassGroup.active ? "transparent" : appRoot.materialTint
    border.width: navGlassGroup.active ? 0 : 1
    edgeGlow: !navGlassGroup.active
    z: 50
    visible: appRoot.sidebarBarFade < 0.999 && !macWindowMetrics.nativeGlassDock && appRoot.navigationCollapse < 0.999
    opacity: (1.0 - appRoot.sidebarBarFade) * (1 - appRoot.navigationCollapse)
    enabled: appRoot.sidebarProgress < 0.15 && !appRoot.sidebarMode && appRoot.navigationCollapse < 0.5
    // iPad's top tab bar, one capsule (tab recording 2026-12-09, measured at 2x, in pt):
    // bar 44 high; the sidebar glyph 20.5 x 16 with its centre 32.25 in from the left
    // end; the first tab from 60.5 (labels 34 apart: 17 a side); the last tab ends
    // 53.5 before the right end; the search glyph 17 x 17, centre 29.25 in from it.
    // Search is on every page (user, 2026-12-09).
    readonly property real leadWidth: 60.5
    readonly property real trailWidth: 53.5
    width: Math.round(leadWidth + compactTabs.contentWidth + trailWidth)
    height: appRoot.navigationBarHeight
    // Pressed, the whole bar (glass, glyphs, labels, lens) is 4.5 % larger; pulled
    // past an end it follows the finger like a rubber band (iPad recording
    // 2026-12-10): up to 30 pt that way, 7.2 % wider and thinner (0.92 high at the
    // most). The shift is a real move, so the glass keeps sampling what is under it.
    // Toggling the sidebar, the bar travels with its glass onto the rail (x 0).
    readonly property real pull: Math.abs(compactTabs.wall)
    readonly property real stretchX: 1 + 0.072 * pull
    readonly property real scaleX: compactTabs.pressScale * stretchX
    readonly property real scaleY: compactTabs.pressScale * Math.pow(stretchX, -1.15)
    transform: Scale { origin.x: topBar.width / 2; origin.y: topBar.height / 2; xScale: topBar.scaleX; yScale: topBar.scaleY }
    x: (Math.round((appRoot.width - width) / 2) + 30 * compactTabs.wall)
       * (1 - (macWindowMetrics.nativeSidebar ? 0 : appRoot.sidebarMorphX))
    // Hiding, it rises a little as it fades (Safari's toolbar).
    y: appRoot.navigationTopInset - appRoot.contentItem.y - 18 * appRoot.navigationCollapse
    radius: height / 2
    emphasized: true
    HoverHandler { id: navHover }
    // Glass Lab: pressed, the bar is a little lighter all over while the lens is
    // out, and as much again around the finger, flashing for three frames at
    // touch-down. The lens sees this as well (navigationBarLayer).
    Rectangle {
        id: navGlow
        // The bar item itself: the bar scales as a whole now (press and pull), so
        // this fills exactly the glass as drawn.
        width: topBar.width
        height: topBar.height
        radius: height / 2
        visible: navGlassGroup.active
        readonly property real base: 0.035 * Math.max(0, Math.min(1.2, compactTabs.lensAmount))
        readonly property real finger: 0.045 * compactTabs.touch + 0.04 * compactTabs.flash
        readonly property real fingerX: compactTabs.pointerX + compactTabs.labelsItem.x
        function level(position) { var d = (x + position * width - fingerX) / 80; return Qt.rgba(1, 1, 1, base + finger * Math.exp(-d * d / 2)) }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: navGlow.level(0) }
            GradientStop { position: .083; color: navGlow.level(.083) }
            GradientStop { position: .167; color: navGlow.level(.167) }
            GradientStop { position: .25; color: navGlow.level(.25) }
            GradientStop { position: .333; color: navGlow.level(.333) }
            GradientStop { position: .417; color: navGlow.level(.417) }
            GradientStop { position: .5; color: navGlow.level(.5) }
            GradientStop { position: .583; color: navGlow.level(.583) }
            GradientStop { position: .667; color: navGlow.level(.667) }
            GradientStop { position: .75; color: navGlow.level(.75) }
            GradientStop { position: .833; color: navGlow.level(.833) }
            GradientStop { position: .917; color: navGlow.level(.917) }
            GradientStop { position: 1; color: navGlow.level(1) }
        }
    }
    GlassNavigation {
        id: compactTabs
        objectName: "compactNavigation"
        // Between the two buttons. iPad: each tab is its label plus 16 pt a side
        // (Home 49 -> centres 74 apart), the resting pill 1 pt narrower than its tab
        // (Home 80 x 36 pt in the 44 pt bar), following the tab it is over. Pressed,
        // the lens is the Glass Lab's, bigger than the bar (user). Held past the first
        // or last tab it hangs over only a little (reach 9), short of the buttons.
        x: topBar.leadWidth; y: 0
        width: contentWidth; height: parent.height
        margin: 0
        tabPadding: 17
        pillExtra: -1
        pillRatio: 36 / 44
        // Held lens 1.28x the resting bar high (iPad recording: 113 of 88 px).
        heldRatio: 1.284
        labelSize: 17
        // Bold text: DemiBold to Bold is hardly visible in Segoe UI (user: the bar
        // did not change), so the bar goes to Black.
        labelWeight: appRoot.boldText ? Font.Black : Font.DemiBold
        selectedLabelWeight: labelWeight
        ownLabelWeight: true
        // Text only (user, 2026-12-09): no icons above the labels.
        tabs: appRoot.pages
        badges: ({ Settings: appRoot.updatesPending })
        currentIndex: Math.max(0, tabs.indexOf(appRoot.activePage))
        reducedMotion: glassTuning.reducedMotion
        selectionParent: navigationOverlay
        foreground: appRoot.navigationText
        // Brighter than accentLabel: the current tab's text must stand
        // out on the glass lens.
        // iPad: the plain accent on the dark pill ((9, 140, 255) on black).
        selectedForeground: appRoot.accent
        selectionColor: appRoot.darkMode ? (appRoot.ultra ? "#8C000000" : "#30FFFFFF") : "#18000000"
        barHeight: topBar.height
        onActivated: function(index) { appRoot.activePage = tabs[index] }
        lensMaterial: appRoot.captureCompactNavigation && navGlassGroup.active ? compactLensMaterial : null
        // One glass for both states (Glass Lab tab lens, liquidglass.frag):
        // at rest a pill of the bar seen darker, without an outline;
        // pressed, the shade clears and the lens optics fade in.
        Component {
            id: compactLensMaterial
            TunedLiquidGlass {
                readonly property real amount: Math.max(0, Math.min(1, compactTabs.lensAmount))
                anchors.fill: parent
                surface: compactTabs.selectionItem
                viewport: navigationViewport
                sharpTexture: navigationTexture
                blurredTexture: navigationBarTexture
                foregroundTexture: navigationForegroundTexture
                density: 0; frost: 0; refraction: 0; shadowAmount: 0
                radius: Math.min(width, height) / 2
                // lens amount, pill shade, refraction zone (pt), what the rim sees (pt in)
                // The pill's shade is gone once the lens is a third clear: a flying
                // lens (taller than the bar) must read as one clear glass, not as
                // a dark pill under a second shell.
                readonly property real clearing: Math.min(1, amount / .35)
                capsuleOne: Qt.vector4d(amount, (appRoot.darkMode ? .435 : .10) * (1 - clearing * clearing * (3 - 2 * clearing)), 14, 4.15)
                // centre lift, rim light, edge shade, mode
                capsuleTwo: Qt.vector4d(.063, 1, .016, 1)
                // the bar inside the lens' viewport, and its corner radius
                // (The viewport is in the bar's own, unscaled frame: it scales with the bar.)
                capsuleThree: Qt.vector4d(32, 32, topBar.width, topBar.height)
                capsuleFour: Qt.vector4d(topBar.height / 2, 0, 0, 0)
            }
        }
    }
    // The two buttons inside the bar's ends (iPad): glyphs on the bar's glass, dimmed
    // and drawn in a little while pressed; the lens never reaches them.
    Item {
        id: barSidebarButton
        width: topBar.leadWidth; height: parent.height
        Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Show sidebar")
        SymbolImage {
            x: 32.25 - width / 2; anchors.verticalCenter: parent.verticalCenter
            width: appRoot.barSidebarGlyph; height: appRoot.barSidebarGlyph; symbol: appRoot.sidebarSymbol("sidebar.left"); tint: appRoot.barInk
            opacity: barSidebarArea.pressed ? 0.45 : 1
            scale: barSidebarArea.pressed && !glassTuning.reducedMotion ? 0.9 : 1
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }
        }
        Item { id: barSidebarRound; x: 32.25 - width / 2; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36 }
        MouseArea { id: barSidebarArea; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Pad.shape: barSidebarRound; onClicked: appRoot.sidebarMode = true }
    }
    Item {
        id: barSearchButton
        x: topBar.width - width; width: topBar.trailWidth; height: parent.height
        Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Search")
        Item {
            id: barSearchGlyph
            x: barSearchButton.width - 29.25 - width / 2; anchors.verticalCenter: parent.verticalCenter
            width: appRoot.barSearchGlyph; height: appRoot.barSearchGlyph
            opacity: barSearchArea.pressed ? 0.45 : 1
            scale: barSearchArea.pressed && !glassTuning.reducedMotion ? 0.9 : 1
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }
            // Accent while the search field is open, like the current tab.
            SymbolImage { id: topSearchSymbol; anchors.fill: parent; symbol: "magnifyingglass"; tint: appRoot.pageSearchOpen ? compactTabs.selectedForeground : appRoot.navigationText }
            GlassText { anchors.centerIn: parent; visible: topSearchSymbol.status !== Image.Ready; text: "⌕"; font.pixelSize: 27; color: appRoot.ink }
        }
        Item { id: barSearchRound; x: barSearchButton.width - 29.25 - width / 2; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36 }
        MouseArea { id: barSearchArea; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Pad.shape: barSearchRound; onClicked: appRoot.barSearch() }
    }
}
