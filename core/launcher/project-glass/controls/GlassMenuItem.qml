// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

MenuItem {
    id: glassMenuItem
    implicitWidth: Math.max(200, menuItemLabel.implicitWidth + 64)
    implicitHeight: 24
    visible: !(subMenu && subMenu.rowHidden)
    height: visible ? implicitHeight : 0
    leftPadding: 25; rightPadding: 28
    readonly property bool lit: highlighted && enabled
    contentItem: GlassText {
        id: menuItemLabel
        text: glassMenuItem.text
        font.pixelSize: 13
        color: glassMenuItem.lit ? "white" : appRoot.ink
        opacity: glassMenuItem.enabled ? 1 : 0.35
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: SymbolImage {
        x: 6; anchors.verticalCenter: parent.verticalCenter
        width: 12; height: 12
        visible: glassMenuItem.checkable && glassMenuItem.checked
        symbol: visible ? "checkmark" : ""
        tint: glassMenuItem.lit ? "white" : appRoot.ink
    }
    arrow: SymbolImage {
        x: glassMenuItem.width - width - 11; anchors.verticalCenter: parent.verticalCenter
        width: 14; height: 14
        visible: !!glassMenuItem.subMenu
        symbol: visible ? "chevron.right" : ""
        tint: glassMenuItem.lit ? "white" : appRoot.ink
        opacity: glassMenuItem.enabled ? 1 : 0.35
    }
    background: Rectangle {
        radius: 8
        color: glassMenuItem.lit ? appRoot.accent : "transparent"
    }
}
