// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// One of an alert's two capsules (AlertSheet.qml).
Button {
    id: alertButton
    property bool primary: false
    property bool destructive: false
    Layout.fillWidth: true; Layout.preferredWidth: 1
    implicitHeight: 44
    scale: down && !glassTuning.reducedMotion ? 0.97 : 1
    Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    opacity: enabled ? 1 : 0.45
    contentItem: GlassText {
        text: alertButton.text; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
        font.pixelSize: 15; font.bold: true
        color: alertButton.destructive ? (appRoot.darkMode ? "#FF8A84" : "#E0342B") : alertButton.primary ? appRoot.accentButtonText : appRoot.ink
    }
    background: Rectangle {
        radius: height / 2
        color: alertButton.primary ? appRoot.primaryFill(alertButton.down, alertButton.hovered) : appRoot.buttonFill(alertButton.down, alertButton.hovered)
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
