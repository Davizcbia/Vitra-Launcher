// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// A small dark value box beside a track (100%, 255), typed into.
TextField {
    property string suffix: ""
    width: 64; height: 30
    leftPadding: 4; rightPadding: 4; topPadding: 0; bottomPadding: 0
    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
    color: "white"; font.pixelSize: 15; font.weight: Font.DemiBold; selectByMouse: true
    inputMethodHints: Qt.ImhDigitsOnly
    background: Rectangle { radius: 8; color: "#E6000000"; border.width: parent.activeFocus ? 1 : 0; border.color: appRoot.accent }
    onAccepted: focus = false
}
