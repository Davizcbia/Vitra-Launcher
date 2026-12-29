// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Shapes

// The Glass Lab's tab bar (2026-12-09), fitted frame by frame (60 fps) to the
// iOS tab bar recordings: six taps, a press-and-hold on another tab, holds, a
// long drag and drags past both ends.
//  - lens centre: critically damped spring (50 % after 75 ms, 90 % after 180 ms,
//    no overshoot). While pressed it heads for the finger, on release for the tab.
//  - lens size: pressed 1.21x the pill wide and 1.18x the bar high, released back
//    to the pill, dipping ~3 % under it after a release that changed the tab.
//  - a lens that flies without a finger (tap, keyboard) gets narrower and taller
//    on the way (down to 0.75x wide, 1.31x the bar high) and relaxes.
//  - dragged fast it stretches (+6 % wide, -10 % high); a held lens that lands
//    after a flight is squeezed once.
//  - pulled past an end (iPad tab bar recording 2026-12-10, 60 fps at 2x): the lens
//    stays on the end tab and the whole bar follows the finger like a rubber band,
//    up to ~30 pt, stretching ~7 % wide and thinning to ~0.92 high (`wall`, from how
//    far the finger is past the end tab's centre); let go, it springs back past its
//    rest by ~4 pt (omega 17, zeta 0.63).
//  - the bar: 4.5 % larger while pressed, small overshoot both ways (pressScale;
//    the owner applies it, the stretch and the shift to the whole bar).
//  - pill -> clear lens (lensAmount): critically damped; a lens flying without a
//    finger only clears to ~0.75.
// One material (lensMaterial) draws both states over the labels: the resting
// pill is the bar seen darker, the held lens the lab shader's tab lens; it shows
// the selected look of the labels (selectedLabelsItem) itself.
Item {
    id: nav
    property var tabs: ["Launch", "Download", "Settings"]
    property int currentIndex: 0
    property bool reducedMotion: false
    property color foreground: "white"
    // Label colour of the current tab (the theme accent).
    property color selectedForeground: foreground
    property color selectionColor: "#30FFFFFF"
    // Drawn over the labels, at the lens; it shows the selected labels itself.
    property Component lensMaterial
    property Item selectionParent: null
    // Height of the bar the tabs sit in (the reference pill is 0.871 of it).
    property real barHeight: height / 0.871
    // Notification badges by tab name, e.g. { "Settings": 1 } (iOS red count).
    property var badges: ({})
    // The Glass Lab bar: tabs end to end inside `margin` pt at both ends, the
    // resting pill `pillExtra` pt wider than a tab.
    property real margin: 0
    property real pillExtra: 0
    // One outline per tab (SVG path in a 24 pt box, stroked): icon above label,
    // placed as in the lab (icon centre 0.384, label baseline 0.782 of the height).
    property var icons: []
    readonly property bool iconLayout: icons.length === faces.length
    // The tabs as drawn: a tab that joins opens from nothing, one that leaves stays until it
    // has folded, and the lens glides or rides along instead of starting over.
    property var faces: []
    property string foldingTab: ""
    property real fold: 1          // how far that tab is open
    property bool refolding: false
    property var lastWidths: []
    NumberAnimation { id: folding; target: nav; property: "fold"; duration: 320; easing.type: Easing.OutCubic; onFinished: nav.folded() }
    function share(i) { return faces[i] === foldingTab ? fold : 1 }
    function folded() { faces = tabs; foldingTab = ""; fold = 1; refolding = false }
    function takeTabs() {
        var old = faces, more = tabs.length > old.length ? tabs : old, less = more === tabs ? old : tabs
        var extra = more.filter(function(name) { return less.indexOf(name) < 0 })
        if (extra.length === 0 && more.length === less.length && more.every(function(name, i) { return name === less[i] })) {
            // The tab that was folding away is wanted again.
            if (refolding) { folding.to = 1; folding.restart() }
            return
        }
        var plain = extra.length === 1 && more.filter(function(name) { return name !== extra[0] }).every(function(name, i) { return name === less[i] })
        if (!plain || reducedMotion || old.length === 0 || refolding && extra[0] !== foldingTab) { folding.stop(); refolding = false; folded(); return }
        refolding = true
        if (foldingTab !== extra[0]) { fold = more === tabs ? 0 : 1; foldingTab = extra[0] }
        faces = more
        folding.to = more === tabs ? 1 : 0; folding.restart()
    }
    onTabsChanged: takeTabs()
    // Where a place on the bar is after the tabs changed their widths.
    function carried(x, from, to) {
        var a = margin, b = margin
        for (var i = 0; i < from.length; ++i) {
            if (x <= a + from[i] || i === from.length - 1) return from[i] > 0 ? b + (x - a) * to[i] / from[i] : b
            a += from[i]; b += to[i]
        }
        return x
    }
    function reshape() {
        var from = lastWidths, to = tabWidths
        lastWidths = to
        // Deferred: settling moves the lens, whose width reads the tab widths being built.
        if (!refolding) { Qt.callLater(settle); return }
        if (from.length === to.length) lens.centerPosition = carried(lens.centerPosition, from, to)
        wake()
    }
    // Proportions; the defaults are the lab's iPhone bar. iPad's top tab bar (user's
    // recording 2026-12-09): pill 36 of 44 pt high (0.818), pressed lens 1.17x the pill
    // wide and 1.06x the bar high, a flying lens hardly taller (1.08x).
    property real pillRatio: 0.871
    property real heldRatio: 1.177
    property real tallRatio: 1.306
    property real heldWidthGrowth: 0.206
    // Text-only labels: size and weight (the selected tab keeps the same weight
    // unless selectedLabelWeight says otherwise, as on iPad).
    property real labelSize: 13
    property int labelWeight: Font.Normal
    property int selectedLabelWeight: Font.Bold
    // The weights above stand even with Settings › Bold text (which makes every
    // GlassText at least Bold): the user of this bar picks its own bold weight.
    property bool ownLabelWeight: false
    // Widest label as drawn, for sizing the tabs to their text.
    FontMetrics { id: labelMetrics; font.pixelSize: nav.labelSize; font.weight: Math.max(nav.labelWeight, nav.selectedLabelWeight) }
    readonly property real labelWidth: {
        var r = prismBridge.languageRevision, mf = labelMetrics.font, w = 0
        for (var i = 0; i < faces.length; ++i) w = Math.max(w, labelMetrics.advanceWidth(qsTranslate("ProjectGlass", faces[i])))
        return Math.ceil(w)
    }
    readonly property alias selectionItem: lens
    readonly property alias labelsItem: labels
    readonly property alias selectedLabelsItem: selectedLabels
    readonly property alias inputArea: pointer
    // Tabs sized to their text (iPad's top tab bar): tabPadding pt on each side of the
    // label; 0 keeps equal tabs filling the width. The pill follows the width of the
    // tab it is over, blending between neighbours on the way.
    property real tabPadding: 0
    readonly property var tabWidths: {
        var r = prismBridge.languageRevision, mf = labelMetrics.font, out = [], shares = 0
        for (var k = 0; k < faces.length; ++k) shares += share(k)
        for (var i = 0; i < faces.length; ++i)
            out.push(share(i) * (tabPadding > 0 ? Math.round(labelMetrics.tightBoundingRect(qsTranslate("ProjectGlass", faces[i])).width) + 2 * tabPadding
                                                : (width - 2 * margin) / shares))
        return out
    }
    readonly property real contentWidth: {
        var w = 2 * margin
        for (var i = 0; i < tabWidths.length; ++i) w += tabWidths[i]
        return w
    }
    function tabStart(i) { var x = margin; for (var k = 0; k < i; ++k) x += tabWidths[k]; return x }
    function tabCenter(i) { return tabStart(i) + tabWidths[i] / 2 }
    // The tab width at a lens centre: blended linearly between the centres either side.
    function widthAt(x) {
        var n = tabWidths.length
        if (n === 0) return 0
        if (x <= tabCenter(0)) return tabWidths[0]
        for (var i = 0; i < n - 1; ++i) {
            var a = tabCenter(i), b = tabCenter(i + 1)
            if (x <= b) return tabWidths[i] + (tabWidths[i + 1] - tabWidths[i]) * (x - a) / (b - a)
        }
        return tabWidths[n - 1]
    }
    readonly property real tabWidth: tabWidths.length ? (contentWidth - 2 * margin) / tabWidths.length : 0
    readonly property int count: faces.length
    readonly property bool pressingSelection: pointer.grabbedLens
    property int previewIndex: currentFace
    property bool draggingSelection: false
    signal activated(int index)
    implicitWidth: 310; implicitHeight: 44

    readonly property int currentFace: Math.max(0, faces.indexOf(tabs[currentIndex]))
    readonly property int slotIndex: pressingSelection ? previewIndex : currentFace
    // A tab that is folding away takes no more clicks.
    function choose(face) { var i = tabs.indexOf(faces[face]); if (i >= 0) activated(i) }
    // Functions, not bindings: change handlers run before dependent bindings refresh.
    function slotCenter() { return tabCenter(slotIndex) }
    function firstCenter() { return tabCenter(0) }
    function lastCenter() { return tabCenter(count - 1) }
    property real pointerX: 0
    property bool flying: false
    property real lensAmount: 0    // 0 dark pill .. 1 clear lens
    property real lensSpeed: 0
    // The tab under the lens reads 1.2x larger on screen (the pressed bar's own 1.038 included).
    readonly property real labelScale: 1 + 0.17 * Math.max(0, Math.min(1.1, lensAmount))
    // The bar lights up around the finger at once (two frames)...
    property real touch: pressingSelection && !reducedMotion ? 1 : 0
    Behavior on touch { NumberAnimation { duration: 45 } }
    // ...and flashes for three frames at touch-down.
    property real flash: 0
    NumberAnimation { id: navFlash; target: nav; property: "flash"; from: 1; to: 0; duration: 150; easing.type: Easing.InQuad }
    property real pressScale: 1
    property real pressScaleSpeed: 0
    property real size: 0          // 0 pill .. 1 held lens
    property real sizeSpeed: 0
    property real centerSpeed: 0
    property real squeeze: 0       // unpressed flight: narrower all the way to the landing
    property real tall: 0          // unpressed flight: taller, almost at once
    property real stretch: 0       // a held lens on the move: wide and flat
    property real wobble: 0        // a held lens is squeezed once as it lands
    property real wobbleSpeed: 0
    property real linger: 0        // seconds the lens stays out after a release that changed the tab
    property real flown: 0
    property bool fresh: true
    property real wall: 0          // -1 .. 1: how far the bar is pulled past its left / right end
    property real wallSpeed: 0
    // Finger travel past the end tab's centre (pt) for 63 % of the full pull.
    property real wallReach: 80
    readonly property real heldScale: 1.045

    function wallTarget() {
        if (!pressingSelection || reducedMotion) return 0
        var right = pointerX - lastCenter(), left = firstCenter() - pointerX
        if (right > 0) return 1 - Math.exp(-right / wallReach)
        if (left > 0) return -(1 - Math.exp(-left / wallReach))
        return 0
    }
    function centerTarget() {
        if (!pressingSelection) return slotCenter()
        // Past an end the lens stays on the end tab (the bar follows the finger instead).
        var lo = firstCenter(), hi = lastCenter(), reach = 3
        if (pointerX < lo) return lo - reach * (1 - Math.exp(-(lo - pointerX) / reach))
        if (pointerX > hi) return hi + reach * (1 - Math.exp(-(pointerX - hi) / reach))
        return pointerX
    }
    function settle() {
        navMotion.stop()
        lens.centerPosition = centerTarget(); centerSpeed = 0
        size = pressingSelection && !reducedMotion ? 1 : 0; sizeSpeed = 0
        lensAmount = size; lensSpeed = 0
        pressScale = pressingSelection && !reducedMotion ? nav.heldScale : 1; pressScaleSpeed = 0
        squeeze = 0; tall = 0; stretch = 0; wobble = 0; wobbleSpeed = 0; linger = 0
        wall = reducedMotion ? 0 : wallTarget(); wallSpeed = 0; flying = false
    }
    function wake() { if (reducedMotion) settle(); else if (!navMotion.running) { fresh = true; navMotion.start() } }
    function step(dt) {
        var target = centerTarget(), pressed = pressingSelection
        // Centre: critically damped; stiffer under a dragging finger so it keeps up,
        // a little slower flying to a held finger than on a tap.
        var w = draggingSelection ? 42 : pressed ? 19 : 22
        centerSpeed += (w * w * (target - lens.centerPosition) - 2 * w * centerSpeed) * dt
        lens.centerPosition += centerSpeed * dt
        var away = Math.abs(target - lens.centerPosition)
        var wasFlying = flying
        flying = away > 6 || Math.abs(centerSpeed) > 60
        if (flying) flown = Math.max(flown, away)
        else {
            // A held lens that lands after a flight is squeezed ~7 % narrower and ~11 %
            // taller about 130 ms later, and recovers over ~350 ms.
            if (wasFlying && pressed && !draggingSelection && flown > tabWidth * 0.5) wobbleSpeed += 18
            flown = 0
        }
        var ww = 9
        wobbleSpeed += (-ww * ww * wobble - 2 * 0.8 * ww * wobbleSpeed) * dt
        wobble += wobbleSpeed * dt
        // A release that commits another tab keeps the lens out for a moment,
        // then it dips ~3.5 % under the pill width before it settles.
        if (pressed) linger = 0
        else if (linger > 0) {
            linger = Math.max(0, linger - dt)
            if (linger <= 0) squeeze = Math.max(squeeze, 0.12)
        }
        var held = pressed || linger > 0
        // Size: no overshoot on press (critically damped, omega 28); quicker out.
        var ws = held ? 28 : 34, zs = held ? 1 : 0.8
        sizeSpeed += (ws * ws * ((pressed ? 1 : linger > 0 ? 0.93 : 0) - size) - 2 * zs * ws * sizeSpeed) * dt
        size += sizeSpeed * dt
        // Pill -> clear lens: critically damped, omega 27. A lens flying without a
        // finger is clearest mid-way and half clear as it lands.
        var clear = pressed ? 1 : linger > 0 ? 0.62 : flying ? 0.45 + 0.3 * Math.min(1, away / (0.5 * tabWidth)) : 0
        var wl = clear > lensAmount ? 27 : 34
        lensSpeed += (wl * wl * (clear - lensAmount) - 2 * wl * lensSpeed) * dt
        lensAmount += lensSpeed * dt
        // Bar: under-damped (zeta 0.65).
        var wb = 19
        pressScaleSpeed += (wb * wb * ((pressed ? nav.heldScale : 1) - pressScale) - 2 * 0.65 * wb * pressScaleSpeed) * dt
        pressScale += pressScaleSpeed * dt
        var free = flying && !pressed && linger <= 0 ? 1 : 0
        squeeze += (free - squeeze) * Math.min(1, dt / (free ? 0.13 : 0.08))
        tall += (free - tall) * Math.min(1, dt / 0.042)
        // Stretch: the lens's speed in units of 330 pt/s, followed within ~90 ms.
        var fast = pressed ? Math.min(4, Math.abs(centerSpeed) / 330) : 0
        stretch += (fast - stretch) * Math.min(1, dt / 0.09)
        // Rubber band: follows the finger critically damped; let go, it springs back
        // past its rest once (iPad: omega 17, zeta 0.63).
        var wwk = pressed ? 22 : 17, zw = pressed ? 1 : 0.63
        wallSpeed += (wwk * wwk * (wallTarget() - wall) - 2 * zw * wwk * wallSpeed) * dt
        wall += wallSpeed * dt
        if (!flying && !pressed && linger <= 0 && away < 0.2 && Math.abs(centerSpeed) < 2 && Math.abs(size) < 0.002 && Math.abs(sizeSpeed) < 0.02
                && Math.abs(lensAmount) < 0.002 && Math.abs(lensSpeed) < 0.02
                && squeeze < 0.002 && tall < 0.002 && stretch < 0.002 && Math.abs(wobble) < 0.002 && Math.abs(wobbleSpeed) < 0.02
                && Math.abs(wall) < 0.002 && Math.abs(wallSpeed) < 0.01 && Math.abs(pressScale - 1) < 0.0002 && Math.abs(pressScaleSpeed) < 0.002) settle()
    }
    FrameAnimation {
        id: navMotion
        onTriggered: {
            // The first frame after a start reports a stale frame time.
            var left = nav.fresh ? 0.008 : Math.min(frameTime, 0.05)
            nav.fresh = false
            while (left > 1e-6 && running) { var dt = Math.min(left, 0.004); nav.step(dt); left -= dt }
        }
    }
    onSlotIndexChanged: wake()
    onPressingSelectionChanged: { if (pressingSelection && !reducedMotion) navFlash.restart(); wake() }
    onPointerXChanged: if (pressingSelection) wake()
    onTabWidthsChanged: reshape()
    onReducedMotionChanged: settle()
    Component.onCompleted: { if (faces.length === 0) folded(); settle() }

    // The selection: the resting pill and the held / flying lens, one item.
    Item {
        id: lens
        objectName: "navigationSelection"
        parent: nav.selectionParent || nav
        visible: nav.visible
        readonly property point origin: {
            var geometry = 0
            for (var item = nav; item; item = item.parent) geometry += item.x + item.y + item.width + item.height
            return nav.mapToItem(parent, 0, 0)
        }
        property real centerPosition: 0
        readonly property real pillWidth: nav.widthAt(centerPosition) + nav.pillExtra
        // Reference: the pill is 0.871 of the bar high.
        readonly property real pillHeight: Math.min(nav.height, nav.pillRatio * nav.barHeight)
        readonly property real heldHeight: pillHeight + (nav.heldRatio * nav.barHeight - pillHeight) * Math.max(0, nav.size)
        // The reference sizes are on-screen sizes: the bar's own scale is divided out.
        // Moving under a finger it is wider and flatter.
        readonly property real stretchSquare: nav.stretch * nav.stretch
        readonly property real freeWidth: pillWidth * (1 + nav.heldWidthGrowth * nav.size) * (1 - 0.30 * nav.squeeze) * (1 + 0.11 * stretchSquare / (stretchSquare + 1)) * (1 - 0.07 * nav.wobble) / nav.pressScale
        readonly property real freeHeight: (heldHeight + (nav.tallRatio * nav.barHeight - heldHeight) * nav.tall) * (1 - 0.13 * stretchSquare / (stretchSquare + 0.37)) * (1 + 0.11 * nav.wobble) / nav.pressScale
        // Past the end tab's centre: up to 8 pt taller and slightly narrower, hanging over the end.
        readonly property real overLeft: Math.max(0, nav.firstCenter() - centerPosition)
        readonly property real overRight: Math.max(0, centerPosition - nav.lastCenter())
        readonly property real over: Math.min(1, Math.max(overLeft, overRight) / 8)
        width: freeWidth - 0.06 * freeWidth * over
        height: freeHeight + 8 * over
        x: origin.x + centerPosition - width / 2; y: origin.y + (nav.height - height) / 2
        // Without a material: a plain shade.
        Rectangle { anchors.fill: parent; radius: Math.min(width, height) / 2; color: nav.selectionColor; visible: !nav.lensMaterial }
    }
    // One tab's icon and label, plain or in the selected look (bold, accent; the
    // lens enlarges it about the tab's centre and the icon a little more).
    component TabFace: Item {
        id: face
        required property string name
        required property int tabIndex
        property bool selected: false
        property color color: nav.foreground
        readonly property bool hasIcon: nav.iconLayout
        readonly property real open: nav.share(tabIndex)
        opacity: Math.max(0, 1.5 * open - 0.5)
        Shape {
            id: tabIcon
            visible: face.hasIcon
            // 20 pt box (24 pt outlines at 20/24), stroke 1.65 pt as in the lab.
            width: 24; height: 24
            x: (face.width - width) / 2; y: face.height * 0.384 - height / 2
            scale: 20 / 24 * (face.selected ? 1 + 0.06 * Math.max(0, Math.min(1.1, nav.lensAmount)) : 1)
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: face.color; strokeWidth: 1.65 * 24 / 20; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                PathSvg { path: face.hasIcon ? nav.icons[face.tabIndex] : "" }
            }
        }
        GlassText {
            id: tabLabel
            x: Math.round((face.width - width) / 2)
            // Icon layout: baseline at 0.782 of the bar (lab); else centred.
            y: face.hasIcon ? face.height * 0.782 - baselineOffset : Math.round((face.height - height) / 2)
            // The selected copy is scaled with the lens: distance-field glyphs stay sharp.
            renderType: face.selected ? Text.QtRendering : Text.NativeRendering
            text: (prismBridge.languageRevision, qsTranslate("ProjectGlass", face.name))
            color: face.color
            font.pixelSize: face.hasIcon ? 10 : nav.labelSize
            font.weight: face.selected ? nav.selectedLabelWeight : face.hasIcon ? Font.DemiBold : nav.labelWeight
            keepWeight: nav.ownLabelWeight
        }
        Rectangle {
            readonly property int count: nav.badges[face.name] || 0
            visible: count > 0
            // On the icon's top right corner, or after the label.
            x: face.hasIcon ? face.width / 2 + 6 : tabLabel.x + tabLabel.width - 2
            y: face.hasIcon ? tabIcon.y + 2 - height / 2 : tabLabel.y - height / 2 + 1
            height: 16; width: Math.max(height, badgeText.implicitWidth + 8); radius: height / 2
            color: "#FF3B30"
            GlassText { id: badgeText; anchors.centerIn: parent; text: parent.count; color: "white"; font.pixelSize: 10; font.bold: true }
        }
    }
    // Above the plain selection, below the lens material.
    Row {
        id: labels
        parent: nav.selectionParent || nav
        x: lens.origin.x; y: lens.origin.y; z: 1
        leftPadding: nav.margin
        Repeater {
            model: nav.faces
            delegate: Item {
                id: tab
                required property string modelData
                required property int index
                width: nav.tabWidths[index] || 0; height: nav.height
                activeFocusOnTab: true
                Accessible.role: Accessible.Button; Accessible.name: modelData
                Keys.onReturnPressed: nav.choose(index)
                Keys.onSpacePressed: nav.choose(index)
                // With a lens material the lens draws the current tab's look itself.
                readonly property bool marked: !nav.lensMaterial && nav.currentFace === index
                TabFace {
                    anchors.fill: parent
                    name: tab.modelData; tabIndex: tab.index
                    selected: tab.marked
                    color: tab.marked ? nav.selectedForeground : nav.foreground
                }
            }
        }
    }
    // The selected look of every tab, for the lens material to show: a label
    // half under the lens is half selected.
    Row {
        id: selectedLabels
        visible: false
        width: nav.width; height: nav.height
        leftPadding: nav.margin
        Repeater {
            model: nav.faces
            delegate: Item {
                id: selectedTab
                required property string modelData
                required property int index
                width: nav.tabWidths[index] || 0; height: nav.height
                TabFace {
                    anchors.fill: parent
                    scale: nav.labelScale
                    name: selectedTab.modelData; tabIndex: selectedTab.index
                    selected: true
                    color: nav.selectedForeground
                }
            }
        }
    }
    Loader {
        parent: nav.selectionParent || nav
        x: lens.x; y: lens.y; z: 2
        width: lens.width; height: lens.height
        sourceComponent: nav.lensMaterial
    }
    MouseArea {
        id: pointer
        objectName: "navigationDragArea"
        anchors.fill: parent; hoverEnabled: true; preventStealing: true
        property bool grabbedLens: false
        property real startX: 0
        property real startWindowX: 0
        // The finger in the bar's own, unmoved frame: the bar slides and scales under a
        // held finger, so its local x would chase itself.
        function restX(mouse) { return startX + (mapToItem(null, mouse.x, mouse.y).x - startWindowX) / nav.pressScale }
        cursorShape: grabbedLens && pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        function tabAt(x) {
            for (var i = 0; i < nav.count - 1; ++i) if (x < nav.tabStart(i + 1)) return i
            return nav.count - 1
        }
        onPressed: function(mouse) {
            startX = mouse.x
            startWindowX = mapToItem(null, mouse.x, mouse.y).x
            nav.pointerX = mouse.x
            nav.previewIndex = tabAt(mouse.x)
            grabbedLens = true
        }
        onPositionChanged: function(mouse) {
            if (!pressed || !grabbedLens) return
            if (!nav.draggingSelection && Math.abs(restX(mouse) - startX) < Qt.styleHints.startDragDistance) return
            nav.draggingSelection = true
            nav.pointerX = restX(mouse)
            nav.previewIndex = tabAt(nav.pointerX)
        }
        onReleased: function(mouse) {
            // The tab under the finger commits, even if the lens has not caught up yet.
            var index = tabAt(nav.draggingSelection ? restX(mouse) : mouse.x)
            if (index !== nav.currentFace && !nav.reducedMotion) nav.linger = 0.17 * Math.max(0, Math.min(1, (nav.size - 0.4) / 0.4))
            nav.previewIndex = index
            nav.choose(index)
            nav.draggingSelection = false; grabbedLens = false
        }
        onCanceled: { nav.draggingSelection = false; grabbedLens = false }
        onEnabledChanged: if (!enabled) { nav.draggingSelection = false; grabbedLens = false }
    }
}
