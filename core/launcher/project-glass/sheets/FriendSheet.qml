// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass
import ProjectGlass.Native

// Puts a friend on the Launch page. The Essential mod gives every player one address, whatever
// world they host; so a card is a friend and the instance to join with, not a world.
GlassSheet {
    id: friendSheet
    width: Math.min(420, appRoot.width - 48)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string key: ""
    property var player: null // {id, name, face}
    property bool looking: false
    property string problem: ""
    property bool renaming: false
    // Essential in the instance: "" (not known yet), "there", "missing", "adding"
    property string essential: ""
    property string addProblem: ""
    readonly property string label: { var record = appRoot.instanceRecord(key); return record ? record.label : "" }
    readonly property bool plain: appRoot.instanceTarget(key).loader === "Vanilla"
    function begin(forKey) { set(forKey, null, "", false) }
    function rename(card) { set(card.owner, { id: card.place, name: card.label, face: card.background }, card.label, true) }
    function set(forKey, who, name, again) {
        key = forKey; player = who; looking = false; problem = ""; addProblem = ""; renaming = again; essential = ""; pinned = false
        nameField.text = ""; cardName.text = name
        open()
        if (!again) prismBridge.askEssential(key)
        Qt.callLater(function() { (again ? cardName : nameField).forceActiveFocus() })
    }
    function find() { if (looking || !nameField.text.trim()) return; problem = ""; looking = true; players.find(nameField.text) }
    // Essential goes on being added after the sheet has gone: only without a pin it is not wanted.
    property bool pinned: false
    function pin() { pinned = true; appRoot.pinFriend(key, player.id, cardName.text.trim() || player.name, player.face); close() }
    onClosed: { players.stop(); if (essential === "adding" && !pinned) { essential = ""; prismBridge.cancelInstall() } }
    Connections {
        target: players
        function onFound(asked, who, problem) {
            if (!friendSheet.looking || asked !== nameField.text) return
            friendSheet.looking = false; friendSheet.problem = problem
            if (!problem) { friendSheet.player = who; cardName.text = who.name }
        }
    }
    function check() {
        if (essential !== "adding") return
        if (prismBridge.batchWaits) { essential = ""; close(); batchSheet.open(); return }
        if (prismBridge.installing) return
        if (prismBridge.status !== appRoot.tr("Installation complete")) addProblem = prismBridge.status
        essential = ""
        Qt.callLater(function() { prismBridge.askEssential(friendSheet.key) })
    }
    Connections {
        target: prismBridge
        function onEssentialKnown(key, there) { if (key === friendSheet.key && friendSheet.essential !== "adding") friendSheet.essential = there ? "there" : "missing" }
        function onChanged() { friendSheet.check() }
        function onBatchChanged() { friendSheet.check() }
    }
    contentItem: ColumnLayout {
        spacing: 14
        ColumnLayout {
            Layout.fillWidth: true; spacing: 3
            GlassText { Layout.fillWidth: true; text: friendSheet.renaming ? appRoot.tr("Name on the card") : appRoot.tr("Pin a friend's world"); color: appRoot.ink; font.pixelSize: 20; font.bold: true; wrapMode: Text.Wrap }
            GlassText {
                visible: !friendSheet.renaming
                Layout.fillWidth: true; color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap; textFormat: Text.PlainText
                text: appRoot.tr("Double-click the card to start “%1” and join the world your friend is hosting. This uses the Essential mod, which both of you need.").replace("%1", friendSheet.label)
            }
        }
        RowLayout {
            visible: !friendSheet.renaming && !friendSheet.player
            Layout.fillWidth: true; spacing: 10
            GroupField { id: nameField; Layout.fillWidth: true; placeholderText: appRoot.tr("Your friend's Minecraft name"); maximumLength: 16; enabled: !friendSheet.looking; onAccepted: friendSheet.find(); onTextEdited: friendSheet.problem = "" }
        }
        GlassProgress { visible: friendSheet.looking; Layout.fillWidth: true; indeterminate: true }
        GlassText { visible: friendSheet.problem.length > 0; Layout.fillWidth: true; text: friendSheet.problem; color: appRoot.warningColor; font.pixelSize: 13; wrapMode: Text.Wrap }
        RowLayout {
            visible: !!friendSheet.player
            Layout.fillWidth: true; spacing: 12
            Item {
                Layout.preferredWidth: 44; Layout.preferredHeight: 44
                layer.enabled: true; layer.smooth: true
                layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
                layer.effect: ContinuousClip { radius: 10 }
                Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#7C8DB0" } GradientStop { position: 1; color: "#4A5775" } } }
                Image { id: friendFace; anchors.fill: parent; source: friendSheet.player ? friendSheet.player.face : ""; sourceSize: Qt.size(64, 64); smooth: false }
                SymbolImage { anchors.centerIn: parent; width: 24; height: 24; visible: String(friendFace.source) === ""; symbol: visible ? "person.crop.circle" : ""; tint: "white" }
            }
            GroupField { id: cardName; Layout.fillWidth: true; placeholderText: appRoot.tr("Name on the card"); maximumLength: 40; onAccepted: friendSheet.pin() }
            ConnectionButton { visible: !friendSheet.renaming; text: appRoot.tr("Someone else"); onClicked: { friendSheet.player = null; nameField.text = ""; nameField.forceActiveFocus() } }
        }
        Rectangle {
            visible: !friendSheet.renaming
            Layout.fillWidth: true; Layout.preferredHeight: needs.implicitHeight + 24
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"
            ColumnLayout {
                id: needs
                x: 16; y: 12; width: parent.width - 32; spacing: 8
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        GlassText { Layout.fillWidth: true; text: appRoot.tr("Essential in this instance"); color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight }
                        GlassText {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; font.pixelSize: 12
                            color: friendSheet.essential === "missing" || friendSheet.addProblem.length ? appRoot.warningColor : appRoot.muted
                            text: friendSheet.essential === "adding" ? prismBridge.status : friendSheet.addProblem.length && friendSheet.essential !== "there" ? friendSheet.addProblem
                                : friendSheet.essential === "there" ? appRoot.tr("Installed") : friendSheet.essential === "" ? appRoot.tr("Checking…")
                                : friendSheet.plain ? appRoot.tr("Not possible without a mod loader. Add one under Edit › Version.") : appRoot.tr("Not installed yet")
                        }
                    }
                    SymbolImage { visible: friendSheet.essential === "there"; Layout.preferredWidth: 18; Layout.preferredHeight: 18; symbol: visible ? "checkmark" : ""; tint: "#30D158" }
                    ConnectionButton {
                        visible: friendSheet.essential === "missing" && !friendSheet.plain; enabled: !prismBridge.installing; text: appRoot.tr("Add")
                        onClicked: {
                            friendSheet.addProblem = ""
                            if (!prismBridge.installBatch(friendSheet.key, [{ category: "Mods", provider: "Modrinth", projectId: "k2ZPuTBm", slug: "essential", name: "Essential", icon: "" }], true, true)) { friendSheet.addProblem = prismBridge.status; return }
                            friendSheet.essential = "adding"; friendSheet.check()
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: appRoot.hairline }
                GlassText { Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12
                    text: appRoot.tr("You get in while your friend hosts a world with Essential that they have added you to, and your game version and mods match theirs. The launcher cannot see whether they are hosting.") }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: friendSheet.close() }
            ConnectionButton { visible: !friendSheet.player; primary: true; enabled: !friendSheet.looking && nameField.text.trim().length > 0; text: appRoot.tr("Find"); onClicked: friendSheet.find() }
            ConnectionButton { visible: !!friendSheet.player; primary: true; text: friendSheet.renaming ? appRoot.tr("Done") : appRoot.tr("Pin"); onClicked: friendSheet.pin() }
        }
    }
}
