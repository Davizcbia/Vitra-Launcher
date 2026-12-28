// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass
import "../DownloadLogic.js" as DownloadLogic

// A new version of the launcher: what is in it, and whether to install it.
GlassSheet {
    id: updateSheet
    property string version: ""
    property string current: ""
    property string notes: ""
    property int answer: 1
    function show(newVersion, oldVersion, text) { version = newVersion; current = oldVersion; notes = text; answer = 1; open() }
    function give(value) { answer = value; close() }
    // Closed in any other way: not now.
    onClosed: prismBridge.answerUpdate(answer)
    width: Math.min(560, appRoot.width - 48)
    contentItem: ColumnLayout {
        spacing: 14
        GlassText { Layout.fillWidth: true; text: appRoot.tr("A new version is here"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText {
            Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 14
            text: appRoot.tr("Vitra Launcher %1 can be installed. You have %2.").replace("%1", updateSheet.version).replace("%2", updateSheet.current)
        }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: Math.min(notesText.implicitHeight + 28, appRoot.height - 280); visible: updateSheet.notes.trim().length > 0
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0D000000"
            Flickable {
                anchors.fill: parent; clip: true; boundsBehavior: appRoot.listEdge
                contentWidth: width; contentHeight: notesText.implicitHeight + 24; interactive: contentHeight > height + 1
                ScrollBar.vertical: ScrollBar { }
                GlassText {
                    id: notesText
                    x: 14; y: 12; width: parent.width - 28; wrapMode: Text.Wrap
                    text: DownloadLogic.inertMarkdown(updateSheet.notes.replace(/!\[[^\]]*\]\([^)]*\)/g, "")); textFormat: Text.MarkdownText
                    color: appRoot.ink; linkColor: appRoot.accentLabel; font.pixelSize: 13
                    onLinkActivated: function(link) { appRoot.openLink(link) }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { text: appRoot.tr("Skip this version"); onClicked: updateSheet.give(2) }
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Not now"); onClicked: updateSheet.give(1) }
            ConnectionButton { primary: true; text: appRoot.tr("Update and restart"); onClicked: updateSheet.give(0) }
        }
    }
}
