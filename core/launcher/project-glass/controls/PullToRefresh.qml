// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A list pulled down past its beginning is loaded anew (iPadOS): the ring fills as it is pulled,
// and turns until the new list is there. Fingers only.
Item {
    id: refresher
    required property Flickable view
    property bool busy: false
    signal refresh()
    readonly property real reach: 84
    readonly property real past: Math.max(0, view.originY - view.topMargin - view.contentY)
    property bool armed: false      // far enough, and still held
    property bool turning: false    // asked for with this, not in another way
    parent: view
    visible: inputMode.touch && (past > 1 || turning)
    anchors.horizontalCenter: parent.horizontalCenter
    y: (turning ? 10 : Math.min(10, past - 46)); width: 34; height: 34; z: 5
    Behavior on y { enabled: refresher.turning && !glassTuning.reducedMotion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    onPastChanged: if (view.dragging) armed = past > reach
    Connections {
        target: refresher.view
        function onDraggingChanged() {
            if (refresher.view.dragging) { refresher.armed = false; return }
            if (refresher.armed && !refresher.busy) { refresher.turning = true; refresher.refresh(); patience.restart() }
            refresher.armed = false
        }
    }
    onBusyChanged: if (!busy) turning = false
    Timer { id: patience; interval: 900; onTriggered: if (!refresher.busy) refresher.turning = false }
    ProgressRing {
        anchors.centerIn: parent
        phase: refresher.turning ? "waiting" : "running"
        value: refresher.past / refresher.reach
        opacity: refresher.turning ? 1 : Math.min(1, refresher.past / refresher.reach)
        scale: refresher.armed ? 1.18 : 1
        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
    }
}
