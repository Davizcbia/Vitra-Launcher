// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// One picture in front of everything, as in Photos: it grows out of its place in the grid and
// goes back into it, can be turned over like pages, looked at closely, and pulled down to close.
Popup {
    id: viewer
    required property var page
    parent: appRoot.contentItem
    x: 0; y: -appRoot.contentItem.y; width: appRoot.width; height: appRoot.height
    padding: 0; modal: true; dim: false; focus: true
    popupType: Popup.Item; closePolicy: Popup.NoAutoClose
    background: null
    readonly property var shots: page.shown
    readonly property var shot: shots[turner.currentIndex] || null
    // 0 in the grid, 1 in front.
    property real t: 0
    property bool leaving: false
    property bool bars: true
    property bool sure: false // "Delete" was pressed once
    property real pulled: 0
    property rect from: Qt.rect(0, 0, 0, 0)
    readonly property bool still: glassTuning.reducedMotion
    GlisseSpring { id: grow; stiffness: 300; damping: 34; onValueChanged: { viewer.t = Math.max(0, value); if (viewer.leaving && value < 0.004) viewer.finish() } }
    // Where the picture lies once it is in front.
    function fitted(shot) {
        var size = pictures.naturalSize(shot.file), w = size.width > 0 ? size.width : 16, h = size.height > 0 ? size.height : 9
        var s = Math.min(width / w, height / h)
        return Qt.rect((width - w * s) / 2, (height - h * s) / 2, w * s, h * s)
    }
    function aim(at) {
        var place = page.placeOf(at), fit = shots[at] ? fitted(shots[at]) : Qt.rect(0, 0, width, height)
        // Scrolled away or not made: it comes out of the middle.
        from = place && place.y + place.height > 0 && place.y < height ? place : Qt.rect(fit.x + fit.width * 0.1, fit.y + fit.height * 0.1, fit.width * 0.8, fit.height * 0.8)
    }
    function show(at) {
        leaving = false; bars = true; sure = false; pulled = 0
        open()
        sheets = shots; edition = -1
        turner.positionViewAtIndex(at, ListView.Beginning); turner.currentIndex = at
        aim(at); page.open = at; hold(at)
        grow.set(0, true); grow.set(1, still)
    }
    function leave() {
        if (leaving) return
        leaving = true; sure = false
        aim(turner.currentIndex)
        grow.set(0, still)
        if (still) finish()
    }
    function finish() { if (visible) close() }
    onVisibleChanged: appRoot.shotOpen = visible
    onClosed: { sheets = []; page.open = -1; leaving = false; told = "" }
    // What has just been done: the button says so for a moment.
    property string told: ""
    property bool toldWell: true
    Connections { target: appRoot; function onShotDone(what, ok) { viewer.told = what; viewer.toldWell = ok; tellTime.restart() } }
    Timer { id: tellTime; interval: 1600; onTriggered: viewer.told = "" }
    // The list is another one: the same picture stays in front. If that was removed, the next one
    // takes its place.
    property string showing: "" // Its file.
    property int held: 0
    // What the pages are made of: given to them here, so that it is known which list their place is in.
    property var sheets: []
    property int edition: -1
    function hold(at) { edition = album.edition; held = at; showing = shots[at] ? shots[at].file : "" }
    onShotsChanged: if (visible) {
        if (!shots.length) { close(); return }
        var at = shots.findIndex(function(s) { return s.file === showing })
        if (at < 0) at = Math.min(held, shots.length - 1)
        sheets = shots
        turner.positionViewAtIndex(at, ListView.Beginning); turner.currentIndex = at; page.open = at
        hold(at)
    }
    function step(by) { if (leaving || glance() > 1.01) return; var to = Math.max(0, Math.min(shots.length - 1, turner.currentIndex + by)); if (to !== turner.currentIndex) turner.currentIndex = to }
    function glance() { return turner.currentItem ? turner.currentItem.zoom : 1 }
    Connections {
        target: album
        function onRemoved(file, ok) {
            if (!viewer.visible) return
            if (ok && !viewer.shots.length) viewer.close()
        }
    }
    Timer { running: viewer.sure; interval: 3000; onTriggered: viewer.sure = false }

    contentItem: Item {
        id: stage
        focus: true
        Keys.onPressed: function(event) {
            event.accepted = true
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Back) viewer.leave()
            else if (event.key === Qt.Key_Left) viewer.step(-1)
            else if (event.key === Qt.Key_Right) viewer.step(1)
            else if (event.key === Qt.Key_Delete) viewer.askRemove()
            else if (event.matches(StandardKey.Copy)) appRoot.copyShot(viewer.shot)
            else event.accepted = false
        }
        Rectangle { anchors.fill: parent; color: "black"; opacity: Math.min(1, viewer.t) * (1 - Math.min(0.75, Math.abs(viewer.pulled) / Math.max(1, viewer.height) * 1.6)) }
        // The picture's rectangle goes from its place to the middle; the pages with it.
        Item {
            id: carrier
            readonly property rect fit: viewer.shot ? viewer.fitted(viewer.shot) : Qt.rect(0, 0, 1, 1)
            readonly property real small: Math.max(0.01, viewer.from.width / Math.max(1, fit.width))
            readonly property real grown: small + (1 - small) * viewer.t
            readonly property real pull: 1 - Math.min(0.35, Math.abs(viewer.pulled) / Math.max(1, viewer.height) * 0.7)
            width: viewer.width; height: viewer.height
            transformOrigin: Item.TopLeft
            scale: grown * pull
            readonly property real middleX: (viewer.from.x + viewer.from.width / 2) * (1 - viewer.t) + (fit.x + fit.width / 2) * viewer.t
            readonly property real middleY: (viewer.from.y + viewer.from.height / 2) * (1 - viewer.t) + (fit.y + fit.height / 2) * viewer.t + viewer.pulled
            x: middleX - (fit.x + fit.width / 2) * scale
            y: middleY - (fit.y + fit.height / 2) * scale
            ListView {
                id: turner
                anchors.fill: parent
                orientation: ListView.Horizontal; snapMode: ListView.SnapOneItem; highlightRangeMode: ListView.StrictlyEnforceRange
                highlightMoveDuration: viewer.still ? 0 : 280; highlightMoveVelocity: -1
                boundsBehavior: Flickable.DragAndOvershootBounds
                interactive: viewer.t > 0.99 && !viewer.leaving && !pinch.active && !pinch.second && viewer.glance() <= 1.01
                spacing: 40
                cacheBuffer: 1 // The next one each way is made: turning shows no empty page.
                model: viewer.sheets
                onCurrentIndexChanged: { viewer.sure = false; if (viewer.visible && !viewer.leaving && currentIndex >= 0 && viewer.edition === album.edition) { viewer.page.open = currentIndex; viewer.hold(currentIndex) } }
                delegate: Item {
                    id: sheet
                    required property var modelData
                    required property int index
                    width: viewer.width; height: viewer.height
                    property real zoom: 1
                    property real panX: 0
                    property real panY: 0
                    readonly property bool current: ListView.isCurrentItem
                    onCurrentChanged: if (!current) { zoom = 1; panX = 0; panY = 0 }
                    function bound() { var mx = Math.max(0, (fitBox.width * zoom - width) / 2), my = Math.max(0, (fitBox.height * zoom - height) / 2); panX = Math.max(-mx, Math.min(mx, panX)); panY = Math.max(-my, Math.min(my, panY)) }
                    // Towards the point it is asked at.
                    function zoomTo(z, x, y) { z = Math.max(1, Math.min(6, z)); var k = z / zoom, cx = x - width / 2, cy = y - height / 2; panX = cx - (cx - panX) * k; panY = cy - (cy - panY) * k; zoom = z; bound() }
                    readonly property rect fitBox: viewer.fitted(modelData)
                    Item {
                        id: frame
                        x: sheet.fitBox.x + sheet.panX; y: sheet.fitBox.y + sheet.panY; width: sheet.fitBox.width; height: sheet.fitBox.height
                        scale: sheet.zoom
                        // On its way it keeps the round corners it has in the grid.
                        layer.enabled: sheet.current && viewer.t < 0.99; layer.smooth: true
                        layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
                        layer.effect: ContinuousClip { radius: 12 / Math.max(0.05, carrier.scale) * Math.max(0, 1 - viewer.t) }
                        Image {
                            // What the grid shows already, until the large one is there.
                            anchors.fill: parent; visible: large.status !== Image.Ready && status === Image.Ready
                            source: pictures.url(sheet.modelData.file, Math.ceil(viewer.page.cellWidth * appRoot.glassPixelRatio / 160) * 160)
                        }
                        Image {
                            id: large
                            anchors.fill: parent; asynchronous: true; smooth: true; mipmap: true
                            source: pictures.url(sheet.modelData.file, sheet.zoom > 1.2 ? 0 : Math.ceil(Math.max(viewer.width, viewer.height) * appRoot.glassPixelRatio))
                            retainWhileLoading: true
                        }
                        Rectangle {
                            visible: large.status === Image.Error; anchors.fill: parent; color: "#1C1C1E"
                            Column {
                                anchors.centerIn: parent; spacing: 10
                                SymbolImage { anchors.horizontalCenter: parent.horizontalCenter; width: 40; height: 40; symbol: "photo"; tint: "#8E8E93" }
                                GlassText { text: appRoot.tr("The picture could not be read."); color: "#AEAEB2"; font.pixelSize: 14 }
                            }
                        }
                    }
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: function(event) { sheet.zoomTo(sheet.zoom * Math.pow(1.0016, event.angleDelta.y), event.x, event.y) }
                    }
                    DragHandler {
                        target: null; enabled: sheet.zoom > 1.01
                        property real x0: 0
                        property real y0: 0
                        onActiveChanged: if (active) { x0 = sheet.panX; y0 = sheet.panY }
                        onTranslationChanged: if (active) { sheet.panX = x0 + translation.x; sheet.panY = y0 + translation.y; sheet.bound() }
                    }
                    TapHandler {
                        exclusiveSignals: TapHandler.SingleTap | TapHandler.DoubleTap
                        onSingleTapped: viewer.bars = !viewer.bars
                        onDoubleTapped: function(point) { sheet.zoomTo(sheet.zoom > 1.01 ? 1 : 2.5, point.position.x, point.position.y) }
                    }
                }
            }
        }
        // Above the pages, and at once: a page would take the first finger for turning.
        Item {
            anchors.fill: parent
            PinchHandler {
                id: pinch
                target: null; enabled: viewer.t > 0.99 && !viewer.leaving
                dragThreshold: 0; grabPermissions: PointerHandler.CanTakeOverFromAnything
                property real start: 1
                // The pages let go of the first finger as soon as there is another: while they
                // still move, they would keep it.
                property bool second: false
                onGrabChanged: function(transition) { if (transition === PointerDevice.GrabPassive) second = true; else if (transition === PointerDevice.UngrabPassive || transition === PointerDevice.CancelGrabPassive) second = false }
                onActiveChanged: { if (!active) second = false; else { start = viewer.glance(); turner.cancelFlick(); turner.positionViewAtIndex(turner.currentIndex, ListView.Beginning) } }
                onActiveScaleChanged: if (active && turner.currentItem) turner.currentItem.zoomTo(start * activeScale, centroid.position.x, centroid.position.y)
            }
        }
        DragHandler {
            id: pullDown
            target: null; enabled: viewer.t > 0.99 && !viewer.leaving && viewer.glance() <= 1.01
            xAxis.enabled: false
            onActiveChanged: {
                if (active) return
                if (viewer.pulled > 110 || centroid.velocity.y > 900) { var at = viewer.pulled; viewer.leave(); viewer.pulled = at; back.restart() }
                else back.restart()
            }
            onTranslationChanged: if (active) viewer.pulled = translation.y > 0 ? translation.y : translation.y * 0.35
        }
        NumberAnimation { id: back; target: viewer; property: "pulled"; to: 0; duration: viewer.still ? 0 : 260; easing.type: Easing.OutCubic }

        // ── What can be done with it ──
        Item {
            id: controls
            anchors.fill: parent
            readonly property bool shown: viewer.bars && !viewer.leaving && viewer.t > 0.6 && !pullDown.active
            opacity: shown ? 1 : 0; visible: opacity > 0
            Behavior on opacity { enabled: !viewer.still; NumberAnimation { duration: 180 } }
            component Round: Rectangle {
                id: round
                property string symbol: ""
                property string name: ""
                property bool first: false
                signal pressed()
                width: 44; height: 44; radius: 22; color: roundArea.pressed ? "#99505055" : roundArea.containsMouse && inputMode.mouse ? "#99404045" : "#99242428"
                border.width: 1; border.color: "#26FFFFFF"
                opacity: enabled ? 1 : 0.35
                SymbolImage { anchors.centerIn: parent; width: 20; height: 20; symbol: round.symbol; tint: "white" }
                MouseArea { id: roundArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: round.pressed(); Pad.first: round.first; Accessible.role: Accessible.Button; Accessible.name: round.name }
            }
            Round { id: closeButton; x: 20; y: 20; symbol: "xmark"; name: appRoot.tr("Close"); onPressed: viewer.leave() }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; y: 20; height: 44; radius: 22; color: "#B3242428"; border.width: 1; border.color: "#26FFFFFF"
                width: Math.min(parent.width - 160, Math.max(whose.implicitWidth, when.implicitWidth) + 40)
                Column {
                    anchors.centerIn: parent; width: parent.width - 40; spacing: 0
                    GlassText { id: whose; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: viewer.shot ? viewer.shot.from : ""; textFormat: Text.PlainText; color: "white"; font.pixelSize: 14; font.bold: true }
                    GlassText { id: when; width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; color: "#D9FFFFFF"; font.pixelSize: 11
                        text: viewer.shot ? appRoot.dayText(viewer.shot.time) + " " + new Date(viewer.shot.time).toLocaleTimeString(Qt.locale(prismBridge.currentLanguage()), Locale.ShortFormat) + "  ·  " + (turner.currentIndex + 1) + " / " + viewer.shots.length : "" }
                }
            }
            Round { x: 20; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.left"; name: appRoot.tr("Previous"); visible: !inputMode.touch; enabled: turner.currentIndex > 0; onPressed: viewer.step(-1) }
            Round { anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.right"; name: appRoot.tr("Next"); first: true; visible: !inputMode.touch; enabled: turner.currentIndex < viewer.shots.length - 1; onPressed: viewer.step(1) }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 28
                width: actions.width + 12; height: 48; radius: 24; color: "#B3242428"; border.width: 1; border.color: "#26FFFFFF"
                Row {
                    id: actions
                    anchors.centerIn: parent; spacing: 2
                    Repeater {
                        model: [{ id: "copy", text: "Copy" }, { id: "folder", text: "Show in folder" }, { id: "card", text: "Use as card picture" }, { id: "remove", text: viewer.sure ? "Move to Recycle Bin" : "Delete" }]
                        delegate: Rectangle {
                            id: action
                            required property var modelData
                            width: actionText.implicitWidth + 28; height: 36; radius: 18
                            color: actionArea.pressed ? "#40FFFFFF" : actionArea.containsMouse && inputMode.mouse ? "#26FFFFFF" : "#00FFFFFF"
                            GlassText { id: actionText; anchors.centerIn: parent; text: appRoot.tr(viewer.told !== action.modelData.id ? action.modelData.text : viewer.toldWell ? "Done" : "Not possible"); color: action.modelData.id === "remove" ? "#FF6961" : "white"; font.pixelSize: 14; font.bold: true }
                            MouseArea {
                                id: actionArea
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.Button; Accessible.name: actionText.text
                                onClicked: {
                                    var id = action.modelData.id, shot = viewer.shot
                                    if (!shot) return
                                    if (id === "copy") appRoot.copyShot(shot)
                                    else if (id === "folder") prismBridge.showInFolder(shot.file)
                                    else if (id === "card") appRoot.useShot(shot)
                                    else viewer.askRemove()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    function askRemove() { if (!shot) return; if (sure) { sure = false; album.remove(shot.file) } else sure = true }
}
