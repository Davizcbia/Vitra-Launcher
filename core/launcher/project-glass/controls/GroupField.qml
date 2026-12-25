// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

TextField {
    id: groupField
    implicitHeight: 34
    color: appRoot.ink
    background: GlassSurface {
        objectName: "accountGlassControl"
        radius: 10
        liquidGlass: !appRoot.customWindowChrome
        color: appRoot.customWindowChrome ? appRoot.fieldFill : ((macWindowMetrics.nativeAccountGlass || (macWindowMetrics.nativeGlassDock && appRoot.activePage==="Instance")) ? "transparent" : appRoot.glass)
        border.width: appRoot.customWindowChrome ? 1 : 0
        border.color: groupField.activeFocus ? appRoot.accent : (appRoot.darkMode ? "#0AFFFFFF" : "#1A000000")
    }
}
