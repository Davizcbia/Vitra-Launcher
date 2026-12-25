// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// A picture from the web or from a file, through PictureStore (PictureStore.h): shown at up to
// `edge` pixels, and asked for again, more and more rarely, for as long as it could not be had.
// One that has been shown stays until the address changes.
Image {
    id: picture
    property string address: ""
    property int edge: 512
    // Nothing will come: the server says there is no such picture, or it is no picture.
    readonly property bool hopeless: status === Image.Error && pictures.hopeless(address)
    property int attempt: 0
    readonly property var pauses: [5000, 15000, 60000, 300000]

    asynchronous: true; smooth: true; mipmap: true
    source: pictures.url(address, edge, attempt)
    onAddressChanged: attempt = 0
    // Nobody sees the window: nothing is asked for; once it is back, from the start.
    readonly property bool paused: appRoot.unseen
    onPausedChanged: if (!paused && status === Image.Error && !hopeless) attempt = 0
    Timer {
        interval: picture.pauses[Math.min(picture.attempt, picture.pauses.length - 1)]
        running: picture.status === Image.Error && !picture.hopeless && !picture.paused
        onTriggered: picture.attempt++
    }
}
