// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// From where the rows' text begins to 16 before the edge.
MenuSeparator {
    // The menu says it: a separator does not know its menu.
    property bool ticks: false
    height: visible ? implicitHeight : 0
    topPadding: 5; bottomPadding: 5; leftPadding: (ticks ? 29 : 16) - 5; rightPadding: 11
    contentItem: Rectangle {
        implicitHeight: 1
        color: appRoot.darkMode ? "white" : "black"
        opacity: appRoot.darkMode ? 0.143 : 0.105
    }
}
