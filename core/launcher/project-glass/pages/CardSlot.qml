// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A card's place on the Launch page. The card itself (a dozen layers and effects) is
// built when it comes within a screen's width of the window, and kept from then on:
// all of them at once held the start for ~8 ms each (4x that on a slow computer),
// also with another page open (2026-12-12).
LazySlot {
    required property string key
    required property int index
    readonly property var card: appRoot.cardOf[key]
    // The card in the window's coordinates.
    property real cardLeft: 0
    property real cardTop: 0
    property real cardRight: 0
    property real cardBottom: 0
    readonly property bool pageOpen: appRoot.activePage === "Launch"
    function within(dx, dy) { return cardRight > -dx && cardLeft < canvas.width + dx && cardBottom > -dy && cardTop < canvas.height + dy }
    // macOS: its native cards read every one of them (syncCanvasCards).
    shown: appRoot.macNativeGlue || (pageOpen && within(0, 0))
    near: shown || ((pageOpen || appRoot.pagesWarm) && within(canvas.width, canvas.height / 2))
    // Ultra Performance: gone while another page is open.
    readonly property bool resting: appRoot.launchResting
    onRestingChanged: if (resting) built = false
    active: built && !!card // While the slot itself is being made, it can be shown before it has its card.
}
