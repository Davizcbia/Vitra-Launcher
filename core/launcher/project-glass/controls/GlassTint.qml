// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Material tint laid over liquid glass. The glass shader draws continuous
// (squircle) corners; a Rectangle's circular corners left glass pixels
// showing outside the tint at each corner, so the tint uses the same clip.
Item {
    id: glassTint
    property color color: appRoot.darkMode ? "#D91C1C20" : "#E0F6F6F8"
    property real radius: 0
    anchors.fill: parent
    layer.enabled: visible; layer.smooth: true
    layer.effect: ContinuousClip { radius: glassTint.radius }
    Rectangle { anchors.fill: parent; color: glassTint.color }
}
