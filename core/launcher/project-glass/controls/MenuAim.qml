// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Over a context menu's rows while a submenu is open (GlassMenu.qml): keeps the submenu there for a
// mouse that heads for it. The cone and the time are those DockOver measured in macOS 27.2.
MouseArea {
    id: aim
    property Item row: null
    // Where the mouse was last on the submenu's own row.
    property point from: Qt.point(0, 0)
    property bool lost: false
    readonly property real slack: 15 * Math.PI / 180
    anchors.fill: parent
    z: 90
    visible: row !== null && inputMode.mouse && !lost
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    onRowChanged: { lost = false; late.stop(); if (row) from = pointer.point.position }
    function heading(x, y) {
        var panel = row.subMenu.contentItem.parent, at = mapFromItem(panel, 0, 0)
        var right = at.x >= from.x, dx = right ? x - from.x : from.x - x, dy = y - from.y
        if (dx * dx + dy * dy <= 4) return true
        var reach = right ? at.x - from.x : from.x - at.x - panel.width
        if (dx <= 0 || reach <= 0) return false
        var angle = Math.atan2(dy, dx)
        return angle >= Math.atan2(at.y - from.y, reach) - slack && angle <= Math.atan2(at.y + panel.height - from.y, reach) + slack
    }
    onPositionChanged: function(mouse) {
        if (!row) return
        if (row.contains(mapToItem(row, mouse.x, mouse.y))) { from = Qt.point(mouse.x, mouse.y); late.stop() }
        else if (!heading(mouse.x, mouse.y)) lost = true
        else if (!late.running) late.start()
    }
    HoverHandler { id: pointer; parent: aim.parent }
    Timer { id: late; interval: 500; onTriggered: aim.lost = true }
    // Back on its row it may set out again.
    Connections { target: aim.row; function onHoveredChanged() { if (aim.row.hovered) aim.lost = false } }
}
