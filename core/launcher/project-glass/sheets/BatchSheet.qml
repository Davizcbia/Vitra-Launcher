// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// Several downloads at once: each with its version and how far it is, and what the user has to
// decide. It rises from the bar at the bottom and goes back there; closed, the download goes on.
GlassSheet {
    id: batchSheet
    width: Math.min(500, appRoot.width - 48)
    height: Math.min(appRoot.height - 60, contentItem.implicitHeight + 2 * padding)
    Behavior on height { enabled: batchSheet.opened && !glassTuning.reducedMotion; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    transformOrigin: Popup.Bottom
    readonly property bool working: prismBridge.batchRunning
    readonly property bool asks: prismBridge.batchWaits
    readonly property string target: { var record = appRoot.instanceRecord(prismBridge.batchInstance || appRoot.selectedId); return record ? record.label : "" }
    property int done: 0
    property int kept: 0 // the installed version stays
    property int failed: 0
    property int manual: 0
    property int clashes: 0
    enter: glassTuning.reducedMotion ? null : growIn
    exit: glassTuning.reducedMotion ? null : shrinkAway
    readonly property Transition growIn: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: 0.86; to: 1; duration: 340; easing.type: Easing.OutExpo }
        }
    }
    readonly property Transition shrinkAway: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; to: 0; duration: 160; easing.type: Easing.InCubic }
            NumberAnimation { property: "scale"; to: 0.9; duration: 180; easing.type: Easing.InCubic }
        }
    }
    onClosed: { if (!working) { prismBridge.clearBatch(); basket.target = "" } Qt.callLater(appRoot.runQuickJobs) }
    // The rows keep their items: a new list each time would build them all again.
    ListModel { id: rows }
    function sync() {
        var list = prismBridge.batchRows, d = 0, k = 0, f = 0, m = 0, c = 0
        for (var i = 0; i < list.length; i++) {
            var r = list[i], at = i
            while (at < rows.count && rows.get(at).key !== r.key) at++
            if (at < rows.count) {
                if (at !== i) rows.move(at, i, 1)
                var old = rows.get(i)
                ;["name", "icon", "version", "phase", "note", "progress", "needed"].forEach(function(k) { if (old[k] !== r[k]) rows.setProperty(i, k, r[k]) })
            } else rows.insert(i, { key: r.key, name: r.name, icon: r.icon, version: r.version, phase: r.phase, note: r.note, progress: r.progress, needed: r.needed })
            if (r.phase === "done") d++; else if (r.phase === "kept") k++; else if (r.phase === "failed") f++; else if (r.phase === "manual") m++; else if (r.phase === "clash") c++
        }
        if (rows.count > list.length) rows.remove(list.length, rows.count - list.length)
        done = d; kept = k; failed = f; manual = m; clashes = c
    }
    Component.onCompleted: sync()
    Connections { target: prismBridge; function onBatchChanged() { batchSheet.sync() } }
    readonly property string title: working ? (clashes ? appRoot.tr("These do not work together") : manual ? appRoot.tr("Download from the website") : appRoot.tr("Downloading"))
                                            : failed && !done ? appRoot.tr("Not installed") : failed ? appRoot.tr("Partly installed") : done ? appRoot.tr("Installed") : kept ? appRoot.tr("Nothing was changed") : appRoot.tr("Cancelled")
    readonly property string text: working ? (clashes ? appRoot.tr("No version was found that fits. Skip one of them, or install them as they are. Nothing in the instance has changed yet.")
                                              : manual ? appRoot.tr("Open the page and download the file there. The launcher finds it in your Downloads folder and goes on by itself.")
                                              : appRoot.tr("For %1").replace("%1", target) + " · " + prismBridge.status)
                                           : target
    contentItem: ColumnLayout {
        spacing: 14
        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            GlassText { Layout.fillWidth: true; text: batchSheet.title; color: appRoot.ink; font.pixelSize: 20; font.bold: true; elide: Text.ElideRight }
            GlassText { Layout.fillWidth: true; text: batchSheet.text; color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        }
        GlassText { visible: !batchSheet.working && prismBridge.batchMissing.length > 0; Layout.fillWidth: true; text: prismBridge.batchMissing; color: appRoot.warningColor; font.pixelSize: 12; wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight }
        GlassProgress { visible: batchSheet.working && !batchSheet.asks; Layout.fillWidth: true; value: prismBridge.installProgress; indeterminate: prismBridge.installProgress <= 0 }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, Math.max(120, appRoot.height - 300))
            clip: true; boundsBehavior: appRoot.listEdge
            layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: list }
            model: rows; spacing: 2
            ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
            add: Transition { enabled: batchSheet.opened && !glassTuning.reducedMotion; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 } }
            remove: Transition { enabled: !glassTuning.reducedMotion; NumberAnimation { property: "opacity"; to: 0; duration: 160 } }
            displaced: Transition { enabled: !glassTuning.reducedMotion; NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutCubic } }
            delegate: Item {
                id: row
                required property string key
                required property string name
                required property string icon
                required property string version
                required property string phase
                required property string note
                required property real progress
                required property bool needed
                width: list.width; height: Math.max(52, words.implicitHeight + 16)
                Rectangle {
                    id: tile
                    anchors.verticalCenter: parent.verticalCenter
                    width: 36; height: 36; radius: 9; color: appRoot.darkMode ? "#1AFFFFFF" : "#14000000"
                    NetPicture { anchors.fill: parent; address: row.icon; edge: 96; fillMode: Image.PreserveAspectFit }
                }
                Column {
                    id: words
                    anchors.left: tile.right; anchors.leftMargin: 12
                    anchors.right: tail.left; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter; spacing: 2
                    GlassText { width: parent.width; text: row.name; color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight }
                    GlassText {
                        width: parent.width; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12
                        visible: text.length > 0
                        text: [row.version, row.needed ? appRoot.tr("Required by another one") : ""].filter(function(t) { return t.length > 0 }).join(" · ")
                    }
                    GlassText {
                        width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; maximumLineCount: 4; elide: Text.ElideRight
                        visible: text.length > 0 && row.phase !== "manual"
                        text: row.note; color: row.phase === "failed" || row.phase === "clash" ? appRoot.warningColor : appRoot.muted
                    }
                    Item { visible: row.phase === "manual"; width: 1; height: 4 }
                    Row {
                        visible: row.phase === "manual"; spacing: 8
                        property bool copied: false
                        GroupButton { text: appRoot.tr("Open page"); onClicked: appRoot.openLink(prismBridge.batchPage(row.key)) }
                        GroupButton { text: parent.copied ? appRoot.tr("Copied") : appRoot.tr("Copy link"); onClicked: { macWindowMetrics.copyText(prismBridge.batchPage(row.key)); parent.copied = true } }
                        GroupButton { visible: !row.needed; text: appRoot.tr("Skip"); onClicked: prismBridge.skipBatchItem(row.key) }
                    }
                }
                Row {
                    id: tail
                    anchors.right: parent.right; anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    GroupButton { visible: row.phase === "clash" && !row.needed; anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr("Skip"); onClicked: prismBridge.skipBatchItem(row.key) }
                    ProgressRing {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.phase !== "clash"
                        value: row.progress
                        phase: row.phase === "done" || row.phase === "kept" ? row.phase : row.phase === "failed" ? "failed" : row.phase === "ready" || row.phase === "checking" ? "ready" : row.phase === "downloading" ? "running" : "waiting"
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { visible: batchSheet.working; enabled: !prismBridge.batchPlacing; text: appRoot.tr("Cancel"); onClicked: { prismBridge.cancelInstall(); batchSheet.close() } }
            Item { Layout.fillWidth: true }
            ConnectionButton { visible: batchSheet.clashes > 0; text: appRoot.tr("Install anyway"); onClicked: prismBridge.installBatchAnyway() }
            ConnectionButton { primary: !batchSheet.asks; text: batchSheet.working ? appRoot.tr("Hide") : appRoot.tr("Done"); onClicked: batchSheet.close() }
        }
    }
}
