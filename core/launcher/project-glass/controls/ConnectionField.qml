// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

TextField {
    id: connectionField
    implicitHeight:36
    font.pixelSize:13; color:appRoot.ink
    leftPadding:12;rightPadding:12
    selectByMouse:true
    onAccepted:focus=false
    Keys.onEscapePressed:focus=false
    background:GlassSurface {
        objectName:"accountGlassControl";radius:10
        liquidGlass: !appRoot.customWindowChrome
        color: appRoot.customWindowChrome ? appRoot.fieldFill : (macWindowMetrics.nativeAccountGlass ? "transparent" : (appRoot.darkMode?"#24FFFFFF":"#60FFFFFF"))
        border.width: macWindowMetrics.nativeAccountGlass ? 0 : 1
        border.color: appRoot.customWindowChrome ? (connectionField.activeFocus ? appRoot.accent : (appRoot.darkMode ? "#0AFFFFFF" : "#1A000000")) : appRoot.outline
    }
}
