// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass

// Instance editor pane. Windows: the sidebar's frosted liquid glass with
// a soft drop shadow; the pane no longer clips (the shadow lies outside
// it), so scrolling contents clip themselves.
GlassSurface {
    id: editorPane
    objectName: "editorGlassControl"
    clip: !appRoot.customWindowChrome
    radius: 24
    frosted: true
    color: macWindowMetrics.nativeGlassDock ? "transparent" : appRoot.glassStrong
    RectangularShadow {
        visible: appRoot.customWindowChrome
        z: -1
        anchors.fill: parent; anchors.topMargin: 4
        radius: editorPane.radius
        blur: 24; spread: 0
        color: appRoot.darkMode ? "#66000000" : "#26000000"
    }
}
