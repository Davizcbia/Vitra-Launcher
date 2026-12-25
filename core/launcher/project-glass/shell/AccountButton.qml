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
    visible: appRoot.sidebarProgress < 0.999 && !macWindowMetrics.nativeGlassDock
    // Disappear in place; do not travel into the sidebar profile footer.
    opacity: Math.max(0, 1.0 - appRoot.sidebarProgress * 4)
    enabled: appRoot.sidebarProgress < 0.10
    // As high as the top bar, as far from the window's side as from its top.
    width: appRoot.navigationBarHeight; height: appRoot.navigationBarHeight
    // Window buttons on the right: the top-left corner is the free one.
    x: appRoot.captionWidth > 0 ? appRoot.navigationSideInset : appRoot.width - width - appRoot.navigationSideInset
    y: appRoot.navigationTopInset - appRoot.contentItem.y
    radius: height / 2
    selectedGlass: appRoot.accountMenuOpen
    HoverHandler { id: accountButtonHover }
    Rectangle {
        anchors.centerIn: parent
        width: 30; height: 30; radius: 15
        color: appRoot.darkMode ? "#476B8CA7" : "#7D93A8"
        Image { anchors.centerIn: parent; width: 24; height: 24; source: macWindowMetrics.defaultAccountAvatar; fillMode: Image.PreserveAspectFit }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: appRoot.toggleAccountMenu()
    }
}
