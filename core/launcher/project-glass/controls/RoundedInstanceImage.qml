// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

Item {
    id: roundedInstanceImage
    property url source
    property real cornerRadius: 6
    property bool defaultArtwork: false
    // The instance's placement of a custom picture (artworkPlacement).
    property var placement: ({})
    // Opaque tile under the artwork (the default art's tint is translucent), cut
    // to the same continuous corners: a round-cornered Rectangle behind showed up
    // to 7 px of its edge past the squircle near each corner (user, 2026-12-11).
    property color backing: "transparent"
    layer.enabled: true
    layer.smooth: true
    layer.effect: ContinuousClip { radius: roundedInstanceImage.cornerRadius }
    Rectangle { anchors.fill: parent; visible: roundedInstanceImage.backing.a > 0; color: roundedInstanceImage.backing }
    Rectangle { anchors.fill: parent; visible: roundedInstanceImage.defaultArtwork; color: roundedInstanceImage.defaultArtwork ? (macWindowMetrics.artworkTint(roundedInstanceImage.source) || "#80466E41") : "transparent" }
    Image {
        anchors.fill: parent
        anchors.margins: Math.min(parent.width,parent.height)*0.175
        visible: roundedInstanceImage.defaultArtwork
        source: roundedInstanceImage.defaultArtwork ? roundedInstanceImage.source : ""
        smooth: true; mipmap: true
        fillMode: Image.PreserveAspectFit
    }
    // Same aspect as a card, centred: a square thumbnail shows the middle
    // of the card's composition, as the card itself would at that size.
    Item {
        anchors.fill: parent
        visible: !roundedInstanceImage.defaultArtwork
        clip: true
        CardArtwork {
            readonly property real cardAspect: 240 / 168
            width: Math.max(parent.width, parent.height * cardAspect); height: width / cardAspect
            anchors.centerIn: parent
            source: roundedInstanceImage.defaultArtwork ? "" : roundedInstanceImage.source
            placement: roundedInstanceImage.placement
        }
    }
}
