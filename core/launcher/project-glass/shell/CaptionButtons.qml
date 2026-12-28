// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// Windows 11 caption buttons (traffic lights switched off): 46 × 32 pt,
// Segoe Fluent Icons glyphs, flush with the top-right corner; close turns
// red (#C42B1C) with a white glyph on hover.
Row {
    id: captionButtons
    Pad.skip: true
    visible: appRoot.customWindowChrome && !appRoot.macWindowControls
    z: 1001
    x: appRoot.width - width; y: -appRoot.contentItem.y
    Repeater {
        model: [{kind: "minimize", name: appRoot.tr("Minimize"), glyph: ""},
                {kind: "zoom", name: appRoot.visibility === Window.Maximized ? appRoot.tr("Restore") : appRoot.tr("Maximize"), glyph: appRoot.visibility === Window.Maximized ? "" : ""},
                {kind: "close", name: appRoot.tr("Close"), glyph: ""}]
        delegate: Rectangle {
            required property var modelData
            readonly property bool closeButton: modelData.kind === "close"
            width: 46; height: 32
            color: captionArea.pressed ? (closeButton ? "#E5C42B1C" : (appRoot.darkMode ? "#0FFFFFFF" : "#0A000000"))
                   : captionArea.containsMouse ? (closeButton ? "#C42B1C" : (appRoot.darkMode ? "#1AFFFFFF" : "#0F000000")) : "transparent"
            Accessible.role: Accessible.Button; Accessible.name: modelData.name
            GlassText {
                anchors.centerIn: parent
                text: modelData.glyph
                font.family: "Segoe Fluent Icons"; font.pixelSize: 10; keepWeight: true
                color: parent.closeButton && captionArea.containsMouse ? "white"
                       : appRoot.active ? appRoot.ink : appRoot.muted
            }
            MouseArea { id: captionArea; anchors.fill: parent; hoverEnabled: true; onClicked: appRoot.windowButton(modelData.kind) }
        }
    }
}
