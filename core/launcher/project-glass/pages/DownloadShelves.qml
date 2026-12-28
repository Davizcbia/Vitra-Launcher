// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// Browse: one sideways row per subcategory. The cards keep their size, so
// the sidebar slide only moves them.
ListView {
    id: shelfList
    objectName: "downloadShelves"
    visible: appRoot.downloadShelvesShown
    Layout.fillWidth: true; Layout.fillHeight: true
    clip: false; boundsBehavior: appRoot.listEdge
    // Nothing is asked for before the page is first opened.
    property bool opened: false
    readonly property bool wanted: appRoot.activePage === "Download" && appRoot.downloadShelvesShown
    onWantedChanged: {
        if (wanted) opened = true
        else {
            var row = indexAt(1, contentY + 60), item = itemAtIndex(row)
            appRoot.pagePlaces.shelves = { of: shelves, row: row, past: item ? contentY - item.y : 0 }
        }
    }
    // Made again: back to where it was.
    readonly property string shelves: appRoot.downloadProvider + appRoot.downloadCategory
    onCountChanged: {
        var place = appRoot.pagePlaces.shelves
        if (!place || count <= place.row) return
        delete appRoot.pagePlaces.shelves
        if (place.of === shelves && place.row > 0) Qt.callLater(returnTo, place)
    }
    function returnTo(place) {
        positionViewAtIndex(place.row, ListView.Beginning)
        var item = itemAtIndex(place.row)
        if (item) contentY = item.y + place.past
    }
    // The pictures of rows once seen stay as long as the page's do.
    readonly property bool picturesKept: appRoot.downloadPicturesKept && appRoot.downloadShelvesShown
    Component.onCompleted: if (wanted) opened = true
    model: opened ? downloadData.shelves(appRoot.downloadCategory, appRoot.downloadProvider,
                                      { loader: appRoot.downloadFitting && appRoot.downloadCategory === "Mods" ? appRoot.targetLoader : "", game: appRoot.queryGame }) : []
    displayMarginBeginning: Math.max(appRoot.compactPageTop, appRoot.sidebarPageTop + appRoot.contentItem.y) + y + 8
    displayMarginEnd: 8
    // Rows being filled, a few ms of every frame: first the topmost row in the
    // window, the others only while nothing scrolls (all rows at once held the
    // window ~60 ms a turn; a card every 4 ms left a slow computer no time to
    // draw, 2026-12-12).
    property var feeding: []
    property double scrolledAt: 0
    onContentYChanged: scrolledAt = Date.now()
    function inWindow(row) { return row.y + row.height > contentY - displayMarginBeginning && row.y < contentY + height }
    function feedSome() {
        // A row that is being taken down can still ask to be filled.
        var there = feeding.filter(function(r) { return r && typeof r.feed === "function" })
        if (there.length !== feeding.length) feeding = there
        if (!there.length) return
        var started = Date.now()
        do {
            var row = feeding.reduce(function(a, b) {
                var seenA = inWindow(a), seenB = inWindow(b)
                return seenA !== seenB ? (seenB ? b : a) : b.y < a.y ? b : a
            })
            var seen = inWindow(row)
            if (!seen && started - scrolledAt < 200) return
            if (row.feed()) feedLater(row, false)
        } while (seen && feeding.length && Date.now() - started < 4)
    }
    function feedLater(row, on) {
        var rest = feeding.filter(function(r) { return r !== row })
        if (on) rest.push(row)
        feeding = rest
    }
    FrameAnimation {
        running: shelfList.wanted && shelfList.feeding.length > 0
        onTriggered: shelfList.feedSome()
    }
    // Every row stays once it is built, and the next ones are built in the
    // background: 9-11 of the ~14 were kept anyway, and building the others
    // again on each way up and down the page took up to 100 ms a frame on a
    // slow computer (2026-12-12). Rows out of the window are not drawn.
    // (Ultra Performance: only the rows about the window.)
    cacheBuffer: appRoot.ultra ? 400 : 20000
    header: Item {
        width: shelfList.width; height: 38
        DownloadTarget { maxWidth: downloadPage.width }
    }
    footer: Item { width: 1; height: bottomDock.barHeight + 32 }
    ScrollBar.vertical: ScrollBar { }
    PullToRefresh { view: shelfList; busy: downloadData.shelvesBusy > 0; onRefresh: { downloadData.dropShelves(); appRoot.refreshCatalogue(true) } }
    delegate: DownloadShelf { }
}
