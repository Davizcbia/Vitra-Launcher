// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

Item {
    id: downloadPage
    parent: contentScene
    z: 12
    visible: appRoot.activePage === "Download" && !appRoot.downloadSelection
    // Top bar mode: out to the account button's outer edge (the bar's top inset).
    readonly property real sideMargin: 28 - (28 - appRoot.navigationSideInset) * (1 - appRoot.sidebarProgress)
    x: appRoot.contentLeft + sideMargin
    y: appRoot.pageTop()
    // Hidden, the page keeps its width: its layouts were re-arranged every frame of a slide.
    // The sidebar slide moves the page as one piece: laying out every card each
    // frame held it to 60-110 fps (2026-12-12). The page keeps the wide layout (no
    // sidebar) for the whole slide, its right side passing out of the window, and
    // changes layout once, under a short cross-fade: opening, as it arrives;
    // closing, before it leaves.
    readonly property real liveWidth: Math.max(0, appRoot.width - appRoot.contentLeft - 2 * sideMargin)
    property bool wide: true
    readonly property real slideWidth: Math.max(0, wide ? appRoot.width - 2 * appRoot.navigationSideInset : appRoot.width - sidebar.width - 56)
    Binding on width { value: appRoot.sidebarMorphRunning ? downloadPage.slideWidth : downloadPage.liveWidth; when: downloadPage.visible; restoreMode: Binding.RestoreNone }
    function setWide(value) {
        if (wide === value) return
        if (!visible || glassTuning.reducedMotion || appRoot.ultra) { layoutFade.stop(); layoutSnapshot.drop(); wide = value }
        else layoutSnapshot.take(value)
    }
    Component.onCompleted: wide = !appRoot.sidebarMode
    Connections {
        target: appRoot
        function onSidebarModeChanged() { if (!appRoot.sidebarMode) downloadPage.setWide(true); else layoutSnapshot.pending = false }
        function onSidebarSlideChanged() { if (appRoot.sidebarMode && downloadPage.wide && !layoutSnapshot.pending && appRoot.sidebarSlide > 0.985) downloadPage.setWide(false) }
    }
    // The old layout, drawn once and faded out over the new one.
    ShaderEffectSource {
        id: layoutSnapshot
        format: appRoot.bufferFormat
        property bool pending: false
        property bool next: false
        function take(value) {
            layoutFade.stop()
            next = value; pending = true
            var view = appRoot.downloadShelvesShown ? shelfList : downloadList, over = view.displayMarginBeginning
            x = -28; y = view.mapToItem(downloadPage, 0, 0).y - over
            width = downloadPage.width + 56; height = view.height + over + view.displayMarginEnd
            sourceRect = Qt.rect(-28, -over, width, height)
            sourceItem = view
            opacity = 1; visible = true
            scheduleUpdate()
        }
        function drop() { pending = false; visible = false; sourceItem = null }
        onScheduledUpdateCompleted: {
            if (!pending) return
            pending = false
            downloadPage.wide = next
            layoutFade.restart()
        }
        z: 5; visible: false; live: false; hideSource: false; smooth: true
        textureSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
        NumberAnimation { id: layoutFade; target: layoutSnapshot; property: "opacity"; from: 1; to: 0; duration: 150; easing.type: Easing.InOutQuad; onFinished: layoutSnapshot.drop() }
    }
    // One height for the whole slide (y moves with it): no layout per frame.
    height: Math.max(0, appRoot.height - (appRoot.sidebarMorphRunning ? Math.min(appRoot.compactPageTop - appRoot.contentItem.y, appRoot.sidebarPageTop) : y))
    // Drawn through one texture (downloadPageTexture), so the cards are drawn
    // once a frame: the window and the scene capture (glass) draw that texture,
    // and the scroll-edge blur reads it (it drew the page a third time).
    // It covers the page's whole part of the window: the rows scroll on above
    // the page to the window's top edge and the grid reaches one gap past its
    // right edge. (layer.sourceRect would squeeze that into the page's size.)
    ShaderEffectSource {
        id: downloadPageTexture
        format: appRoot.bufferFormat
        parent: contentScene
        z: 12
        readonly property bool active: downloadPage.visible && appRoot.liquidGlass
        // The sidebar slide: the page does not change, so it is drawn once and that
        // picture moves (the cards alone took ~4 ms of every frame).
        readonly property bool gliding: active && appRoot.sidebarMorphRunning
        readonly property bool still: gliding && !layoutFade.running && !layoutSnapshot.pending
        onStillChanged: if (still) scheduleUpdate()
        onSourceRectChanged: if (still) scheduleUpdate()
        // As much of the page as the window shows anywhere along the slide.
        readonly property real above: Math.max(appRoot.compactPageTop, appRoot.sidebarPageTop + appRoot.contentItem.y)
        // From the window's left edge, so the cards scrolled under the sidebar show
        // through its glass: it began at the sidebar's right edge, and the glass had
        // nothing behind it (user, 2026-12-13).
        readonly property real under: Math.ceil(sidebar.width)
        x: gliding ? downloadPage.x - 28 - under : 0
        y: gliding ? downloadPage.y - above : -appRoot.contentItem.y
        width: gliding ? downloadPage.width + 56 + under : appRoot.width
        height: gliding ? above + downloadPage.height : appRoot.height
        visible: active
        sourceItem: active ? downloadPage : null
        sourceRect: gliding ? Qt.rect(-28 - under, -above, width, height) : Qt.rect(x - downloadPage.x, y - downloadPage.y, width, height)
        textureSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
        live: active && !still; hideSource: active; smooth: true
    }
    // The rows scrolled under the toolbar blur toward the top edge. In the
    // scene, so the bar and the toolbar's glass see the blurred rows. The
    // radius falls from the window's top edge to nothing a little under
    // the search row (no fully blurred band; user, 2026-12-10).
    ScrollEdgeBlur {
        id: downloadEdgeBlur
        parent: contentScene
        pageItem: downloadPage
        pageTexture: downloadPageTexture
        pageRect: Qt.rect(x - downloadPage.x, y - downloadPage.y, width, height)
        // Fades in over the first 40 pt of scrolling: at rest nothing is under the toolbar.
        readonly property var view: appRoot.downloadShelvesShown ? shelfList : downloadList
        opacity: Math.max(0, Math.min(1, (view.contentY - view.originY) / 40))
        visible: downloadPage.visible && opacity > 0
        x: 0; y: -appRoot.contentItem.y
        width: appRoot.width
        solidHeight: 0
        fadeHeight: downloadToolbar.y + downloadToolbar.searchBottom + appRoot.contentItem.y + 14
        height: fadeHeight
    }
    DownloadToolbar { id: downloadToolbar }
    // A list that failed is asked for again now and then while it is looked at; the pages
    // above a failed further one stay.
    Timer {
        interval: 60000; repeat: true
        running: downloadToolbar.failed && !downloadData.catalogueBusy && appRoot.visibility !== Window.Minimized
        onTriggered: downloadToolbar.retry(true)
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 12
        Item { Layout.fillWidth: true; Layout.preferredHeight: downloadToolbar.implicitHeight }
        DownloadShelves { id: shelfList }
        DownloadGrid { id: downloadList }
    }
}
