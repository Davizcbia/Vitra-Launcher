// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// How a background picture is fitted into the window.
Row {
    spacing: 10
    GlassText { anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr("Placement"); color: appRoot.ink; font.pixelSize: 14; width: parent.width - 170 }
    GlassSelect {
        width: 160; options: ["Fill", "Fit", "Stretch", "Center", "Tile"]
        selected: appRoot.backgroundPlacement
        onChosen: function(value) { appRoot.backgroundPlacement = value }
    }
}
