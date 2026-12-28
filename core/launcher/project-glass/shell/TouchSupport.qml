// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// What a finger does with the window as a whole, as on an iPad: from the left edge it pulls the
// page aside and what was before it comes out (or, where there is nothing before it, the
// sidebar); on the sidebar it pushes that away. What belongs to one control is in that control.
Item {
    id: touchSupport
    parent: appRoot.contentItem
    anchors.fill: parent
    z: 900
    visible: inputMode.touch
    Pad.skip: true

    // ── Back ──
    // The step back is taken as the pull begins; a picture of the page that was left lies over
    // it and follows the finger. Let go too early, it returns, and so does the page.
    property var before: null           // what to put back
    property bool pulling: false
    // What a page that is left lets go of (Main.qml, onDownloadSelectionChanged).
    readonly property var kept: ["projectSegments", "projectGallery", "projectBody", "projectBodyHtml", "projectTranslation", "projectTranslatedSegments", "projectTranslatedDetail", "projectBodyError", "selectedRelease"]
    function pageOf() {
        var now = { page: appRoot.activePage, selection: appRoot.downloadSelection, shelf: appRoot.downloadShelf, history: appRoot.downloadHistory,
                    introduction: appRoot.projectIntroduction, seen: appRoot.projectIntroductionSeen, favorites: appRoot.downloadFavoritesOnly, loading: appRoot.projectBodyBusy,
                    place: releasePageLoader.item ? releasePageLoader.item.introduction.contentY + releasePageLoader.item.introduction.topMargin : 0, texts: {} }
        kept.forEach(function(name) { now.texts[name] = appRoot[name] })
        return now
    }
    readonly property bool pageBefore: !appRoot.ultra && appRoot.liquidGlass
        && !appRoot.instancePickerOpen && !appRoot.accountMenuOpen && !appRoot.cardSizeEditing // These are what goes first.
        && (appRoot.activePage === "Instance" || (appRoot.activePage === "Download" && !basket.shown && (!!appRoot.downloadSelection || !!appRoot.downloadShelf)))
    function putBack() {
        var was = before
        if (!was) return
        if (was.page === "Instance") {
            appRoot.activePage = "Instance"
            if (appRoot.coreEditing) prismBridge.watchInstance(appRoot.editingInstanceKey)
        } else {
            appRoot.downloadFavoritesOnly = was.favorites
            appRoot.downloadShelf = was.shelf; appRoot.downloadSelection = was.selection; appRoot.downloadHistory = was.history
            appRoot.projectIntroductionSeen = was.seen; appRoot.projectIntroduction = was.introduction
            if (!was.selection) return
            var held = appRoot.projectHeld
            appRoot.projectHeld = false
            if (!held) kept.forEach(function(name) { appRoot[name] = was.texts[name] })
            if (!held && was.introduction && was.loading) appRoot.loadIntroduction()
            else if (releasePageLoader.item) releasePageLoader.item.introduction.place = was.place
        }
    }
    ShaderEffectSource {
        id: leaf
        parent: appRoot.contentItem
        z: 30 // Over the pages, under the bars.
        property bool wanted: false
        property bool out: false
        function take() { wanted = true; sourceItem = contentScene; x = 0; out = true; letGo.stop(); scheduleUpdate() }
        function drop() { out = false; sourceItem = null; wanted = false; touchSupport.before = null; appRoot.releaseProject(); letGo.restart() }
        width: contentScene.width; height: contentScene.height
        format: appRoot.bufferFormat
        textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
        // A moment longer than it is needed: the picture's memory is only given back by a frame
        // that finds it without a source.
        visible: out || letGo.running; live: false; smooth: true
        onScheduledUpdateCompleted: if (wanted) { wanted = false; touchSupport.before = touchSupport.pageOf(); touchSupport.pulling = true; appRoot.projectHeld = !!appRoot.downloadSelection && appRoot.activePage === "Download" && !appRoot.downloadHistory.length; appRoot.goBack() }
    }
    Timer { id: letGo; interval: 100 }
    // The page below is a little darker until it is reached.
    Rectangle { parent: appRoot.contentItem; z: 29; anchors.fill: parent; color: "black"; visible: leaf.out; opacity: 0.28 * (1 - Math.min(1, leaf.x / Math.max(1, leaf.width))) }
    Rectangle {
        parent: appRoot.contentItem; z: 29; visible: leaf.out
        x: leaf.x - width; width: 26; height: leaf.height
        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#59000000" } }
    }
    GlisseSpring {
        id: glide
        property bool leaving: false
        stiffness: 300; damping: 35
        // Done where it cannot be told from done; the spring itself takes a second longer.
        function go(from, speed, out) {
            leaving = out; value = from; velocity = speed
            if (glassTuning.reducedMotion) { value = out ? leaf.width : 0; arrive() } else set(out ? leaf.width : 0, false)
        }
        function arrive() {
            moving = false
            leaf.x = leaving ? leaf.width : 0
            if (leaving) leaf.drop(); else { touchSupport.putBack(); after.restart() }
        }
        onValueChanged: {
            if (!moving) return
            leaf.x = Math.max(0, value)
            if (leaving ? value > leaf.width - 1 : value < 0.6 && Math.abs(velocity) < 60) arrive()
        }
    }
    // The page that came back has to be drawn before its picture goes.
    Timer { id: after; interval: 90; onTriggered: leaf.drop() }

    Item {
        width: 16; height: parent.height
        enabled: inputMode.touch && !appRoot.Overlay.overlay.visible
        // A row of cards under it would have taken a quick pull for its own.
        MouseArea { anchors.fill: parent }
        DragHandler {
            id: edgeDrag
            target: null
            acceptedDevices: PointerDevice.TouchScreen
            yAxis.enabled: false
            dragThreshold: 8
            property real speed: 0
            property real way: 0
            property real from: 0 // where the page was as it was caught
            onActiveChanged: {
                if (active) {
                    way = 0; speed = 0; from = 0
                    if (glide.moving) { from = leaf.x; glide.moving = false; touchSupport.pulling = true } // Caught on its way.
                    else if (touchSupport.pageBefore && !leaf.out) leaf.take()
                    return
                }
                if (inputMode.rested()) speed = 0
                if (leaf.out) {
                    // A picture that is not there yet has moved nothing.
                    var gone = touchSupport.pulling && leaf.x + speed * 0.25 > leaf.width * 0.4
                    touchSupport.pulling = false
                    if (leaf.wanted) { leaf.drop(); if (way + speed * 0.2 > 70) appRoot.goBack(); return }
                    glide.go(leaf.x, speed, gone)
                } else if (way + speed * 0.2 > 70 && appRoot.canGoBack) appRoot.goBack()
            }
            onCentroidChanged: {
                if (!active) return
                way = centroid.scenePosition.x - centroid.scenePressPosition.x; speed = centroid.velocity.x
                if (leaf.out && touchSupport.pulling) leaf.x = Math.max(0, from + way)
                else if (!leaf.out && !appRoot.canGoBack && !appRoot.sidebarMode && way > 26) appRoot.sidebarMode = true
            }
        }
    }
    // The sidebar is pushed away over all of its width.
    Item {
        x: 16; width: Math.max(0, sidebar.width - 16); height: parent.height
        enabled: inputMode.touch && appRoot.sidebarMode && !appRoot.Overlay.overlay.visible
        DragHandler {
            target: null
            acceptedDevices: PointerDevice.TouchScreen
            yAxis.enabled: false
            dragThreshold: 14
            onCentroidChanged: if (active && centroid.scenePosition.x - centroid.scenePressPosition.x < -46) appRoot.sidebarMode = false
        }
    }
    // Everything a tap on the top edge does: to the beginning of the page (WindowDragStrip).
    NumberAnimation { id: toTop; property: "contentY"; duration: glassTuning.reducedMotion ? 0 : 380; easing.type: Easing.OutCubic }
    Connections {
        target: appRoot
        function onTopRequested() {
            var view = pad.view()
            if (!view) return
            view.cancelFlick(); toTop.stop(); toTop.target = view; toTop.to = view.originY - view.topMargin; toTop.start()
        }
    }
}
