// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// A project's versions (or a game version's loaders), in groups.
ListView {
    id: releaseList
    header: ReleaseListHeader { }
    // The very top: the header (notice, target) just below the bar.
    // originY alone left it under the bar (topMargin is room for the bar).
    function toTop() { Qt.callLater(function() { releaseList.contentY = releaseList.originY - releaseList.topMargin; releaseList.restingTop = releaseList.contentY }) }
    // Versions load after the list appears; the header (notice, target)
    // then grows upward and ListView keeps the first row in place,
    // which pushed the header under the bar. While the list rests at
    // its top, it stays there as the header changes; once scrolled,
    // it is left alone.
    property real restingTop: NaN
    onOriginYChanged: {
        var top = originY - topMargin
        if (!isNaN(restingTop) && Math.abs(contentY - restingTop) < 2 && !moving) contentY = top
        restingTop = Math.abs(contentY - top) < 2 ? top : NaN
    }
    // A new project or loader, the list coming into view, or the notice
    // growing the header: start from the top.
    Component.onCompleted: toTop()
    onVisibleChanged: if (visible) toTop()
    Connections {
        target: appRoot
        function onReleasesAllIncompatibleChanged() { if (appRoot.releasesAllIncompatible) releaseList.toTop() }
        function onDownloadSelectionChanged() { releaseList.toTop() }
        function onSelectedLoaderChanged() { releaseList.toTop() }
        // Loader builds have no changelog.
        function onSelectedReleaseDetailsChanged() {
            var release = appRoot.selectedReleaseDetails
            if (release && release.provider && appRoot.downloadSelection) downloadData.loadChangelog(appRoot.downloadSelection, release)
        }
    }
    property real lastTop: 0
    property real held: 0
    onTopMarginChanged: {
        releasePage.keepPlace(releaseList)
        restingTop = Math.abs(contentY - originY + topMargin) < 2 ? contentY : NaN
    }
    // Folding a group builds the rows anew, from the list's start: back to where its heading was.
    function toggleGroup(index, group) {
        releasePage.placing = true
        var shown = itemAtIndex(index).y - contentY
        appRoot.toggleReleaseGroup(group)
        positionViewAtIndex(index, ListView.Beginning)
        var heading = itemAtIndex(index)
        if (heading) contentY = Math.max(originY - topMargin, Math.min(heading.y - shown, originY + contentHeight - height))
        releasePage.placing = false
        // What is left may fit the window: with nothing to scroll, the navigation bar would stay hidden.
        releasePage.trackScroll(releaseList)
    }
    Layout.topMargin: releasePage.barScroll ? -releasePage.naturalTop : 0
    // 16 pt between the bar and the first block, as on the introduction.
    topMargin: releasePage.barScroll ? releasePage.barReach + 16 : 0
    // Rows run to the window bottom and scroll clear of the dock.
    footer: Item { width: releaseList.width; height: bottomDock.barHeight + 32 }
    // AppKit rows need off-screen delegates; elsewhere a toggle that
    // rebuilds the model should only create what is on screen.
    displayMarginBeginning: macWindowMetrics.nativeGlassDock ? appRoot.height : 0
    displayMarginEnd: macWindowMetrics.nativeGlassDock ? appRoot.height : 120
    Layout.fillWidth: true; Layout.fillHeight: true
    visible: !appRoot.projectIntroduction && (!releasePage.game || appRoot.selectedLoader !== "Vanilla")
    clip: !macWindowMetrics.nativeGlassDock; spacing: macWindowMetrics.nativeGlassDock ? 8 : 0
    model: appRoot.releaseRows()
    ScrollBar.vertical: ScrollBar { }
    delegate: ReleaseRow { }
}
