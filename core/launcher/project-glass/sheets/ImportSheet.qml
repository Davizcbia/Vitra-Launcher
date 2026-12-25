// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

GlassSheet {
    id: importSheet
    property var items: []
    property var chosen: []
    property bool importing: false
    property int searches: 0  // under way
    property string message: ""
    width: Math.min(640, appRoot.width - 48)
    closePolicy: importing ? Popup.NoAutoClose : Popup.CloseOnEscape
    function begin() { message = ""; importing = false; items = []; chosen = []; searches++; prismBridge.findForeignInstances(""); open() }
    function addFolder(url) { message = ""; searches++; prismBridge.findForeignInstances(url) }
    function toggle(path, on) {
        var next = chosen.filter(function(p) { return p !== path })
        if (on) next.push(path)
        chosen = next
    }
    function sourceName(item) {
        if (item.source === "MultiMC") return appRoot.tr("MultiMC / Prism")
        if (item.source === "CurseForge") return "CurseForge"
        return item.gameDir === item.path ? appRoot.tr("Official / HMCL / PCL (isolated)") : appRoot.tr("Official / HMCL / PCL")
    }
    Connections {
        target: prismBridge
        // inFolder: a folder the user chose, so what is in it is chosen too.
        function onForeignInstancesFound(inFolder, found) {
            importSheet.searches--
            var known = importSheet.items.map(function(i) { return i.path })
            var added = found.filter(function(i) { return known.indexOf(i.path) < 0 })
            if (added.length) importSheet.items = importSheet.items.concat(added)
            if (!inFolder) return
            importSheet.chosen = importSheet.chosen.concat(added.map(function(i) { return i.path }))
            if (!found.length) importSheet.message = appRoot.tr("No instances found in this folder.")
        }
        function onForeignImportFinished(success, message) {
            importSheet.importing = false; importSheet.message = message
            if (success) { importSheet.close(); appRoot.notify(appRoot.tr("Import from Another Launcher"), message) }
        }
    }
    contentItem: ColumnLayout {
        spacing: 14
        GlassText { Layout.fillWidth: true; text: appRoot.tr("Import from Another Launcher"); wrapMode: Text.Wrap; color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText {
            Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
            text: appRoot.tr("Instances of the official launcher, HMCL, PCL, MultiMC, Prism and the CurseForge app. Mods, worlds, packs and settings are copied; the originals stay as they are.")
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: importSheet.items.length ? Math.min(importRows.implicitHeight, Math.max(160, appRoot.height - 400)) : 88
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"; clip: true
            GlassText {
                visible: !importSheet.items.length
                anchors.centerIn: parent; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: importSheet.searches > 0 ? appRoot.tr("Looking for other launchers…") : appRoot.tr("No other launcher found in the usual places. Choose its folder below.")
                color: appRoot.muted; font.pixelSize: 13
            }
            Flickable {
                anchors.fill: parent; contentHeight: importRows.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: importRows
                    width: parent.width
                    Repeater {
                        model: importSheet.items
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: importRows.width; height: 62
                            Rectangle {
                                visible: index > 0
                                x: 16; width: parent.width - 32; height: 1
                                color: appRoot.darkMode ? "#1FFFFFFF" : "#14000000"
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 16; spacing: 12
                                GlassCheck {
                                    enabled: !importSheet.importing
                                    checked: importSheet.chosen.indexOf(modelData.path) >= 0
                                    onToggled: importSheet.toggle(modelData.path, checked)
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    GlassText { Layout.fillWidth: true; text: modelData.name; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 14 }
                                    GlassText {
                                        Layout.fillWidth: true; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12
                                        text: [importSheet.sourceName(modelData), (modelData.loader === "Vanilla" ? "Minecraft" : modelData.loader) + " " + modelData.game,
                                               (modelData.mods === 1 ? appRoot.tr("1 mod") : appRoot.tr("%1 mods").replace("%1", modelData.mods)), (modelData.worlds === 1 ? appRoot.tr("1 world") : appRoot.tr("%1 worlds").replace("%1", modelData.worlds))].join(" · ")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            visible: importSheet.importing || !!importSheet.message
            Layout.fillWidth: true; spacing: 10
            GlassText { Layout.fillWidth: true; wrapMode: Text.Wrap; text: importSheet.importing ? prismBridge.status : importSheet.message; color: appRoot.muted; font.pixelSize: 13 }
        }
        GlassProgress { visible: importSheet.importing; Layout.fillWidth: true; indeterminate: prismBridge.installProgress <= 0; value: prismBridge.installProgress }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { glass: false; text: appRoot.tr("Choose Folder…"); enabled: !importSheet.importing; onClicked: foreignFolderDialog.open() }
            Item { Layout.fillWidth: true }
            ConnectionButton { glass: false; text: appRoot.tr("Cancel"); enabled: !importSheet.importing || prismBridge.canCancelInstall; onClicked: if (importSheet.importing) prismBridge.cancelInstall(); else importSheet.close() }
            ConnectionButton {
                glass: false; primary: true
                enabled: importSheet.chosen.length > 0 && !importSheet.importing && !prismBridge.installing
                text: appRoot.tr("Import (%1)").replace("%1", importSheet.chosen.length)
                onClicked: {
                    var picked = importSheet.items.filter(function(i) { return importSheet.chosen.indexOf(i.path) >= 0 })
                    importSheet.message = ""
                    if (prismBridge.importForeignInstances(picked)) importSheet.importing = true
                    else importSheet.message = prismBridge.status
                }
            }
        }
    }
}
