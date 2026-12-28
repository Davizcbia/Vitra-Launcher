// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// The launcher with a game controller: what the buttons do here (PadNavigator.h moves the focus),
// the ring around what is focused and the bar that names the buttons. Its contents are only
// there while a controller is used.
Item {
    id: padSupport
    // Beside the layer the sheets are in, and over it.
    parent: appRoot.Overlay.overlay.parent
    anchors.fill: parent
    z: 1000010
    visible: inputMode.pad

    Binding { target: pad; property: "enabled"; value: appRoot.gamepadEnabled }
    Binding { target: pad; property: "swapped"; value: appRoot.gamepadSwapped }
    Binding { target: pad; property: "calm"; value: glassTuning.reducedMotion }
    Binding { target: pad; property: "page"; value: appRoot.activePage + (appRoot.activePage === "Download" && appRoot.downloadSelection ? " project" : "") }
    Binding { target: pad; property: "content"; value: contentScene }
    Binding { target: pad; property: "panel"; value: appRoot.instancePickerOpen ? instancePicker : null }
    // What the bars leave of the window.
    Binding {
        target: pad; property: "clearArea"
        value: Qt.rect(appRoot.contentLeft, Math.max(0, appRoot.pageTop() + appRoot.contentItem.y), appRoot.width - appRoot.contentLeft,
                       Math.max(100, appRoot.height - Math.max(0, appRoot.pageTop() + appRoot.contentItem.y) - (bottomDock.visible ? bottomDock.barHeight + 40 : 0)))
    }

    function step(list, now, by) { return list[Math.max(0, Math.min(list.length - 1, list.indexOf(now) + by))] }
    Connections {
        target: pad
        function onBackRequested() { appRoot.goBack() }
        function onPageRequested(by) { appRoot.activePage = padSupport.step(appRoot.pages, appRoot.activePage === "Instance" ? "Launch" : appRoot.activePage, by) }
        function onPartRequested(by) {
            if (appRoot.activePage === "Instance") { editor.tab = padSupport.step(appRoot.editorTabs, editor.tab, by); pad.restart(60) }
            else if (appRoot.activePage === "Settings") { appRoot.sectionRequested(by); pad.restart(360) }
            else if (appRoot.activePage === "Launch") { if (!appRoot.hasInstanceGroups) appRoot.changeZoom(by > 0 ? 1.12 : 1 / 1.12) }
            else if (appRoot.activePage === "Album") { /* It has no parts. */ }
            else if (appRoot.downloadSelection) { appRoot.projectIntroduction = by < 0; pad.restart(60) }
            else { appRoot.openDownloadCategory(padSupport.step(appRoot.downloadCategories, appRoot.downloadCategory, by)); pad.restart(60) }
        }
        function onSearchRequested() { if (appRoot.activePage !== "Instance") { appRoot.barSearch(); searchFocus.restart() } }
        function onViewRequested() { appRoot.sidebarMode = !appRoot.sidebarMode }
        function onResetRequested() { if (appRoot.activePage === "Launch") appRoot.resetCanvas() }
        function onPanned(dx, dy) { if (appRoot.activePage === "Launch" && !appRoot.hasInstanceGroups) { appRoot.panX -= dx; appRoot.panY -= dy } }
        // The launch bar and back: under a long list it is out of the way of the arrows.
        function onBarRequested() {
            if (padSupport.awayFrom) { pad.focusItem(padSupport.awayFrom); padSupport.awayFrom = null }
            else if (bottomDock.visible) { padSupport.awayFrom = pad.focused; pad.focusItem(bottomDock) }
        }
        function onNothingThere(direction) { if (appRoot.activePage === "Launch") canvas.padBeyond(direction) }
    }
    property Item awayFrom: null
    Connections { target: appRoot; function onActivePageChanged() { padSupport.awayFrom = null } }
    // The search field that has just opened.
    Timer { id: searchFocus; interval: 120; onTriggered: if (appRoot.activeFocusItem instanceof TextInput) { pad.focusItem(appRoot.activeFocusItem); pad.write() } }

    // ── The ring ──
    // Set a little off the item, in the accent and in the item's own shape; a second, fainter one
    // outside it keeps it legible on a background of the same colour.
    Loader {
        anchors.fill: parent
        active: inputMode.pad
        sourceComponent: Item {
            Item {
                id: ring
                readonly property real off: pad.pressing ? 1 : 4
                property real around: off
                Behavior on around { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                x: pad.ring.x - around; y: pad.ring.y - around
                width: pad.ring.width + 2 * around; height: pad.ring.height + 2 * around
                opacity: pad.ringShown ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                ShaderEffect {
                    readonly property real haloWidth: 3
                    readonly property real ringWidth: 3
                    readonly property real radius: pad.ringRadius + ring.around
                    readonly property vector2d surfaceSize: Qt.vector2d(width, height)
                    readonly property color ringColor: appRoot.accent
                    readonly property color haloColor: appRoot.darkMode ? "#40000000" : "#33FFFFFF"
                    anchors.fill: parent; anchors.margins: -haloWidth
                    fragmentShader: "qrc:/pgshaders/focusring.frag.qsb"
                }
            }

            PadHints { }
        }
    }
}
