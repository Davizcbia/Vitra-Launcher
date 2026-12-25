// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

Item {
    id: packImportPanel
    objectName: "packImportPanel"
    z: 2001; visible: appRoot.packImportNotice
    x: appRoot.noticeCenter - width / 2; y: appRoot.noticeTop
    width: Math.min(440,appRoot.width-appRoot.contentLeft-48); height: packImportContent.implicitHeight+32
    RoundedPanel { anchors.fill: parent; radius: 20; color: appRoot.popupSurface; rimWidth: 1; rimColor: appRoot.hairline }
    Column {
        id: packImportContent; x: 16; y: 16; width: parent.width-32; spacing: 10
        GlassText { width: parent.width; text: prismBridge.importingLocalPack ? appRoot.tr("Importing modpack") : appRoot.noticeTitle || appRoot.tr("Modpack import"); color: appRoot.ink; font.pixelSize: 15; font.bold: true }
        GlassText { width: parent.width; text: appRoot.packImportOverride ? appRoot.packImportMessage : prismBridge.status; color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap; textFormat: Text.PlainText }
        RowLayout {
            width: parent.width; spacing: 10
            GlassProgress {
                visible: prismBridge.importingLocalPack
                Layout.fillWidth: true; indeterminate: prismBridge.installProgress <= 0; value: prismBridge.installProgress
            }
            Item { visible: !prismBridge.importingLocalPack; Layout.fillWidth: true }
            ConnectionButton { glass: false; visible: prismBridge.importingLocalPack; enabled: prismBridge.canCancelInstall; text: appRoot.tr("Cancel"); onClicked: prismBridge.cancelInstall() }
            ConnectionButton { glass: false; visible: appRoot.noticeFile.toString().length > 0; text: appRoot.tr("Show in folder"); onClicked: prismBridge.showInFolder(appRoot.noticeFile) }
            ConnectionButton { glass: false; visible: !prismBridge.importingLocalPack; text: appRoot.tr("Close"); onClicked: appRoot.packImportNotice=false }
        }
    }
}
