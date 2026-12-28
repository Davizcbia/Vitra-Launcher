// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Context menu, with the measures DockOver took of macOS 27.2: 12 pt corners, 5 pt padding, rows of
// 24 with their text 16 from the edge (29 when any has a tick), as wide as the widest, a plate of the
// accent colour that is on the row at once. It is there at once, too, as the right button goes down
// (InputMode.cpp); a choice blinks, and the menu fades in 0.23 s. macOS itself keeps the system's
// menu (Popup.Native).
Menu {
    id: glassMenu
    popupType: Qt.platform.os === "osx" ? Popup.Native : Popup.Item
    // One that does not fit into the window scrolls to its own edges, and is cut there.
    readonly property bool scrolls: contentItem ? contentItem.contentHeight + 10 > appRoot.height - 16 : false
    padding: 5; topPadding: scrolls ? 0 : 5; bottomPadding: scrolls ? 0 : 5
    contentItem: ListView {
        id: rows
        topMargin: glassMenu.scrolls ? 5 : 0; bottomMargin: topMargin
        implicitHeight: contentHeight + 2 * topMargin
        model: glassMenu.contentModel; currentIndex: glassMenu.currentIndex
        interactive: glassMenu.scrolls; clip: glassMenu.scrolls
        ScrollIndicator.vertical: ScrollIndicator { }
        layer.enabled: glassMenu.scrolls; layer.smooth: true
        layer.effect: MenuMorphEffect { shapeRect: Qt.rect(-5, 0, width + 10, height); cornerX: 12; headY: 12; footY: 12 }
    }
    margins: 8
    overlap: 6
    // A finger or a controller has it beside what it belongs to (besideItem), with a width that knows.
    implicitWidth: {
        var wide = inputMode.mouse ? 110 : inputMode.touch ? 270 : 244
        for (var i = 0; i < count; ++i) { var row = itemAt(i); if (row && row.visible && row.wanted !== undefined) wide = Math.max(wide, row.wanted + 10) }
        return Math.min(460, wide)
    }
    // Hides this submenu's row. `visible` would open the menu itself.
    property bool rowHidden: false
    // Room for the ticks' column.
    readonly property bool ticks: { for (var i = 0; i < count; ++i) { var row = itemAt(i); if (row && row.checkable === true && row.checked === true && row.visible) return true } return false }
    function tellLines() { for (var i = 0; i < count; ++i) { var row = itemAt(i); if (row && row.ticks !== undefined) row.ticks = ticks } }
    onTicksChanged: tellLines()
    onCountChanged: tellLines()
    // A row was chosen: its plate goes off and on once.
    property bool chosen: false
    property bool dark: false
    delegate: GlassMenuItem { }
    background: MenuPanel {
        mac: true; open: glassMenu.visible; resting: glassMenu.openRow !== null
        // The mouse on its way to a submenu crosses other rows, which would close it: they do not feel it
        // while it stays inside the cone to the submenu's near side, for half a second at the most.
        MenuAim { parent: glassMenu.contentItem ? glassMenu.contentItem.parent : null; row: glassMenu.openRow }
        // What fades takes no more clicks. (Over the rows, which are its neighbours.)
        MouseArea { parent: glassMenu.contentItem ? glassMenu.contentItem.parent : null; anchors.fill: parent; z: 100; visible: glassMenu.going; acceptedButtons: Qt.AllButtons; hoverEnabled: true }
    }
    // The row whose submenu is open.
    readonly property Item openRow: { var row = itemAt(currentIndex); return row && row.subMenu && row.subMenu.visible && !row.subMenu.going ? row : null }
    onAboutToShow: { opacity = 1; chosen = false; dark = false; going = false }
    property bool going: false
    // In place of popup(): Qt's menus do not hear it while they are on their way out, since they still
    // count as shown. Asked for then, it comes as soon as that is over.
    property var again: null
    function show(x, y) { if (going) again = Qt.point(x, y); else place(x, y) }
    // One point beside the pointer; on its other side where the window ends.
    function place(x, y) {
        if (!inputMode.mouse) { popup(x, y); return }
        popup(x + 1, y)
        if (x + 1 + width > appRoot.width - margins) glassMenu.x = Math.max(margins, x - 1 - width)
    }
    onClosed: { going = false; if (again) { var at = again; again = null; place(at.x, at.y) } }
    onAboutToHide: going = true
    // Asked for with a finger or a controller, it grows out of what it belongs to; the mouse has it
    // at once, as every menu of the system.
    transformOrigin: Popup.TopLeft
    readonly property bool moves: !glassTuning.reducedMotion && !appRoot.ultra && popupType === Popup.Item
    readonly property bool grows: !inputMode.mouse && moves
    // (A popup does not ask a Transition whether it is enabled.)
    enter: grows ? growIn : null
    exit: grows ? shrinkAway : moves ? fadeAway : null
    readonly property Transition growIn: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.55; to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.9 }
    }
    readonly property Transition shrinkAway: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 130; easing.type: Easing.InCubic }
        NumberAnimation { property: "scale"; to: 0.8; duration: 130; easing.type: Easing.InCubic }
    }
    readonly property Transition fadeAway: Transition {
        SequentialAnimation {
            PropertyAction { target: glassMenu; property: "dark"; value: glassMenu.chosen }
            PauseAnimation { duration: glassMenu.chosen ? 67 : 0 }
            PropertyAction { target: glassMenu; property: "dark"; value: false }
            PauseAnimation { duration: glassMenu.chosen ? 34 : 0 }
            NumberAnimation { property: "opacity"; to: 0; duration: 230; easing.type: Easing.Bezier; easing.bezierCurve: [0.25, 0.1, 0.25, 1, 1, 1] }
        }
    }
}
