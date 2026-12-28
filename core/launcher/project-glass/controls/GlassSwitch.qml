// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Switch from the Glass Lab (2026-12-09), timed frame by frame against
// the iOS switch recordings (dark and light): a press turns the thumb into
// a lens larger than the track in ~100 ms (overshooting), a tap crosses in
// ~250 ms without bounce while the lens stretches along the track, and the
// lens shrinks back from ~230 ms after the press; a held lens follows the
// pointer and rubber-bands past either end; the track recolours late.
// Click, drag and keys keep the stock Switch behaviour, including toggled().
// Its measures are the iPad's Settings (recording of 2026-12-26, 2 px = 1 pt): track 63 x 28, thumb 37 x 24,
// lens 59 x 38, and the shadow right under the lens.
Switch {
    id: glassSwitch
    readonly property bool calm: glassTuning.reducedMotion
    readonly property real trackWidth: 63
    readonly property real trackHeight: 28
    readonly property real unit: trackHeight / 50
    readonly property real inset: 2
    readonly property real thumbWidth: appRoot.customWindowChrome ? 37 : 40
    readonly property real thumbHeight: 24
    readonly property real travel: trackWidth - thumbWidth - 2 * inset
    // Pointer drag with a rubber band past either end (the stock Switch clamps).
    property bool dragging: false
    property real dragPosition: 0
    property real startPosition: 0
    function rubber(value) {
        var limit = .4
        if (value < 0) return -limit * (1 - 1 / (-value / limit + 1))
        if (value > 1) return 1 + limit * (1 - 1 / ((value - 1) / limit + 1))
        return value
    }
    readonly property real restPosition: checked ? 1 : 0
    property real thumbPosition: dragging ? dragPosition : restPosition
    // Frame by frame, share of the way across: .08 .19 .32 .44 .55 .. .87 (frame 12)
    // .93 (15) .975 (18) 1 (21): a short lag, then an exponential approach.
    // Tapped again while the lens is still up (iOS dark recording, rapid taps): the lens
    // swings end to end in ~120 ms, ease in and out, so each tap clearly lands on a side.
    property bool quickTap: false
    Behavior on thumbPosition {
        enabled: !glassSwitch.dragging && !glassSwitch.calm
        SequentialAnimation {
            PauseAnimation { duration: glassSwitch.quickTap ? 0 : 20 }
            NumberAnimation { duration: glassSwitch.quickTap ? 130 : 600; easing.type: glassSwitch.quickTap ? Easing.InOutSine : Easing.OutExpo }
        }
    }
    readonly property bool traveling: !dragging && Math.abs(thumbPosition - restPosition) > .02
    // Crossing on its own the lens stretches along the track (+14 % mid-way).
    readonly property real crossing: traveling ? 4 * Math.max(0, Math.min(1, thumbPosition)) * (1 - Math.max(0, Math.min(1, thumbPosition))) : 0
    readonly property bool visualOn: dragging ? dragPosition >= .5 : checked
    // The lens lasts at least ~230 ms from the press (a tap crosses meanwhile).
    Timer { id: switchLensHold; interval: 230 }
    // The lens and what it looks through: made in the background as the pointer comes
    // over the switch, at the latest by the press, and then kept.
    property bool lensMade: false
    onHoveredChanged: if (hovered && appRoot.liquidGlass) lensMade = true
    // Liquid Glass's own switch turns the glass on while its thumb is already clear.
    onGlassActiveChanged: if (glassActive) lensMade = true
    onPressedChanged: {
        if (pressed) {
            if (appRoot.liquidGlass) lensMade = true
            quickTap = grow > .3
            switchLensHold.restart()
            startPosition = checked ? 1 : 0
            dragPosition = startPosition
        } else dragging = false
    }
    PointHandler {
        id: switchPointer; target: null
        onPointChanged: {
            if (!glassSwitch.pressed || !active) return
            var dx = point.position.x - point.pressPosition.x
            if (!glassSwitch.dragging && Math.abs(dx) < Qt.styleHints.startDragDistance) return
            var p = glassSwitch.startPosition + dx / glassSwitch.travel
            glassSwitch.dragPosition = glassSwitch.calm ? Math.max(0, Math.min(1, p)) : glassSwitch.rubber(p)
            glassSwitch.dragging = true
        }
    }
    readonly property bool lensActive: !calm && (pressed || switchLensHold.running)
    // 0 = thumb, 1 = lens. In: overshooting; out (light recording, from the release):
    // .85 .6 .45 .3 .2 .1 .05, a little under the resting size, then back.
    property real grow: 0
    NumberAnimation { id: switchGrowIn; target: glassSwitch; property: "grow"; to: 1; duration: 230; easing.type: Easing.OutBack; easing.overshoot: 1.9 }
    // Out (iOS dark recording 2026-12-10, rapid taps): about linear, the full lens
    // back to the thumb in ~140 ms; a press on the way grows it again from there.
    SequentialAnimation {
        id: switchGrowOut
        NumberAnimation { target: glassSwitch; property: "grow"; to: -.05; duration: 150 }
        PauseAnimation { duration: 60 }
        NumberAnimation { target: glassSwitch; property: "grow"; to: 0; duration: 250; easing.type: Easing.InOutSine }
    }
    onLensActiveChanged: {
        switchGrowIn.stop(); switchGrowOut.stop()
        if (calm) grow = 0
        else if (lensActive) switchGrowIn.start()
        else switchGrowOut.start()
    }
    // How clear the thumb is (0 white .. 1 lens). Press: .7 .4 .2 .05 in four frames.
    // Back to white only once the lens has (nearly) shrunk back, in two frames (iOS
    // dark recording, rapid taps): tapped again and again it stays a clear lens that
    // only breathes, never flashing white between the taps.
    property real interactionAmount: 0
    readonly property bool lensWanted: pressed || lensActive
    NumberAnimation { id: switchAmountIn; target: glassSwitch; property: "interactionAmount"; to: 1; duration: 75; easing.type: Easing.OutSine }
    NumberAnimation { id: switchAmountOut; target: glassSwitch; property: "interactionAmount"; to: 0; duration: 35; easing.type: Easing.OutQuad }
    function settleAmount() {
        if (!lensWanted && grow < .1 && interactionAmount > 0 && !switchAmountOut.running) {
            switchAmountIn.stop(); switchAmountOut.start()
        }
    }
    onGrowChanged: settleAmount()
    onLensWantedChanged: {
        switchAmountIn.stop(); switchAmountOut.stop()
        if (calm) interactionAmount = lensWanted ? 1 : 0
        else if (lensWanted) switchAmountIn.start()
        else settleAmount()
    }
    readonly property bool glassActive: appRoot.liquidGlass && interactionAmount > 0.001
    indicator: Item {
        id: switchIndicator
        implicitWidth: glassSwitch.trackWidth; implicitHeight: glassSwitch.trackHeight
        x: glassSwitch.text ? (glassSwitch.mirrored ? glassSwitch.width - width - glassSwitch.rightPadding : glassSwitch.leftPadding)
                            : glassSwitch.leftPadding + (glassSwitch.availableWidth - width) / 2
        y: glassSwitch.topPadding + (glassSwitch.availableHeight - height) / 2
        opacity: glassSwitch.enabled ? 1 : 0.45
        Rectangle {
            id: switchTrack
            anchors.fill: parent; radius: height / 2
            // Accent (macOS) or green (iOS): Settings › Appearance. Off: the lab's
            // measured greys (light recording 195,195,199).
            color: glassSwitch.visualOn ? (appRoot.accentSwitches ? appRoot.accent : "#2ED158") : (appRoot.darkMode ? "#59595E" : "#C3C3C7")
            // Light recording, a tap: still fully on 100 ms in, half way at 170 ms.
            Behavior on color { enabled: !glassSwitch.calm; SequentialAnimation { PauseAnimation { duration: 60 } ColorAnimation { duration: 150 } } }
        }
        Loader {
            id: switchBackdrop
            x: -24; y: -20; width: parent.width + 48; height: parent.height + 40
            active: glassSwitch.lensMade
            asynchronous: !glassSwitch.pressed && !glassSwitch.glassActive
            sourceComponent: GlassThumbBackdrop {
                active: glassSwitch.glassActive
                Rectangle { x: 24; y: 20; width: switchTrack.width; height: switchTrack.height; radius: switchTrack.radius; color: switchTrack.color }
            }
        }
        GlassThumb {
            // The resting thumb's centre stays fixed while the lens grows; only a
            // drag may leave the track (rubber band), a settling thumb never does.
            readonly property real lensWidth: 59
            readonly property real lensHeight: 38
            readonly property real position: glassSwitch.dragging ? glassSwitch.thumbPosition : Math.max(0, Math.min(1, glassSwitch.thumbPosition))
            width: (glassSwitch.thumbWidth + (lensWidth - glassSwitch.thumbWidth) * glassSwitch.grow) * (1 + .14 * glassSwitch.crossing * Math.min(1, glassSwitch.grow))
            height: glassSwitch.thumbHeight + (lensHeight - glassSwitch.thumbHeight) * glassSwitch.grow
            x: glassSwitch.inset + glassSwitch.thumbWidth / 2 + position * glassSwitch.travel - width / 2
            y: (switchIndicator.height - height) / 2
            amount: glassSwitch.interactionAmount
            backdrop: switchBackdrop.item
            held: glassSwitch.pressed || glassSwitch.glassActive
            refractionDirection: -1
            gain: 3
            magnificationScale: 1 - .23 * glassSwitch.interactionAmount
            // Dark: an eighth darker from 2 pt under the lens on. Light: fainter and softer.
            shadowStyle: Qt.vector4d((appRoot.darkMode ? 18 : 20) * glassSwitch.unit, (appRoot.darkMode ? 0.5 : 5.5) * glassSwitch.unit,
                                     (appRoot.darkMode ? 13 : 12) * glassSwitch.unit, appRoot.darkMode ? .14 : .055)
            pointer: switchPointer.active ? mapFromItem(glassSwitch, switchPointer.point.position.x, switchPointer.point.position.y)
                                          : Qt.point(width / 2, height / 2)
        }
    }
}
