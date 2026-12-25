// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Download page › Select: the projects picked to be downloaded together, and what becomes of
// them (BatchInstall.h). The launch bar turns into the bar for it (LaunchBar.qml), the
// cards carry a check mark each (DownloadCard.qml), the progress has a sheet (BatchSheet.qml).
QtObject {
    id: basket
    // One basket for mods, resource packs and shaders: another category changes nothing in it.
    property bool open: false
    property var items: []
    property bool listed: false   // the bar shows them all (BasketList.qml)
    readonly property bool unfolded: listed && shown && items.length > 0
    readonly property var counts: { var n = {}; items.forEach(function(e) { n[e.category] = (n[e.category] || 0) + 1 }); return n }
    readonly property var lookup: { var keys = {}; items.forEach(function(e) { keys[appRoot.favoriteKey(e)] = true }); return keys }
    readonly property bool possible: appRoot.quickReady && ["Mods", "Resource packs", "Shaders"].indexOf(appRoot.downloadCategory) >= 0
    readonly property bool here: appRoot.activePage === "Download" && !appRoot.downloadSelection
    readonly property bool shown: open && here
    // Downloading: its own rows by project, for the instance they are for.
    property bool running: false
    property string target: ""
    property int count: 0
    property var pictures: []   // the last few icons, for the bar
    // The same of the download that runs: others can be picked meanwhile.
    property int runningCount: 0
    property var runningPictures: []
    readonly property var states: {
        var found = {}
        if (target && target === prismBridge.batchInstance) prismBridge.batchRows.forEach(function(r) { found[r.key] = r })
        return found
    }
    function can(entry) { return appRoot.canQuickDownload(entry) && !appRoot.isInstalled(entry) }
    function has(entry) { return !!entry && !!lookup[appRoot.favoriteKey(entry)] }
    function toggle(entry) {
        if (has(entry)) remove(appRoot.favoriteKey(entry))
        else if (can(entry)) { items = items.concat([JSON.parse(JSON.stringify(entry))]); show() }
    }
    function remove(key) {
        items = items.filter(function(e) { return appRoot.favoriteKey(e) !== key })
        if (items.length) show(); else listed = false
    }
    function show() { pictures = items.slice(-3).map(function(e) { return e.icon || "" }); count = items.length }
    function begin(entry) {
        if (!possible) { appRoot.notify(appRoot.tr("Select"), appRoot.tr("Select a stopped, installed instance first.")); return }
        open = true
        if (entry && !has(entry)) toggle(entry)
    }
    function close() { open = false; listed = false; items = [] }
    function download() {
        if (!items.length || prismBridge.installing) return
        show()
        var chosen = items
        target = appRoot.selectedId
        if (!prismBridge.installBatch(target, chosen, appRoot.fitDownloads, appRoot.addRequiredMods)) {
            target = ""
            appRoot.notify(appRoot.tr("Download"), prismBridge.status)
            return
        }
        runningCount = chosen.length; runningPictures = pictures
        running = prismBridge.batchRunning
        close()
        batchSheet.open()
    }
    // An installation that was started elsewhere (updates, an upgraded instance) is shown the same way.
    property bool expected: false
    function follow() { expected = true; bridge.onBatchChanged() }
    // Another instance: what does not go into that one is let go; again once it is known what it has.
    function sift() {
        if (items.length) items = items.filter(function(e) { return e.category === appRoot.downloadCategory ? can(e) : appRoot.canQuickDownload(e) })
        if (items.length) show(); else listed = false
        if (open && !appRoot.quickReady) close()
    }
    property Connections watch: Connections {
        target: appRoot
        function onSelectedIdChanged() { Qt.callLater(basket.sift) }
        function onInstalledContentChanged() { if (basket.items.length) Qt.callLater(basket.sift) }
    }
    property bool live: false
    property Connections bridge: Connections {
        target: prismBridge
        function onBatchChanged() {
            var was = basket.live
            basket.live = prismBridge.batchRunning
            if (basket.expected && basket.live) { basket.expected = false; batchSheet.open() }
            if (basket.asks !== prismBridge.batchWaits) basket.asks = prismBridge.batchWaits
            if (was && !basket.live) basket.ended()
        }
    }
    // With the sheet open it says how it went. Else what went wrong is told here, and nothing is kept.
    function ended() {
        var own = running
        running = false
        if (batchSheet.shown) return
        var failed = prismBridge.batchRows.filter(function(r) { return r.phase === "failed" }), lines = []
        if (own && failed.length) lines.push(appRoot.tr("Not installed: %1").replace("%1", failed.map(function(r) { return r.name }).join(", ")))
        if (prismBridge.batchMissing) lines.push(prismBridge.batchMissing)
        if (lines.length) appRoot.notify(appRoot.tr("Download"), lines.join("\n"))
        if (own) Qt.callLater(function() { if (!basket.running && !batchSheet.shown) { basket.target = ""; prismBridge.clearBatch() } })
    }
    // Something only the user can decide, or do in the browser.
    property bool asks: false
    onAsksChanged: if (asks && !batchSheet.shown) batchSheet.open()
}
