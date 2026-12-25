// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

Item {
    id: settingsRow
    property string symbol: ""
    property color tileColor: "#8E8E93"
    property string title: ""
    property string value: ""
    property bool chevron: false
    property bool last: false
    readonly property real titleX: symbol.length ? 62 : 18
    default property alias accessory: rowAccessory.data
    signal clicked()
    width: parent ? parent.width : 0
    height: 54
    // Found by the Settings search (settingsSearch) and briefly lit there.
    readonly property bool isSettingsRow: true
    property real searchFlash: 0
    function flash() { rowFlash.restart() }
    SequentialAnimation {
        id: rowFlash
        NumberAnimation { target: settingsRow; property: "searchFlash"; to: 1; duration: 160; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 700 }
        NumberAnimation { target: settingsRow; property: "searchFlash"; to: 0; duration: 600; easing.type: Easing.InOutQuad }
    }
    Rectangle {
        anchors.fill: parent; anchors.margins: 4; radius: 20
        color: appRoot.accent; opacity: settingsRow.searchFlash * 0.28
        visible: opacity > 0
    }
    // Concentric with the section: 24 − 4 inset.
    Rectangle {
        anchors.fill: parent; anchors.margins: 4; radius: 20
        color: appRoot.darkMode ? "#16FFFFFF" : "#10000000"
        visible: settingsRow.chevron && settingsRow.enabled && (rowHover.hovered || rowTap.pressed)
    }
    Rectangle {
        visible: settingsRow.symbol.length > 0
        x: 18; anchors.verticalCenter: parent.verticalCenter
        width: 30; height: 30; radius: 8
        color: settingsRow.tileColor
        SymbolImage { anchors.centerIn: parent; width: 19; height: 19; symbol: settingsRow.symbol; tint: "white" }
    }
    GlassText {
        x: settingsRow.titleX; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, rowTrailing.x - x - 12)
        text: settingsRow.title; color: appRoot.ink; font.pixelSize: 15; elide: Text.ElideRight; textFormat: Text.PlainText
    }
    Row {
        id: rowTrailing
        anchors.right: parent.right; anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        GlassText {
            visible: settingsRow.value.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: settingsRow.value; color: appRoot.muted; font.pixelSize: 15; textFormat: Text.PlainText
        }
        Row { id: rowAccessory; spacing: 8; anchors.verticalCenter: parent.verticalCenter }
        SymbolImage {
            visible: settingsRow.chevron
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14; symbol: "chevron.right"; tint: appRoot.muted
        }
    }
    // A visible SettingsBlock right after this row is the same setting
    // (its slider or options), so no separator between them (Apple
    // Settings); the block draws the one that ends the setting.
    readonly property bool detailFollows: {
        var siblings = parent ? parent.children : []
        var mine = -1
        for (var j = 0; j < siblings.length; j++) if (siblings[j] === settingsRow) mine = j
        if (mine < 0) return false
        // The next *visible* sibling: hidden blocks (e.g. the image options
        // while a colour background is chosen) sit between a row and its
        // shown options.
        for (var i = mine + 1; i < siblings.length; i++)
            if (siblings[i].visible) return !!siblings[i].isSettingsBlock
        return false
    }
    Rectangle {
        visible: !settingsRow.last && !settingsRow.detailFollows && appRoot.settingsContentFollows(settingsRow)
        anchors.left: parent.left; anchors.leftMargin: settingsRow.titleX
        anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom
        height: 1; color: appRoot.darkMode ? "#2EFFFFFF" : "#26000000"
    }
    HoverHandler { id: rowHover; enabled: settingsRow.chevron }
    TapHandler { id: rowTap; enabled: settingsRow.chevron; onTapped: settingsRow.clicked() }
}
