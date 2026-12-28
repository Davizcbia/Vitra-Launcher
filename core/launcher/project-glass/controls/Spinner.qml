// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The spinner of macOS 27: eight capsules, 0.8 s a round in 24 steps that are not quite even, the newest at 56 %
// and the oldest at 6 %. 16 or 32 pt.
Item {
    id: spinner
    property real size: 32
    property color color: appRoot.darkMode ? "white" : "black"
    property bool running: true
    width: size; height: size
    property real time: 0
    readonly property var places: [0, 10, 20, 30, 43, 56, 68, 78, 88, 99, 112, 125, 136, 146, 156, 166, 176, 186, 196, 206, 216, 226, 236, 246]
    readonly property int tick: Math.floor(time / 0.8 * 24) % 24
    readonly property real head: places[tick] / 32
    FrameAnimation { running: spinner.running && spinner.visible && !glassTuning.reducedMotion; onTriggered: spinner.time = (spinner.time + Math.min(0.1, frameTime)) % 0.8 }
    Repeater {
        model: 8
        Item {
            id: spoke
            required property int index
            anchors.fill: parent; rotation: index * 45
            readonly property real age: ((spinner.head - index) % 8 + 8) % 8
            opacity: 0.56 * (1 - (1 - 8 / 70) * Math.min(age / 7, 8 - age))
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; antialiasing: true
                width: Math.max(1.25, spinner.size * 0.125); height: spinner.size * 0.297; radius: width / 2; color: spinner.color
            }
        }
    }
}
