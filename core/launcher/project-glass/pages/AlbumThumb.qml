// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native

// One picture of the album's grid.
Item {
    id: thumb
    required property var modelData // {shot, at}
    required property var page
    readonly property bool taken: page.open === modelData.at
    readonly property bool lit: area.containsMouse && inputMode.mouse
    Component.onCompleted: page.places[modelData.at] = thumb
    Component.onDestruction: if (page && page.places[modelData.at] === thumb) delete page.places[modelData.at]
    Item {
        anchors.fill: parent
        opacity: thumb.taken ? 0 : 1
        scale: area.pressed && !glassTuning.reducedMotion ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        layer.enabled: true; layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
        layer.effect: ContinuousClip { radius: 12 }
        Rectangle { anchors.fill: parent; color: appRoot.darkMode ? "#1C1C1E" : "#E5E5EA" }
        Image {
            id: picture
            anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; smooth: true
            source: pictures.url(thumb.modelData.shot.file, Math.ceil(thumb.width * appRoot.glassPixelRatio / 160) * 160)
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 160 } }
        }
        SymbolImage { anchors.centerIn: parent; width: 26; height: 26; visible: picture.status === Image.Error; symbol: visible ? "photo" : ""; tint: appRoot.muted }
        // Whose it is, while it is pointed at and all are shown.
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 44
            opacity: thumb.lit && !thumb.page.only ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "#A0000000" } }
            GlassText { x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 9; width: parent.width - 24; text: thumb.modelData.shot.from; textFormat: Text.PlainText; elide: Text.ElideRight; color: "white"; font.pixelSize: 12; font.bold: true }
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        Pad.hint: "Open"
        Accessible.role: Accessible.Button; Accessible.name: thumb.modelData.shot.name
        function menu(x, y) { var at = mapToItem(appRoot.contentItem, x, y); thumb.page.openMenu(thumb.modelData.shot, at.x, at.y) }
        onClicked: function(mouse) { if (mouse.button === Qt.RightButton) menu(mouse.x, mouse.y); else thumb.page.show(thumb.modelData.at) }
        onPressAndHold: function(mouse) { if (inputMode.touch) menu(mouse.x, mouse.y); else mouse.accepted = false }
    }
}
