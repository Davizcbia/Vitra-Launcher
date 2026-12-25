// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Free-form content inside a section, aligned with the row titles.
Item {
    id: settingsBlock
    readonly property bool isSettingsBlock: true
    property bool last: false
    default property alias content: blockContent.data
    width: parent ? parent.width : 0
    // Continues the row above: little top padding, the row's own bottom.
    height: blockContent.implicitHeight + 16
    Column { id: blockContent; x: 62; y: 2; width: parent.width - 62 - 16; spacing: 10 }
    Rectangle {
        visible: !settingsBlock.last && appRoot.settingsContentFollows(settingsBlock)
        anchors.left: parent.left; anchors.leftMargin: 62
        anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom
        height: 1; color: appRoot.darkMode ? "#2EFFFFFF" : "#26000000"
    }
}
