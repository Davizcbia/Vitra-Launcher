// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What a sheet or a notice stands on: the glass of iOS 26's questions (MenuPanel.qml), a little darker
// (in light: lighter), for whole sentences are read on it.
MenuPanel {
    radius: 36
    // While it can be seen: the page is blurred for it only then.
    property bool shown: visible
    open: shown
    overArtwork: true
}
