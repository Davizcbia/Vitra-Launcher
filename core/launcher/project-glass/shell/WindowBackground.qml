// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Wallpaper only: the Liquid Glass source for cards and page surfaces.
Item {
    id: backgroundLayer
    anchors.fill: parent
Rectangle {
    id: backgroundBackdrop
    anchors.fill: parent
    color: appRoot.backgroundMode==="Custom color"?appRoot.customColorStart:appRoot.backgroundColor
    visible: !macWindowMetrics.nativeSidebar
}
// A turned rectangle, not a Canvas: the GPU runs the colours between the stops, at the
// full depth of the texture it is drawn into (a Canvas is an 8-bit picture).
Item {
    id: customGradientLayer
    anchors.fill: parent; clip: true
    visible: appRoot.backgroundMode==="Custom color" && appRoot.customGradient && !macWindowMetrics.nativeSidebar
    Component { id: customGradientStop; GradientStop {} }
    Component { id: customGradientFill; Gradient { orientation: Gradient.Horizontal } }
    function rebuild() {
        var old = customGradientSheet.gradient
        var stops = appRoot.gradientStops.slice().sort(function(a, b) { return a.position - b.position })
        var fill = customGradientFill.createObject(customGradientSheet)
        fill.stops = stops.map(function(s) { return customGradientStop.createObject(fill, { position: s.position, color: s.color }) })
        customGradientSheet.gradient = fill
        if (old) old.destroy()
    }
    Component.onCompleted: rebuild()
    Connections { target: appRoot; function onGradientStopsJsonChanged() { customGradientLayer.rebuild() } }
    Rectangle {
        id: customGradientSheet
        readonly property real turn: appRoot.customGradientAngle * Math.PI / 180
        anchors.centerIn: parent
        width: Math.abs(parent.width * Math.cos(turn)) + Math.abs(parent.height * Math.sin(turn))
        height: Math.abs(parent.width * Math.sin(turn)) + Math.abs(parent.height * Math.cos(turn)) + 4
        rotation: appRoot.customGradientAngle
        antialiasing: false
    }
}
// The picture, and while it changes the next one over it. What is shown stays until the next one
// has been read; an address that cannot be read is asked again (NetPicture).
Item {
    id: wallpaperLayer
    anchors.fill: parent
    visible: appRoot.pictured && !macWindowMetrics.nativeSidebar
    readonly property string address: appRoot.wallpaper
    // The screen's pixels: no larger is it read where it is made to fit the window.
    readonly property size room: Qt.size(Math.ceil(Screen.width * Screen.devicePixelRatio), Math.ceil(Screen.height * Screen.devicePixelRatio))
    readonly property bool ownSize: appRoot.backgroundPlacement === "Center" || appRoot.backgroundPlacement === "Tile"
    readonly property bool fillsWindow: appRoot.backgroundPlacement === "Fill" || appRoot.backgroundPlacement === "Stretch"
    readonly property int fadeTime: appRoot.ultra ? 0 : glassTuning.reducedMotion ? 200 : 800
    property Item front: firstPicture
    readonly property Item next: front === firstPicture ? secondPicture : firstPicture
    property real blend: 0
    component Wallpaper: NetPicture {
        anchors.fill: parent
        clip: true; mipmap: false; cache: false; retainWhileLoading: true
        source: wallpaperLayer.ownSize ? pictures.url(address, 0, attempt)
                                       : pictures.wallpaper(address, wallpaperLayer.room, appRoot.backgroundPlacement === "Fit", attempt)
        fillMode: appRoot.backgroundPlacement === "Stretch" ? Image.Stretch
                  : appRoot.backgroundPlacement === "Fit" ? Image.PreserveAspectFit
                  : appRoot.backgroundPlacement === "Center" ? Image.Pad
                  : appRoot.backgroundPlacement === "Tile" ? Image.Tile : Image.PreserveAspectCrop
        z: wallpaperLayer.front === this ? 0 : 1
        // Under one that fills the window it need not fade out: the sum would be darker on the way.
        opacity: wallpaperLayer.front !== this ? wallpaperLayer.blend : wallpaperLayer.fillsWindow ? 1 : 1 - wallpaperLayer.blend
        visible: opacity > 0
        onStatusChanged: wallpaperLayer.arrived()
    }
    Wallpaper { id: firstPicture }
    Wallpaper { id: secondPicture }
    Component.onCompleted: change()
    onAddressChanged: change()
    function change() {
        settle()
        if (address === front.address) next.address = ""
        else if (address.length && front.address.length && front.status === Image.Ready) { next.address = address; arrived() }
        else { front.address = address; next.address = "" }
    }
    function arrived() {
        if (!next.address.length || next.status !== Image.Ready || wallpaperFade.running) return
        if (appRoot.backgroundMode === "Slideshow" && !wallpapers.mayChange()) { wallpaperWait.restart(); return }
        if (fadeTime > 0 && !appRoot.unseen) wallpaperFade.start()
        else { blend = 1; settle() }
    }
    // The next one is there now: it is the picture, and the one before is let go.
    function settle() {
        wallpaperFade.stop()
        if (blend > 0) { front = next; blend = 0; next.address = "" }
    }
    Timer { id: wallpaperWait; interval: 250; onTriggered: wallpaperLayer.arrived() }
    NumberAnimation {
        id: wallpaperFade
        target: wallpaperLayer; property: "blend"; from: 0; to: 1
        duration: wallpaperLayer.fadeTime; easing.type: Easing.InOutQuad
        onFinished: wallpaperLayer.settle()
    }
}
Image {
    id: themeCatArtwork
    objectName: "themeCatArtwork"
    anchors.right: parent.right; anchors.bottom: parent.bottom
    width: Math.min(460,appRoot.width*0.42); height: Math.min(540,appRoot.height*0.70)
    horizontalAlignment: Image.AlignRight; verticalAlignment: Image.AlignBottom
    fillMode: Image.PreserveAspectFit
    source: appRoot.themeCat.length ? themeStore.catImage(appRoot.themeCat) : ""
    visible: appRoot.activePage === "Launch" && appRoot.themeCat.length > 0
    asynchronous: true
}
}
