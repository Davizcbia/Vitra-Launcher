// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A GlassSheet whose contents are made when it first opens, and then kept: most
// sheets are never opened in a session. Ids in `body` are not visible outside it;
// its root has begin() where opening has to prepare something.
GlassSheet {
    id: lazySheet
    property Component body: null
    property bool made: false
    readonly property Item view: sheetBody.item
    onAboutToShow: made = true
    onVisibleChanged: if (visible && view && view.begin) view.begin() // Not onOpened: that waits for the animation.
    // The id also keeps Qt from putting this off (a deferred contentItem), which left
    // the sheets' bindings on a stand-in item.
    contentItem: Loader { id: sheetBody; active: lazySheet.made; sourceComponent: lazySheet.body }
}
