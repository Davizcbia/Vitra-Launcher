// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// The download search field, after macOS Tahoe's Spotlight: with the
// pointer over it (and nothing typed), the field's right end draws back and
// its glass pulls out of it as a drop that stretches into a row of circles
// (one per mode) and comes apart; the icons come into focus as they part.
// Leaving, or typing, runs them back into the field, quickly and without
// bounce. Studied frame by frame from screen recordings of Spotlight:
// see LIQUID_GLASS_WINDOWS.md, "搜索条".
Item {
    id: spot
    property alias field: spotField
    property alias placeholderText: spotField.placeholderText
    property alias text: spotField.text
    signal textEdited()
    signal accepted()
    property var modes: []          // [{ name, symbol }]
    property string current: ""
    signal modeChosen(string name)
    readonly property bool morphs: appRoot.customWindowChrome
    readonly property bool calm: glassTuning.reducedMotion
    readonly property int count: modes.length
    readonly property real gap: 8
    // Circles as tall as the field (smaller only when it's short of room).
    readonly property real dia: Math.max(26, Math.min(height, (width - 140) / Math.max(1, count) - gap))
    readonly property real restBar: width - count * (dia + gap)
    readonly property bool canOpen: morphs && count > 0 && restBar >= 100 && spotField.text.length === 0
    property bool shown: false
    implicitHeight: appRoot.downloadControlHeight

    function open() {
        if (shown || !canOpen) return
        shown = true
        closeDelay.stop()
        barSpring.stiffness = 900; barSpring.damping = 60
        barSpring.set(1, calm)
        // The drop leaves a moment after the field starts to draw back.
        if (calm) { circleSpring.set(1, true); return }
        circleDelay.restart()
    }
    function close() {
        if (!shown) return
        shown = false
        circleDelay.stop()
        // Back in together, the field taking them as it reaches them.
        circleSpring.stiffness = 900; circleSpring.damping = 60
        barSpring.stiffness = 900; barSpring.damping = 60
        circleSpring.set(0, calm)
        barSpring.set(0, calm)
    }
    Timer {
        id: circleDelay
        interval: 16
        onTriggered: { circleSpring.stiffness = 95; circleSpring.damping = 14; circleSpring.set(1, false) }
    }
    Timer { id: closeDelay; interval: 220; onTriggered: spot.close() }
    onCanOpenChanged: if (!canOpen) close(); else if (spotHover.hovered) open()
    GlisseSpring { id: barSpring }
    GlisseSpring { id: circleSpring }
    HoverHandler {
        id: spotHover
        onHoveredChanged: {
            if (hovered) { closeDelay.stop(); spot.open() }
            else closeDelay.restart()
        }
    }

    // ── The shape, from the two springs ──
    readonly property real barT: barSpring.value
    readonly property real circleT: circleSpring.value
    readonly property bool active: morphs && (barSpring.moving || circleSpring.moving || barT > 0.002 || circleT > 0.002)
    readonly property real barEnd: width - (width - restBar) * barT
    // The field's end becomes the drop: it starts as one blob a third of the
    // way along the row (under the field until the field draws back past
    // it), and stretches into a chain, the farther circles faster.
    readonly property real startX: restBar + gap + dia / 2 + (count - 1) * (dia + gap) * 0.3
    function circleX(i) {
        var target = restBar + gap + dia / 2 + i * (dia + gap)
        return startX + (target - startX) * circleT
    }
    function clamp01(v) { return Math.max(0, Math.min(1, v)) }
    function smooth(a, b, v) { var t = clamp01((v - a) / (b - a)); return t * t * (3 - 2 * t) }
    readonly property real circleR: circleT <= 0.001 ? 0 : dia / 2 * (0.7 + 0.3 * clamp01(circleT * 1.6))
    // The drop lets go of the field early, the circles of each other late.
    readonly property real joinK: dia * 0.35 * (1 - smooth(0.7, 1.0, circleT))
    // ...and lets go of it again as they sink back into it: a smooth union
    // swells where shapes overlap, which left a bump on the field's edges
    // while the circles were still inside it at the end of closing.
    readonly property real barK: dia * 0.6 * (1 - smooth(0.2, 0.55, circleT)) * smooth(0.0, 0.25, circleT)
    readonly property real tailAlpha: 0.45 + 0.55 * smooth(0.3, 0.9, circleT)
    function circleRect(i) {
        return i < count && circleR > 0 ? Qt.vector4d(circleX(i) - circleR, height / 2 - circleR, 2 * circleR, 2 * circleR)
                                        : Qt.vector4d(0, 0, 0, 0)
    }
    function circleVec(i) {
        return i < count ? Qt.vector4d(circleX(i), height / 2, circleR, 0) : Qt.vector4d(0, 0, 0, 0)
    }

    // One piece of the field's glass, the size of the whole field, cut to the shape.
    GlassPane {
        anchors.fill: parent
        objectName: "editorGlassControl"
        property string materialRole: "button"
        color: macWindowMetrics.nativeGlassDock ? "transparent" : (appRoot.darkMode ? "#0CFFFFFF" : "#35FFFFFF")
        border.width: macWindowMetrics.nativeGlassDock ? 0 : 1
        edgeGlow: !macWindowMetrics.nativeGlassDock
        radius: appRoot.downloadControlRadius
        subtle: true
        // Liquid Glass draws the chain itself, lit along its own edge; the
        // field alone is a capsule the size of the glass, as before.
        readonly property bool chained: liquidActive && glassTuning.materialVisible && spot.morphs
        readonly property bool circlesOut: spot.active && spot.circleR > 0
        chainCount: !chained ? 0 : circlesOut ? 1 + Math.min(5, spot.count) : 1
        chainFirstJoin: spot.barK
        chainJoin: spot.joinK
        chainOne: Qt.vector4d(0, 0, Math.max(spot.height, spot.barEnd), spot.height)
        chainTwo: spot.circleRect(0); chainThree: spot.circleRect(1); chainFour: spot.circleRect(2)
        chainFive: spot.circleRect(3); chainSix: spot.circleRect(4)
        // Without Liquid Glass: the plain glass cut to the shape.
        layer.enabled: spot.active && !chained
        layer.smooth: true
        layer.effect: ShaderEffect {
            readonly property size itemSize: Qt.size(width, height)
            readonly property vector4d bar: Qt.vector4d(0, 0, Math.max(spot.height, spot.barEnd), spot.height)
            readonly property vector4d c0: spot.circleVec(0)
            readonly property vector4d c1: spot.circleVec(1)
            readonly property vector4d c2: spot.circleVec(2)
            readonly property vector4d c3: spot.circleVec(3)
            readonly property vector4d c4: spot.circleVec(4)
            readonly property real k: spot.joinK
            readonly property real kBar: spot.barK
            readonly property real tailAlpha: spot.tailAlpha
            readonly property real rimA: appRoot.darkMode ? 0.2 : 0.45
            readonly property vector4d rim: Qt.vector4d(rimA, rimA, rimA, rimA)
            fragmentShader: "qrc:/pgshaders/liquidunion.frag.qsb"
        }
    }
    SearchField {
        id: spotField
        width: Math.max(spot.height, spot.barEnd)
        height: spot.height
        clip: true
        background: Item { }
        Keys.onEscapePressed: focus = false
        onTextEdited: spot.textEdited()
        onAccepted: spot.accepted()
    }
    Repeater {
        model: spot.morphs ? spot.modes : []
        delegate: Item {
            id: modeButton
            required property var modelData
            required property int index
            readonly property bool isCurrent: spot.current === modelData.name
            // In focus as they part.
            readonly property real focusT: spot.clamp01((spot.circleT - 0.45) / 0.45)
            visible: spot.active && spot.circleR > 0
            width: spot.dia; height: spot.dia
            x: spot.circleX(index) - width / 2
            y: (spot.height - height) / 2
            opacity: focusT
            scale: 0.7 + 0.3 * spot.clamp01(spot.circleT)
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: modeButton.isCurrent ? Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, modeTap.pressed ? 0.34 : 0.22)
                     : modeTap.pressed ? (appRoot.darkMode ? "#26FFFFFF" : "#1A000000")
                     : modeHover.hovered ? (appRoot.darkMode ? "#14FFFFFF" : "#0D000000") : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }
            Item {
                anchors.fill: parent
                layer.enabled: modeButton.focusT < 0.98
                layer.effect: MenuMorphEffect { masked: 0; blur: 5 * (1 - modeButton.focusT) }
                SymbolImage {
                    anchors.centerIn: parent
                    // The traced stand-ins sit in a 28 pt box (glyph about 2/3 of it).
                    width: Math.round(spot.dia * (Qt.platform.os === "osx" ? 0.46 : 0.6)); height: width
                    sourceSize.width: width * 2; sourceSize.height: height * 2
                    symbol: modeButton.modelData.symbol
                    tint: modeButton.isCurrent ? appRoot.accentLabel : appRoot.ink
                }
            }
            HoverHandler { id: modeHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: modeTap; enabled: spot.shown; onTapped: spot.modeChosen(modeButton.modelData.name) }
            Accessible.role: Accessible.Button
            Accessible.name: appRoot.tr(modelData.name)
            GlassHint { target: modeButton; text: appRoot.tr(modeButton.modelData.name); wanted: modeHover.hovered && spot.shown && modeButton.focusT > 0.9 }
        }
    }
}
