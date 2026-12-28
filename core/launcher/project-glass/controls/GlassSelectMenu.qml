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
        drop.open = false; drop.settle()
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
    // Windows: iPadOS's pull-down (the Glass Lab's, 2026-12-27; Files' View Options on the iPad, 60 fps):
    //  open    the words turn into a clear drop that grows over them into the menu, its top edge where it
    //          is, passes its size a little and settles, while it frosts and its rows come into focus.
    //  press   one highlight capsule follows the pointer from row to row and
    //          the menu leans a few pixels after it; the row it's released on
    //          is chosen.
    //  close   clear at once, back into the words, which come out of the last of it with the new value.
    // The motion is DropMotion.qml's.
    // With no room below, the window's margins push the card up; it still grows out of the field.
    readonly property bool growMenu: appRoot.customWindowChrome
    readonly property bool calm: glassTuning.reducedMotion || appRoot.ultra
    readonly property real cardRadius: growMenu ? 20 : 14
    // Windows: as wide as its longest option.
    FontMetrics { id: selectMenuMetrics; font.pixelSize: 14; font.bold: appRoot.boldText }
    readonly property real menuTextWidth: {
        var widest = 0
        for (var i = 0; i < field.options.length; ++i)
            widest = Math.max(widest, selectMenuMetrics.advanceWidth(appRoot.tr(field.options[i])))
        return Math.ceil(widest)
    }
    // A list that scrolls runs to the menu's edges, and is cut there: the padding is its own then.
    readonly property bool scrolls: growMenu && field.options.length * field.rowHeight + 12 > height + 1
    padding: 6; topPadding: scrolls ? 0 : 6; bottomPadding: scrolls ? 0 : 6
    z: 300
    margins: growMenu ? 8 : -1
    width: growMenu ? Math.min(appRoot.width - 16, Math.max(field.width, menuTextWidth + 32 + 12 + 12))
                    : field.width
    // Up to 12 rows show whole. A longer list (languages, game versions) is ten and
    // a half high and scrolls: the cut row says that there is more.
    readonly property real visibleRows: field.options.length > 12 ? 10.5 : field.options.length
    height: Math.min(visibleRows * field.rowHeight + 12, appRoot.height - 24)
    // The field's top in the window as the menu opens (macOS: under the field, or over it).
    property real fieldTop: 0
    x: growMenu ? field.width - width : 0
    y: growMenu ? 0
                : fieldTop + field.height + 8 + height <= appRoot.height - 12
                  ? field.height + 8 : -height - 8
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

    // The words in the card's coordinates, taken as the menu opens
    // (the window's margins may have pushed the card off its edge).
    function captureTrigger() {
        var w = field.wordsWidth, left = field.width - w
        // From the card's requested place: the popup item isn't moved
        // there yet when the enter transition starts. Corrected a moment
        // later in case the window's margins pushed it.
        drop.source = Qt.rect(left - x, -y, w, field.height)
        Qt.callLater(function() {
            if (!selectorPopup.visible) return
            var p = field.mapToItem(selectorBackground, left, 0)
            drop.source = Qt.rect(p.x, p.y, w, field.height)
        })
    }
    DropMotion { id: drop; kind: "label"; panelWidth: selectorPopup.width; panelHeight: selectorPopup.height; corner: selectorPopup.cardRadius }
    readonly property DropMotion bloom: drop
    readonly property bool leaving: drop.busy && !drop.open
    Binding { target: selectorPopup.field; property: "labelReveal"; value: 0; when: selectorPopup.growMenu && selectorPopup.visible }
    enter: growMenu && !calm ? growIn : null
    exit: growMenu && !calm ? shrinkAway : null
    readonly property Transition growIn: Transition {
        SequentialAnimation {
            ScriptAction { script: { selectorPopup.captureTrigger(); drop.begin(true) } }
            NumberAnimation { target: drop; property: "clock"; from: 0; to: 1; duration: drop.openMs }
            ScriptAction { script: drop.settle() }
        }
    }
    readonly property Transition shrinkAway: Transition {
        SequentialAnimation {
            ScriptAction { script: drop.begin(false) }
            NumberAnimation { target: drop; property: "clock"; from: 0; to: 1; duration: drop.closeMs }
            ScriptAction { script: drop.settle() }
        }
    }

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
        if (calm || !growMenu) { drop.open = true; drop.settle() }
        fieldTop = field.mapToItem(appRoot.contentItem, 0, 0).y
        pressing = false; dragIndex = -1; litRow = -1; highlightMoved = false; leanX = 0; leanY = 0
        // A long list opens with the chosen row in the middle (its rows exist once it is visible).
        Qt.callLater(function() { if (visible && selectorList.interactive && field.currentIndex >= 0) selectorList.positionViewAtIndex(field.currentIndex, ListView.Center) })
    }
    background: Item {
        id: selectorBackground
        // The card's glass: the drop while it moves, then the card.
        MenuPanel {
            visible: selectorPopup.growMenu
            x: selectorPopup.leanX; y: selectorPopup.leanY; width: parent.width; height: parent.height
            open: selectorPopup.growMenu && selectorPopup.visible
            host: selectorPopup.field
            overArtwork: selectorPopup.field.overArtwork
            radius: selectorPopup.cardRadius
            bloom: drop
            // The field's words, on the glass: under it they would be bent by its edge.
            // On its way out or back its rows take no clicks (the second of two would choose the first row),
            // but where the field is, one opens it again.
            MouseArea {
                parent: selectorList.parent; anchors.fill: parent; z: 200
                visible: drop.busy && (!drop.open || drop.pw < 0.85)
                acceptedButtons: Qt.AllButtons; hoverEnabled: true
                onClicked: function(mouse) {
                    var at = mapToItem(selectorPopup.field, mouse.x, mouse.y)
                    if (selectorPopup.leaving && selectorPopup.field.contains(at)) selectorPopup.open()
                }
            }
            Item {
                visible: drop.busy && opacity > 0.01
                opacity: drop.open ? drop.words : drop.ease(0.05, 0.75, drop.seed)
                x: drop.source.x; y: drop.source.y; width: drop.source.width; height: drop.source.height
                GlassText {
                    readonly property Item own: selectorPopup.field.contentItem
                    anchors.fill: parent; leftPadding: selectorPopup.field.plain ? 0 : own.leftPadding; rightPadding: own.rightPadding
                    text: own.text; color: own.color; font.pixelSize: 13; horizontalAlignment: own.horizontalAlignment; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                }
                NativeChevron { anchors.right: parent.right; anchors.rightMargin: selectorPopup.field.plain ? 2 : 7; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; symbol: "appkit.selector"; tint: appRoot.ink; opacity: selectorPopup.field.plain ? 0.6 : 1 }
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
        topMargin: selectorPopup.scrolls ? 6 : 0; bottomMargin: topMargin
        implicitHeight: contentHeight + 2 * topMargin
        // A drag across the rows selects; the list only scrolls when it must.
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        ScrollBar.vertical: ScrollBar { }
        opacity: selectorPopup.growMenu ? drop.clear : 1
        transform: [Matrix4x4 { matrix: drop.matrixAt(selectorPopup.leftPadding, selectorPopup.topPadding) }, Translate { x: selectorPopup.leanX; y: selectorPopup.leanY }]
        // Cut to the drop and coming into focus.
        layer.enabled: drop.busy || selectorPopup.scrolls
        layer.smooth: true
        layer.effect: DropMotion.Contents { bloom: drop; atX: selectorPopup.leftPadding; atY: selectorPopup.topPadding }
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
