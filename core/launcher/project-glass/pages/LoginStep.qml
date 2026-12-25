// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Numbered instruction for the sign-in sheet.
Row {
    id: loginStep
    property string number: ""
    property string text: ""
    width: parent ? parent.width : 0; spacing: 10
    Rectangle {
        width: 22; height: 22; radius: 11
        color: appRoot.darkMode ? "#24FFFFFF" : "#14000000"
        GlassText { anchors.centerIn: parent; text: loginStep.number; color: appRoot.ink; font.pixelSize: 12; font.bold: true }
    }
    GlassText { width: loginStep.width - 32; anchors.verticalCenter: parent.verticalCenter; text: loginStep.text; wrapMode: Text.Wrap; color: appRoot.ink; font.pixelSize: 14 }
}
