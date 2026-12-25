// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

GlassSheet {
    id: deleteInstanceDialog
    width: Math.min(440, appRoot.width - 48)
    contentItem: ColumnLayout {
        spacing: 14
        GlassText { Layout.fillWidth: true; text: appRoot.tr("Delete this instance?"); wrapMode: Text.Wrap; color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText { Layout.fillWidth: true; text: String(appRoot.deletionKeys[0]).indexOf("prism:")===0 ? appRoot.tr("“%1” goes to the Recycle Bin with its worlds, mods and settings.").replace("%1",(appRoot.instanceRecord(appRoot.deletionKeys[0])||{label:""}).label) : appRoot.tr("The Quick Download card is hidden. “Show Quick Download cards” brings it back."); wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13 }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: deleteInstanceDialog.close() }
            ConnectionButton { primary: true; text: appRoot.tr("Delete"); onClicked: { deleteInstanceDialog.close(); appRoot.deleteInstances(appRoot.deletionKeys) } }
        }
    }
}
