// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

Button {
    id: groupButton
    // Windows: liquid glass instead of the flat fill (page-level actions).
    property bool glass: false
    property real cornerRadius: appRoot.customWindowChrome ? height / 2 : 14
    // Windows: the flat plate of the selector it sits beside.
    property bool plate: false
    // Blurred backdrop only, no Liquid Glass (navigation bar actions).
    property bool plainBlur: false
    // Optional symbol before the label (assets/symbols), in the label's colour or symbolTint.
    property string symbol: ""
    property color symbolTint: "transparent"
    implicitHeight: 34
    implicitWidth: Math.max(80,groupButtonLabel.implicitWidth+28)
    // Glass page actions grow under the pointer like the dock's Launch button.
    scale: !glass || glassTuning.reducedMotion ? 1 : down ? 1.06 : hovered ? 1.02 : 1
    Behavior on scale { enabled: groupButton.glass && !glassTuning.reducedMotion; SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.002 } }
    contentItem: GlassText {
        id: groupButtonLabel
        text: groupButton.text; font.pixelSize: 13; color: groupButton.background && groupButton.background.barTone === true ? appRoot.barInk : appRoot.customWindowChrome ? appRoot.buttonText : appRoot.ink
        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        // Room for the symbol (and its 6 px gap); implicitWidth includes the padding.
        // Without text the button is the symbol alone, centred.
        leftPadding: groupButton.symbol ? (groupButton.text ? 20 : 14) : 0
        SymbolImage {
            visible: !!groupButton.symbol
            width: 14; height: 14
            x: (groupButtonLabel.width - groupButtonLabel.leftPadding - groupButtonLabel.paintedWidth) / 2
            y: (groupButtonLabel.height - height) / 2
            symbol: groupButton.symbol
            tint: groupButton.symbolTint.a > 0 ? groupButton.symbolTint : groupButtonLabel.color
        }
    }
    background: GlassSurface {
        objectName: "accountGlassControl"
        property bool glassHovered: groupButton.hovered
        radius: groupButton.cornerRadius
        liquidGlass: !appRoot.customWindowChrome || groupButton.glass || groupButton.plainBlur
        forcePlainBlur: groupButton.plainBlur
        opacity: groupButton.enabled ? 1 : 0.45
        color: groupButton.plate ? appRoot.selectFill(groupButton.down, groupButton.hovered) : appRoot.customWindowChrome ? appRoot.buttonFill(groupButton.down, groupButton.hovered) : ((macWindowMetrics.nativeAccountGlass || (macWindowMetrics.nativeGlassDock && appRoot.activePage==="Instance")) ? "transparent" : appRoot.glass)
        ButtonRim { visible: appRoot.customWindowChrome && !groupButton.glass && !groupButton.plainBlur; radius: groupButton.cornerRadius }
    }
}
