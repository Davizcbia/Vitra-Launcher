// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// The Download lists' header: the instance downloads go to, and whether only what works
// with it is listed.
Row {
    id: downloadTarget
    property real maxWidth: 0
    spacing: 12; height: 38
    BackdropText {
        height: parent.height; verticalAlignment: Text.AlignVCenter
        width: Math.min(implicitWidth, Math.max(0, downloadTarget.maxWidth - (fitsChip.visible ? fitsChip.width + 12 : 0)))
        text: appRoot.tr("Target · ") + appRoot.targetText; textFormat: Text.PlainText
        color: appRoot.muted; font.pixelSize: 12; elide: Text.ElideRight
    }
    Rectangle {
        id: fitsChip
        readonly property bool on: appRoot.downloadFitsOnly
        visible: appRoot.downloadFitsKnown && !appRoot.downloadFavoritesOnly
        anchors.verticalCenter: parent.verticalCenter
        width: fitsRow.width + 22; height: 26; radius: 13
        color: on ? Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, fitsTap.pressed ? 0.5 : fitsHover.hovered ? 0.4 : 0.3)
                  : appRoot.buttonFill(fitsTap.pressed, fitsHover.hovered)
        Row {
            id: fitsRow
            anchors.centerIn: parent; spacing: 5
            SymbolImage { visible: fitsChip.on; width: 11; height: 11; anchors.verticalCenter: parent.verticalCenter; symbol: "checkmark.round"; tint: appRoot.accentLabel }
            GlassText { text: appRoot.tr("Compatible only"); color: fitsChip.on ? appRoot.accentLabel : appRoot.muted; font.pixelSize: 12; font.bold: fitsChip.on }
        }
        HoverHandler { id: fitsHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: fitsTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: appRoot.downloadFitsOnly = !appRoot.downloadFitsOnly }
        Accessible.role: Accessible.CheckBox; Accessible.name: appRoot.tr("Compatible only"); Accessible.checked: on
    }
}
