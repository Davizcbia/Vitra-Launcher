// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass
import "../DownloadLogic.js" as DownloadLogic

// Instance editor › Version › Upgrade Minecraft…: a copy of the instance for another version of the
// game, with its mods. What becomes of each mod is shown first (PrismBridge.checkUpgrade).
GlassSheet {
    id: upgradeSheet
    property string key: ""
    property string loader: ""
    property string game: ""
    property string target: ""
    property string loaderVersion: ""
    property bool loaderBusy: false
    property string error: ""
    property bool started: false
    readonly property var check: prismBridge.upgradeCheck
    readonly property bool checked: check.key === key && check.game === target && !check.busy && !check.error
    readonly property var choices: downloadData.quickVersions.filter(function(v) { return DownloadLogic.compareGame(v, upgradeSheet.game) > 0 })
    onChoicesChanged: if (visible && !target && choices.length) choose(choices[0])
    function show(instance, name, minecraft) {
        key = instance; loader = name; game = minecraft; target = ""; error = ""; started = false; loaderVersion = ""
        downloadData.loadQuickVersions(false)
        open()
        if (choices.length) choose(choices[0])
    }
    function choose(version) {
        target = version; error = ""; loaderVersion = ""; loaderBusy = loader !== "Vanilla"
        if (loaderBusy) downloadData.loadLoaderVersions("upgrade", loader, version, function(problem, rows) {
            if (upgradeSheet.target !== version) return
            loaderBusy = false; error = problem
            if (rows.length) loaderVersion = rows[0].loaderVersion
            else if (!problem) error = appRoot.tr("%1 has no version for Minecraft %2 yet.").replace("%1", loader).replace("%2", version)
        })
        prismBridge.checkUpgrade(key, version)
    }
    function begin() {
        error = prismBridge.upgradeInstance(key, loaderVersion, appRoot.fitDownloads, appRoot.addRequiredMods)
        started = !error.length
        if (started) basket.follow() // Its downloads are listed as any others.
    }
    width: Math.min(460, appRoot.width - 48)
    height: Math.min(appRoot.height - 60, contentItem.implicitHeight + 2 * padding)
    closePolicy: started ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onClosed: { if (!started) prismBridge.dropUpgrade(); started = false }
    Connections {
        target: prismBridge
        // From here on the list of downloads shows how far it is.
        function onBatchChanged() { if (upgradeSheet.started && prismBridge.batchRunning) upgradeSheet.close() }
        function onUpgradeEnded(made, good, text) {
            if (!upgradeSheet.started) return
            upgradeSheet.started = false
            if (good || made) { upgradeSheet.close(); return }
            // Nothing was made: ready for another try.
            upgradeSheet.error = text
            prismBridge.checkUpgrade(upgradeSheet.key, upgradeSheet.target)
        }
    }
    component Line: RowLayout {
        id: line
        property int count: 0
        property string text: ""
        property color tint: appRoot.ink
        visible: count > 0
        Layout.fillWidth: true; spacing: 10
        GlassText { Layout.preferredWidth: 34; text: line.count; color: line.tint; font.pixelSize: 15; font.bold: true; horizontalAlignment: Text.AlignRight }
        GlassText { Layout.fillWidth: true; text: line.text; color: appRoot.ink; font.pixelSize: 14; wrapMode: Text.Wrap }
    }
    // Not the layout itself: with the height that the sheet gives it, it does not tell when it wants another.
    contentItem: Item {
        implicitHeight: column.implicitHeight
        ColumnLayout {
            id: column
            width: parent.width; spacing: 14
            ColumnLayout {
                Layout.fillWidth: true; spacing: 4
                GlassText { Layout.fillWidth: true; text: appRoot.tr("Upgrade Minecraft"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
                GlassText { Layout.fillWidth: true; text: appRoot.tr("A copy is made for the new version, with its worlds and settings. This instance stays as it is."); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 10; visible: !upgradeSheet.started
                GlassText { Layout.fillWidth: true; text: upgradeSheet.game + "  →"; color: appRoot.ink; font.pixelSize: 15 }
                GlassSelect { Layout.preferredWidth: 190; enabled: upgradeSheet.choices.length > 0; options: upgradeSheet.choices; selected: upgradeSheet.target; onChosen: function(value) { upgradeSheet.choose(value) } }
            }
            GlassText { visible: !upgradeSheet.choices.length; Layout.fillWidth: true; text: downloadData.quickVersionsBusy ? appRoot.tr("Loading Minecraft versions…") : downloadData.quickVersionsError || appRoot.tr("This is the newest version."); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
            GlassProgress { visible: upgradeSheet.started || !!upgradeSheet.check.busy; Layout.fillWidth: true; indeterminate: !upgradeSheet.started || prismBridge.installProgress <= 0; value: prismBridge.installProgress }
            GlassText { visible: text.length > 0; Layout.fillWidth: true; text: upgradeSheet.started ? prismBridge.status : upgradeSheet.check.busy ? upgradeSheet.check.status || "" : ""; color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
            ColumnLayout {
                visible: upgradeSheet.checked && !upgradeSheet.started
                Layout.fillWidth: true; spacing: 6
                Line { count: upgradeSheet.check.newer || 0; text: appRoot.tr("mods have a version for it"); tint: "#34C759" }
                Line { count: upgradeSheet.check.fits || 0; text: appRoot.tr("mods work with it as they are"); tint: "#34C759" }
                Line { count: (upgradeSheet.check.missing || []).length; text: appRoot.tr("mods have none yet and are switched off in the copy"); tint: appRoot.warningColor }
                Line { count: (upgradeSheet.check.unknown || []).length; text: appRoot.tr("files are not known and are switched off, unless they say that they run there"); tint: appRoot.warningColor }
                GlassText {
                    readonly property var names: (upgradeSheet.check.missing || []).concat(upgradeSheet.check.unknown || [])
                    visible: names.length > 0; Layout.fillWidth: true; Layout.leftMargin: 44
                    text: names.join(", "); color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 6; elide: Text.ElideRight
                }
            }
            GlassText { visible: text.length > 0; Layout.fillWidth: true; text: upgradeSheet.error || upgradeSheet.check.error || ""; color: appRoot.warningColor; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: 6; elide: Text.ElideRight }
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                Item { Layout.fillWidth: true }
                ConnectionButton { text: appRoot.tr("Cancel"); enabled: !upgradeSheet.started || prismBridge.canCancelInstall; onClicked: { if (upgradeSheet.started) prismBridge.cancelInstall(); else upgradeSheet.close() } }
                ConnectionButton {
                    primary: true; visible: !upgradeSheet.started; text: appRoot.tr("Copy and Upgrade")
                    enabled: upgradeSheet.checked && !upgradeSheet.loaderBusy && (upgradeSheet.loader === "Vanilla" || upgradeSheet.loaderVersion.length > 0) && !prismBridge.installing
                    onClicked: upgradeSheet.begin()
                }
            }
        }
    }
}
