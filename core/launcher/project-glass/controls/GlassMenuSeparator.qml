// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

MenuSeparator {
    height: visible ? implicitHeight : 0
    topPadding: 5; bottomPadding: 5; leftPadding: 25; rightPadding: 10
    contentItem: Rectangle {
        implicitHeight: 1
        color: appRoot.darkMode ? "#26FFFFFF" : "#1A000000"
    }
}
