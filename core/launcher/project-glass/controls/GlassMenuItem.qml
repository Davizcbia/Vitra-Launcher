// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// A row of a context menu (GlassMenu.qml has where its measures come from).
MenuItem {
    id: glassMenuItem
    readonly property bool wide: inputMode.touch
    readonly property real lead: (menu && menu.ticks ? 29 : 16) - 5
    // As macOS's label colours: black or white, never the page's own ink.
    readonly property color ink: appRoot.darkMode ? "white" : "black"
    // The room before and behind its text; the menu is as wide as the widest row (GlassMenu.qml).
    readonly property real wanted: lead + Math.ceil(menuItemLabel.implicitWidth) + (subMenu ? 43 : 19)
    implicitWidth: wanted
    // What cannot be taken back (iPadOS shows it in red).
    property bool destructive: false
    implicitHeight: wide ? 38 : 24
    visible: !(subMenu && subMenu.rowHidden)
    height: visible ? implicitHeight : 0
    leftPadding: lead; rightPadding: subMenu ? 25 : 9; topPadding: 0; bottomPadding: 0
    readonly property bool lit: highlighted && enabled && !(menu && menu.dark)
    // On the accent colour, as macOS has it.
    readonly property color mark: lit ? appRoot.accentButtonText : ink
    readonly property real strength: lit ? 1 : enabled ? 0.847 : 0.247
    onTriggered: if (!subMenu && menu && menu.chosen !== undefined) menu.chosen = true
    contentItem: GlassText {
        id: menuItemLabel
        text: glassMenuItem.text
        font.pixelSize: glassMenuItem.wide ? 15 : 13
        color: glassMenuItem.destructive && !inputMode.mouse && !glassMenuItem.lit ? (appRoot.darkMode ? "#FF6961" : "#E0342B") : glassMenuItem.mark
        opacity: glassMenuItem.strength
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: SymbolImage {
        x: 7.5; anchors.verticalCenter: parent.verticalCenter
        width: 10; height: 10
        visible: glassMenuItem.checkable && glassMenuItem.checked
        symbol: visible ? "checkmark" : ""
        tint: glassMenuItem.mark; opacity: glassMenuItem.strength
    }
    arrow: SymbolImage {
        x: glassMenuItem.width - width - 8; anchors.verticalCenter: parent.verticalCenter
        width: 14; height: 14
        visible: !!glassMenuItem.subMenu
        symbol: visible ? "chevron.right" : ""
        tint: glassMenuItem.mark; opacity: glassMenuItem.strength
    }
    background: Rectangle {
        radius: 7
        color: glassMenuItem.lit ? appRoot.accent : "transparent"
    }
}
