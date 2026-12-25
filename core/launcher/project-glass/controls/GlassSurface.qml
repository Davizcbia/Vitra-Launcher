// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Rectangle-compatible surface. Where macOS places an NSGlassEffectView,
// Windows draws the Glass Lab LiquidGlass material instead of the fill. All
// surfaces share four captures: the wallpaper (for glass inside pages and
// the canvas) and the composed content (for floating chrome), each sharp
// and blurred. A surface never samples a texture that contains itself.
Item {
    id: glassSurface
    property alias color: surfaceFill.color
    property alias gradient: surfaceFill.gradient
    property alias border: surfaceFill.border
    property real radius: 0
    property bool prominent: false
    property string materialRole: "glass"
    property bool selectedGlass: false
    property color selectedTint: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.6)
    // Tint of the Liquid Glass when neither prominent nor selected.
    property color glassTint: "transparent"
    // Large glass only (instance cards): see LiquidGlass.cardStyle.
    property vector4d cardStyle: Qt.vector4d(0, 0, 0, 0)
    // Dark mode: lifts the material to AppKit's level. Rim: see hairline.
    property real surfaceLift: 0
    property color rimColor: "transparent"
    // AppKit uses NSVisualEffectView for content backgrounds and scroll
    // edges; those keep the fill.
    property bool liquidGlass: (objectName === "accountGlassControl" || objectName === "editorGlassControl")
                               && materialRole !== "content" && materialRole.indexOf("scrollEdge") !== 0
    // Where the surface stands, from one walk up its parents (a page has hundreds of
    // surfaces). `glass`: the surfaces it stands on, whose own properties can still change.
    readonly property var place: {
        var found = {popup: false, content: false, sidebar: false, menu: false, bar: false, glass: []}
        for (var item = parent; item; item = item.parent) {
            if (item.plainBlurOnGlass !== undefined) found.glass.push(item)
            var name = item.objectName
            if (name === "menuPanelContent") found.menu = true
            else if (name === "downloadToolbar" || name === "releaseBar") found.bar = true
            if (item === contentScene) found.content = true
            else if (item === sidebar || item === sidebarAccountFooter) found.sidebar = true
            else if (String(item).indexOf("QQuickPopupItem") === 0) found.popup = true
        }
        return found
    }
    // Popup.Window content lives in another QQuickWindow and cannot use
    // this window's textures.
    readonly property bool insidePopup: place.popup
    readonly property bool liquidActive: appRoot.liquidGlass && liquidGlass && Window.window === appRoot && !insidePopup
    readonly property bool insideContent: place.content
    // The sidebar rail and its account footer use a frostier material.
    readonly property bool insideSidebar: place.sidebar
    // The sidebar's frostier material, for large panes (instance editor).
    property bool frosted: false
    // Buttons and fields on a frosted pane (instance editor) take its frost:
    // with the clearer default glass they looked like holes in the pane.
    readonly property bool insideFrosted: place.glass.some(function(pane) { return pane.frosted })
    // Off for a row of a menu, which shows the menu's own panel.
    property bool solidInPopup: !place.menu && objectName !== "menuPanelContent"
    // Extra frost on top of the Settings value (e.g. the dock fan's capsules).
    property real frostBoost: 0
    // Keeps Liquid Glass in performance mode (navigation and launch bars).
    property bool primaryGlass: false
    // The navigation bar's base over dark content (liquidglass.frag, appearance.w):
    // on for the Download toolbar's controls, so they are the same material
    // as the bar above them (user, 2026-12-11).
    property bool barTone: place.bar
    // Labels on it stay readable over anything (appRoot.textGlassStyle).
    property bool holdsText: barTone
    readonly property vector4d faceStyle: holdsText ? (objectName === "bottomDock" ? appRoot.launchBarStyle : appRoot.textGlassStyle) : cardStyle
    readonly property bool onTextPane: place.glass.some(function(pane) { return pane.holdsText })
    // A chain of shapes the glass is cut to and lit along (the download
    // search field's buttons coming out of it): see liquidglass.frag, z = -2.
    property int chainCount: 0
    property real chainFirstJoin: 0
    property real chainJoin: 0
    property vector4d chainOne: Qt.vector4d(0, 0, 0, 0)
    property vector4d chainTwo: Qt.vector4d(0, 0, 0, 0)
    property vector4d chainThree: Qt.vector4d(0, 0, 0, 0)
    property vector4d chainFour: Qt.vector4d(0, 0, 0, 0)
    property vector4d chainFive: Qt.vector4d(0, 0, 0, 0)
    property vector4d chainSix: Qt.vector4d(0, 0, 0, 0)
    readonly property real glassFrost: Math.min(1, (insideSidebar || frosted || insideFrosted ? glassTuning.effectiveSidebarFrost : glassTuning.effectiveFrost) + frostBoost)
    // A button or selector on a Liquid Glass pane (instance editor, dock,
    // sidebar panels) is plain blur: the blurred backdrop only, without
    // refraction, rim, highlights or press response, so glass never sits
    // on glass. Elsewhere it stays Liquid Glass.
    property bool plainBlurOnGlass: true
    readonly property bool onLiquidPane: plainBlurOnGlass && place.glass.some(function(pane) { return pane.liquidActive })
    // Plain blur wherever it sits (the sidebar's quick download panel).
    property bool forcePlainBlur: false
    property bool softPlainBlur: false
    readonly property bool plainBlur: liquidActive && (onLiquidPane || forcePlainBlur)
    Rectangle {
        anchors.fill: parent
        radius: glassSurface.radius
        visible: glassSurface.solidInPopup && glassSurface.insidePopup && appRoot.customWindowChrome
        color: appRoot.popupSurface
    }
    Rectangle {
        id: surfaceFill
        anchors.fill: parent
        radius: glassSurface.radius
        visible: !glassSurface.liquidActive
    }
    Loader {
        anchors.fill: parent
        active: glassSurface.liquidActive && !glassSurface.plainBlur && glassTuning.materialVisible && glassSurface.visible
                && glassSurface.width > 0 && glassSurface.height > 0
        sourceComponent: TunedLiquidGlass {
            lite: appRoot.performanceMode && !glassSurface.primaryGlass
            surface: glassSurface
            viewport: glassSurface.insideContent ? backgroundLayer : contentScene
            sharpTexture: glassSurface.insideContent ? wallpaperSharpTexture : sceneSharpTexture
            blurredTexture: glassSurface.glassFrost <= 0.001 && !lite || glassTuning.reducedTransparency ? sharpTexture
                            : glassSurface.insideContent ? wallpaperFrostTexture : sceneFrostTexture
            frost: glassSurface.glassFrost
            radius: Math.min(glassSurface.radius, glassSurface.width / 2, glassSurface.height / 2)
            tint: glassSurface.prominent ? appRoot.accent
                  : glassSurface.selectedGlass ? glassSurface.selectedTint : glassSurface.glassTint
            barTone: glassSurface.barTone ? 1 : 0
            cardStyle: glassSurface.faceStyle
            softTexture: glassSurface.faceStyle.w > 0.5 ? (glassSurface.insideContent ? wallpaperSoftTexture : sceneSoftTexture) : null
            capsuleCount: glassSurface.chainCount
            pressedCapsule: glassSurface.chainCount > 0 ? -2 : -1
            fusionDistance: glassSurface.chainCount > 0 ? Math.max(0.01, glassSurface.chainFirstJoin) : 40
            capsuleFusionProgress: glassSurface.chainJoin
            capsuleOne: glassSurface.chainOne; capsuleTwo: glassSurface.chainTwo; capsuleThree: glassSurface.chainThree
            capsuleFour: glassSurface.chainFour; capsuleFive: glassSurface.chainFive; capsuleSix: glassSurface.chainSix
        }
    }
    Loader {
        anchors.fill: parent
        active: glassSurface.plainBlur && glassTuning.materialVisible && glassSurface.visible
                && glassSurface.width > 0 && glassSurface.height > 0
        sourceComponent: TunedLiquidGlass {
            readonly property var softBackdrop: glassSurface.insideContent ? wallpaperSoftTexture : sceneSoftTexture
            lite: appRoot.performanceMode
            surface: glassSurface
            viewport: glassSurface.insideContent ? backgroundLayer : contentScene
            sharpTexture: glassSurface.insideContent ? wallpaperSharpTexture : sceneSharpTexture
            blurredTexture: glassTuning.reducedTransparency ? sharpTexture
                            : (glassSurface.softPlainBlur || glassSurface.onTextPane) && softBackdrop.active ? softBackdrop
                            : glassSurface.insideContent ? wallpaperFrostTexture : sceneFrostTexture
            radius: Math.min(glassSurface.radius, glassSurface.width / 2, glassSurface.height / 2)
            cardStyle: Qt.vector4d(0, 0, glassSurface.onTextPane ? -3 : 0, 0)
            // As the menus' panel: all frost, no optics.
            frost: 1; density: 0; refraction: 0; glare: 0; dispersion: 0; magnification: 1
            bevelWidth: 1
            fresnelAmount: 0; specularAmount: 0; edgeAmount: 0; strokeWidth: 0; shadowAmount: 0
            interactionStrength: 0
            staticReflection: true
            macStyle: Qt.vector4d(0, 0, 0, glassTuning.macStyle.w)
            tint: glassSurface.prominent ? Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.55)
                  : glassSurface.selectedGlass ? glassSurface.selectedTint : glassSurface.glassTint
            capsuleCount: glassSurface.chainCount
            pressedCapsule: glassSurface.chainCount > 0 ? -2 : -1
            fusionDistance: glassSurface.chainCount > 0 ? Math.max(0.01, glassSurface.chainFirstJoin) : 40
            capsuleFusionProgress: glassSurface.chainJoin
            capsuleOne: glassSurface.chainOne; capsuleTwo: glassSurface.chainTwo; capsuleThree: glassSurface.chainThree
            capsuleFour: glassSurface.chainFour; capsuleFive: glassSurface.chainFive; capsuleSix: glassSurface.chainSix
        }
    }
    // A plain-blur control's own light veil, brighter under the pointer,
    // so it reads as a button on the pane.
    Loader {
        anchors.fill: parent
        active: glassSurface.plainBlur && !glassSurface.prominent && glassSurface.chainCount === 0
        sourceComponent: Rectangle {
            radius: glassSurface.radius
            color: glassSurface.glassHovered === true
                   ? (appRoot.darkMode ? "#26FFFFFF" : "#59FFFFFF")
                   : (appRoot.darkMode ? "#14FFFFFF" : "#40FFFFFF")
            Behavior on color { ColorAnimation { duration: 120 } }
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: glassSurface.radius
        visible: appRoot.customWindowChrome && (glassSurface.surfaceLift > 0 || glassSurface.rimColor.a > 0) && glassSurface.chainCount === 0
        // With the bar's tone the shader already lifts it (the search field was lighter than the bar).
        color: appRoot.darkMode && !(glassSurface.barTone && glassSurface.liquidActive) ? Qt.rgba(1, 1, 1, glassSurface.surfaceLift) : "transparent"
        // Over Liquid Glass the shader draws the edge from Settings › Liquid
        // Glass (stroke width, outline highlight); no fixed hairline on top.
        border.width: glassSurface.rimColor.a > 0 && !glassSurface.liquidActive ? 1 : 0
        border.color: glassSurface.rimColor
    }
    // Selection outlines (cards, account button) stay visible over glass.
    Loader {
        anchors.fill: parent
        active: glassSurface.liquidActive && glassSurface.selectedGlass && surfaceFill.border.width > 0
        sourceComponent: Rectangle {
            radius: glassSurface.radius
            color: "transparent"
            border.width: surfaceFill.border.width
            border.color: surfaceFill.border.color
        }
    }
}
