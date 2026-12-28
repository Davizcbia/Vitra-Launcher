// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Sheet and dialog background (macOS: the system's glass).
GlassPane {
    radius: 36
    color: appRoot.customWindowChrome || macWindowMetrics.nativeAccountGlass ? "transparent" : appRoot.glassStrong
    border.width: 0
    solidInPopup: false
    liquidGlass: !appRoot.customWindowChrome
    FrostPanel { anchors.fill: parent; visible: appRoot.customWindowChrome; radius: parent.radius }
}
