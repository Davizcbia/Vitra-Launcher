// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// The menu of a GlassSelect. In a file of its own, and never read by the closed
// field, so that ComboBox makes it only when it is first needed.
Popup {
    id: selectorPopup
    required property ComboBox field
    popupType:macWindowMetrics.nativeGlassDock ? Popup.Window : Popup.Item
    onOpened:if(macWindowMetrics.nativeGlassDock)macWindowMetrics.setAccountGlass(contentItem,true)
    onClosed: {
        if (macWindowMetrics.nativeGlassDock) macWindowMetrics.setAccountGlass(contentItem, false)
        pressing = false; dragIndex = -1; litRow = -1; leanX = 0; leanY = 0
    }
    Timer { interval:16;repeat:true;running:selectorPopup.visible && macWindowMetrics.nativeGlassDock;onTriggered:macWindowMetrics.setAccountGlass(selectorPopup.contentItem,true) }
    onVisibleChanged: field.menuOpen = visible
    // The open menu highlights a row once the pointer or a key moves there,
    // not the chosen row as soon as it opens.
    Connections { target: selectorPopup.field; function onHighlightedIndexChanged() { if (selectorPopup.opened) selectorPopup.highlightMoved = true } }
    // In the window the field keeps the focus: ComboBox takes the arrows, Enter and Space.
    focus: popupType === Popup.Window
    modal: false
    // Windows: the Glass Lab's menu picker (2026-12-09), aligned frame by
    // frame with the iOS Settings picker recording (60 fps):
    //  open    the field's label vanishes at once; a round, clear glass blob
    //          starts on the field, grows into the menu (held by the field's
    //          right edge) in ~150 ms, overshoots ~3 % and settles by ~200 ms
    //          while it frosts and its rows come into focus.
    //  press   one highlight capsule follows the pointer from row to row and
    //          the menu leans a few pixels after it; the row it's released on
    //          is chosen.
    //  close   the menu turns clear at once and shrinks back into the field
    //          in ~130 ms; only then the label fades and grows back (~170 ms),
    //          already showing the new value.
    // With no room below, the window's margins push the card up; it still grows out of the field.
    readonly property bool growMenu: appRoot.customWindowChrome
    readonly property bool calm: glassTuning.reducedMotion
    readonly property real cardRadius: growMenu ? 20 : 14
    // Windows: as wide as its longest option.
    FontMetrics { id: selectMenuMetrics; font.pixelSize: 14; font.bold: appRoot.boldText }
    readonly property real menuTextWidth: {
        var widest = 0
        for (var i = 0; i < field.options.length; ++i)
            widest = Math.max(widest, selectMenuMetrics.advanceWidth(appRoot.tr(field.options[i])))
        return Math.ceil(widest)
    }
    padding: 6
    z: 300
    margins: growMenu ? 8 : -1
    width: growMenu ? Math.min(appRoot.width - 16, Math.max(field.width, menuTextWidth + 32 + 12 + 2 * padding))
                    : field.width
    // Up to 12 rows show whole. A longer list (languages, game versions) is ten and
    // a half high and scrolls: the cut row says that there is more.
    readonly property real visibleRows: field.options.length > 12 ? 10.5 : field.options.length
    height: Math.min(visibleRows * field.rowHeight + 2 * padding, appRoot.height - 24)
    // The field's top in the window as the menu opens (macOS: under the field, or over it).
    property real fieldTop: 0
    x: growMenu ? field.width - width : 0
    y: growMenu ? 0
                : fieldTop + field.height + 8 + height <= appRoot.height - 12
                  ? field.height + 8 : -height - 8
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

    // The selector in the card's coordinates, taken as the menu opens
    // (the window's margins may have pushed the card off its edge).
    property rect triggerRect: Qt.rect(width - field.width, 0, field.width, field.height)
    function captureTrigger() {
        // From the card's requested place: the popup item isn't moved
        // there yet when the enter transition starts. Corrected a moment
        // later in case the window's margins pushed it.
        triggerRect = Qt.rect(-x, -y, field.width, field.height)
        Qt.callLater(function() {
            if (!selectorPopup.visible) return
            var p = field.mapToItem(selectorBackground, 0, 0)
            selectorPopup.triggerRect = Qt.rect(p.x, p.y, field.width, field.height)
        })
    }
    // 0 = the field, 1 = the menu; unclamped, so the overshoot carries the
    // size past the end.
    property real progress: 1
    property bool leaving: false
    enter: Transition {
        enabled: selectorPopup.growMenu
        SequentialAnimation {
            ScriptAction { script: {
                selectorPopup.captureTrigger()
                selectorPopup.leaving = false
                field.hideLabel()
                selectorPopup.progress = 0
            } }
            NumberAnimation { target: selectorPopup; property: "progress"; to: 1; duration: selectorPopup.calm ? 0 : 230; easing.type: Easing.OutBack; easing.overshoot: 1.0 }
        }
    }
    exit: Transition {
        enabled: selectorPopup.growMenu
        SequentialAnimation {
            ScriptAction { script: { selectorPopup.leaving = true; field.showLabel() } }
            NumberAnimation { target: selectorPopup; property: "progress"; to: 0; duration: selectorPopup.calm ? 0 : 130; easing.type: Easing.InOutQuad }
        }
    }

    // ── The morph, from progress ──
    function clamp01(v) { return Math.max(0, Math.min(1, v)) }
    readonly property real p: growMenu ? progress : 1
    readonly property real shapeT: clamp01(p)
    readonly property bool morphing: growMenu && shapeT > 0.001 && shapeT < 0.999
    readonly property real fromW: triggerRect.width
    readonly property real fromH: triggerRect.height
    // The glass grows between the field's rectangle and the menu's, held by
    // the field's right edge, dipping ~10 pt on the way. It ends on the card's own
    // place: the window's margins may have pushed the card off the field (it used to
    // stay at the field then, its last rows below the window).
    readonly property real dropW: fromW + (width - fromW) * p
    readonly property real dropH: fromH + (height - fromH) * p
    readonly property real fromRight: triggerRect.x + triggerRect.width
    readonly property real heldRight: fromRight + (width - fromRight) * p
    readonly property real bump: Math.sin(Math.PI * shapeT) * 10
    readonly property real dropX: heldRight - dropW + leanX
    readonly property real dropY: triggerRect.y * (1 - p) + bump + leanY
    // Round while small, the card's corners once open.
    readonly property real dropCorner: Math.min(dropW / 2, dropH / 2, cardRadius + Math.max(0, dropH / 2 - cardRadius) * (1 - shapeT))
    // The rows: scaled about the glass' middle (0.55 -> 1.04 with the
    // overshoot), coming into focus as it opens.
    readonly property real contentScale: growMenu ? Math.min(1.04, 0.55 + 0.45 * p) : 1
    readonly property real contentX: dropX + (dropW - width * contentScale) / 2
    readonly property real contentY: dropY + (dropH - height * contentScale) / 2
    readonly property real contentOpacity: !growMenu ? 1 : clamp01((shapeT - 0.2) / 0.5)
    // Clear and strongly refracting while small, dense frost once open; it
    // clears again the moment it is dismissed.
    readonly property real glassOpacity: !growMenu ? 1 : leaving ? Math.min(1, shapeT * 1.4) * 0.75 : Math.min(1, shapeT * 4)
    readonly property real glassFrost: leaving ? 0.25 * shapeT : 0.15 + 0.85 * shapeT
    readonly property real glassRefraction: 0.6 * (1 - shapeT)

    // ── Pressed: the menu leans a few pixels after the pointer ──
    property bool pressing: false
    property int dragIndex: -1
    property int pressIndex: -1
    property int litRow: -1
    property bool highlightMoved: false
    property real leanX: 0
    property real leanY: 0
    Behavior on leanX { enabled: !selectorPopup.pressing && !selectorPopup.calm; NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
    Behavior on leanY { enabled: !selectorPopup.pressing && !selectorPopup.calm; NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
    function lean(delta) { return calm ? 0 : 9 * delta / (Math.abs(delta) + 90) }
    onAboutToShow: {
        fieldTop = field.mapToItem(appRoot.contentItem, 0, 0).y
        pressing = false; dragIndex = -1; litRow = -1; highlightMoved = false; leanX = 0; leanY = 0
        // A long list opens with the chosen row in the middle (its rows exist once it is visible).
        Qt.callLater(function() { if (visible && selectorList.interactive && field.currentIndex >= 0) selectorList.positionViewAtIndex(field.currentIndex, ListView.Center) })
    }
    // The rows' list (at the padding) onto the glass: card point q goes to
    // (contentX, contentY) + s·q.
    readonly property matrix4x4 contentMatrix: {
        var s = contentScale, p = leftPadding, q = topPadding
        return Qt.matrix4x4(s, 0, 0, s * p + contentX - p,
                            0, s, 0, s * q + contentY - q,
                            0, 0, 1, 0,
                            0, 0, 0, 1)
    }

    background: Item {
        id: selectorBackground
        // The card's glass: the blob while it morphs, then the card.
        Item {
            id: grownCard
            visible: selectorPopup.growMenu && selectorPopup.shapeT > 0.001
            x: selectorPopup.dropX
            y: selectorPopup.dropY
            width: Math.max(1, selectorPopup.dropW)
            height: Math.max(1, selectorPopup.dropH)
            opacity: selectorPopup.glassOpacity
            layer.enabled: selectorPopup.morphing
            layer.smooth: true
            layer.effect: MenuMorphEffect {
                shapeRect: Qt.rect(0, 0, grownCard.width, grownCard.height)
                cornerX: selectorPopup.dropCorner
                headY: selectorPopup.dropCorner
                footY: selectorPopup.dropCorner
                // Its own lit edge while it is still a clear blob.
                rim: (appRoot.darkMode ? 0.22 : 0.5) * (1 - selectorPopup.shapeT)
            }
            MenuPanel {
                anchors.fill: parent
                open: selectorPopup.growMenu && selectorPopup.visible
                host: selectorPopup.field
                overArtwork: selectorPopup.field.overArtwork
                radius: selectorPopup.morphing ? selectorPopup.dropCorner : selectorPopup.cardRadius
                glassFrost: selectorPopup.glassFrost
                glassRefraction: selectorPopup.glassRefraction
            }
        }
        Loader {
            anchors.fill: parent; active: !selectorPopup.growMenu
            sourceComponent: GlassPane {
                // Item radius (8) plus the 6 pt menu padding.
                radius: 14
                emphasized: true
                color:macWindowMetrics.nativeAccountGlass?"transparent":appRoot.glassStrong
                edgeGlow:!macWindowMetrics.nativeAccountGlass
                border.width:macWindowMetrics.nativeAccountGlass?0:1
                border.color: appRoot.outline
            }
        }
    }
    contentItem: ListView {
        id: selectorList
        clip: true
        model: selectorPopup.visible ? selectorPopup.field.delegateModel : null
        currentIndex: selectorPopup.field.highlightedIndex
        onContentYChanged:if(selectorPopup.visible && macWindowMetrics.nativeGlassDock)macWindowMetrics.setAccountGlass(selectorPopup.contentItem,true)
        implicitHeight: contentHeight
        // A drag across the rows selects; the list only scrolls when it must.
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        ScrollBar.vertical: ScrollBar { }
        opacity: selectorPopup.contentOpacity
        transform: Matrix4x4 { matrix: selectorPopup.growMenu ? selectorPopup.contentMatrix : Qt.matrix4x4() }
        // Clipped to the drop (in the list's own coordinates) and coming into focus.
        layer.enabled: selectorPopup.morphing
        layer.smooth: true
        layer.effect: MenuMorphEffect {
            readonly property real s: Math.max(0.001, selectorPopup.contentScale)
            shapeRect: Qt.rect((selectorPopup.dropX - selectorPopup.contentX) / s - selectorPopup.leftPadding,
                               (selectorPopup.dropY - selectorPopup.contentY) / s - selectorPopup.topPadding,
                               selectorPopup.dropW / s, selectorPopup.dropH / s)
            cornerX: selectorPopup.dropCorner / s
            headY: selectorPopup.dropCorner / s
            footY: selectorPopup.dropCorner / s
            blur: 8 * (1 - selectorPopup.shapeT)
        }
        // The plate: lights the row under the pointer. The first row lights
        // up in place and at once; later rows slide to it.
        Rectangle {
            id: selectorPlate
            // Among the rows, so it scrolls with them (a ListView keeps its own children still).
            parent: selectorList.contentItem
            visible: selectorPopup.growMenu
            z: -1
            // Glass Lab: one capsule slides between rows; brighter while pressed.
            width: selectorList.width
            height: selectorPopup.field.rowHeight - 2
            radius: height / 2
            color: appRoot.ink
            opacity: selectorPopup.litRow < 0 ? 0 : selectorPopup.pressing ? 0.2 : 0.11
            Behavior on opacity { enabled: !selectorPopup.calm; NumberAnimation { duration: 110 } }
            property bool slides: false
            Behavior on y {
                enabled: selectorPlate.slides && !selectorPopup.calm
                NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
            }
            Connections {
                target: selectorPopup
                function onLitRowChanged() {
                    if (selectorPopup.litRow < 0) { selectorPlate.slides = false; return }
                    selectorPlate.y = selectorPopup.litRow * selectorPopup.field.rowHeight + 1
                    selectorPlate.slides = true
                }
            }
        }
        // Watches presses without taking them, so the rows still click.
        Item {
            parent: selectorList
            anchors.fill: parent
            z: 100
            visible: selectorPopup.growMenu
            PointHandler {
                acceptedButtons: Qt.LeftButton
                function rowAt(pos) {
                    var row = selectorList.indexAt(pos.x + selectorList.contentX, pos.y + selectorList.contentY)
                    return row >= 0 && row < selectorPopup.field.options.length ? row : -1
                }
                onActiveChanged: {
                    if (active) {
                        selectorPopup.pressIndex = rowAt(point.pressPosition)
                        selectorPopup.dragIndex = selectorPopup.pressIndex
                        selectorPopup.pressing = true
                        selectorPopup.leanX = selectorPopup.lean(point.position.x - selectorList.width / 2)
                        selectorPopup.leanY = selectorPopup.lean(point.position.y - selectorList.height / 2)
                        return
                    }
                    var release = selectorPopup.dragIndex
                    selectorPopup.pressing = false
                    selectorPopup.dragIndex = -1
                    selectorPopup.leanX = 0; selectorPopup.leanY = 0
                    // A press released on the row it started on is that row's click.
                    if (release >= 0 && release !== selectorPopup.pressIndex) {
                        selectorPopup.field.currentIndex = release
                        selectorPopup.field.chosen(selectorPopup.field.options[release])
                        selectorPopup.close()
                    }
                }
                onPointChanged: {
                    if (!active) return
                    selectorPopup.dragIndex = rowAt(point.position)
                    selectorPopup.leanX = selectorPopup.lean(point.position.x - selectorList.width / 2)
                    selectorPopup.leanY = selectorPopup.lean(point.position.y - selectorList.height / 2)
                }
            }
        }
    }
}
