// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass

// The picture side of a pinned world's, server's or friend's card. All there is of it are 64 x 64 pixels:
// as large as the card they are a grid of squares. So there the picture is out of focus, just
// enough to be a place seen from afar, and stands on it once more, small, every pixel a sharp square.
Item {
    id: pinFace
    required property var card
    // Its colours alone, for the light around the card.
    property bool plain: false
    readonly property bool world: card.kind === "world"
    readonly property url picture: card.background || (world ? Qt.resolvedUrl("../assets/version-grass.png") : "")
    readonly property bool ready: String(picture) === "" || ground.status === Image.Ready || ground.status === Image.Error
    // Under a picture with holes, and for a server that shows none.
    Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: pinFace.world ? "#4A5A52" : "#5B6B8C" } GradientStop { position: 1; color: pinFace.world ? "#26302B" : "#2A3348" } } }
    Item {
        anchors.fill: parent; clip: true
        Image {
            id: ground
            anchors.centerIn: parent
            // Past the edges: a blur is thin there.
            width: Math.max(parent.width, parent.height) * 1.16; height: width
            source: pinFace.picture; sourceSize: Qt.size(64, 64); asynchronous: true; smooth: true
            fillMode: Image.PreserveAspectCrop
            visible: pinFace.plain
        }
        MultiEffect {
            visible: !pinFace.plain && ground.status === Image.Ready
            anchors.fill: ground; source: ground
            autoPaddingEnabled: false
            blurEnabled: true; blur: 1; blurMax: pinFace.card.kind === "friend" ? 64 : 32 // A face is 8 x 8: only its colours.
            saturation: 0.2; brightness: -0.05
        }
        // Light from above, as on glass.
        Rectangle { visible: !pinFace.plain; anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#1FFFFFFF" } GradientStop { position: 0.55; color: "#00FFFFFF" } } }
    }
    Item {
        id: tile
        visible: !pinFace.plain
        readonly property real wanted: Math.max(44, Math.min(160, Math.min(parent.width, parent.height) * 0.4))
        // Whole screen pixels for each of its own, where that is about the size.
        readonly property real grid: 64 / appRoot.glassPixelRatio
        readonly property real fitting: Math.max(1, Math.round(wanted / grid)) * grid
        width: Math.abs(fitting - wanted) < wanted * 0.18 ? fitting : Math.round(wanted); height: width
        x: 18; y: 18
        RectangularShadow { anchors.fill: parent; radius: tile.width * 0.225; blur: tile.width * 0.3; offset: Qt.vector2d(0, tile.width * 0.05); color: "#66000000" }
        Item {
            anchors.fill: parent
            layer.enabled: true; layer.smooth: true
            layer.textureSize: Qt.size(Math.round(width * appRoot.glassPixelRatio * appRoot.cardTextureZoom), Math.round(height * appRoot.glassPixelRatio * appRoot.cardTextureZoom))
            layer.effect: ContinuousClip { radius: tile.width * 0.225; rimWidth: 1; rimColor: "#40FFFFFF" }
            Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#7C8DB0" } GradientStop { position: 1; color: "#4A5775" } } }
            // Enlarged eight times without smoothing, then brought to its size: the squares stay
            // sharp and equal at any scale of the screen and the canvas.
            Item {
                width: 512; height: 512
                transformOrigin: Item.TopLeft; scale: tile.width / width
                layer.enabled: true; layer.smooth: true; layer.mipmap: true; layer.textureSize: Qt.size(512, 512)
                Image { anchors.fill: parent; source: pinFace.picture; sourceSize: Qt.size(64, 64); smooth: false; fillMode: Image.PreserveAspectCrop }
            }
            SymbolImage { anchors.centerIn: parent; width: parent.width * 0.52; height: width; visible: String(pinFace.picture) === ""; symbol: !visible ? "" : pinFace.card.kind === "friend" ? "person.crop.circle" : "server.rack"; tint: "white" }
        }
    }
}
