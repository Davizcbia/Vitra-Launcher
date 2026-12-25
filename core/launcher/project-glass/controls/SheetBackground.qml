// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Sheet and dialog background: an opaque panel with a hairline rim, so nothing
// behind reads through the text (macOS: the system's glass).
GlassPane {
    radius: 24
    color: appRoot.customWindowChrome || macWindowMetrics.nativeAccountGlass ? "transparent" : appRoot.glassStrong
    border.width: 0
    solidInPopup: false
    liquidGlass: !appRoot.customWindowChrome
    RoundedPanel {
        anchors.fill: parent; visible: appRoot.customWindowChrome
        radius: parent.radius; color: appRoot.popupSurface
        rimWidth: 1; rimColor: appRoot.darkMode ? "#1FFFFFFF" : "#14000000"
    }
}
