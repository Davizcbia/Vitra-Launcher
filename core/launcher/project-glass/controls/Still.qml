// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Something that hardly ever changes, drawn once and kept as one picture. What it was made from
// (the decoded photograph, masks, the steps of a blur) goes again: for 23 instance cards that was
// 100 MB of video memory, which on a computer without a graphics card of its own is the
// launcher's memory (2026-12-25). The picture before stays until the new one is drawn.
//
// `made` names everything the content depends on: when it changes, it is made again.
Item {
    id: still
    property Component content
    property string made: ""
    // Whose picture it is: when that changes, the one before is not shown any longer.
    property string subject: ""
    onSubjectChanged: { drawn = false; again() }
    // Everything is there that is to be in the picture (a photograph is read on another thread).
    // The content says so with a property of the same name; without one it is ready at once.
    readonly property bool ready: !!maker.item && (maker.item.ready === undefined || maker.item.ready)
    // Drawn again in every frame, while it is being resized.
    property bool live: false
    property size pixels: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
    // Shown as it is; otherwise only `picture` is used.
    property alias shown: kept.visible
    readonly property alias picture: kept
    property bool wanted: true

    property alias mipmap: kept.mipmap

    property bool settled: false
    property bool last: false
    readonly property string version: made + "|" + pixels.width + "x" + pixels.height + "|" + appRoot.graphicsMade
    // Before the first picture whatever is there is shown; after that the old one, until all is ready.
    property bool drawn: false
    function again() { settled = false; last = false; if (ready || (maker.item && !drawn)) kept.scheduleUpdate() }
    onVersionChanged: again()
    onLiveChanged: if (!live) again()
    onReadyChanged: if (ready) kept.scheduleUpdate()
    Item {
        id: stage
        width: still.width; height: still.height
        Loader {
            id: maker
            anchors.fill: parent
            active: still.wanted && (still.live || !still.settled)
            sourceComponent: still.content
            onLoaded: if (still.ready || !still.drawn) kept.scheduleUpdate()
        }
    }
    ShaderEffectSource {
        id: kept
        anchors.fill: parent
        visible: false; smooth: true
        // Not the loaded item: that one goes, and the picture would go with it.
        sourceItem: still.wanted ? stage : null
        hideSource: true; live: still.live
        textureSize: still.pixels
        onScheduledUpdateCompleted: {
            if (!still.ready) return
            still.drawn = true
            if (still.last) still.settled = true
            else if (!still.live) settle.restart()
        }
    }
    // Not let go at once: what comes with this change (a new size, a layer within) may take
    // another frame. Drawn a last time then.
    Timer { id: settle; interval: 300; onTriggered: if (still.ready && !still.live) { still.last = true; kept.scheduleUpdate() } }
}
