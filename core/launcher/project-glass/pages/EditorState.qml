// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The instance editor's state: the instance it shows, what is being typed there and its logs.
// Everything saves itself. An edit is kept under the instance it was typed for, so it is
// written to that one whatever is shown by then.
Item {
    id: editor
    // The page, once it has been created (InstanceEditorPage.qml).
    property Item page: null
    property string instanceKey: ""
    property string tab: "Overview"
    readonly property bool core: instanceKey.indexOf("prism:") === 0
    readonly property var record: appRoot.instanceRecord(instanceKey)
    readonly property var details: Object.assign({mods: [], resourcePacks: [], shaderPacks: [], worlds: [], screenshots: [], servers: [], components: []},
                                                 core && prismBridge.editorInstanceKey === instanceKey ? prismBridge.editorDetails : {})
    readonly property bool shown: appRoot.activePage === "Instance"
    readonly property bool loaded: shown && core && prismBridge.editorInstanceKey === instanceKey

    function open(key, onTab) {
        instanceKey = key
        tab = onTab || "Overview"
        appRoot.activePage = "Instance"
        prismBridge.watchInstance(core ? key : "")
    }
    function refresh() {
        if (!loaded) return
        prismBridge.refreshEditor()
        readLogs()
    }
    onPageChanged: fill()
    onDetailsChanged: fill()
    onInstanceKeyChanged: leave()
    onShownChanged: if (!shown) leave()
    onTabChanged: { if (page) page.dropFocus(); refresh() }
    onLoadedChanged: if (loaded) readLogs(); else otherLogs = ""
    Connections {
        target: appRoot
        function onClosing() { editor.flush() }
        function onActiveChanged() { if (appRoot.active) editor.readOtherLogs() }
    }

    // ---- Typed text ----
    // Not written yet: instance key → { field: value }. Changed in place; revision tells the bindings.
    property var pending: ({})
    property int revision: 0
    property bool failed: false
    // True for a moment after something was written.
    property bool saved: false
    Timer { id: savedTimer; interval: 1500; onTriggered: editor.saved = false }
    Timer { id: saveTimer; property double since: 0; onTriggered: editor.save() }
    function put(key, patch) {
        pending[key] = Object.assign(pending[key] || {}, patch)
        // A memory value turns the instance's own memory on again.
        if (patch.useDefaultMemory) delete pending[key].memoryMiB
        revision++
    }
    function edit(patch) {
        if (!core) return
        put(instanceKey, patch)
        // Once it has been quiet for a moment, but while someone writes on and on every 3 s as well.
        if (!saveTimer.running || saveTimer.interval > 3000) saveTimer.since = Date.now()
        saveTimer.interval = Math.max(0, Math.min(800, saveTimer.since + 3000 - Date.now())); saveTimer.restart()
    }
    function write(key, patch) { if (key.indexOf("prism:") === 0) { put(key, patch); save() } }
    function save() {
        saveTimer.stop()
        // Taken out first: writing refreshes the instance list, which can lead back here.
        var waiting = pending, unwritten = false, written = false
        pending = ({})
        for (var key in waiting) {
            var patch = waiting[key]
            if (!appRoot.instanceRecord(key)) continue // Deleted meanwhile.
            if (patch.name !== undefined && !patch.name.trim().length) {
                // Never written. It stays in its field until another instance or page is shown.
                if (shown && key === instanceKey) put(key, {name: patch.name})
                delete patch.name
            }
            if (!Object.keys(patch).length) continue
            if (prismBridge.saveEditorSettings(key, patch)) written = true
            else { unwritten = true; put(key, Object.assign(patch, pending[key])) }
        }
        failed = unwritten
        if (unwritten) { saveTimer.interval = 10000; saveTimer.start() }
        else if (written) { saved = true; savedTimer.restart() }
        revision++
        fill()
    }
    // Also what a control still holds back: a value being dragged, a number being typed.
    function flush() { if (page) page.flush(); save() }
    function leave() {
        if (page) page.dropFocus()
        flush()
    }
    // What was entered for the instance shown and is not written yet; undefined: nothing.
    function held(field) {
        revision
        return (pending[instanceKey] || {})[field]
    }
    // Why a field's text is not in force, shown beside it.
    function note(field) {
        var typed = held(field)
        if (typed === undefined) return ""
        if (field === "name" && !typed.trim().length) return appRoot.tr("Enter an instance name")
        return failed ? appRoot.tr("Not saved yet. Trying again…") : ""
    }
    // The fields follow the instance, except the one being typed in and text not written yet.
    function fill() {
        if (!page) return
        for (var name in page.fields) {
            var field = page.fields[name], typed = held(name)
            if (field.activeFocus) continue
            field.text = typed !== undefined ? typed : details[name] || (name === "name" && record ? record.label : "")
        }
    }

    // ---- Logs ----
    readonly property string log: prismBridge.editorLog || ""
    property string otherLogs: ""
    property bool logKeepUpdating: true
    property bool logWrapLines: true
    function readLogs() {
        if (tab === "Minecraft Log") prismBridge.refreshEditorLog()
        else if (tab === "Other Logs") otherLogs = prismBridge.editorOtherLogs()
    }
    // The other logs are read again when a game has ended (a crash report, say) and when the
    // window is used again: watching their folders would go on all through a game.
    readonly property bool running: appRoot.coreInstances.some(function(r) { return r.key === editor.instanceKey && r.running })
    onRunningChanged: if (!running) readOtherLogs()
    function readOtherLogs() { if (loaded && tab === "Other Logs") readLogs() }
    // Windows reports the growth of a file the game holds open late or not at all.
    Timer {
        interval: 1000; repeat: true
        running: editor.loaded && editor.tab === "Minecraft Log" && editor.logKeepUpdating
                 && appRoot.visible && appRoot.visibility !== Window.Minimized
        onTriggered: prismBridge.refreshEditorLog()
    }

    // ---- Files and servers ----
    function toggleAsset(bucket, entry, enabled) { return core && prismBridge.setEditorAssetEnabled(instanceKey, bucket, entry.fileName, enabled) }
    function removeAsset(bucket, entry) { if (core) prismBridge.removeEditorAsset(instanceKey, bucket, entry.fileName) }
    function openAsset(bucket, entry) { if (core) prismBridge.revealEditorAsset(instanceKey, bucket, entry.fileName) }
    function addServer(address) { return core && address.trim().length > 0 && prismBridge.editServer(instanceKey, address.trim(), -1) }
    function removeServer(entry) { if (core) prismBridge.editServer(instanceKey, entry.address || entry.name, entry.index) }
}
