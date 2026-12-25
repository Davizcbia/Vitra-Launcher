// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Slider from the Glass Lab (2026-12-09): thin track with an accent fill and
// a white capsule (46 x 30 at rest, 1.55:1 as in the iOS reference) that
// grows ~1.56x into the control lens while pressed, stretches and flattens
// while it changes speed, and pulls the track (rubber band) when dragged
// past an end. thumbScale shrinks it for compact toolbars.
Slider {
    id: glassSlider
    readonly property bool calm: glassTuning.reducedMotion
    // Windows: a smaller pill, close to the macOS 26 slider knob.
    property real thumbScale: appRoot.customWindowChrome ? 0.8 : 1
    // Marks under the track (the lab's detent dots); snapToTick() pulls a
    // value within 2.5% of the range onto the nearest mark.
    property var tickValues: []
    function snapToTick(v) {
        var reach = Math.abs(to - from) * 0.025
        for (var i = 0; i < tickValues.length; i++) if (Math.abs(v - tickValues[i]) <= reach) return tickValues[i]
        return v
    }
    readonly property real thumbWidth: 46 * thumbScale
    readonly property real thumbHeight: 30 * thumbScale
    readonly property real trackHeight: 7 * thumbScale
    PointHandler { id: sliderPointer; target: null }
    // Pulling past either end drags the track a few points (rubber band, at
    // most 9 pt) and it springs back on release, as in the iOS reference.
    readonly property real overdrag: {
        if (!pressed || !sliderPointer.active || calm) return 0
        var px = sliderPointer.point.position.x
        var lo = leftPadding + thumbWidth / 2, hi = width - rightPadding - thumbWidth / 2
        return px < lo ? px - lo : px > hi ? px - hi : 0
    }
    property real stretch: (overdrag < 0 ? -1 : 1) * 9 * thumbScale * (1 - 1 / (Math.abs(overdrag) / (50 * thumbScale) + 1))
    Behavior on stretch { enabled: !glassSlider.pressed && !glassSlider.calm; NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
    // At full over-drag the far end of the track moves ~3.5 % of its length,
    // the near end a third of that, and the track thins; the lens is pushed
    // narrower and taller.
    readonly property real strain: Math.abs(stretch) / (9 * thumbScale)
    readonly property real lowShift: stretch < 0 ? stretch : .37 * stretch
    readonly property real highShift: stretch < 0 ? .37 * stretch : stretch
    // 0 = resting thumb, 1 = lens. Height 70 -> 117 in 7 frames, 112 by frame 15;
    // release eases back over ~19 frames, dipping ~5 % under the resting size.
    property real grow: 0
    NumberAnimation { id: sliderGrowIn; target: glassSlider; property: "grow"; to: 1; duration: 230; easing.type: Easing.OutBack; easing.overshoot: 1.9 }
    SequentialAnimation {
        id: sliderGrowOut
        NumberAnimation { target: glassSlider; property: "grow"; to: -.05; duration: 270; easing.type: Easing.OutSine }
        PauseAnimation { duration: 130 }
        NumberAnimation { target: glassSlider; property: "grow"; to: 0; duration: 50 }
    }
    // How clear the thumb is. Press: .90 .56 .31 .13 .02 (white share); release:
    // a straight ramp over ten frames, a jump, then full white at frame 25.
    property real interactionAmount: 0
    SequentialAnimation {
        id: sliderAmountIn
        PauseAnimation { duration: 12 }
        NumberAnimation { target: glassSlider; property: "interactionAmount"; to: 1; duration: 83; easing.type: Easing.OutQuad }
    }
    SequentialAnimation {
        id: sliderAmountOut
        PauseAnimation { duration: 13 }
        NumberAnimation { target: glassSlider; property: "interactionAmount"; to: .25; duration: 150 }
        NumberAnimation { target: glassSlider; property: "interactionAmount"; to: .08; duration: 16 }
        NumberAnimation { target: glassSlider; property: "interactionAmount"; to: 0; duration: 230 }
    }
    // The lens and what it looks through: made in the background as the pointer comes
    // over the slider, at the latest by the press, and then kept.
    property bool lensMade: false
    onHoveredChanged: if (hovered && appRoot.liquidGlass) lensMade = true
    onPressedChanged: {
        if (pressed && appRoot.liquidGlass) lensMade = true
        sliderGrowIn.stop(); sliderGrowOut.stop(); sliderAmountIn.stop(); sliderAmountOut.stop()
        if (calm) { grow = 0; interactionAmount = pressed ? 1 : 0 }
        else if (pressed) { sliderGrowIn.start(); sliderAmountIn.start() }
        else { sliderGrowOut.start(); sliderAmountOut.start() }
    }
    // While the lens changes speed it stretches along the track and flattens
    // (up to +6 % wide, -7 % high), then relaxes at a steady speed.
    property real motion: 0
    property real lastCentre: 0
    property real steadySpeed: 0
    FrameAnimation {
        running: glassSlider.pressed && !glassSlider.calm
        onRunningChanged: { glassSlider.lastCentre = glassSlider.visualPosition; glassSlider.steadySpeed = 0; if (!running) glassSlider.motion = 0 }
        onTriggered: {
            var dt = Math.max(frameTime, .004)
            var speed = (glassSlider.visualPosition - glassSlider.lastCentre) * (glassSlider.availableWidth - glassSlider.thumbWidth) / dt
            glassSlider.lastCentre = glassSlider.visualPosition
            glassSlider.steadySpeed += (speed - glassSlider.steadySpeed) * Math.min(1, dt / .25)
            var target = Math.min(1, Math.abs(speed - glassSlider.steadySpeed) / 200)
            glassSlider.motion += (target - glassSlider.motion) * Math.min(1, dt / .06)
        }
    }
    Behavior on motion { enabled: !glassSlider.pressed && !glassSlider.calm; NumberAnimation { duration: 120 } }
    readonly property bool glassActive: appRoot.liquidGlass && interactionAmount > 0.001
    background: Item {
        id: sliderBackground
        x: glassSlider.leftPadding
        y: glassSlider.topPadding + (glassSlider.availableHeight - height) / 2
        implicitWidth: 200; implicitHeight: glassSlider.trackHeight
        width: glassSlider.availableWidth; height: glassSlider.trackHeight
        opacity: glassSlider.enabled ? 1 : 0.45
        // The track ends at the thumb centres, as in the lab; a stretched track thins.
        Rectangle {
            id: sliderTrack
            x: glassSlider.thumbWidth / 2 + glassSlider.lowShift
            width: Math.max(0, parent.width - glassSlider.thumbWidth + glassSlider.highShift - glassSlider.lowShift)
            height: glassSlider.trackHeight * (1 - .4 * glassSlider.strain); y: (parent.height - height) / 2; radius: height / 2
            color: appRoot.darkMode ? Qt.rgba(120 / 255, 120 / 255, 128 / 255, 0.24) : "#DADADA"
            Rectangle { width: parent.width * glassSlider.visualPosition; height: parent.height; radius: height / 2; color: appRoot.accent }
        }
        Repeater {
            model: glassSlider.tickValues
            delegate: Rectangle {
                required property var modelData
                readonly property real position: (modelData - glassSlider.from) / Math.max(1e-9, glassSlider.to - glassSlider.from)
                // Lab: 3 pt dots, ~13 % of the label colour, centred 9 pt below the axis.
                x: sliderTrack.x + 3 + position * (sliderTrack.width - 6) - width / 2
                y: sliderBackground.height / 2 + 9 * glassSlider.thumbScale - height / 2
                width: 3; height: 3; radius: 1.5
                color: appRoot.ink; opacity: .13
            }
        }
        Loader {
            id: sliderBackdrop
            x: -24; y: -32; width: parent.width + 48; height: parent.height + 64
            active: glassSlider.lensMade
            asynchronous: !glassSlider.pressed
            sourceComponent: GlassThumbBackdrop {
                active: glassSlider.glassActive
                Rectangle {
                    x: 24 + sliderTrack.x; y: 32 + sliderTrack.y; width: sliderTrack.width; height: sliderTrack.height; radius: sliderTrack.radius; color: sliderTrack.color
                    Rectangle { width: parent.width * glassSlider.visualPosition; height: parent.height; radius: height / 2; color: appRoot.accent }
                }
            }
        }
        // The visible thumb. The over-drag offset is part of x: the glass tracks
        // geometry, not transforms.
        GlassThumb {
            z: 2
            readonly property real grownScale: 1 + .56 * glassSlider.grow
            width: glassSlider.thumbWidth * grownScale * (1 - .13 * glassSlider.strain) * (1 + .06 * glassSlider.motion)
            height: glassSlider.thumbHeight * grownScale * (1 + .15 * Math.pow(glassSlider.strain, 3)) * (1 - .07 * glassSlider.motion)
            x: glassSlider.thumbWidth / 2 + glassSlider.visualPosition * (sliderBackground.width - glassSlider.thumbWidth) - width / 2 + glassSlider.stretch * 1.6
            y: (sliderBackground.height - height) / 2
            amount: glassSlider.interactionAmount
            backdrop: sliderBackdrop.item
            held: glassSlider.pressed
            gain: 1.8
            // Lab, dark: 13.5 pt lower, spread 1.9, blur 5, 19 %; light: fainter and softer.
            shadowStyle: Qt.vector4d(13.5 * glassSlider.thumbScale, (appRoot.darkMode ? 1.9 : 4.2) * glassSlider.thumbScale,
                                     (appRoot.darkMode ? 5 : 8.5) * glassSlider.thumbScale, appRoot.darkMode ? .19 : .05)
            pointer: sliderPointer.active ? mapFromItem(glassSlider, sliderPointer.point.position.x, sliderPointer.point.position.y)
                                          : Qt.point(width / 2, height / 2)
        }
    }
    // A fixed-size handle keeps Slider's pointer-to-value mapping exact (the
    // grown lens as the handle moved 12 % further than the finger); the
    // visible thumb is drawn with the track above.
    handle: Item {
        x: glassSlider.leftPadding + glassSlider.visualPosition * (glassSlider.availableWidth - width)
        y: glassSlider.topPadding + (glassSlider.availableHeight - height) / 2
        implicitWidth: glassSlider.thumbWidth; implicitHeight: glassSlider.thumbHeight
    }
}
