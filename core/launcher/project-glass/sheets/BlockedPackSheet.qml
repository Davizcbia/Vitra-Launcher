// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// A modpack that its author allows on CurseForge's website only. (Mods, packs and shaders: BatchSheet.qml.)
GlassSheet {
    id: blockedPack
    property string name: ""
    property string page: ""
    property bool copied: false
    function show(what, url) { name = what; page = url; copied = false; open() }
    width: Math.min(440, appRoot.width - 48)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    contentItem: ColumnLayout {
        spacing: 14
        GlassText { Layout.fillWidth: true; text: appRoot.tr("Download from the website"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText { Layout.fillWidth: true; text: blockedPack.name; color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight }
        GlassText { Layout.fillWidth: true; text: appRoot.tr("The author only allows this file to be downloaded from CurseForge’s website.") + " " + appRoot.tr("Then drag the file into this window to install it."); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: blockedPack.close() }
            Item { Layout.fillWidth: true }
            ConnectionButton { text: blockedPack.copied ? appRoot.tr("Copied") : appRoot.tr("Copy link"); onClicked: { macWindowMetrics.copyText(blockedPack.page); blockedPack.copied = true } }
            ConnectionButton { primary: true; text: appRoot.tr("Open page"); onClicked: { appRoot.openLink(blockedPack.page); blockedPack.close() } }
        }
    }
}
