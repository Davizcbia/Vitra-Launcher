// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// The launcher's sheet: centred and dimmed. It comes and goes as iOS 27's do, measured frame by frame on a
// recording of 2026-12-27: opening, the whole of it settles from 1.18 of its size while it fades in and the
// page goes dark, all three on one spring (22 rad/s, no overshoot); closing, it fades where it is (24).
// Under a finger it also has a grabber, and can be pulled down and thrown away, from any place that is
// not a control.
Popup {
    id: glassSheet
    parent: appRoot.contentItem
    modal: true; focus: true; padding: 24
    popupType: appRoot.liquidGlass || appRoot.ultra ? Popup.Item : Popup.Window
    closePolicy: Popup.CloseOnEscape
    Overlay.modal: SheetDim { Behavior on opacity { NumberAnimation { duration: glassTuning.reducedMotion ? 0 : 320; easing.type: Easing.Bezier; easing.bezierCurve: [0.2, 0.36, 0.28, 1, 1, 1] } } }
    onOpened: macWindowMetrics.setAccountGlass(contentItem, true)
    onClosed: { macWindowMetrics.setAccountGlass(contentItem, false); leaving = false; pull = 0 }
    Timer { interval: 32; repeat: true; running: glassSheet.visible && macWindowMetrics.nativeGlassDock; onTriggered: macWindowMetrics.setAccountGlass(glassSheet.contentItem, true) }
    background: SheetBackground {}

    // On its way out: no longer there for what asks whether it is open (OnDemand.shown).
    property bool leaving: false
    readonly property bool still: glassTuning.reducedMotion || popupType === Popup.Window
    // How far below its place it is, and how large.
    property real pull: 0
    property real grown: 1
    // A keyboard on the screen: above that.
    readonly property real room: parent ? parent.height - appRoot.keyboardHeight : height
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: Math.round(Math.max(Math.min(12, (parent ? parent.height - height : 0) / 2), (room - height) / 2)) + pull
    scale: grown
    onAboutToShow: { leaving = false; pull = 0; grown = 1; if (still) opacity = 1 }
    onAboutToHide: leaving = true
    // How much of it is there, on its spring; turned round on its way, from where it is.
    property real there: 1
    property real rest: 0
    property real pace: 22
    property real clock: 1
    property bool moves: false
    readonly property int openMs: 340
    readonly property int closeMs: 260
    // (Sheets have a begin() of their own.)
    function glide(opens) { rest = opens ? (moves ? 1 - there : 1) : there; pace = opens ? 22 : 24; clock = 0; moves = true }
    onClockChanged: {
        if (!moves) return
        var t = pace * clock * (leaving ? closeMs : openMs) / 1000, left = rest * (1 + t) * Math.exp(-t)
        there = leaving ? left : 1 - left
        opacity = there
        // Closing, it keeps the size it has.
        if (!leaving) grown = 1 + 0.18 * left
    }
    function glided() { moves = false; there = leaving ? 0 : 1; if (!leaving) { grown = 1; opacity = 1 } }
    // Fading, it is one picture: its parts would show through each other.
    Binding { target: glassSheet.contentItem ? glassSheet.contentItem.parent : null; property: "layer.enabled"; value: glassSheet.moves }
    Binding { target: glassSheet.contentItem ? glassSheet.contentItem.parent : null; property: "layer.smooth"; value: true }
    Binding { target: glassSheet.contentItem ? glassSheet.contentItem.parent : null; property: "layer.sourceRect"; value: Qt.rect(-20, -20, glassSheet.width + 40, glassSheet.height + 40) }
    // (A popup does not ask a Transition whether it is enabled.)
    enter: still ? null : comeForward
    exit: still ? null : goBackIn
    readonly property Transition comeForward: Transition {
        SequentialAnimation {
            ScriptAction { script: glassSheet.glide(true) }
            NumberAnimation { target: glassSheet; property: "clock"; from: 0; to: 1; duration: glassSheet.openMs }
            ScriptAction { script: glassSheet.glided() }
        }
    }
    readonly property Transition goBackIn: Transition {
        SequentialAnimation {
            ScriptAction { script: glassSheet.glide(false) }
            ParallelAnimation {
                NumberAnimation { target: glassSheet; property: "clock"; from: 0; to: 1; duration: glassSheet.closeMs }
                // Thrown away with a finger it goes on down.
                NumberAnimation { target: glassSheet; property: "pull"; to: glassSheet.pull > 1 ? glassSheet.pull + 260 : 0; duration: glassSheet.pull > 1 ? glassSheet.closeMs : 0; easing.type: Easing.OutQuad }
            }
            ScriptAction { script: glassSheet.glided() }
        }
    }

    // An answer is given once: what leaves takes no more.
    MouseArea {
        parent: glassSheet.contentItem ? glassSheet.contentItem.parent : null
        anchors.fill: parent; z: 100
        visible: glassSheet.leaving; acceptedButtons: Qt.AllButtons
        Pad.skip: true
    }

    // ── A finger ──
    property bool pulls: true
    readonly property bool throwable: pulls && inputMode.touch && popupType !== Popup.Window && (closePolicy & Popup.CloseOnEscape) !== 0
    GlisseSpring { id: settle; stiffness: 340; damping: 32; onValueChanged: if (moving || !pullDrag.active) glassSheet.pull = value }
    DragHandler {
        id: pullDrag
        parent: glassSheet.contentItem ? glassSheet.contentItem.parent : null
        target: null
        enabled: glassSheet.throwable && glassSheet.opened && !glassSheet.leaving
        acceptedDevices: PointerDevice.TouchScreen
        xAxis.enabled: false
        // In the window: the sheet itself moves under the finger.
        property real from: 0
        property real speed: 0
        onActiveChanged: {
            if (active) { from = centroid.scenePressPosition.y; settle.moving = false; return }
            if (inputMode.rested()) speed = 0
            // Where a throw would come to rest decides, not where it was let go.
            if (glassSheet.pull + speed * 0.22 > Math.min(200, glassSheet.height * 0.45)) glassSheet.close()
            else { settle.value = glassSheet.pull; settle.velocity = speed; settle.set(0, glassTuning.reducedMotion) }
        }
        onCentroidChanged: {
            if (!active) return
            var way = centroid.scenePosition.y - from
            speed = centroid.velocity.y
            glassSheet.pull = way > 0 ? way : -30 * (1 - 1 / (-way / 60 + 1)) // Upwards it only gives a little.
        }
    }
    Loader {
        parent: glassSheet.contentItem ? glassSheet.contentItem.parent : null
        active: glassSheet.throwable; z: 10
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        y: 7
        sourceComponent: Rectangle { width: 36; height: 5; radius: 2.5; color: appRoot.ink; opacity: 0.32 }
    }
}
