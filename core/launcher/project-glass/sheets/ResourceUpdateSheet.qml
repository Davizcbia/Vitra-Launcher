// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// Instance editor › Update: newer releases from Modrinth / CurseForge.
Popup {
    id: resourceUpdatePopup
    parent: appRoot.contentItem
    popupType: macWindowMetrics.nativeGlassDock ? Popup.Window : Popup.Item
    property string bucket: "mods"
    property var chosen: []
    readonly property var updates: prismBridge.resourceUpdates || []
    readonly property bool checking: prismBridge.checkingResourceUpdates
    function iconFor(update) {
        var list = appRoot.editingMetadata[bucket] || []
        for (var i = 0; i < list.length; i++) if (list[i].fileName === update.fileName) return list[i].icon || ""
        return ""
    }
    function toggle(index, on) {
        var next = chosen.filter(function(item) { return item !== index })
        if (on) next.push(index)
        chosen = next
    }
    function all() { return updates.map(function(update) { return update.index }) }
    Connections {
        target: prismBridge
        function onResourceUpdatesChecked(success, count, message) { resourceUpdatePopup.chosen = resourceUpdatePopup.all() }
    }
    anchors.centerIn: parent
    width: Math.min(560, appRoot.width - 48); padding: 24
    modal: true; dim: true; focus: true
    Overlay.modal: SheetDim {}
    closePolicy: Popup.CloseOnEscape
    onClosed: {
        shown = false
        if (checking) prismBridge.cancelEditorUpdateCheck(); else prismBridge.dismissEditorUpdates()
    }
    background: Rectangle {
        radius: 24
        color: appRoot.darkMode ? "#2B2B2B" : "#F6F6F6"
        border.width: 1; border.color: appRoot.hairline
    }
    // Built as it opens: few sessions need it.
    property bool shown: false
    onAboutToShow: shown = true
    contentItem: Loader {
        active: resourceUpdatePopup.shown
        sourceComponent: Column {
            spacing: 14
            GlassText {
                width: parent.width; wrapMode: Text.Wrap
                text: appRoot.tr("Update %1").replace("%1", appRoot.tr(appRoot.editorTab))
                color: appRoot.ink; font.pixelSize: 20; font.bold: true
            }
            Row {
                width: parent.width; spacing: 10
                GlassText {
                    width: parent.width; wrapMode: Text.Wrap
                    text: prismBridge.resourceUpdateStatus || (resourceUpdatePopup.checking ? appRoot.tr("Checking for updates…") : "")
                    color: appRoot.muted; font.pixelSize: 13; textFormat: Text.PlainText
                }
            }
            GlassProgress { visible: resourceUpdatePopup.checking; width: parent.width; indeterminate: true }
            Row {
                visible: !resourceUpdatePopup.checking && resourceUpdatePopup.updates.length > 0
                width: parent.width; spacing: 10
                GlassText {
                    width: parent.width - 30; height: 34; verticalAlignment: Text.AlignVCenter
                    text: appRoot.tr("Select all") + "  (" + resourceUpdatePopup.chosen.length + "/" + resourceUpdatePopup.updates.length + ")"
                    color: appRoot.ink; font.pixelSize: 14
                }
                GlassCheck {
                    height: 34; partial: !checked && resourceUpdatePopup.chosen.length > 0
                    checked: resourceUpdatePopup.updates.length > 0 && resourceUpdatePopup.chosen.length === resourceUpdatePopup.updates.length
                    onToggled: resourceUpdatePopup.chosen = checked ? resourceUpdatePopup.all() : []
                }
            }
            Rectangle { visible: !resourceUpdatePopup.checking && resourceUpdatePopup.updates.length > 0; width: parent.width; height: 1; color: appRoot.hairline }
            Flickable {
                visible: !resourceUpdatePopup.checking && resourceUpdatePopup.updates.length > 0
                width: parent.width; height: Math.min(updateRows.implicitHeight, Math.max(160, appRoot.height - 360))
                contentHeight: updateRows.implicitHeight; clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: updateRows
                    width: parent.width - 10; spacing: 6
                    Repeater {
                        model: resourceUpdatePopup.checking ? [] : resourceUpdatePopup.updates
                        delegate: RowLayout {
                            required property var modelData
                            width: updateRows.width; height: 48; spacing: 12
                            GlassCheck {
                                checked: resourceUpdatePopup.chosen.indexOf(modelData.index) >= 0
                                onToggled: resourceUpdatePopup.toggle(modelData.index, checked)
                            }
                            Image { source: resourceUpdatePopup.iconFor(modelData); Layout.preferredWidth: 28; Layout.preferredHeight: 28 }
                            Column {
                                Layout.fillWidth: true; spacing: 2
                                GlassText { width: parent.width; text: modelData.name; color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight }
                                GlassText {
                                    width: parent.width; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12
                                    text: (modelData.oldVersion || "?") + "  →  " + modelData.newVersion
                                          + (modelData.versionType && modelData.versionType !== "release" ? " (" + modelData.versionType + ")" : "")
                                          + "  ·  " + modelData.provider
                                }
                            }
                        }
                    }
                }
            }
            RowLayout {
                width: parent.width; spacing: 10
                Item { Layout.fillWidth: true }
                ConnectionButton {
                    glass: false
                    text: resourceUpdatePopup.checking ? appRoot.tr("Cancel") : resourceUpdatePopup.updates.length ? appRoot.tr("Cancel") : appRoot.tr("Close")
                    onClicked: resourceUpdatePopup.close()
                }
                ConnectionButton {
                    glass: false; primary: true
                    visible: !resourceUpdatePopup.checking && resourceUpdatePopup.updates.length > 0
                    enabled: resourceUpdatePopup.chosen.length > 0 && !prismBridge.installing
                    text: appRoot.tr("Update selected (%1)").replace("%1", resourceUpdatePopup.chosen.length)
                    onClicked: {
                        var chosen = resourceUpdatePopup.chosen.slice()
                        if (prismBridge.applyEditorUpdates(chosen)) resourceUpdatePopup.close()
                    }
                }
            }
        }
    }
}
