// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import ProjectGlass

EditorGlassPane {
    id: assetList
    property string bucket: "mods"
    readonly property var entries: editor.details[bucket]||[]
    readonly property string instanceKey: editor.instanceKey
    readonly property string query: assetSearch.text.trim().toLowerCase()
    readonly property var matchingEntries: query.length ? entries.filter(function(entry) {
        return [entry.name, entry.fileName, entry.version].some(function(value) {
            return String(value || "").toLowerCase().includes(assetList.query)
        })
    }) : entries
    onInstanceKeyChanged: { kept = null; assetSearch.clear() }
    readonly property ListView view: appRoot.customWindowChrome ? windowsAssetList : nativePane.item ? nativePane.item.viewport : null
    // The page may be let go while another one is open: made again for the same instance, the
    // search and the place are as they were.
    property var kept: null
    Component.onCompleted: {
        var left = appRoot.pagePlaces["editor " + bucket]
        if (left && left.of === instanceKey) { kept = left; assetSearch.text = left.search; restorePlace() }
    }
    function restorePlace() {
        if (!kept || !view || shownKey !== instanceKey || shownQuery !== query) return
        view.forceLayout()
        view.contentY = view.originY + Math.max(-view.topMargin, Math.min(kept.y, view.contentHeight + view.bottomMargin - view.height))
        kept = null
    }
    // The rows shown, brought in line one by one: a new model would build them all again and
    // go back to the top whenever a file is switched on or off, or a name is read later.
    ListModel { id: assetRows }
    property var shownRows: []
    property string shownKey: ""
    property string shownQuery: ""
    onMatchingEntriesChanged: syncRows()
    onVisibleChanged: {
        if (!visible && view && shownKey && shownKey === instanceKey)
            appRoot.pagePlaces["editor " + bucket] = { of: instanceKey, search: assetSearch.text, y: view.contentY - view.originY }
        syncRows()
    }
    function syncRows() {
        // Nothing yet for this instance: the rows stay, so coming back to the page finds its place.
        if (!visible || (editor.core && prismBridge.editorInstanceKey !== instanceKey)) return
        var sameKey = shownKey === instanceKey, sameQuery = shownQuery === query
        if (!sameKey) { assetRows.clear(); shownRows = [] }
        shownKey = instanceKey; shownQuery = query
        var used = {}
        var wanted = matchingEntries.map(function(entry) {
            // Switched off, a file ends in ".disabled" but is still the same row.
            var id = entry.fileName.replace(/\.disabled$/i, "")
            if (used[id]) id = entry.fileName + "/"
            used[id] = true
            return {id: id, entry: entry, content: JSON.stringify(entry)}
        })
        for (var i = shownRows.length - 1; i >= 0; i--)
            if (!used[shownRows[i].id]) { assetRows.remove(i); shownRows.splice(i, 1) }
        for (i = 0; i < wanted.length; i++) {
            var row = wanted[i], at = i
            while (at < shownRows.length && shownRows[at].id !== row.id) at++
            if (at === shownRows.length) { assetRows.insert(i, {entry: row.entry}); shownRows.splice(i, 0, row); continue }
            if (at !== i) { assetRows.move(at, i, 1); shownRows.splice(i, 0, shownRows.splice(at, 1)[0]) }
            if (shownRows[i].content !== row.content) { assetRows.set(i, {entry: row.entry}); shownRows[i] = row }
        }
        if (!sameKey || !sameQuery) {
            if (!view) return
            view.positionViewAtBeginning()
            view.contentY = view.originY - view.topMargin
            restorePlace()
        }
    }
    readonly property bool canUpdate: editor.core && !!appRoot.editorDownloadCategories[bucket]
    readonly property string addText: appRoot.editorDownloadCategories[bucket] ? appRoot.tr("Add from File…") : editor.core && (bucket==="worlds" || bucket==="screenshots")?appRoot.tr("Open folder…"):appRoot.tr("Add…")
    Shortcut {
        sequences: [StandardKey.Find]
        enabled: appRoot.activePage === "Instance" && assetList.visible
        onActivated: {
            assetSearch.forceActiveFocus()
            assetSearch.selectAll()
        }
    }
    SearchField {
        id: assetSearch
        objectName: "editorAssetSearch-" + assetList.bucket
        parent: appRoot.customWindowChrome ? windowsAssetSearchSlot : nativePane.item ? nativePane.item.searchSlot : null
        anchors.fill: parent
        placeholderText: appRoot.tr("Search")
        Accessible.name: placeholderText
        rightPadding: clearAssetSearch.visible ? 40 : 14
        Keys.onEscapePressed: function(event) {
            event.accepted = text.length > 0
            if (event.accepted)
                clear()
        }
        background: GlassSurface {
            radius: height / 2
            liquidGlass: glassTuning.materialVisible && !glassTuning.reducedTransparency && !glassTuning.increaseContrast
            forcePlainBlur: true
            softPlainBlur: true
            color: glassTuning.reducedTransparency || glassTuning.increaseContrast ? appRoot.popupSurface : appRoot.fieldFill
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: "transparent"
                border.color: assetSearch.activeFocus ? appRoot.accent
                              : glassTuning.increaseContrast ? (appRoot.darkMode ? "#80FFFFFF" : "#66000000")
                              : appRoot.darkMode ? "#24FFFFFF" : "#1F000000"
            }
        }
        ToolButton {
            id: clearAssetSearch
            objectName: "editorAssetSearchClear"
            visible: assetSearch.text.length > 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 4
            width: 32; height: 32
            Accessible.name: appRoot.tr("Reset")
            onClicked: {
                assetSearch.clear()
                assetSearch.forceActiveFocus()
            }
            background: Rectangle {
                anchors.centerIn: parent
                width: 17; height: 17; radius: width / 2
                color: clearAssetSearch.down || clearAssetSearch.hovered ? appRoot.ink : appRoot.muted
                border.width: clearAssetSearch.visualFocus ? 2 : 0
                border.color: appRoot.accent
                SymbolImage {
                    anchors.centerIn: parent
                    width: 9; height: 9; symbol: "xmark"
                    tint: appRoot.darkMode ? "#1C1C1E" : "white"
                }
            }
            contentItem: Item {}
        }
    }
    // macOS: header, search field and list below each other.
    Loader {
        id: nativePane
        active: !appRoot.customWindowChrome
        anchors.fill: parent; anchors.margins: 16
        sourceComponent: ColumnLayout {
            property alias searchSlot: assetSearchSlot
            property alias viewport: editorAssetViewport
            spacing: 12
            EditorSectionHeader {
                title: editor.tab
                actionText: editor.core && (assetList.bucket==="worlds" || assetList.bucket==="screenshots")?appRoot.tr("Open folder…"):appRoot.tr("Add…")
                onTriggered: appRoot.openEditorAssets(assetList.bucket)
                GroupButton { visible: !!appRoot.editorDownloadCategories[assetList.bucket]; text: appRoot.tr("Download"); onClicked: appRoot.downloadForEditor(assetList.bucket) }
                GroupButton { visible: assetList.canUpdate; text: appRoot.tr("Update"); onClicked: appRoot.checkEditorUpdates(assetList.bucket) }
                GroupButton { visible: assetList.bucket === "mods" && !!appRoot.editorRollback.set; text: appRoot.tr("Undo Update"); onClicked: undoUpdateSheet.open() }
                GroupButton { visible: assetList.bucket === "worlds"; text: appRoot.tr("Backups"); onClicked: worldBackupSheet.get().begin(editor.instanceKey) }
                GroupButton { text: assetList.addText; onClicked: appRoot.openEditorAssets(assetList.bucket) }
            }
            Item {
                id: assetSearchSlot
                Layout.fillWidth: true
                Layout.preferredHeight: assetSearch.implicitHeight
            }
            ListView {
                id: editorAssetViewport
                objectName: "editorAssetViewport"
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                displayMarginBeginning: height; displayMarginEnd: height
                Layout.fillWidth: true; Layout.fillHeight: true; clip: !macWindowMetrics.nativeGlassDock; spacing: 8
                model: assetRows
                delegate: EditorAssetRow { bucket: assetList.bucket }
            }
            GlassText {
                visible: !assetList.matchingEntries.length
                text: assetList.query.length ? appRoot.tr("No matches · Try another search") : appRoot.tr("No entries found")
                color: appRoot.muted
            }
        }
    }
    // Windows: the rows run to the pane's top and bottom edges. Under the
    // header they show blurred (macOS scroll edge effect), as in the log.
    Item {
        id: assetPage
        visible: appRoot.customWindowChrome
        anchors.fill: parent
        readonly property real actionRowHeight: 64
        readonly property real headerHeight: actionRowHeight + assetSearch.implicitHeight + 10
        // The blur reaches a little under the search field (as the Download page's).
        readonly property real edgeHeight: Math.round(actionRowHeight + assetSearch.implicitHeight + 14)
        ListView {
            id: windowsAssetList
            objectName: "windowsEditorAssetViewport"
            anchors.fill: parent
            topMargin: assetPage.headerHeight + 8; bottomMargin: 16
            clip: true; spacing: 8
            boundsBehavior: appRoot.listEdge
            displayMarginBeginning: assetPage.edgeHeight
            model: appRoot.customWindowChrome ? assetRows : null
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; topPadding: assetPage.headerHeight + 4; bottomPadding: 16; rightPadding: 4 }
            delegate: EditorAssetRow { bucket: assetList.bucket; inset: 16 }
            layer.enabled: assetPage.visible
            layer.effect: MultiEffect { maskEnabled: true; maskSource: assetListMask; maskThresholdMin: 0.5 }
        }
        // The sharp rows start where the progressive blur above reaches nothing.
        Item {
            id: assetListMask
            width: windowsAssetList.width; height: windowsAssetList.height
            visible: false; layer.enabled: true
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: assetPage.edgeHeight
                color: "white"
                radius: assetList.radius
                topLeftRadius: 0
                topRightRadius: 0
            }
        }
        // The rows under the header: a progressive blur toward the pane's top
        // edge (no divider; user, 2026-12-10), inside the pane's top corners.
        PaneEdgeBlur {
            visible: assetPage.visible
            width: parent.width; height: assetPage.edgeHeight
            radius: assetList.radius
            listItem: windowsAssetList.contentItem
            listRect: Qt.rect(0, windowsAssetList.contentY, width, height)
        }
        RowLayout {
            x: 16; width: parent.width - 32; height: assetPage.actionRowHeight
            // The rows' spacing and button width: the last two actions sit
            // above Open and Remove.
            spacing: 14
            GlassText { text: appRoot.tr(editor.tab); color: appRoot.ink; font.pixelSize: 20; font.bold: true; Layout.fillWidth: true; elide: Text.ElideRight }
            GroupButton { glass: true; Layout.preferredWidth: appRoot.editorButtonWidth; visible: !!appRoot.editorDownloadCategories[assetList.bucket]; text: appRoot.tr("Download"); onClicked: appRoot.downloadForEditor(assetList.bucket) }
            GroupButton { glass: true; Layout.preferredWidth: appRoot.editorButtonWidth; visible: assetList.canUpdate; text: appRoot.tr("Update"); onClicked: appRoot.checkEditorUpdates(assetList.bucket) }
            GroupButton { glass: true; Layout.preferredWidth: appRoot.editorButtonWidth; visible: assetList.bucket === "mods" && !!appRoot.editorRollback.set; text: appRoot.tr("Undo Update"); onClicked: undoUpdateSheet.open() }
            GroupButton { glass: true; Layout.preferredWidth: Math.max(appRoot.editorButtonWidth, implicitWidth); visible: assetList.bucket === "screenshots"; text: appRoot.tr("All instances"); onClicked: appRoot.activePage = "Album" }
            GroupButton { glass: true; Layout.preferredWidth: appRoot.editorButtonWidth; visible: assetList.bucket === "worlds"; text: appRoot.tr("Backups"); onClicked: worldBackupSheet.get().begin(editor.instanceKey) }
            GroupButton { glass: true; Layout.preferredWidth: appRoot.editorButtonWidth; text: assetList.addText; onClicked: appRoot.openEditorAssets(assetList.bucket) }
        }
        Item {
            id: windowsAssetSearchSlot
            x: 16; y: assetPage.actionRowHeight
            width: parent.width - 32; height: assetSearch.implicitHeight
        }
        GlassText {
            visible: !assetList.matchingEntries.length
            x: 16; y: assetPage.headerHeight + 16; width: parent.width - 32; wrapMode: Text.Wrap
            text: assetList.query.length ? appRoot.tr("No matches · Try another search")
                : appRoot.tr("No entries found") + (appRoot.editorDropBuckets[assetList.bucket] ? " · " + appRoot.tr("Drop files here to add them") : "")
            color: appRoot.muted
        }
    }
}
