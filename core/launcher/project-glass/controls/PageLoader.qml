// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A page other than Launch. Made when it is opened, or before that when it is `soon` to be.
// One that is slow to make (Settings: a quarter of a second) is `kept`: made ahead while the
// window is idle, and then there for good. The others go half a minute after they were left;
// what they showed is found again through appRoot.pagePlaces. Of the memory a visit to every
// page left behind, that was a third (2026-12-24). Ultra Performance keeps none.
Loader {
    property bool wanted: false
    // It will probably be opened next: made in the background.
    property bool soon: false
    property bool kept: false
    // Left a moment ago: a quick look elsewhere finds it as it was, and it can still put away
    // what it holds (its handlers for being hidden do not run once it is let go).
    property bool lingering: false
    readonly property bool needed: wanted || soon
    onNeededChanged: { lingering = true; if (needed) away.stop(); else { away.interval = appRoot.ultra ? 1000 : 30000; away.restart() } }
    Timer {
        id: away
        onTriggered: {
            // Letting a page go takes a frame or two: not while something is moved or scrolled.
            if (!appRoot.ultra && wallpapers.moving()) { interval = 1000; restart(); return }
            lingering = false
            if (appRoot.ultra) prismBridge.trimInterface()
        }
    }
    active: appRoot.eagerPages || needed || lingering || (kept && !appRoot.ultra && appRoot.pagesWarm)
    asynchronous: !appRoot.eagerPages && !wanted
}
