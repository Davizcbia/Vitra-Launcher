// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// The launcher's sheet: centred and dimmed.
Popup {
    id: glassSheet
    parent: appRoot.contentItem
    anchors.centerIn: parent
    modal: true; focus: true; padding: 24
    popupType: appRoot.liquidGlass || appRoot.ultra ? Popup.Item : Popup.Window
    closePolicy: Popup.CloseOnEscape
    Overlay.modal: SheetDim {}
    onOpened: macWindowMetrics.setAccountGlass(contentItem, true)
    onClosed: macWindowMetrics.setAccountGlass(contentItem, false)
    Timer { interval: 32; repeat: true; running: glassSheet.visible && macWindowMetrics.nativeGlassDock; onTriggered: macWindowMetrics.setAccountGlass(glassSheet.contentItem, true) }
    background: SheetBackground {}
}
