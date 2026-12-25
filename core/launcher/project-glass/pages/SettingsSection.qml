// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

GlassPane {
    default property alias rows: sectionRows.data
    width: parent ? parent.width : 0
    height: sectionRows.implicitHeight
    radius: 24
    subtle: true
    edgeGlow: false
    cardStyle: appRoot.panelGlassStyle
    Column { id: sectionRows; width: parent.width }
}
