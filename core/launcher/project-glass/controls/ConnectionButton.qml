// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

Button {
    id: connectionButton
    property bool primary:false
    // Every button of a sheet or page is this flat capsule; true: Liquid Glass.
    property bool glass:false
    // On a sheet its words are bold, as in iOS's questions; as high as a mouse needs it, not a finger.
    readonly property bool onSheet:appRoot.customWindowChrome && background && background.insidePopup===true
    implicitHeight:inputMode.touch && onSheet?40:34;implicitWidth:Math.max(80,implicitContentWidth+28)
    leftPadding:14;rightPadding:14
    contentItem:GlassText { text:parent.text;color:appRoot.customWindowChrome && parent.primary ? appRoot.accentButtonText : appRoot.customWindowChrome ? appRoot.buttonText : appRoot.ink;font.pixelSize:13;font.bold:connectionButton.onSheet || appRoot.boldText;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;opacity:parent.enabled?1:parent.primary?0.75:0.5 }
    background:GlassSurface {
        objectName:"accountGlassControl";radius:height/2
        prominent:appRoot.liquidGlass && parent.primary
        liquidGlass: connectionButton.glass // Liquid Glass (and its press response) on Windows too
        opacity: connectionButton.enabled ? 1 : 0.45
        property bool glassHovered:parent.hovered
        color: appRoot.customWindowChrome ? (connectionButton.primary ? appRoot.primaryFill(connectionButton.down, connectionButton.hovered) : appRoot.buttonFill(connectionButton.down, connectionButton.hovered)) : (parent.primary?Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,0.28):(macWindowMetrics.nativeAccountGlass?"transparent":appRoot.glassSoft))
        border.width: appRoot.customWindowChrome ? 0 : (parent.primary?1:0);border.color:appRoot.accent
        ButtonRim { visible: appRoot.customWindowChrome && !connectionButton.glass; primary: connectionButton.primary }
    }
}
