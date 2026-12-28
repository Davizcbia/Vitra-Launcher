// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import ProjectGlass

// Share / receive an instance's content list (InstanceSync.h): with a code on the same network,
// or from a file (mode "open"; InstanceListSheet.qml makes one).
GlassSheet {
    id: instanceSyncPopup
    property string mode: "share"
    property string key: ""
    // Content kinds, with the labels both sides show.
    readonly property var kindTitles: ({ mods: appRoot.tr("Mods"), resourcepacks: appRoot.tr("Resource packs"), shaderpacks: appRoot.tr("Shader packs"), background: appRoot.tr("Instance background") })
    // The card picture of the shared instance, sent along when chosen.
    readonly property string shareBackground: mode === "share" ? ((appRoot.cardMetadata[key] || {}).background || "") : ""
    readonly property var shareKinds: ["mods", "resourcepacks", "shaderpacks"].concat(shareBackground.length ? ["background"] : [])
    // Share: kinds to leave out. Receive: leave the versions as they are.
    property var skippedKinds: []
    property bool keepVersions: false
    property bool allowDirect: false
    readonly property string phase: instanceSync.state
    readonly property var preview: instanceSync.preview
    readonly property bool versionsDiffer: !!preview.versions && preview.versions.length > 0
    function toggleKind(kind, on) {
        var kinds = skippedKinds.filter(function(item) { return item !== kind })
        if (!on) kinds.push(kind)
        skippedKinds = kinds
    }
    function selectedKinds(all) { return all.filter(function(kind) { return skippedKinds.indexOf(kind) < 0 }) }
    function begin(newMode, newKey) { instanceSync.cancel(); mode = newMode; key = newKey; skippedKinds = []; keepVersions = false; allowDirect = false; syncCode.text = ""; open() }
    property url file: ""
    function beginFile(url, forKey) { begin("open", forKey || ""); file = url; instanceSync.openList(key, url) }
    // Receiving with no instance chosen: the share becomes a new instance.
    readonly property bool createsInstance: mode !== "share" && key === ""
    // Of a list from a file: what no site has. The user can have it from the friend.
    readonly property var missing: phase === "review" ? instanceSync.missing : []
    readonly property bool takesFiles: missing.length > 0
    // A site did not answer the sharing computer.
    readonly property string unreachableNote: preview.unreachable ? "\n" + appRoot.tr("Modrinth or CurseForge could not be reached, so some of these files may be there after all.") : ""
    width: 420
    // Also by Esc: without its content the new instance is not what was shared.
    onClosed: {
        if (phase === "creating") prismBridge.cancelInstall()
        instanceSync.cancel()
    }
    FileDialog {
        id: missingDialog
        title: appRoot.tr("Choose files…"); fileMode: FileDialog.OpenFiles
        nameFilters: [appRoot.tr("Mods and packs (*.jar *.zip *.litemod)")]
        onAccepted: instanceSync.giveFiles(selectedFiles)
    }
    contentItem: Column {
        spacing: 14
        GlassText {
            width: parent.width; wrapMode: Text.Wrap
            text: instanceSyncPopup.mode === "share" ? appRoot.tr("Share this instance") : instanceSyncPopup.mode === "receive" ? appRoot.tr("Sync from a code") : instanceSyncPopup.createsInstance ? appRoot.tr("New instance from a list") : appRoot.tr("Sync from a list")
            color: appRoot.ink; font.pixelSize: 20; font.bold: true
        }
        GlassText {
            visible: instanceSyncPopup.phase === "idle"
            width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
            text: instanceSyncPopup.mode === "share"
                  ? appRoot.tr("Sends the game version and the lists you choose below. The other computer downloads the files from Modrinth and CurseForge itself; files on neither site can be sent from here if it accepts. Both computers must be on the same network.")
                  : instanceSyncPopup.createsInstance ? appRoot.tr("Creates a new instance with the shared game version, mod loader and content, and downloads everything.")
                  : appRoot.tr("Compares this instance with the shared one and shows what will change before anything does.")
        }
        // Share: options
        Row {
            visible: instanceSyncPopup.mode === "share" && instanceSyncPopup.phase === "idle"
            spacing: 10; width: parent.width
            GlassText { width: parent.width - 170; height: 34; verticalAlignment: Text.AlignVCenter; text: appRoot.tr("Code expires after (minutes)"); color: appRoot.ink; font.pixelSize: 14 }
            GlassSelect {
                id: syncDuration
                anchors.verticalCenter: parent.verticalCenter
                width: 160
                property string minutes: "5"
                options: ["1", "5", "10"]
                selected: minutes
                onChosen: function(value) { minutes = value }
            }
        }
        Row {
            visible: instanceSyncPopup.mode === "share" && instanceSyncPopup.phase === "idle"
            spacing: 10; width: parent.width
            GlassText { width: parent.width - 83; height: 34; verticalAlignment: Text.AlignVCenter; text: appRoot.tr("Expire after one use"); color: appRoot.ink; font.pixelSize: 14 }
            GlassSwitch { id: syncSingleUse; checked: true }
        }
        Repeater {
            model: instanceSyncPopup.mode === "share" && instanceSyncPopup.phase === "idle" ? instanceSyncPopup.shareKinds : []
            delegate: Row {
                required property string modelData
                spacing: 10; width: instanceSyncPopup.availableWidth
                GlassText { width: parent.width - 83; height: 34; verticalAlignment: Text.AlignVCenter; text: instanceSyncPopup.kindTitles[parent.modelData]; color: appRoot.ink; font.pixelSize: 14 }
                GlassSwitch {
                    checked: instanceSyncPopup.skippedKinds.indexOf(parent.modelData) < 0
                    onToggled: instanceSyncPopup.toggleKind(parent.modelData, checked)
                }
            }
        }
        // Receive: code
        GroupField {
            id: syncCode
            visible: instanceSyncPopup.mode === "receive" && (instanceSyncPopup.phase === "idle" || instanceSyncPopup.phase === "error")
            width: parent.width
            placeholderText: appRoot.tr("6-digit code")
            onAccepted: instanceSync.connectCode(instanceSyncPopup.key, text)
        }
        // Share: the code
        GlassText {
            visible: instanceSyncPopup.phase === "sharing"
            width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: instanceSync.pin.slice(0, 3) + " " + instanceSync.pin.slice(3)
            color: appRoot.ink; font.pixelSize: 44; font.bold: true; font.letterSpacing: 2
        }
        GlassText {
            visible: instanceSyncPopup.phase === "sharing"
            width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
            color: appRoot.muted; font.pixelSize: 13
            text: appRoot.tr("Expires in %1:%2").replace("%1", Math.floor(instanceSync.secondsLeft / 60)).replace("%2", String(instanceSync.secondsLeft % 60).padStart(2, "0"))
                  + "\n" + appRoot.tr("%1 items shared, %2 unavailable").replace("%1", instanceSyncPopup.preview.shared || 0).replace("%2", instanceSyncPopup.preview.unavailableCount || 0)
                  + (instanceSyncPopup.preview.directCount ? "\n" + appRoot.tr("%1 not on Modrinth or CurseForge: sent from this computer if the other side accepts").replace("%1", instanceSyncPopup.preview.directCount) + instanceSyncPopup.unreachableNote : "")
                  + (instanceSyncPopup.preview.background ? "\n" + appRoot.tr("The instance background is sent from this computer") : "")
                  + (instanceSync.address.length ? "\n" + instanceSync.address : "")
        }
        // Receive: review
        Column {
            visible: instanceSyncPopup.phase === "review" && instanceSyncPopup.createsInstance
            width: parent.width; spacing: 2
            GlassText { width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: appRoot.tr("New instance: %1").replace("%1", instanceSyncPopup.preview.name || ""); color: appRoot.ink; font.pixelSize: 14 }
            GlassText { visible: !!instanceSyncPopup.preview.background; width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12; text: appRoot.tr("Includes the instance background") }
            GlassText { width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12; text: (instanceSyncPopup.preview.versions || []).join("\n") }
        }
        Row {
            visible: instanceSyncPopup.phase === "review" && instanceSyncPopup.versionsDiffer && !instanceSyncPopup.createsInstance
            spacing: 10; width: parent.width
            Column {
                width: parent.width - 83; spacing: 2
                GlassText { width: parent.width; text: appRoot.tr("Sync to the shared version"); color: appRoot.ink; font.pixelSize: 14 }
                GlassText {
                    width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12
                    text: (instanceSyncPopup.preview.versions || []).join("\n")
                }
            }
            GlassSwitch {
                checked: !instanceSyncPopup.keepVersions
                onToggled: instanceSyncPopup.keepVersions = !checked
            }
        }
        GlassText {
            visible: instanceSyncPopup.phase === "review" && !instanceSyncPopup.createsInstance && !!instanceSyncPopup.preview.background
            width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
            text: appRoot.tr("Includes the instance background")
        }
        GlassText {
            visible: instanceSyncPopup.phase === "review" && instanceSyncPopup.versionsDiffer && instanceSyncPopup.keepVersions
            width: parent.width; wrapMode: Text.Wrap; color: "#FF9F0A"; font.pixelSize: 13
            text: appRoot.tr("Files made for the shared version may not work on this instance's version.")
        }
        // A large pack lists hundreds of names: every one stays readable by scrolling.
        Flickable {
            id: planList
            layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: planList }
            visible: instanceSyncPopup.phase === "review"
            width: parent.width; height: Math.min(syncPlan.implicitHeight, Math.max(160, appRoot.height - 340))
            contentHeight: syncPlan.implicitHeight; clip: true
            boundsBehavior: appRoot.listEdge
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            Column {
                id: syncPlan
                width: parent.width - 10; spacing: 14
        Repeater {
            model: instanceSyncPopup.phase === "review" ? (instanceSyncPopup.preview.kinds || []) : []
            delegate: Column {
                required property var modelData
                width: syncPlan.width; spacing: 2
                    GlassText { width: parent.width; text: instanceSyncPopup.kindTitles[modelData.kind]; color: appRoot.ink; font.pixelSize: 14 }
                    GlassText {
                        width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12
                        text: {
                            var p = modelData, parts = []
                            if (p.add + p.replace > 0) parts.push(appRoot.tr("%1 to download (%2 MB)").replace("%1", p.add + p.replace).replace("%2", p.megabytes))
                            if (p.replace) parts.push(appRoot.tr("%1 replaced with another version").replace("%1", p.replace))
                            if (p.remove) parts.push(appRoot.tr("%1 extra mods moved to a backup folder").replace("%1", p.remove))
                            if (!instanceSyncPopup.createsInstance || !parts.length) parts.push(appRoot.tr("%1 already match").replace("%1", p.unchanged))
                            return parts.join(" · ")
                        }
                    }
                    GlassText {
                        visible: modelData.unavailable.length > 0
                        width: parent.width; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: "#FF9F0A"; font.pixelSize: 12
                        text: visible ? appRoot.tr("Not available for download, add these yourself: %1").replace("%1", modelData.unavailable.join(", ")) : ""
                    }
            }
        }
                GlassText {
                    visible: text.length > 0
                    width: parent.width; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: appRoot.muted; font.pixelSize: 12
                    text: (instanceSyncPopup.preview.direct || []).join(", ")
                }
            }
        }
        Column {
            visible: instanceSyncPopup.missing.length > 0
            width: parent.width; spacing: 6
            GlassText { width: parent.width; wrapMode: Text.Wrap; text: appRoot.tr("%1 files cannot be downloaded automatically").replace("%1", instanceSyncPopup.missing.length); color: appRoot.ink; font.pixelSize: 14 }
            GlassText { width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12; text: appRoot.tr("Ask your friend for them, or download them from the website, then drop them here. Mods run as programs on this computer: take them only from someone you trust.") }
            Rectangle {
                width: parent.width; height: Math.min(missingRows.implicitHeight, 160); radius: 14; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"
                Flickable {
                    anchors.fill: parent; contentHeight: missingRows.implicitHeight; clip: true; boundsBehavior: appRoot.listEdge
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: missingRows
                        width: parent.width
                        Repeater {
                            model: instanceSyncPopup.missing
                            delegate: Item {
                                id: missingRow
                                required property var modelData
                                required property int index
                                width: missingRows.width; height: 40
                                Rectangle { visible: missingRow.index > 0; x: 14; width: parent.width - 14; height: 1; color: appRoot.hairline }
                                GlassText { x: 14; width: missingSide.x - x - 10; anchors.verticalCenter: parent.verticalCenter; text: missingRow.modelData.name; textFormat: Text.PlainText; elide: Text.ElideMiddle; color: appRoot.ink; font.pixelSize: 13 }
                                Item {
                                    id: missingSide
                                    anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height
                                    width: missingRow.modelData.given ? 18 : missingRow.modelData.page ? missingPage.width : 0
                                    SymbolImage { visible: missingRow.modelData.given; anchors.centerIn: parent; width: 18; height: 18; symbol: visible ? "checkmark" : ""; tint: "#30D158" }
                                    ConnectionButton { id: missingPage; visible: !missingRow.modelData.given && missingRow.modelData.page.length > 0; anchors.verticalCenter: parent.verticalCenter; implicitHeight: 28; text: appRoot.tr("Website"); onClicked: appRoot.openLink(missingRow.modelData.page) }
                                }
                            }
                        }
                    }
                }
                DropArea {
                    id: missingDrop
                    anchors.fill: parent
                    onEntered: function(drag) { drag.accepted = drag.hasUrls }
                    onDropped: function(drop) { drop.accept(Qt.CopyAction); instanceSync.giveFiles(drop.urls) }
                }
                Rectangle { anchors.fill: parent; radius: parent.radius; color: "transparent"; border.width: 2; border.color: appRoot.accent; visible: missingDrop.containsDrag }
            }
            ConnectionButton { text: appRoot.tr("Choose files…"); onClicked: missingDialog.open() }
        }
        // Files neither site has: code from the other computer, so off until chosen.
        Row {
            visible: instanceSyncPopup.phase === "review" && (instanceSyncPopup.preview.direct || []).length > 0
            spacing: 10; width: parent.width
            Column {
                width: parent.width - 83; spacing: 2
                GlassText { width: parent.width; wrapMode: Text.Wrap; text: appRoot.tr("Receive %1 files directly from that computer").replace("%1", (instanceSyncPopup.preview.direct || []).length); color: appRoot.ink; font.pixelSize: 14 }
                GlassText {
                    width: parent.width; wrapMode: Text.Wrap; color: "#FF9F0A"; font.pixelSize: 12
                    text: (instanceSyncPopup.allowDirect
                           ? appRoot.tr("These files are not on Modrinth or CurseForge, and mods run as programs on this computer. Accept them only from a computer you trust.")
                           : appRoot.tr("Without these files the instance may not start.")) + instanceSyncPopup.unreachableNote
                }
            }
            GlassSwitch {
                checked: instanceSyncPopup.allowDirect
                onToggled: instanceSyncPopup.allowDirect = checked
            }
        }
        // Progress
        GlassProgress {
            visible: instanceSyncPopup.phase === "downloading" || instanceSyncPopup.phase === "creating"
            width: parent.width
            value: instanceSyncPopup.phase === "creating" ? prismBridge.installProgress : instanceSync.total > 0 ? instanceSync.completed / instanceSync.total : 0
        }
        GlassText {
            visible: instanceSync.message.length > 0 || instanceSyncPopup.phase === "downloading"
            width: parent.width; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
            text: instanceSyncPopup.phase === "downloading"
                  ? appRoot.tr("Downloading %1 of %2").replace("%1", instanceSync.completed).replace("%2", instanceSync.total)
                  : instanceSync.message
        }
        Flickable {
            id: failureList
            layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: failureList }
            visible: instanceSync.failures.length > 0 && instanceSyncPopup.phase === "error"
            width: parent.width; height: Math.min(syncFailures.implicitHeight, Math.max(160, appRoot.height - 340))
            contentHeight: syncFailures.implicitHeight; clip: true
            boundsBehavior: appRoot.listEdge
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            GlassText {
                id: syncFailures
                width: parent.width - 10; wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: "#FF9F0A"; font.pixelSize: 13
                text: appRoot.tr("Failed: %1").replace("%1", instanceSync.failures.join(", "))
            }
        }
        Row {
            anchors.right: parent.right
            spacing: 10
            ConnectionButton {
                primary: instanceSyncPopup.phase === "done"
                text: instanceSyncPopup.phase === "done" || instanceSyncPopup.phase === "expired" ? appRoot.tr("Done")
                      : instanceSyncPopup.phase === "sharing" ? appRoot.tr("Stop sharing") : appRoot.tr("Cancel")
                onClicked: instanceSyncPopup.close()
            }
            ConnectionButton {
                primary: true
                visible: instanceSyncPopup.mode === "share" && instanceSyncPopup.phase === "idle"
                text: appRoot.tr("Create code")
                onClicked: instanceSync.startShare(instanceSyncPopup.key, Number(syncDuration.minutes), syncSingleUse.checked, instanceSyncPopup.selectedKinds(instanceSyncPopup.shareKinds), instanceSyncPopup.shareBackground, JSON.stringify(appRoot.artworkPlacement(instanceSyncPopup.key)))
            }
            ConnectionButton {
                primary: true
                visible: instanceSyncPopup.mode === "receive" && (instanceSyncPopup.phase === "idle" || instanceSyncPopup.phase === "error")
                text: appRoot.tr("Connect")
                onClicked: instanceSync.connectCode(instanceSyncPopup.key, syncCode.text)
            }
            ConnectionButton {
                primary: true
                visible: instanceSyncPopup.mode === "open" && instanceSyncPopup.phase === "error"
                text: appRoot.tr("Try again")
                onClicked: if (!instanceSync.retry()) instanceSync.openList(instanceSyncPopup.key, instanceSyncPopup.file)
            }
            ConnectionButton {
                primary: true
                visible: instanceSyncPopup.phase === "review"
                text: !instanceSyncPopup.createsInstance ? appRoot.tr("Sync") : instanceSyncPopup.mode === "open" ? appRoot.tr("Create Instance") : appRoot.tr("Create and sync")
                onClicked: instanceSync.apply(!instanceSyncPopup.keepVersions, instanceSyncPopup.allowDirect)
            }
        }
    }
}
