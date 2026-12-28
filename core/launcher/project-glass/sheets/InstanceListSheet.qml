// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import ProjectGlass
import ProjectGlass.Native

// An instance as a small file for a friend who is somewhere else (InstanceListFile.h): what will be
// in it, what the friend will not find anywhere, and where to save it.
GlassSheet {
    id: listSheet
    width: Math.min(440, appRoot.width - 48)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string key: ""
    property var skipped: [] // kinds that stay out
    property url file: ""
    readonly property string phase: instanceSync.state
    readonly property bool known: phase === "listed" || phase === "saved"
    readonly property var preview: instanceSync.preview
    readonly property var plans: known ? preview.kinds || [] : []
    readonly property var chosen: plans.filter(function(p) { return skipped.indexOf(p.kind) < 0 }).map(function(p) { return p.kind })
    readonly property var missing: { var out = []; plans.forEach(function(p) { if (skipped.indexOf(p.kind) < 0) out = out.concat(p.missing) }); return out }
    readonly property var titles: ({ mods: appRoot.tr("Mods"), resourcepacks: appRoot.tr("Resource packs"), shaderpacks: appRoot.tr("Shader packs") })
    function begin(forKey) { key = forKey; skipped = []; file = ""; instanceSync.prepareList(forKey); open() }
    function toggle(kind) { skipped = skipped.indexOf(kind) < 0 ? skipped.concat([kind]) : skipped.filter(function(k) { return k !== kind }) }
    onClosed: instanceSync.cancel()
    FileDialog {
        id: saveDialog
        title: appRoot.tr("Save instance list"); fileMode: FileDialog.SaveFile
        defaultSuffix: "vitra-instance.json"
        nameFilters: [appRoot.tr("Instance lists (*.vitra-instance.json)")]
        onAccepted: { listSheet.file = selectedFile; instanceSync.writeList(selectedFile, listSheet.chosen) }
    }
    contentItem: ColumnLayout {
        spacing: 14
        ColumnLayout {
            Layout.fillWidth: true; spacing: 3
            GlassText { Layout.fillWidth: true; text: listSheet.phase === "saved" ? appRoot.tr("Ready to send") : appRoot.tr("Share as a file"); color: appRoot.ink; font.pixelSize: 20; font.bold: true; wrapMode: Text.Wrap }
            GlassText {
                Layout.fillWidth: true; color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap
                text: listSheet.phase === "saved" ? appRoot.tr("Send the file to your friend. Dropped on their Vitra, it creates the same instance.")
                                                  : appRoot.tr("A small file for a friend who is somewhere else. Their launcher downloads the same game, mod loader and files by itself.")
            }
        }
        GlassProgress { visible: listSheet.phase === "preparing"; Layout.fillWidth: true; indeterminate: true }
        GlassText { visible: text.length > 0; Layout.fillWidth: true; text: instanceSync.message; color: listSheet.phase === "preparing" ? appRoot.muted : appRoot.warningColor; font.pixelSize: 13; wrapMode: Text.Wrap }
        Rectangle {
            visible: listSheet.known
            Layout.fillWidth: true; Layout.preferredHeight: listRows.implicitHeight
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"
            Column {
                id: listRows
                width: parent.width
                Item {
                    width: parent.width; height: 58
                    Column {
                        x: 16; width: parent.width - 32; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                        GlassText { width: parent.width; text: listSheet.preview.name || ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 14; font.bold: true }
                        GlassText { width: parent.width; text: (listSheet.preview.versions || []).join(" · "); textFormat: Text.PlainText; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12 }
                    }
                }
                Repeater {
                    model: listSheet.plans
                    delegate: Item {
                        id: planRow
                        required property var modelData
                        readonly property bool on: listSheet.skipped.indexOf(modelData.kind) < 0
                        width: listRows.width; height: 54
                        Rectangle { x: 16; width: parent.width - 16; height: 1; color: appRoot.hairline }
                        Column {
                            x: 16; width: parent.width - 32 - planSwitch.width - 10; anchors.verticalCenter: parent.verticalCenter; spacing: 2; opacity: planRow.on ? 1 : 0.5
                            GlassText { width: parent.width; text: listSheet.titles[planRow.modelData.kind]; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 14 }
                            GlassText { width: parent.width; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12
                                text: appRoot.tr("%1 to download").replace("%1", planRow.modelData.count) + (planRow.modelData.missing.length ? " · " + appRoot.tr("%1 missing").replace("%1", planRow.modelData.missing.length) : "") }
                        }
                        GlassSwitch {
                            id: planSwitch
                            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                            enabled: listSheet.phase === "listed"; checked: planRow.on
                            onToggled: listSheet.toggle(planRow.modelData.kind)
                        }
                    }
                }
            }
        }
        ColumnLayout {
            visible: listSheet.known && listSheet.missing.length > 0
            Layout.fillWidth: true; spacing: 4
            GlassText { Layout.fillWidth: true; text: appRoot.tr("Send these files along"); color: appRoot.ink; font.pixelSize: 14; font.bold: true; wrapMode: Text.Wrap }
            GlassText {
                Layout.fillWidth: true; color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                text: appRoot.tr("They cannot be downloaded automatically. The list only names them.") + (listSheet.preview.unreachable ? " " + appRoot.tr("Modrinth or CurseForge could not be reached, so some of these files may be there after all.") : "")
            }
            Flickable {
                id: missingList
                layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: missingList }
                Layout.fillWidth: true; Layout.preferredHeight: Math.min(missingNames.implicitHeight, 110)
                contentHeight: missingNames.implicitHeight; clip: true; boundsBehavior: appRoot.listEdge
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                GlassText { id: missingNames; width: parent.width - 10; text: listSheet.missing.join("\n"); textFormat: Text.PlainText; color: appRoot.warningColor; font.pixelSize: 12; wrapMode: Text.WrapAtWordBoundaryOrAnywhere }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { visible: listSheet.phase === "listed" && listSheet.preview.unreachable === true; text: appRoot.tr("Try again"); onClicked: instanceSync.prepareList(listSheet.key) }
            ConnectionButton { visible: listSheet.phase === "saved"; text: appRoot.tr("Show in folder"); onClicked: prismBridge.showInFolder(listSheet.file) }
            ConnectionButton { primary: listSheet.phase === "saved"; text: listSheet.phase === "saved" ? appRoot.tr("Done") : appRoot.tr("Cancel"); onClicked: listSheet.close() }
            ConnectionButton {
                visible: listSheet.phase !== "saved" && listSheet.phase !== "error"
                primary: true; enabled: listSheet.phase === "listed"; text: appRoot.tr("Save…")
                onClicked: { saveDialog.selectedFile = saveDialog.currentFolder + "/" + encodeURIComponent((listSheet.preview.name || "instance").replace(/[\\/:*?"<>|]/g, "_") + ".vitra-instance.json"); saveDialog.open() }
            }
        }
    }
}
