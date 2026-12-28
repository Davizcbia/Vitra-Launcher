// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The progress bar of macOS 27.
// Apple's design kit: 10 pt high, 6 small; a track of 6 % black (8 % white in dark) with half a point of 7 % (4 %)
// round it; at nothing there is still a dot of 10 (8) pt. Without an end 60 % of it goes to and fro.
// Not glass, on the Mac neither. handoff/HANDOFF-progress.md
Item {
    id: progress
    property real value: 0
    property bool indeterminate: false
    property bool small: false
    readonly property real shown: Math.max(0, Math.min(1, value || 0))
    readonly property alias drawn: glide.shown
    readonly property Item fill: fill
    implicitWidth: 200; implicitHeight: 18
    Accessible.role: Accessible.ProgressBar
    Accessible.name: indeterminate ? "" : Math.floor(shown * 100 + 0.000001) + "%"
    ProgressGlide { id: glide; target: progress.shown; still: glassTuning.reducedMotion || !progress.visible }
    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: progress.small ? 6 : 10; radius: height / 2
        color: appRoot.darkMode ? "#14FFFFFF" : "#0F000000"
        // Half a point: a whole one at half its strength.
        border.width: 1; border.color: appRoot.darkMode ? "#05FFFFFF" : "#09000000"
        Rectangle {
            id: fill
            property real phase: 0
            readonly property real least: progress.small ? 8 : 10
            width: progress.indeterminate ? track.width * 0.6 : Math.min(track.width, Math.max(least, track.width * glide.shown))
            x: progress.indeterminate ? (track.width - width) * phase : 0
            height: parent.height; radius: height / 2
            color: appRoot.accent
            SequentialAnimation on phase {
                running: progress.indeterminate && progress.visible && !glassTuning.reducedMotion; loops: Animation.Infinite
                NumberAnimation { from: 0; to: 1; duration: 1000; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1; to: 0; duration: 1000; easing.type: Easing.InOutSine }
            }
        }
    }
}
