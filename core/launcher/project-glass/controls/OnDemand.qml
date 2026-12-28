// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A sheet or menu that is made when it is first opened, and then kept. One that is opened often
// is made `ahead` of that, while the window is idle (not with Ultra Performance). `get()` makes
// it now.
Loader {
    property bool ahead: false
    property bool asked: false
    // Something that opens it by itself.
    property bool wanted: false
    onWantedChanged: if (wanted) asked = true
    // Not any more while it is on its way out (GlassSheet.leaving).
    readonly property bool shown: item !== null && item.visible && item.leaving !== true
    function get() { asked = true; return item }
    function open() { get().open() }
    active: asked || appRoot.eagerPages || (ahead && appRoot.pagesWarm)
    asynchronous: !asked && !appRoot.eagerPages
}
