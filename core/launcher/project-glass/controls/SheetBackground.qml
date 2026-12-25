// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Sheet and dialog background: frosted glass, so strong that nothing behind can be read
// through the text (macOS: the system's glass).
GlassPane {
    radius: 30
    color: appRoot.customWindowChrome || macWindowMetrics.nativeAccountGlass ? "transparent" : appRoot.glassStrong
    border.width: 0
    solidInPopup: false
    liquidGlass: !appRoot.customWindowChrome
    FrostPanel { anchors.fill: parent; visible: appRoot.customWindowChrome; radius: parent.radius }
}
