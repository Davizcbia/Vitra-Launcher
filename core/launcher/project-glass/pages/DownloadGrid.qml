// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// A grid: one column of rows (Comfortable, Compact) or 16:10 cards. It
// reaches one gap past the right edge so the columns divide evenly.
GridView {
    id: downloadList
    visible: !appRoot.downloadShelvesShown
    readonly property bool picturesShown: true
    readonly property bool close: true
    // Rows scrolled out are reused for the ones scrolling in instead of being
    // destroyed and built again (each card: icon sample, palette, its layers).
    reuseItems: true
    readonly property string listStyle: macWindowMetrics.nativeGlassDock ? "Comfortable" : appRoot.downloadListStyle
    readonly property bool cards: !macWindowMetrics.nativeGlassDock && appRoot.downloadCards
    readonly property bool compactCards: cards && listStyle === "Compact"
    // Gap between cards: 16 (Comfortable) or 12 (Compact).
    readonly property real gapX: cards ? Math.round(appRoot.downloadCardGap * (compactCards ? 0.75 : 1)) : 0
    readonly property real pageWidth: width - gapX
    readonly property bool narrow: pageWidth < 650
    // Cards at least 340 wide and 16:9 (user: smaller, so the icon is sharper;
    // 300 at 16:10 left the text ~90 px beside the square icon); Compact
    // cards at least 270, so a row holds one or two more.
    readonly property int columns: cards ? Math.max(1, Math.floor((pageWidth + gapX) / ((compactCards ? 270 : 340) * appRoot.downloadCardScale + gapX))) : 1
    readonly property real rowHeight: cards ? Math.round((cellWidth - gapX) * 9 / 16)
                                    : listStyle === "Compact" ? (narrow ? 112 : 84) : (narrow ? 142 : 118)
    cellWidth: cards ? Math.floor((pageWidth + gapX) / columns) : pageWidth
    cellHeight: rowHeight + (cards ? gapX : listStyle === "Compact" ? 10 : 12)
    header: Item {
        width:downloadList.pageWidth; height: appRoot.downloadShelf ? 84 : 38
        // See All: back to the rows, and the row's name.
        Item {
            visible: !!appRoot.downloadShelf
            width: shelfBackRow.width; height: 46
            Row {
                id: shelfBackRow
                height: parent.height; spacing: 8
                SymbolImage { width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.left"; tint: appRoot.ink }
                BackdropText { anchors.verticalCenter: parent.verticalCenter; text: appRoot.downloadShelf ? appRoot.tr(appRoot.downloadShelf.name) : ""; color: appRoot.ink; font.pixelSize: 22; font.bold: true }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: appRoot.downloadShelf = null }
            Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Back")
        }
        DownloadTarget { anchors.bottom: parent.bottom; maxWidth: downloadList.pageWidth }
    }
    objectName: "downloadList"
    Layout.preferredWidth: downloadPage.width + gapX; Layout.fillHeight: true
    // Rows continue behind the floating toolbar to the window edge.
    // The toolbar is outside contentScene, so its glass samples these rows.
    clip: false
    // Rows are drawn out to the window's edges (behind the toolbar above, to the
    // bottom edge) and no further. A whole window height each way kept three
    // screens of cards alive far down the page, and the sidebar slide re-lays
    // every one of them each frame (~60 fps there; user, 2026-12-11).
    // The larger of the page's two places (with and without the sidebar), so
    // the slide between them changes nothing here.
    displayMarginBeginning: Math.max(appRoot.compactPageTop, appRoot.sidebarPageTop + appRoot.contentItem.y) + y + 8
    displayMarginEnd: 8
    readonly property bool favoritesShown: appRoot.downloadFavoritesOnly && appRoot.downloadCategory !== "Versions"
    model: favoritesShown ? favoriteRows : downloadRows
    boundsBehavior: appRoot.listEdge
    // Append preserves scroll position. New queries reset below via the query key.
    property string displayedQuery: ""
    function maybeFetchMore() {
        if (favoritesShown || appRoot.downloadShelvesShown || appRoot.activePage !== "Download" || appRoot.downloadSelection || downloadData.catalogueBusy || downloadData.catalogueError || !downloadData.hasMore) return
        // A screen ahead, so the end is seldom seen.
        if (contentY + height >= contentHeight - Math.max(284, height) && appRoot.catalogueCurrent()) appRoot.catalogueQuery(true)
    }
    // A further page that failed or was broken off as the page was left.
    onVisibleChanged: {
        if (!visible) {
            if (seen) appRoot.pagePlaces.grid = { of: listShown, at: indexAt(1, contentY + cellHeight / 2) }
            return
        }
        if (downloadData.catalogueError && !favoritesShown && appRoot.catalogueCurrent()) downloadToolbar.retry(false)
        else autoPage.restart()
    }
    // The page may be let go while another one is open: made again, the same list goes back to the
    // row that was on top, as soon as it has its size.
    property bool seen: false
    readonly property string listShown: favoritesShown ? "Favorites " + appRoot.downloadCategory : downloadData.shownKey + " " + downloadData.catalogueTime
    readonly property bool ready: visible && width > 0 && height > 0 && count > 0
    onReadyChanged: if (ready && !seen) Qt.callLater(returnToPlace)
    function returnToPlace() {
        if (!ready || seen) return
        seen = true
        var place = appRoot.pagePlaces.grid
        if (place && place.of === listShown && place.at > 0 && place.at < count) positionViewAtIndex(place.at, GridView.Beginning)
    }
    onContentYChanged: autoPage.restart()
    onHeightChanged: autoPage.restart()
    onContentHeightChanged: autoPage.restart()
    // The row at the top stays put while the cells change size (the sidebar
    // slide narrows the page every frame; a window resize). The view keeps
    // contentY, so every row above shrank under it: 60 rows down the page the
    // slide carried you ~600 px away, and the column change (7 -> 6) jumped
    // dozens of rows (2026-12-11).
    property real heldCellHeight: 0
    property int heldColumns: 0
    function holdTopRow() {
        var head = headerItem ? headerItem.height : 0
        var top = contentY - originY - head
        if (heldCellHeight > 0 && heldColumns > 0 && top > 0 && (cellHeight !== heldCellHeight || columns !== heldColumns)) {
            var r = top / heldCellHeight, first = Math.floor(r)
            var row = Math.floor(first * heldColumns / columns)
            heldCellHeight = cellHeight; heldColumns = columns
            contentY = originY + head + (row + r - first) * cellHeight
        } else {
            heldCellHeight = cellHeight; heldColumns = columns
        }
    }
    onCellHeightChanged: holdTopRow()
    onColumnsChanged: holdTopRow()
    Component.onCompleted: { heldCellHeight = cellHeight; heldColumns = columns }
    Connections {
        target: downloadData
        function onCatalogueBusyChanged() { autoPage.restart() }
        function onShownKeyChanged() {
            if (downloadList.displayedQuery !== downloadData.shownKey) {
                downloadList.displayedQuery = downloadData.shownKey
                downloadList.positionViewAtBeginning()
            }
        }
    }
    Timer { id: autoPage; interval: 80; onTriggered: downloadList.maybeFetchMore() }
    footer: Item {
        width: downloadList.pageWidth
        height: bottomDock.barHeight + 32
        GlassText {
            anchors.horizontalCenter: parent.horizontalCenter; y: 8
            text: downloadData.catalogueBusy && downloadList.count > 0 && !downloadData.stale && !downloadList.favoritesShown ? appRoot.tr("Loading…") : ""
            color: appRoot.muted; font.pixelSize: 12
        }
    }
    ScrollBar.vertical: ScrollBar { }
    PullToRefresh { view: downloadList; busy: downloadData.catalogueBusy; onRefresh: if (!downloadList.favoritesShown) appRoot.refreshCatalogue(true) }
    delegate: DownloadCard { }
    // The last results while the next ones load: there, but on their way out.
    opacity: downloadData.stale && !favoritesShown ? 0.5 : 1
    Behavior on opacity { NumberAnimation { duration: 140 } }
    readonly property bool waiting: !favoritesShown && count === 0 && !downloadToolbar.failed && (downloadData.catalogueBusy || catalogueRefresh.running)
    // While the first page loads: where the cards or rows will be.
    Grid {
        visible: downloadList.waiting
        y: downloadList.headerItem ? downloadList.headerItem.height : 38
        columns: downloadList.columns; columnSpacing: downloadList.gapX; rowSpacing: downloadList.cellHeight - downloadList.rowHeight
        Repeater {
            model: downloadList.waiting ? downloadList.columns * Math.ceil(downloadList.height / Math.max(1, downloadList.cellHeight)) : 0
            Rectangle {
                width: downloadList.cellWidth - downloadList.gapX; height: downloadList.rowHeight
                radius: downloadList.cards ? appRoot.downloadCardRadius : 28
                color: appRoot.darkMode ? "#12FFFFFF" : "#14000000"
            }
        }
    }
    Column {
        x: (downloadList.pageWidth - width) / 2; y: Math.max(60, (downloadList.height - bottomDock.barHeight) / 2 - height)
        visible: downloadList.count === 0 && !downloadList.waiting && (downloadList.favoritesShown || !downloadToolbar.failed)
        spacing: 14
        GlassText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: downloadList.favoritesShown ? appRoot.tr("No favorites here yet · Star a project to keep it for later")
                  : appRoot.downloadFitting ? appRoot.tr("Nothing here works with %1").replace("%1", appRoot.fittingText)
                  : appRoot.tr("No matches · Try another search")
            color: appRoot.muted; font.pixelSize: 15
        }
        // The ways out of it.
        Row {
            visible: !downloadList.favoritesShown
            anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
            GroupButton { visible: appRoot.downloadFitting; text: appRoot.tr("Show All"); onClicked: appRoot.downloadFitsOnly = false }
            GroupButton { visible: appRoot.downloadSearch.length > 0; text: appRoot.tr("Clear Search"); onClicked: appRoot.downloadSearch = "" }
        }
    }
}
