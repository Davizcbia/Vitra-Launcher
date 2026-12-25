// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass

// A sheet's title or button bar, as a Download page's bar: the content
// under it blurred, and a hairline toward the content.
Item {
    id: sheetBar
    property Item source: null
    property bool hairlineAtBottom: true
    // The sheet's own glass is in what is blurred, so the bar needs no colour.
    Rectangle { anchors.fill: parent; visible: appRoot.ultra; color: appRoot.popupSurface }
    ShaderEffectSource {
        id: sheetBarSource
        anchors.fill: parent
        sourceItem: appRoot.ultra ? null : sheetBar.source
        sourceRect: Qt.rect(sheetBar.x, sheetBar.y, sheetBar.width, sheetBar.height)
        live: true; hideSource: false; visible: false
    }
    MultiEffect {
        anchors.fill: parent; visible: !appRoot.ultra
        source: sheetBarSource
        blurEnabled: true; blur: 1.0; blurMax: 40
        autoPaddingEnabled: false
    }
    Rectangle {
        width: parent.width; height: 1
        y: sheetBar.hairlineAtBottom ? parent.height - 1 : 0
        color: appRoot.darkMode ? "#2EFFFFFF" : "#1F000000"
    }
}
