// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// ---- Instance editor › Worlds › Backups (WorldBackups.h) ----
GlassSheet {
    id: worldBackupSheet
    property string key: ""
    property var rows: []
    property string confirmPath: ""
    property string error: ""
    width: Math.min(580, appRoot.width - 48)
    function begin(k) { key = k; confirmPath = ""; error = ""; reload(); open() }
    function reload() { rows = prismBridge.worldBackups(key) }
    function size(bytes) { return bytes >= 1073741824 ? (bytes / 1073741824).toFixed(1) + " GB" : Math.max(0.1, bytes / 1048576).toFixed(1) + " MB" }
    Connections {
        target: prismBridge
        function onWorldBackupsChanged(k) { if (k === worldBackupSheet.key) worldBackupSheet.reload() }
        function onWorldBackupRestored(k, error) { if (k === worldBackupSheet.key) worldBackupSheet.error = error }
        function onWorldBackupFailed(k, error) { if (k === worldBackupSheet.key) worldBackupSheet.error = error }
    }
    contentItem: ColumnLayout {
        spacing: 14
        ColumnLayout {
            Layout.fillWidth: true; spacing: 3
            GlassText { Layout.fillWidth: true; text: appRoot.tr("World Backups"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
            GlassText {
                Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
                text: (appRoot.backupWorldsBeforeLaunch ? appRoot.tr("Worlds changed since their last backup are saved before each launch. %1 kept per world.").replace("%1", appRoot.worldBackupsKept)
                                                       : appRoot.tr("Automatic backups are off (Settings › Before launching)."))
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: worldBackupSheet.rows.length ? Math.min(backupRows.implicitHeight, Math.max(160, appRoot.height - 380)) : 80
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"; clip: true
            GlassText {
                visible: !worldBackupSheet.rows.length
                anchors.centerIn: parent; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: prismBridge.backingUpWorlds ? appRoot.tr("Backing up worlds…") : appRoot.tr("No backups yet.")
                color: appRoot.muted; font.pixelSize: 13
            }
            Flickable {
                anchors.fill: parent; contentHeight: backupRows.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: backupRows
                    width: parent.width
                    Repeater {
                        model: worldBackupSheet.rows
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: backupRows.width; height: 58
                            readonly property bool confirming: worldBackupSheet.confirmPath === modelData.path
                            Rectangle {
                                visible: index > 0
                                x: 16; width: parent.width - 32; height: 1
                                color: appRoot.darkMode ? "#1FFFFFFF" : "#14000000"
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 12; spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    GlassText { Layout.fillWidth: true; text: modelData.world; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 14 }
                                    GlassText {
                                        Layout.fillWidth: true; elide: Text.ElideRight; color: confirming ? appRoot.warningColor : appRoot.muted; font.pixelSize: 12
                                        text: confirming ? appRoot.tr("The world as it is now is backed up first.")
                                                         : modelData.time + " · " + worldBackupSheet.size(modelData.size) + (modelData.beforeRestore ? " · " + appRoot.tr("before a restore") : "")
                                    }
                                }
                                ConnectionButton {
                                    glass: false; primary: confirming
                                    text: confirming ? appRoot.tr("Restore Now") : appRoot.tr("Restore")
                                    onClicked: {
                                        if (!confirming) { worldBackupSheet.confirmPath = modelData.path; return }
                                        worldBackupSheet.confirmPath = ""
                                        worldBackupSheet.error = ""
                                        prismBridge.restoreWorldBackup(worldBackupSheet.key, modelData.path)
                                    }
                                }
                                ConnectionButton {
                                    glass: false; text: confirming ? appRoot.tr("Cancel") : appRoot.tr("Delete")
                                    onClicked: if (confirming) worldBackupSheet.confirmPath = ""; else prismBridge.removeWorldBackup(worldBackupSheet.key, modelData.path)
                                }
                            }
                        }
                    }
                }
            }
        }
        GlassText { visible: !!worldBackupSheet.error; Layout.fillWidth: true; wrapMode: Text.Wrap; text: worldBackupSheet.error; color: appRoot.warningColor; font.pixelSize: 13 }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { glass: false; text: appRoot.tr("Open Folder"); onClicked: prismBridge.openWorldBackups(worldBackupSheet.key) }
            ConnectionButton {
                glass: false; text: prismBridge.backingUpWorlds ? appRoot.tr("Backing Up…") : appRoot.tr("Back Up Now")
                enabled: !prismBridge.backingUpWorlds; onClicked: prismBridge.backUpWorldsNow(worldBackupSheet.key)
            }
            Item { Layout.fillWidth: true }
            ConnectionButton { glass: false; text: appRoot.tr("Close"); onClicked: worldBackupSheet.close() }
        }
    }
}
