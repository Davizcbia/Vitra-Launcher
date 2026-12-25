// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Small round glyph button (macOS list +/− controls).
Rectangle {
    id: glyphButton
    property string glyph: ""
    signal clicked()
    implicitWidth: 26; implicitHeight: 26; radius: height / 2
    opacity: enabled ? 1 : 0.4
    color: appRoot.buttonFill(glyphTap.pressed, glyphHover.hovered)
    Accessible.role: Accessible.Button; Accessible.name: glyph
    ButtonRim {}
    GlassText { anchors.centerIn: parent; text: glyphButton.glyph; color: appRoot.buttonText; font.pixelSize: 16; font.bold: true }
    HoverHandler { id: glyphHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: glyphTap; onTapped: glyphButton.clicked() }
}
