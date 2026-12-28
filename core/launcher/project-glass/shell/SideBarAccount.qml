// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Sidebar account footer, similar to Apple Music's bottom-left profile.
SidebarControl {
    id: sidebarAccountFooter
    nativeRole: "accountContents"
    z: 67
    visible: sidebar.visible
    enabled: sidebar.enabled
    // Match the sidebar and its native glass during the entire transition. With the
    // bar-to-rail morph it sits below the growing glass until late: in last, out first.
    opacity: sidebar.morphs ? Math.max(0, Math.min(1, (appRoot.sidebarMorphY - 0.75) / 0.2))
                            : Math.min(1, appRoot.sidebarProgress * 1.7)
    x: sidebar.x + 22
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 20
    width: sidebar.width - 44
    height: 68
    radius: appRoot.macOSWindowCornerRadius
    fallbackColor: "transparent"
    border.width: 0
    border.color: appRoot.outline
    Row {
        anchors.fill: parent
        anchors.margins: 9
        spacing: 11
        SidebarControl {
            nativeRole: "avatar"
            width: 41; height: 41; radius: 20.5
            anchors.verticalCenter: parent.verticalCenter
            fallbackColor: appRoot.darkMode ? "#527FA0C4" : "#9ED5EBFC"
            Rectangle { anchors.fill: parent; anchors.margins: 3; radius: width / 2; visible: appRoot.customWindowChrome && !appRoot.darkMode; color: "#7D93A8" } // the default picture is white
            Image { anchors.centerIn: parent; width: 29; height: 29; source: macWindowMetrics.defaultAccountAvatar; fillMode: Image.PreserveAspectFit; visible: !face.visible }
            PlayerFace { id: face; anchors.margins: 3 }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            width: parent.width - 78
            GlassText { text: prismBridge.offlineMode ? prismBridge.offlineName : (prismBridge.currentAccountName || appRoot.tr("Not signed in")); color: appRoot.ink; font.pixelSize: 14; font.bold: true; elide: Text.ElideRight; width: parent.width }
            GlassText { text: prismBridge.offlineMode ? appRoot.tr("Offline profile") : (prismBridge.currentAccountName?appRoot.tr("Microsoft account"):appRoot.tr("Not signed in")); color: appRoot.muted; font.pixelSize: 11; elide: Text.ElideRight; width: parent.width }
        }
        NativeChevron { anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: appRoot.toggleAccountMenu()
    }
}
