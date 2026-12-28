// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native
import "../DownloadLogic.js" as DownloadLogic

// One project: a card (grid, browse rows) or a list row.
GlassPane {
    id: downloadCard
    objectName: "editorGlassControl"
    materialRole: "downloadRow"
    // The cards' frost, soft blur and dimming (Settings › Layout › Card glass).
    cardStyle: appRoot.panelGlassStyle
    readonly property var nativeRow: modelData
    readonly property url nativeIconSource: modelData.category === "Versions" ? Qt.resolvedUrl("../assets/version-grass.png") : modelData.icon || ""
    // A card's face is opaque: the glass under it was never seen, and cost a
    // pass and a position update per card per frame.
    liquidGlass: !cards
    color: macWindowMetrics.nativeGlassDock || cards ? "transparent" : (appRoot.darkMode ? "#0CFFFFFF" : "#35FFFFFF")
    border.width: 0
    edgeGlow: false
    // The grid, or one browse row: its cell size, gap and density.
    readonly property var host: GridView.view || downloadList
    required property var entry
    readonly property var modelData: entry
    readonly property bool cards: host.cards
    readonly property bool compact: host.listStyle === "Compact"
    width: cards ? host.cellWidth - host.gapX : host.pageWidth
    readonly property bool narrow: !cards && host.narrow
    height: host.rowHeight
    radius: cards ? appRoot.downloadCardRadius : Math.max(appRoot.macOSWindowCornerRadius, downloadCard.padding + 12)
    readonly property bool previewShown: (modelData.category === "Resource packs" || modelData.category === "Shaders") && !!modelData.preview
    readonly property url rowIconSource: modelData.category === "Versions" ? Qt.resolvedUrl("../assets/version-grass.png") : previewShown ? modelData.preview : modelData.icon || ""
    // No picture at all: its letters. One that is still on its way leaves the plate empty.
    readonly property bool letters: String(rowIconSource) === ""
    // The size to keep the icon at: a step above what is drawn, so it stays as sharp.
    readonly property int iconPixels: { var drawn = height * appRoot.glassPixelRatio * 1.4; return drawn <= 256 ? 256 : drawn <= 512 ? 512 : 1024 }
    readonly property bool installed: appRoot.isInstalled(modelData) || (!!job && job.state === "done")
    readonly property var job: appRoot.quickJob(modelData)
    readonly property bool favorite: appRoot.isFavorite(modelData)
    // Icon plate (dockover's Dock icon mask): an icon that is not a full
    // square tile sits at 86 % on a plate of its own alpha-weighted mean
    // colour, half local (top/bottom half) half overall, scaled 0.37
    // toward black (dark) or white (light), 5.5 % lighter at the top.
    // Worked out once per icon, away from the interface thread (PictureStore.cpp).
    PictureColours { id: iconColours; address: String(downloadCard.rowIconSource); dark: appRoot.darkMode }
    readonly property bool sampled: iconColours.ready
    readonly property bool squareIcon: iconColours.square
    readonly property color meanTop: iconColours.meanTop
    readonly property color meanBottom: iconColours.meanBottom
    // How bright the icon is where the installed mark lies over its edge.
    readonly property real cornerLuma: iconColours.cornerLuma
    // The card's colour pools (dockover music, artwork_match.h Palette), ranked; w is
    // each one's share of the icon.
    readonly property var pools: iconColours.palette
    readonly property bool plated: sampled && !squareIcon
    function maskTone(c, sheen) {
        function f(v) { v = appRoot.darkMode ? v * 0.37 : 1 - (1 - v) * 0.37; return v + sheen * (1 - v) }
        return Qt.rgba(f(c.r), f(c.g), f(c.b), 1)
    }
    readonly property color fallbackFill: appRoot.darkMode ? "#355B7890" : "#A3DEECF8"
    readonly property color plateTop: sampled ? maskTone(meanTop, 0.055) : fallbackFill
    readonly property color plateBottom: sampled ? maskTone(meanBottom, 0) : fallbackFill
    // Brightness (0..1) of a card w x h with the icon edge wide, at (x, y) near the
    // bottom: the three steps of shaders/cardseam.frag (keep them alike), with the
    // icon's bottom-right corner standing for the blurred picture. The check takes
    // its colour from it: at every card size it lies elsewhere on the fade.
    function faceLuma(x, y, w, h, edge) {
        function ramp(a, b) { return Math.max(0, Math.min(1, (x - a) / Math.max(b - a, 0.0001))) }
        function luma(c) { return 0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z } // Pools are vector4d: rgb, share.
        var side = 0, total = 0, black = 0, i
        for (i = 0; i < pools.length; i++) {
            var share = Math.max(0.02, pools[i].w)
            total += share
            if (Math.max(pools[i].x, pools[i].y, pools[i].z) < 0.06) black += share
        }
        if (pools.length) side = luma(pools[0]) * 0.18
        for (i = 0; i < pools.length; i++) {
            var phase = i * 2.39996
            var dx = (x / w - 0.48 - 0.31 * Math.cos(phase)) / (0.65 + 0.12 * Math.sin(phase * 0.73))
            var dy = (y / h - 0.5 - 0.31 * Math.sin(phase * 0.91)) / (0.72 + 0.11 * Math.cos(phase))
            var d = Math.sqrt(dx * dx + dy * dy), t = d < 0.48 ? d / 0.48 : Math.min(1, (d - 0.48) / 0.52)
            var k = d < 0.48 ? 0.66 - 0.11 * t : 0.55 - 0.13 * t
            var al = (i < 2 ? 0.92 : 0.75) * (1 - black / total) * (d < 0.48 ? 1 - 0.41 * t : 0.59 * (1 - t))
            side += (luma(pools[i]) * k - side) * al
        }
        var f = ramp(edge - 0.1 * w, edge + 0.3 * w), g = ramp(edge, edge + 0.13 * w)
        var l = cornerLuma + (side - cornerLuma) * f * f * f * (f * (f * 6 - 15) + 10)
        return l * (1 - Math.max(0, Math.min(0.65, 1 - 0.3 / Math.max(l, 0.01))) * g * g * (3 - 2 * g))
    }
    // Windows: every row is the same material (an accent-tinted
    // "quick version" row and a hairline in the gaps read as
    // stray colours); AppKit keeps its selected row.
    selectedGlass: macWindowMetrics.nativeGlassDock && modelData.category === "Versions" && modelData.version === appRoot.sidebarQuickVersion
    readonly property real padding: compact ? 12 : 16
    MouseArea {
        id: cardArea
        // While several are picked the gaps between the cards belong to them too.
        anchors.fill: parent; anchors.margins: basket.shown ? -Math.min(8, Math.max(0, (downloadCard.host.cellHeight - downloadCard.height) / 2)) : 0
        // A controller: Ⓧ downloads, as the button on the card does; ≡ begins picking several.
        Pad.hint: basket.shown ? (downloadCard.picked ? "Remove" : "Select") : "Open"
        Pad.secondaryHint: "Download"
        Pad.menuHint: basket.shown ? "Stop selecting" : "Select"
        Pad.onSecondary: if (!basket.shown) appRoot.downloadPressed(downloadCard.modelData, appRoot.isInstalled(downloadCard.modelData))
        Pad.onMenu: if (basket.shown) basket.close(); else if (basket.can(downloadCard.modelData)) basket.begin(downloadCard.modelData)
        cursorShape: Qt.PointingHandCursor
        // Selecting: a click picks the card. Held down, a card begins it (Photos).
        onClicked: if (basket.shown) basket.toggle(downloadCard.modelData); else appRoot.openProject(downloadCard.modelData)
        pressAndHoldInterval: 450
        // The finger that began it goes on over the next cards and takes them along (Photos).
        property bool sweeps: false
        preventStealing: sweeps
        onPressAndHold: function(mouse) {
            // Not accepted, a press held that long still is a click: slow ones picked nothing.
            if (basket.shown || !basket.can(downloadCard.modelData)) { mouse.accepted = false; return }
            sweeps = inputMode.touch
            basket.begin(downloadCard.modelData)
        }
        onPositionChanged: function(mouse) { if (sweeps) appRoot.sweepCards(downloadCard.host, mapToItem(downloadCard.host, mouse.x, mouse.y)) }
        onReleased: sweeps = false
        onCanceled: sweeps = false
    }
    // Answers the press at once, as a button does; not while a button on it is pressed.
    HoverHandler { id: cardHover }
    readonly property bool held: cardArea.pressed && !cardGet.pressed && !cardStarTap.pressed
    readonly property bool picked: basket.shown && basket.has(modelData)
    readonly property bool pickable: basket.shown && basket.can(modelData)
    // What cannot go along steps back while the others are picked.
    opacity: basket.shown && !pickable && !picked ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    scale: cards && !glassTuning.reducedMotion ? (held ? 0.965 : picked ? 0.98 : 1) : 1
    Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
    // Cards: the icon full height on the left, joined to the text side the
    // way dockover's music wallpaper joins the cover to the lyrics side
    // (shaders/cardseam.frag); white text (title 96 %, text 62 %).
    Item {
        id: cardFace
        visible: downloadCard.cards && !macWindowMetrics.nativeGlassDock
        anchors.fill: parent
        // No layer: the continuous corners are drawn by the face's shader, without
        // an outline (user, 2026-12-12); the text and button sit 18 px inside.
        // A layer per card was one more offscreen pass per card per frame.
        readonly property real edge: height
        // Text and button inset, and their sizes: Compact cards are smaller.
        readonly property bool small: host.compactCards
        readonly property real inset: small ? 14 : 18
        // The side's tint (SideTint): the icon's colour scaled to luma 0.058,
        // 55 % back toward grey, each channel at most 0.24; darker icons darker.
        readonly property color sideTint: {
            var a = downloadCard.meanTop, b = downloadCard.meanBottom
            var r = (a.r + b.r) / 2, g = (a.g + b.g) / 2, bl = (a.b + b.b) / 2
            var luma = 0.2126 * r + 0.7152 * g + 0.0722 * bl
            var dim = Math.max(0, Math.min(1, luma / 0.12)), k = 0.058 * dim / Math.max(0.02, luma)
            function tone(v) { return Math.max(0, Math.min(0.24, v * k * 0.45 + 0.058 * dim * 0.55)) }
            return Qt.rgba(tone(r), tone(g), tone(bl), 1)
        }
        // The icon's texture keeps its size while the sidebar slides (the page
        // narrows every frame): re-making ~16 mipmapped textures a frame held
        // the slide to ~50 fps. The shader samples it normalised, so a texture
        // a few px off the card's size for those 300 ms only scales it.
        property real iconEdge: cardFace.edge
        Binding on iconEdge { value: cardFace.edge; when: !appRoot.sidebarMorphRunning; restoreMode: Binding.RestoreNone }
        // Drawn once and kept: the icon itself goes again (Still.qml).
        readonly property string iconAddress: downloadCard.cards && downloadCard.host.picturesShown && !macWindowMetrics.nativeGlassDock && appRoot.downloadPicturesKept ? String(downloadCard.rowIconSource) : ""
        Still {
            id: cardIcon
            width: cardFace.iconEdge; height: cardFace.iconEdge
            mipmap: true
            subject: downloadCard.modelData.projectId || downloadCard.modelData.name || ""
            made: [cardFace.iconAddress, downloadCard.iconPixels, downloadCard.plated, downloadCard.plateTop, downloadCard.plateBottom, downloadCard.letters, downloadCard.modelData.badge, appRoot.darkMode].join("|")
            // Without its picture it is one plain plate.
            pixels: cardFace.iconAddress || downloadCard.letters ? Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio)) : Qt.size(16, 16)
            content: Item {
                readonly property bool ready: !cardFace.iconAddress || cardIconImage.status === Image.Ready || cardIconImage.hopeless
                Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: downloadCard.plateTop } GradientStop { position: 1; color: downloadCard.plateBottom } } }
                NetPicture {
                    id: cardIconImage
                    anchors.centerIn: parent
                    width: parent.width * (downloadCard.plated ? 0.86 : 1); height: width
                    address: cardFace.iconAddress
                    edge: downloadCard.iconPixels
                    fillMode: downloadCard.plated ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                    // A small icon (mostly pixel art) shown 2x or more: bilinear scaling
                    // smeared every pixel edge. Sharp-bilinear instead (cardIconSharp):
                    // nearest-neighbour by the whole factor k, then smooth for the rest
                    // (under 1 + 1/k), so the pixels stay square and even (user, 2026-12-11).
                    readonly property real basePx: downloadCard.plated ? Math.max(implicitWidth, implicitHeight) : Math.min(implicitWidth, implicitHeight)
                    readonly property int pixelK: status === Image.Ready && basePx > 0 ? Math.floor(width * appRoot.glassPixelRatio / basePx) : 0
                    readonly property bool blocky: pixelK >= 2
                    opacity: blocky ? 0 : 1
                }
                Item {
                    id: cardIconSharp
                    visible: cardIconImage.blocky
                    anchors.centerIn: parent
                    width: cardIconImage.basePx * cardIconImage.pixelK / appRoot.glassPixelRatio; height: width
                    scale: width > 0 ? cardIconImage.width / width : 1
                    layer.enabled: visible; layer.smooth: true
                    Image {
                        anchors.fill: parent
                        source: cardIconImage.blocky ? cardIconImage.source : ""
                        smooth: false; mipmap: false
                        fillMode: cardIconImage.fillMode
                    }
                }
                GlassText { visible: downloadCard.letters || cardIconImage.hopeless; anchors.centerIn: parent; text: appRoot.tr(downloadCard.modelData.badge); textFormat: Text.PlainText; color: appRoot.darkMode ? "#F5FFFFFF" : "#8C000000"; font.pixelSize: 14; font.bold: true }
            }
        }
        ShaderEffect {
            anchors.fill: parent
            property size cardSize: Qt.size(width, height)
            property real edge: cardFace.edge
            property color tint: cardFace.sideTint
            // Up to six pools (rgb, share); share 0 = none.
            readonly property var pal: downloadCard.pools
            property vector4d pal0: pal.length > 0 ? pal[0] : Qt.vector4d(0, 0, 0, 0)
            property vector4d pal1: pal.length > 1 ? pal[1] : Qt.vector4d(0, 0, 0, 0)
            property vector4d pal2: pal.length > 2 ? pal[2] : Qt.vector4d(0, 0, 0, 0)
            property vector4d pal3: pal.length > 3 ? pal[3] : Qt.vector4d(0, 0, 0, 0)
            property vector4d pal4: pal.length > 4 ? pal[4] : Qt.vector4d(0, 0, 0, 0)
            property vector4d pal5: pal.length > 5 ? pal[5] : Qt.vector4d(0, 0, 0, 0)
            property real palCount: pal.length
            property real texScale: appRoot.glassPixelRatio
            property real radius: downloadCard.radius
            property var iconTex: cardIcon.picture
            fragmentShader: "qrc:/pgshaders/cardseam.frag.qsb"
            // Kept as a picture while the card is near the window. It does not
            // change, yet its blur (25 samples a pixel) was worked out again every
            // frame: half the GPU time of a scroll on a Radeon 610M (2026-12-12).
            // Only at 100 %, 200 %…: at 125 or 150 % cards can lie between pixels and the
            // picture came out a little softer than drawing it; performance mode takes that.
            layer.enabled: downloadCard.host.close && (appRoot.performanceMode || Screen.devicePixelRatio % 1 === 0)
            layer.smooth: true; layer.format: appRoot.bufferFormat
        }
        Column {
            id: cardText
            // Past the brightest part of the edge glow; a 1 px dark relief (no
            // offscreen layer) so the white text holds over a light icon's glow.
            x: cardFace.edge + Math.round(cardFace.width * 0.07); y: cardFace.inset
            width: downloadCard.cards && !macWindowMetrics.nativeGlassDock ? Math.max(0, parent.width - x - cardFace.inset) : 0
            spacing: cardFace.small ? 4 : 6
            GlassText { id: cardTitle; width: parent.width; text: DownloadLogic.softBreaks(downloadCard.modelData.name); textFormat: Text.PlainText; color: "#F5FFFFFF"; style: Text.Raised; styleColor: "#8C000000"; font.pixelSize: appRoot.cardTitleSize(text, width, cardFace.small ? 15 : 18); font.bold: true; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 2; elide: Text.ElideRight }
            GlassText {
                visible: appRoot.downloadCardSummary
                width: parent.width
                text: appRoot.shownSummary(downloadCard.modelData.detail); textFormat: Text.PlainText
                color: "#9EFFFFFF"; style: Text.Raised; styleColor: "#8C000000"; font.pixelSize: cardFace.small ? 12 : 13; wrapMode: Text.WordWrap; elide: Text.ElideRight
                // Lines that fit above the button (and a 12 px gap).
                maximumLineCount: Math.max(1, Math.floor((cardFace.height - 2 * cardFace.inset - cardTitle.height - parent.spacing - cardGet.height - 12) / (cardFace.small ? 16 : 18)))
            }
        }
        // Installed in the target instance, left of the Download button: a thick
        // round-ended check, nothing around it (user, 2026-12-12). White like the
        // text; black where the card is light under it (faceLuma).
        Item {
            id: cardInstalled
            visible: downloadCard.installed
            height: cardGet.height; width: 2 * Math.round(height * 0.34)
            x: cardGet.x - width - 10; y: cardGet.y
            SymbolImage {
                anchors.centerIn: parent
                width: parent.width; height: width
                symbol: "checkmark.round"
                readonly property real under: downloadCard.faceLuma(cardInstalled.x + cardInstalled.width / 2, cardInstalled.y + cardInstalled.height / 2,
                                                                   cardFace.width, cardFace.height, cardFace.edge)
                tint: under > 0.55 ? "#E6000000" : "#F5FFFFFF"
            }
            HoverHandler { id: cardInstalledHover }
            Loader {
                id: installedHint; property bool used: false
                active: used
                Connections { target: cardInstalledHover; function onHoveredChanged() { installedHint.used = true } }
                sourceComponent: GlassHint { target: cardInstalled; text: appRoot.tr("Installed"); wanted: cardInstalledHover.hovered && cardInstalled.visible }
            }
        }
        // Top left, on the picture: keep for later. The same dark pill as
        // Download, so the title keeps the text column's full width.
        GlassPane {
            id: cardStar
            // Only where it is wanted: a favorite, or the card under the pointer.
            visible: downloadCard.modelData.category !== "Versions" && opacity > 0
            opacity: !basket.shown && (downloadCard.favorite || cardHover.hovered || inputMode.touch) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            x: cardFace.inset - 4; y: cardFace.inset - 4
            liquidGlass: false; border.width: 0; edgeGlow: false
            color: Qt.rgba(0, 0, 0, cardStarTap.pressed ? 0.46 : cardStarHover.hovered ? 0.38 : 0.3)
            width: cardFace.small ? 26 : 30; height: width; radius: width / 2
            SymbolImage { anchors.centerIn: parent; width: parent.width * 0.55; height: width; symbol: downloadCard.favorite ? "star.fill" : "star"; tint: downloadCard.favorite ? "#FFD60A" : "#C8FFFFFF" }
            HoverHandler { id: cardStarHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: cardStarTap; margin: inputMode.touch ? 9 : 0; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: appRoot.toggleFavorite(downloadCard.modelData) }
        }
        // Bottom-right corner, inset as the text is (18 pt from the right and
        // bottom; 14 on Compact cards).
        DownloadGet {
            id: cardGet
            entry: downloadCard.modelData; installed: downloadCard.installed
            x: parent.width - width - cardFace.inset; y: parent.height - height - cardFace.inset
            color: Qt.rgba(0, 0, 0, pressed ? 0.46 : hovered ? 0.38 : 0.3)
            labelColor: "#F5FFFFFF"; fontSize: cardFace.small ? 12 : 13
            width: cardFace.small ? 84 : 96; height: cardFace.small ? 26 : 30
            opacity: basket.shown ? 0 : 1; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }
        // Under the pointer a card is a little lighter, pressed a little darker.
        RoundedPanel {
            anchors.fill: parent; radius: downloadCard.radius
            color: downloadCard.held ? "#24000000" : "#0FFFFFFF"
            visible: opacity > 0
            opacity: downloadCard.held || (cardHover.hovered && !inputMode.touch) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
    }
    // Selecting: a mark on every card that can go along, and an outline on the picked ones.
    // Made while it is on only.
    Loader {
        anchors.fill: parent; z: 2
        property bool kept: false
        active: basket.shown || kept
        sourceComponent: Item {
            id: pickMark
            property bool shown: false
            Component.onCompleted: { parent.kept = true; shown = Qt.binding(function() { return downloadCard.pickable || downloadCard.picked }) }
            opacity: shown ? 1 : 0
            onOpacityChanged: if (opacity === 0 && !basket.shown) Qt.callLater(function() { if (pickMark.parent && !basket.shown) pickMark.parent.kept = false })
            Behavior on opacity { NumberAnimation { duration: 160 } }
            RoundedPanel {
                anchors.fill: parent; radius: downloadCard.radius
                color: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.14)
                rimWidth: appRoot.ultra ? 2.5 : 0; rimColor: appRoot.accent
                opacity: downloadCard.picked ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                // Beside the panel's own rim, which is as faint as its fill.
                ShaderEffect {
                    visible: !appRoot.ultra
                    parent: pickMark; anchors.fill: parent; opacity: downloadCard.picked ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    property real radius: downloadCard.radius
                    property vector2d surfaceSize: Qt.vector2d(width, height)
                    property real ringWidth: 2.5
                    property color ringColor: appRoot.accent
                    fragmentShader: "qrc:/pgshaders/continuousring.frag.qsb"
                }
            }
            Rectangle {
                // A card carries it in its corner; a row makes room for it in front (DownloadRow.qml), as a list in edit mode does.
                x: downloadCard.cards ? (downloadCard.host.compactCards ? 10 : 14) : downloadCard.padding + 2
                y: downloadCard.cards ? x : downloadCard.narrow ? downloadCard.padding + (downloadCard.height - 2 * downloadCard.padding - height) / 2 : (downloadCard.height - height) / 2
                width: 28; height: 28; radius: 14
                readonly property bool onPage: !downloadCard.cards && !downloadCard.picked
                color: downloadCard.picked ? appRoot.accent : onPage ? "transparent" : "#59000000"
                Behavior on color { ColorAnimation { duration: 120 } }
                border.width: 2; border.color: !onPage ? "white" : appRoot.darkMode ? "#8CFFFFFF" : "#59000000"
                SymbolImage {
                    anchors.centerIn: parent; width: 16; height: 16; symbol: "checkmark"; tint: "white"
                    scale: downloadCard.picked ? 1 : 0.3; opacity: downloadCard.picked ? 1 : 0
                    Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                }
            }
        }
    }
    // The list row's parts, built for rows only: every card made a hidden
    // set too (half of what a card cost as it scrolled in).
    Loader {
        anchors.fill: parent
        active: !downloadCard.cards
        sourceComponent: DownloadRow { }
    }
}
