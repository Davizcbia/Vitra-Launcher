// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

DropArea {
    id: modpackDropArea
    objectName: "modpackDropArea"
    anchors.fill: parent; z: 2000
    onEntered: function(drag) {
        if (drag.hasUrls && (drag.supportedActions & Qt.CopyAction)) drag.accept(Qt.CopyAction)
        else drag.accepted=false
    }
    onDropped: function(drop) {
        if (!drop.hasUrls || !(drop.supportedActions & Qt.CopyAction)) return
        drop.accept(Qt.CopyAction)
        if (appRoot.takeListDrop(drop.urls)) return
        if (appRoot.editorDropBucket) appRoot.handleEditorDrop(appRoot.editorDropBucket, drop.urls)
        else appRoot.handleModpackDrop(drop.urls)
    }
    Rectangle {
        anchors.fill: parent; visible: modpackDropArea.containsDrag
        color: appRoot.darkMode ? "#B01A1D25" : "#B0F2F4F8"
        Rectangle {
            anchors.centerIn: parent; width: Math.min(440,parent.width-48); height: 140
            radius: 24; color: appRoot.popupSurface; border.width: 2; border.color: appRoot.accent
            Column {
                anchors.centerIn: parent; width: parent.width-32; spacing: 10
                GlassText { anchors.horizontalCenter: parent.horizontalCenter; text: "↓"; color: appRoot.accent; font.pixelSize: 32 }
                GlassText { width: parent.width; text: appRoot.editorDropBucket ? appRoot.tr("Drop files to add them to %1").replace("%1", appRoot.tr(appRoot.editorTab)) : appRoot.tr("Drop a modpack or an instance list to create an instance"); color: appRoot.ink; font.pixelSize: 17; font.bold: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap }
                GlassText { width: parent.width; text: appRoot.editorDropBucket ? (appRoot.editorDropBucket === "worlds" ? appRoot.tr("World folders (with level.dat)") : appRoot.editorDropBuckets[appRoot.editorDropBucket]) + "  ·  " + appRoot.tr("several at once") : ".mrpack  ·  .zip  ·  .json"; color: appRoot.muted; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter }
            }
        }
    }
}
