// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// macOS menu item: leading symbol, left-aligned title, something at its end if there is any.
// Under the pointer, or where the controller is, it gets a light plate.
Item {
    id: menuRow
    property string symbol: ""
    property string title: ""
    readonly property color label: appRoot.ink
    default property alias trailing: menuRowEnd.data
    signal activated()
    width: parent ? parent.width : 0; height: inputMode.touch ? 42 : 34
    Accessible.role: Accessible.MenuItem; Accessible.name: title
    Accessible.onPressAction: activated()
    Rectangle {
        id: menuRowPlate
        anchors.fill: parent; radius: 12
        color: !menuRow.lit ? "transparent" : appRoot.darkMode ? "#26FFFFFF" : "#17000000"
    }
    SymbolImage { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; symbol: menuRow.symbol; tint: menuRow.label }
    GlassText { x: 36; width: menuRowEnd.x - x - 8; anchors.verticalCenter: parent.verticalCenter; text: menuRow.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: menuRow.label; font.pixelSize: 13 }
    Row { id: menuRowEnd; anchors.right: parent.right; anchors.rightMargin: 8; height: parent.height }
    readonly property bool lit: menuRowArea.pressed || (menuRowArea.containsMouse && inputMode.mouse) || (inputMode.pad && pad.focused === menuRowArea)
    // Over what is at the end too: the whole row is one thing to press.
    MouseArea {
        id: menuRowArea
        anchors.fill: parent; hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Pad.quiet: true
        onClicked: menuRow.activated()
    }
}
