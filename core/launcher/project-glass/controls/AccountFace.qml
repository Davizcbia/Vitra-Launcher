// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The round picture on the account button, and in the drop its menu comes out as.
Rectangle {
    width: 30; height: 30; radius: 15
    color: appRoot.darkMode ? "#476B8CA7" : "#7D93A8"
    Image { anchors.centerIn: parent; width: 24; height: 24; source: macWindowMetrics.defaultAccountAvatar; fillMode: Image.PreserveAspectFit; visible: !face.visible }
    PlayerFace { id: face }
}
