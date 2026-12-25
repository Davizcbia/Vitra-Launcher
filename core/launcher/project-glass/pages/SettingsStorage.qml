// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Storage: where instances and Java are kept.
Column {
    property alias caption: settingsCaptionStorage
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionStorage; text: appRoot.tr("Storage") }
    SettingsSection {
        SettingsRow {
            symbol: "folder"; tileColor: "#0A84FF"; title: appRoot.tr("Instance folder")
            GroupButton { text: appRoot.tr("Open"); onClicked: prismBridge.openStorageFolder("InstanceDir") }
            GroupButton { text: appRoot.tr("Change…"); onClicked: instanceFolderDialog.open() }
        }
        SettingsBlock {
            GlassText { width: parent.width; wrapMode: Text.WrapAnywhere; text: appRoot.storagePath("InstanceDir"); color: appRoot.muted; font.pixelSize: 12 }
        }
        SettingsRow {
            symbol: "folder"; tileColor: "#FF9F0A"; title: appRoot.tr("Java download folder")
            GroupButton { text: appRoot.tr("Open"); onClicked: prismBridge.openStorageFolder("JavaDir") }
            GroupButton { text: appRoot.tr("Change…"); onClicked: javaFolderDialog.open() }
        }
        SettingsBlock {
            last: true
            GlassText { width: parent.width; wrapMode: Text.WrapAnywhere; text: appRoot.storagePath("JavaDir"); color: appRoot.muted; font.pixelSize: 12 }
        }
    }
    SettingsCaption {
        text: (appRoot.storageError ? appRoot.storageError + "\n" : "")
              + appRoot.tr("New instances go to the instance folder. Existing instances stay where they are and remain in your list.")
    }
}
