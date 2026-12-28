// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Account access in compact-navigation mode, aligned to the upper-right.
GlassPane {
    id: compactAccountButton
    primaryGlass: true
    barTone: true // in the bar's row: the bar's own base
    backdropBlur: false // Disable misaligned local scene sampling; keep glass tint and highlight
    z: 72
    // While its menu is out it is that menu (AccountMenu.qml).
    readonly property bool out: accountPopup.item !== null && accountPopup.item.tookButton
    visible: appRoot.sidebarProgress < 0.999 && !macWindowMetrics.nativeGlassDock && !out
    // Disappear in place; do not travel into the sidebar profile footer.
    opacity: Math.max(0, 1.0 - appRoot.sidebarProgress * 4)
    enabled: appRoot.sidebarProgress < 0.10
    // As high as the top bar, as far from the window's side as from its top.
    width: appRoot.navigationBarHeight; height: appRoot.navigationBarHeight
    // Window buttons on the right: the top-left corner is the free one.
    x: appRoot.captionWidth > 0 ? appRoot.navigationSideInset : appRoot.width - width - appRoot.navigationSideInset
    y: appRoot.navigationTopInset - appRoot.contentItem.y
    radius: height / 2
    HoverHandler { id: accountButtonHover }
    AccountFace { anchors.centerIn: parent }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: appRoot.toggleAccountMenu()
    }
}
