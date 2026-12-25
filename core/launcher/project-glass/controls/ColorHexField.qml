// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Hex field with a leading colour well (macOS NSColorWell): the well shows the
// colour and opens the shared colour panel. A typed colour counts once it is whole.
ConnectionField {
    id: colorHexField
    property string value: "#000000"
    signal picked(string value)
    leftPadding: 38
    font.family: "Consolas"
    onTextEdited: if (/^#[0-9a-fA-F]{6}$/.test(text)) picked(text)
    Binding on text { when: !colorHexField.activeFocus; value: colorHexField.value; restoreMode: Binding.RestoreNone }
    Rectangle {
        x: 8; anchors.verticalCenter: parent.verticalCenter
        width: 22; height: 22; radius: 11
        color: colorHexField.value
        border.width: 1; border.color: appRoot.darkMode ? "#40FFFFFF" : "#26000000"
        TapHandler { cursorShape: Qt.PointingHandCursor; onTapped: appRoot.pickColor(colorHexField.value, function(value) { colorHexField.picked(value) }) }
    }
}
