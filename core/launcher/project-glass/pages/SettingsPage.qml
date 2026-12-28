// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The Settings page: one file per section, in their order, and the rail that is
// the page's scroll bar. A section's ids stay inside it; what the page needs of
// it (caption, header) is an alias on its root.
Item {
    id: pageContent
    parent: contentScene
    z: 12
    opacity: macWindowMetrics.nativeGlassDock ? 0 : 1
    enabled: !macWindowMetrics.nativeGlassDock
    visible: appRoot.activePage === "Settings"
    x: appRoot.contentLeft + 28
    y: appRoot.pageTop()
    // Hidden, a page keeps its width: its layouts were re-arranged every frame of a sidebar slide.
    Binding on width { value: appRoot.width - appRoot.contentLeft - 56; when: appRoot.activePage === "Settings"; restoreMode: Binding.RestoreNone }
    height: appRoot.height-appRoot.contentItem.y-y
    // The column stays centred at every width: equal gutters on both sides,
    // the section rail in the right one. Its labels need 122 pt from the
    // column to the window edge (the page's own 28 pt inset included);
    // below that the rail is bars only and the labels float out on hover.
    readonly property real railGutter: 24
    readonly property bool railLabels: (width - settingsColumn.width) / 2 + 28 >= 122
    readonly property var railSections: {
        // Grouped and ordered by use (user, 2026-12-11).
        var sections = [{title: "General", item: settingsGeneral.header}, {title: "Appearance", item: settingsAppearance.caption}]
        if (appRoot.customWindowChrome) sections.push({title: "Window", item: settingsWindow.caption}, {title: "Touch and controllers", item: settingsInput.caption})
        return sections.concat([{title: "Home cards", item: settingsLayout.caption},
                                {title: "Downloads", item: settingsDownloads.caption},
                                {title: "Launch", item: settingsLaunch.caption},
                                {title: "Memory and Java", item: settingsMemory.caption},
                                {title: "Storage", item: settingsStorage.caption},
                                {title: "Updates", item: settingsUpdates.caption}])
    }
    // 2.4 = 40% of the way from section 2 to section 3, for the thumb.
    property real railPosition: 0
    property int railTarget: -1
    property real railTargetY: 0
    function railStops() {
        var maxY = Math.max(0, settingsFlick.contentHeight - settingsFlick.height)
        return railSections.map(function(section) { return Math.min(maxY, section.item.mapToItem(settingsContent, 0, 0).y) })
    }
    function syncRail() {
        if (!visible) return
        // A click holds its section until the page is scrolled away from it:
        // the sections at the end can share one scroll position.
        if (railTarget >= 0 && !railScroll.running && Math.abs(settingsFlick.contentY - railTargetY) > 1) railTarget = -1
        if (railTarget >= 0) { railPosition = railTarget; return }
        var stops = railStops(), y = settingsFlick.contentY, i = 0
        while (i < stops.length - 1 && y >= stops[i + 1]) i++
        var span = i < stops.length - 1 ? stops[i + 1] - stops[i] : 0
        railPosition = i + (span > 0 ? (y - stops[i]) / span : 0)
    }
    function scrollTo(y) {
        railScroll.stop()
        settingsFlick.cancelFlick()
        railTarget = -1
        railScroll.to = y
        railScroll.start()
    }
    function jumpToSection(index) {
        railScroll.stop()
        settingsFlick.cancelFlick()
        railTarget = index
        railTargetY = railStops()[index]
        railPosition = index
        railScroll.to = railTargetY
        railScroll.start()
    }
    // Dragging: position runs over the bars as in railPosition.
    function scrollToRail(position) {
        railScroll.stop()
        settingsFlick.cancelFlick()
        railTarget = -1
        var stops = railStops(), p = Math.max(0, Math.min(stops.length - 1, position)), i = Math.floor(p)
        var next = Math.min(i + 1, stops.length - 1)
        settingsFlick.contentY = stops[i] + (stops[next] - stops[i]) * (p - i)
    }
    // A search result: a third down the window, and lit briefly.
    function revealRow(row) {
        if (!row) return
        var maxY = Math.max(0, settingsFlick.contentHeight - settingsFlick.height)
        scrollTo(Math.max(0, Math.min(maxY, row.mapToItem(settingsContent, 0, 0).y + settingsContent.y - settingsFlick.height / 3)))
        row.flash()
    }
    // A field saves when it loses the focus, and an item keeps it while hidden:
    // Launch started the game with the old value, and later keys went on editing.
    function leaveField() {
        var field = Window.activeFocusItem
        for (var item = field; item; item = item.parent)
            if (item === settingsContent) { field.focus = false; return }
    }
    // The default Liquid Glass. A chosen preset would take the defaults over and lose its
    // own values, so the choice becomes "Keep current"; the accessibility switches belong
    // to this computer and stay.
    function resetGlass() {
        if (appRoot.glassPresetIndex(appRoot.glassPresetChoice) >= 0) appRoot.glassPresetChoice = "custom"
        var parameters = Object.assign({}, glassTuning.defaults)
        appRoot.glassAccessibilityKeys.forEach(function(key) { parameters[key] = glassTuning[key] })
        glassTuning.apply(parameters)
        appRoot.glassTuningStatus = appRoot.tr("Restored the default parameters")
    }
    // Made ahead, the page is hidden as well, but was nowhere yet.
    property bool seen: false
    Component.onCompleted: if (visible) seen = true
    onVisibleChanged: {
        if (visible) seen = true
        else { leaveField(); if (seen) appRoot.pagePlaces.settings = place > 0 ? place : settingsFlick.contentY }
        syncRail()
    }
    // Made again: back to where it was, once it is as high as that, or as far as it goes.
    property real place: appRoot.pagePlaces.settings || 0
    function restorePlace(asFarAsItGoes) {
        var most = settingsFlick.contentHeight - settingsFlick.height
        if (place > 0 && (most >= place || asFarAsItGoes)) { settingsFlick.contentY = Math.max(0, Math.min(place, most)); place = 0 }
    }
    Timer { interval: 100; running: pageContent.visible && pageContent.place > 0; onTriggered: pageContent.restorePlace(true) }
    Connections {
        target: appRoot
        function onClosing() { pageContent.leaveField() }
        function onSectionRequested(by) { if (pageContent.visible) pageContent.jumpToSection(Math.max(0, Math.min(pageContent.railSections.length - 1, Math.round(pageContent.railPosition) + by))) }
    }
    NumberAnimation {
        id: railScroll
        target: settingsFlick; property: "contentY"
        duration: glassTuning.reducedMotion ? 0 : 320; easing.type: Easing.OutCubic
    }
    Flickable {
        id: settingsFlick
        objectName: "settingsFlickable"
        x: 0; y: -pageContent.y-appRoot.contentItem.y
        width: parent.width; height: appRoot.height
        contentWidth: width; contentHeight: settingsContent.y+settingsContent.implicitHeight+bottomDock.barHeight+44
        clip: false; boundsBehavior: appRoot.listEdge
        onContentYChanged: pageContent.syncRail()
        onContentHeightChanged: { if (pageContent.visible) pageContent.restorePlace(false); pageContent.syncRail() }
        onHeightChanged: pageContent.syncRail()
        Column {
            id: settingsContent
            y: pageContent.y+appRoot.contentItem.y
            width: parent.width
            spacing: 24
            Column {
                id: settingsColumn
                visible: appRoot.activePage === "Settings"
                // The closed search slot takes no room, its spacing included.
                // (A Column skips a zero-height item and its spacing: then nothing to cancel.)
                topPadding: settingsSearch.slot.height > 0 ? -spacing * (1 - settingsSearch.slot.reveal) : 0
                width: Math.min(760, pageContent.width - pageContent.railGutter * 2)
                x: (pageContent.width - width) / 2
                spacing: 10
                SettingsSearch { id: settingsSearch }
                SettingsGeneral { id: settingsGeneral }
                SettingsAppearance { id: settingsAppearance }
                SettingsGlass { }
                // The fine tuning: many controls, made when first shown and then kept
                // (its own switch can hide it).
                Loader {
                    readonly property bool shown: Qt.platform.os !== "windows" || appRoot.showGlassSettings
                    property bool made: false
                    function make() { if (shown) made = true }
                    onShownChanged: make()
                    Component.onCompleted: make()
                    width: parent.width
                    active: made
                    sourceComponent: SettingsGlassTuning { }
                }
                SettingsWindow { id: settingsWindow }
                SettingsInput { id: settingsInput }
                SettingsLayout { id: settingsLayout }
                SettingsDownloads { id: settingsDownloads }
                SettingsDownloadPage { }
                SettingsLaunch { id: settingsLaunch }
                SettingsMemory { id: settingsMemory }
                SettingsJava { }
                SettingsStorage { id: settingsStorage }
                SettingsUpdates { id: settingsUpdates }
            }
        }
    }
    SettingsRail { }
}
