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
    implicitHeight: 48
    scale: down && !glassTuning.reducedMotion ? 1.03 : 1
    Behavior on scale { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.002 } }
    opacity: enabled ? 1 : 0.45
    contentItem: GlassText {
        text: alertButton.text; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
        font.pixelSize: 16; font.bold: true
        color: alertButton.destructive ? (appRoot.darkMode ? "#FF9A94" : "#E0342B") : alertButton.primary ? appRoot.accentButtonText : appRoot.ink
    }
    background: Rectangle {
        radius: height / 2
        color: alertButton.primary ? appRoot.primaryFill(alertButton.down, alertButton.hovered) : appRoot.buttonFill(alertButton.down, alertButton.hovered)
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
