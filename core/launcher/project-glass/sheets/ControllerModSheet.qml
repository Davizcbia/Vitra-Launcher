// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../DownloadLogic.js" as Logic
import ProjectGlass
import ProjectGlass.Native

// A game started with a controller, and no mod in it that reads one: Minecraft does not by
// itself. The first of the known mods that runs on this instance is offered, and put in with
// what it requires; then the game starts. "Start without it" is remembered for the instance.
GlassSheet {
    id: controllerModSheet
    width: Math.min(360, appRoot.width - 48)
    padding: 18
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string key: ""
    // looking, found, none (nothing fits), offline, plain (no mod loader), installing, failed
    property string phase: "looking"
    property var offer: null
    property string problem: ""
    property int run: 0
    property bool eager: false // "Download" was pressed before one was found
    readonly property var known: [
        { provider: "Modrinth", projectId: "DOUdJVEm", slug: "controlify", name: "Controlify", loaders: ["Fabric", "Quilt", "NeoForge"] },
        { provider: "Modrinth", projectId: "bXX9h73M", slug: "midnightcontrols", name: "MidnightControls", loaders: ["Fabric", "Quilt", "NeoForge"] },
        { provider: "CurseForge", projectId: "317269", slug: "controllable", name: "Controllable", loaders: ["Forge", "NeoForge", "Fabric"] }]
    readonly property string label: { var record = appRoot.instanceRecord(key); return record ? record.label : "" }
    function show(forKey) {
        key = forKey; problem = ""; offer = null
        phase = appRoot.instanceTarget(key).loader === "Vanilla" ? "plain" : "looking"
        appRoot.bringWindowForward(); open()
        if (phase === "looking") look()
    }
    function look() {
        phase = "looking"; eager = false
        var target = appRoot.instanceTarget(key), mine = ++run, unanswered = false
        var list = known.filter(function(k) { return k.loaders.indexOf(target.loader) >= 0 && (k.provider !== "CurseForge" || downloadData.curseForgeKey) })
        function next(i) {
            if (mine !== run) return
            if (i >= list.length) { phase = unanswered ? "offline" : "none"; return }
            var one = list[i], curse = one.provider === "CurseForge"
            var url = curse ? Logic.curseForgeFilesUrl(downloadData.curseForgeBase, one.projectId, "Mods", target.loader, target.game)
                            : Logic.modrinthFittingUrl(downloadData.modrinthBase, one.projectId, target.loader, target.game)
            downloadData.request("controllerMod", url, function(error, data) {
                if (mine !== run) return
                var files = curse ? data && data.data : data
                if (error) unanswered = true
                else if (Array.isArray(files) && files.length) { offer = one; phase = "found"; if (eager) install(); return }
                next(i + 1)
            })
        }
        next(0)
    }
    function start(remember) { if (leaving) return; var it = key; run++; close(); if (remember) appRoot.rememberNoControllerMod(it); appRoot.startNow(it) }
    function install() {
        problem = ""
        if (!prismBridge.installBatch(key, [{ category: "Mods", provider: offer.provider, projectId: offer.projectId, slug: offer.slug, name: offer.name, icon: "" }], true, true)) {
            problem = prismBridge.status; phase = "failed"; return
        }
        phase = "installing"
        check() // It can have ended by now.
    }
    function check() {
        if (phase !== "installing") return
        // Something only the user can decide: the sheet for that takes over, and the game waits for them.
        if (prismBridge.batchWaits) { phase = "found"; close(); batchSheet.open(); return }
        if (prismBridge.installing) return
        if (prismBridge.status === appRoot.tr("Installation complete")) { phase = "found"; Qt.callLater(start, false) } // The installation is still putting its things away.
        else if (prismBridge.status === appRoot.tr("Installation cancelled")) phase = "found"
        else { problem = prismBridge.status; phase = "failed" }
    }
    Connections { target: prismBridge; function onChanged() { controllerModSheet.check() } function onBatchChanged() { controllerModSheet.check() } }
    // Put away while it loads: then it is not wanted.
    onClosed: { run++; downloadData.cancel("controllerMod"); if (phase === "installing") { phase = "found"; prismBridge.cancelInstall() } }

    readonly property string text: phase === "plain" ? appRoot.tr("“%1” has no mod loader, so it cannot take a controller mod. A loader can be added under Edit › Version.").replace("%1", label)
        : phase === "looking" ? appRoot.tr("There is no controller mod in “%1”. Looking for one that fits…").replace("%1", label)
        : phase === "none" ? appRoot.tr("There is no controller mod in “%1”, and none was found for this version. A program that turns the controller into keys and a mouse, like Steam Input, still works.").replace("%1", label)
        : phase === "offline" ? appRoot.tr("There is no controller mod in “%1”, and the download sites cannot be reached right now.").replace("%1", label)
        : phase === "installing" ? prismBridge.status
        : phase === "failed" ? problem
        : appRoot.tr("There is no controller mod in “%1”. %2 fits this version and can be added now, with what it requires.").replace("%1", label).replace("%2", offer ? offer.name : "")
    contentItem: ColumnLayout {
        spacing: 6
        Rectangle {
            Layout.leftMargin: 12; Layout.topMargin: 6; Layout.bottomMargin: 6
            Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 11; color: "#30D158"
            SymbolImage { anchors.centerIn: parent; width: 27; height: 27; symbol: "gamecontroller"; tint: "white" }
        }
        GlassText { Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12; text: controllerModSheet.phase === "installing" ? appRoot.tr("Adding %1").replace("%1", controllerModSheet.offer.name) : controllerModSheet.phase === "failed" ? appRoot.tr("Not installed") : appRoot.tr("The controller may not work in the game"); color: appRoot.ink; font.pixelSize: 17; font.bold: true; wrapMode: Text.Wrap }
        GlassText { Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12; text: controllerModSheet.text; color: controllerModSheet.phase === "failed" ? appRoot.warningColor : appRoot.muted; font.pixelSize: 14; lineHeight: 1.12; wrapMode: Text.Wrap; maximumLineCount: 7; elide: Text.ElideRight }
        GlassProgress {
            visible: controllerModSheet.phase === "installing" || controllerModSheet.phase === "looking"
            Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12; Layout.topMargin: 8
            value: prismBridge.installProgress; indeterminate: controllerModSheet.phase === "looking" || prismBridge.installProgress <= 0
        }
        // One under the other, the wanted one first.
        ColumnLayout {
            Layout.fillWidth: true; Layout.topMargin: 14; spacing: 8
            AlertButton {
                visible: ["looking", "found", "failed"].indexOf(controllerModSheet.phase) >= 0
                // Never off while it looks: the focus would go to the next one, and stay there.
                primary: true; enabled: !prismBridge.installing
                text: controllerModSheet.phase === "failed" ? appRoot.tr("Try again") : appRoot.tr("Download and start")
                Pad.first: true
                onClicked: if (controllerModSheet.offer) controllerModSheet.install(); else controllerModSheet.eager = true
            }
            AlertButton { visible: controllerModSheet.phase === "offline"; primary: true; text: appRoot.tr("Try again"); onClicked: controllerModSheet.look() }
            AlertButton { visible: controllerModSheet.phase !== "installing"; text: appRoot.tr("Start without it"); onClicked: controllerModSheet.start(controllerModSheet.phase !== "offline" && controllerModSheet.phase !== "looking") }
            AlertButton { text: appRoot.tr("Cancel"); onClicked: controllerModSheet.phase === "installing" ? prismBridge.cancelInstall() : controllerModSheet.close() }
        }
        GlassText {
            visible: controllerModSheet.phase === "found" || controllerModSheet.phase === "none" || controllerModSheet.phase === "plain"
            Layout.fillWidth: true; Layout.topMargin: 4; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12
            text: appRoot.tr("Started without it, this instance does not ask again.")
        }
    }
}
