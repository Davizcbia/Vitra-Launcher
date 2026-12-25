// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Progress bar (Glisse's Progress): a thin track. While the end is unknown
// a part of it slides back and forth (macOS).
Item {
    id: glassProgress
    property real value: 0
    property bool indeterminate: false
    readonly property real shown: Math.max(0, Math.min(1, value || 0))
    implicitWidth: 200; implicitHeight: 18
    Accessible.role: Accessible.ProgressBar
    Accessible.name: indeterminate ? "" : Math.floor(shown * 100 + 0.000001) + "%"
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6; radius: 3
        color: appRoot.darkMode ? "#26FFFFFF" : "#1A000000"
        Rectangle {
            visible: !glassProgress.indeterminate && glassProgress.shown > 0
            width: Math.max(height, parent.width * glassProgress.shown); height: parent.height; radius: 3
            color: appRoot.accent
            Behavior on width { enabled: glassProgress.visible && !glassTuning.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            property real phase: 0
            visible: glassProgress.indeterminate
            width: Math.max(24, parent.width * 0.3); height: parent.height; radius: 3
            x: (parent.width - width) * phase
            color: appRoot.accent
            SequentialAnimation on phase {
                running: glassProgress.indeterminate && glassProgress.visible; loops: Animation.Infinite
                NumberAnimation { from: 0; to: 1; duration: 1200; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1; to: 0; duration: 1200; easing.type: Easing.InOutSine }
            }
        }
    }
}
