// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// The layer's effect of a list that cannot reach the edge of what it stands on, because something is
// below or above it: it fades there, as far as there is more, instead of being cut through a row.
ShaderEffect {
    property Flickable view
    readonly property real reach: 22
    readonly property real itemHeight: height
    readonly property real above: view ? Math.max(0, Math.min(reach, view.contentY - view.originY + view.topMargin)) : 0
    readonly property real below: view ? Math.max(0, Math.min(reach, view.originY + view.contentHeight + view.bottomMargin - view.contentY - view.height)) : 0
    fragmentShader: "qrc:/pgshaders/edgefade.frag.qsb"
}
