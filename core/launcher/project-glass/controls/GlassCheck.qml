// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Checkbox of a list of options (Glisse, macOS). `partial`: some of them.
CheckBox {
    id: glassCheck
    property bool partial: false
    readonly property bool filled: checked || partial
    padding: 0; implicitWidth: 20; implicitHeight: 20
    hoverEnabled: true
    opacity: enabled ? 1 : 0.4
    contentItem: null
    indicator: Rectangle {
        width: 20; height: 20; radius: 6
        x: (glassCheck.width - width) / 2; y: (glassCheck.height - height) / 2
        scale: glassCheck.down ? 0.92 : 1
        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 120 } }
        color: glassCheck.filled ? appRoot.accent : appRoot.darkMode ? "#1AFFFFFF" : "#1A000000"
        Behavior on color { enabled: !glassTuning.reducedMotion; ColorAnimation { duration: 120 } }
        border.width: glassCheck.filled ? 0 : 1; border.color: appRoot.darkMode ? "#14FFFFFF" : "#14000000"
        Image {
            anchors.fill: parent; visible: glassCheck.filled
            sourceSize: Qt.size(20, 20)
            source: "../assets/symbols/control." + (glassCheck.partial ? "dash" : "check") + (appRoot.accentButtonText.hslLightness > 0.5 ? ".white" : "") + ".svg"
        }
    }
}
