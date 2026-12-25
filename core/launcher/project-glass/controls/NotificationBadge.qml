// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// iOS/macOS notification badge: a red capsule with the white count.
Rectangle {
    property int count: 1
    height: 18; width: Math.max(height, badgeCount.implicitWidth + 10); radius: height / 2
    color: "#FF3B30"
    GlassText { id: badgeCount; anchors.centerIn: parent; text: parent.count; color: "white"; font.pixelSize: 11; font.bold: true }
}
