// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Builds its content when it is needed and keeps it from then on: at once when it has to be on
// the screen (shown), otherwise in turn with the others that are near it.
// (Not `asynchronous`: a card built over several frames lost its glow.)
Loader {
    property bool shown: false
    property bool near: shown
    property bool built: false
    function want() { if (shown) built = true; else if (near && !built) appRoot.buildCardLater(this) }
    onShownChanged: want()
    onNearChanged: want()
    Component.onCompleted: want()
    Component.onDestruction: if (appRoot) appRoot.dropCardToBuild(this)
    active: built
}
