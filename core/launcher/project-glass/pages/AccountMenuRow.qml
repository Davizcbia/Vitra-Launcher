// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// macOS menu item: leading symbol, left-aligned title; the hovered item
// gets an accent highlight with white text and symbol.
Item {
    id: menuRow
    property string symbol: ""
    property string title: ""
    signal activated()
    width: parent ? parent.width : 0; height: 34
    Accessible.role: Accessible.MenuItem; Accessible.name: title
    Rectangle {
        anchors.fill: parent; radius: 8
        color: menuRowHover.hovered ? appRoot.accent : "transparent"
    }
    SymbolImage { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; symbol: menuRow.symbol; tint: menuRowHover.hovered ? "white" : appRoot.ink }
    GlassText { x: 36; width: parent.width - 44; anchors.verticalCenter: parent.verticalCenter; text: menuRow.title; elide: Text.ElideRight; color: menuRowHover.hovered ? "white" : appRoot.ink; font.pixelSize: 13 }
    HoverHandler { id: menuRowHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: menuRow.activated() }
}
