// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// One browse row: its title, its order, and its cards, sideways.
Item {
    id: shelf
    required property var modelData
    readonly property string sort: appRoot.shelfSort(modelData)
    readonly property string stateKey: downloadData.shelfKey(modelData, sort)
    readonly property var rowState: downloadData.shelfStates[stateKey] || null
    // While a failed row is asked for again by itself, it goes on saying what it said.
    property string said: ""
    readonly property string error: !rowState ? "" : rowState.busy ? said : rowState.error
    // One value for all: worked out from `error` and `busy`, a row was empty (and so without
    // height) for a moment between failing and loading, and the page jumped to its start.
    readonly property string phase: !rowState ? "loading" : rowState.busy ? (said ? "failed" : "loading") : rowState.error ? "failed" : rowState.rows.length ? "full" : "empty"
    readonly property bool busy: phase === "loading"
    // A category the provider does not have takes no room.
    readonly property bool empty: phase === "empty"
    // Asks only for what is not there, failed or is old (loadShelf).
    function fetch(quietly) {
        if (!shelfList.wanted) return
        said = quietly ? error : ""
        downloadData.loadShelf(modelData, sort)
    }
    // The rows shown, so that the same ones, asked for again, leave the strip where it is.
    property string shown: ""
    property bool ending: false // On its way out, its data can still change once more.
    function fill() {
        if (ending) return
        var rows = rowState ? rowState.rows : []
        var now = JSON.stringify([stateKey, rows.map(function(row) { return row.projectId })])
        if (rows.length && now === shown) return
        shown = now
        shelfRows.clear()
        strip.positionViewAtBeginning()
        shelfList.feedLater(shelf, rows.length > 0)
        translate()
    }
    // Summaries in the launcher language, as in the grid; for rows far down the
    // page not before they are near the window (every row is built ahead).
    // A row is made at the list's top and put in its place after that.
    property bool placed: false
    readonly property bool near: placed && y < shelfList.contentY + shelfList.height + 700
    onNearChanged: if (near) translate()
    // Its pictures are loaded as it comes near the window and kept until the page's
    // go: every row's at once made coming back to the page slow.
    readonly property bool close: shelfList.wanted && near && y + height > shelfList.contentY - 700
    property bool picturesShown: false
    onCloseChanged: if (close) picturesShown = true
    // Two windows away they go: they are on the disk, and back before the row is.
    readonly property bool far: placed && (y > shelfList.contentY + 3 * shelfList.height || y + height < shelfList.contentY - 2 * shelfList.height)
    onFarChanged: if (far) picturesShown = false
    function translate() { if (rowState && near) appRoot.prefetchSummaries(rowState.rows) }
    Connections {
        target: appRoot
        function onContentLanguageChanged() { shelf.translate() }
        function onAutoTranslatingChanged() { shelf.translate() }
    }
    // One more card; true once the row is full. Cards past the
    // window's edge are only data, so the rest goes in at once.
    function feed() {
        var rows = rowState ? rowState.rows : [], n = shelfRows.count
        var seen = strip.lines * Math.ceil(strip.width / strip.cellWidth)
        do { if (n < rows.length) shelfRows.append({ entry: rows[n] }) } while (++n > seen && n < rows.length)
        // Makes the card now, so that feedSome() counts its time; left to the next
        // layout, a whole window of cards came in one frame.
        strip.forceLayout()
        return shelfRows.count >= rows.length
    }
    Component.onDestruction: { ending = true; shelfList.feedLater(shelf, false) }
    onStateKeyChanged: fetchSoon.restart()
    onRowStateChanged: { fill(); if (!rowState) fetchSoon.restart() }
    Component.onCompleted: fill()
    // A timer goes with its row: the rows are made again when the target changes
    // (at startup too, as the instances load), and must not ask for the old one.
    Timer { id: fetchSoon; interval: 1; running: true; onTriggered: { shelf.placed = true; shelf.fetch(false) } }
    // One that failed: again now and then while the page is looked at.
    Timer {
        interval: 60000; repeat: true
        running: shelfList.visible && shelf.phase === "failed" && appRoot.visibility !== Window.Minimized
        onTriggered: shelf.fetch(true)
    }
    Connections {
        target: shelfList
        function onWantedChanged() { shelf.fetch(false) }
        function onVisibleChanged() { if (shelfList.visible) shelf.fetch(false) }
        function onPicturesKeptChanged() { if (!shelfList.picturesKept) shelf.picturesShown = false }
    }
    ListModel { id: shelfRows; dynamicRoles: true }
    width: shelfList.width
    height: empty ? 0 : shelfHead.height + strip.height + 14
    visible: !empty
    HoverHandler { id: shelfHover }
    Item {
        id: shelfHead
        // The page's layout width: laid out once per slide, like the cards.
        width: downloadPage.width; height: 46
        Row {
            id: shelfTitle
            height: parent.height; spacing: 6
            BackdropText { anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr(shelf.modelData.name); color: appRoot.ink; font.pixelSize: 22; font.bold: true }
            SymbolImage { width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.right"; tint: appRoot.muted }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: appRoot.openShelf(shelf.modelData) }
        }
        Row {
            anchors.right: parent.right; height: parent.height; spacing: 14
            GlassSelect {
                anchors.verticalCenter: parent.verticalCenter
                width: 158; controlHeight: 30; cornerRadius: 15; overArtwork: true
                options: ["Featured", "Most Downloaded", "Newest", "Updated"]
                selected: shelf.sort
                onChosen: function(value) { appRoot.setShelfSort(shelf.modelData, value) }
            }
            GlassText {
                anchors.verticalCenter: parent.verticalCenter
                text: appRoot.tr("See All"); color: appRoot.accentLabel; font.pixelSize: 14; font.bold: true
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: appRoot.openShelf(shelf.modelData) }
                Accessible.role: Accessible.Button; Accessible.name: text
            }
        }
    }
    // The rows run on to the window's edges, past the page's margins.
    GridView {
        id: strip
        objectName: "downloadShelf"
        readonly property bool picturesShown: shelf.picturesShown
        readonly property bool close: shelf.close
        readonly property bool cards: true
        readonly property bool compactCards: !shelf.modelData.large || appRoot.downloadListStyle === "Compact"
        readonly property string listStyle: compactCards ? "Compact" : "Comfortable"
        readonly property real gapX: Math.round(appRoot.downloadCardGap * (compactCards ? 0.75 : 1))
        readonly property real cardWidth: Math.round((shelf.modelData.large ? (compactCards ? 304 : 352) : 280) * appRoot.downloadCardScale)
        readonly property real rowHeight: Math.round(cardWidth * 9 / 16)
        readonly property real pageWidth: cardWidth
        readonly property bool narrow: false
        readonly property int lines: appRoot.downloadShelfRows > 0 ? appRoot.downloadShelfRows : shelf.modelData.rows === 2 ? 2 : 1
        cellWidth: cardWidth + gapX; cellHeight: rowHeight + gapX
        x: -28; y: shelfHead.height
        width: downloadPage.width + 56; height: lines * cellHeight
        // Not margins: the view starts at its first card, past a left margin.
        header: Item { width: 28; height: 1 }
        footer: Item { width: 28 - strip.gapX; height: 1 }
        flow: GridView.FlowTopToBottom
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: appRoot.listEdge
        reuseItems: true; cacheBuffer: 0
        // Cards that scrolled on under the sidebar stay: its glass shows them.
        displayMarginBeginning: sidebar.visible ? Math.ceil(sidebar.width) : 0
        model: shelfRows
        delegate: DownloadCard { }
        NumberAnimation { id: stripPage; target: strip; property: "contentX"; duration: glassTuning.reducedMotion ? 0 : 320; easing.type: Easing.OutCubic }
        readonly property real firstX: originX
        readonly property real lastX: Math.max(firstX, originX + contentWidth - width)
        // A screen of whole cards on (or back).
        function turn(way) {
            var step = Math.max(1, Math.floor((downloadPage.width + gapX) / cellWidth)) * cellWidth
            stripPage.stop(); stripPage.from = contentX
            stripPage.to = Math.max(firstX, Math.min(lastX, contentX + way * step)); stripPage.start()
        }
    }
    // While it loads: where the cards will be.
    Grid {
        visible: shelf.busy
        y: strip.y; rows: strip.lines; spacing: strip.gapX; flow: Grid.TopToBottom
        Repeater {
            model: shelf.busy ? strip.lines * 10 : 0
            Rectangle { width: strip.cardWidth; height: strip.rowHeight; radius: appRoot.downloadCardRadius; color: appRoot.darkMode ? "#12FFFFFF" : "#14000000" }
        }
    }
    Row {
        visible: shelf.phase === "failed"
        y: strip.y + 24; spacing: 14
        GlassText { text: shelf.error; color: appRoot.muted; font.pixelSize: 13 }
        GlassText {
            text: appRoot.tr("Retry"); color: appRoot.accentLabel; font.pixelSize: 13; font.bold: true
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: shelf.fetch(false) }
        }
    }
    Repeater {
        model: [-1, 1]
        GlassPane {
            id: turnButton
            required property int modelData
            readonly property bool can: modelData < 0 ? strip.contentX > strip.firstX + 1 : strip.contentX < strip.lastX - 1
            liquidGlass: false; border.width: 0; edgeGlow: false
            color: Qt.rgba(0, 0, 0, turnTap.pressed ? 0.75 : turnHover.hovered ? 0.66 : 0.55)
            width: 40; height: 40; radius: 20
            x: modelData < 0 ? 8 : downloadPage.width - width - 8
            y: strip.y + (strip.height - strip.gapX - height) / 2
            opacity: can && shelfHover.hovered && inputMode.mouse && !shelf.busy ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            SymbolImage { anchors.centerIn: parent; width: 18; height: 18; symbol: turnButton.modelData < 0 ? "chevron.left" : "chevron.right"; tint: "#F5FFFFFF" }
            HoverHandler { id: turnHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: turnTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: strip.turn(turnButton.modelData) }
        }
    }
}
