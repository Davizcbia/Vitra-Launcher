// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What a pinned card is, in its top right corner: a world, a friend, or a server and how many play there.
Rectangle {
    id: pinBadge
    required property var card
    readonly property bool server: card.kind === "server"
    readonly property string text: card.gone ? appRoot.tr("Not found") : !server ? "" : card.state === "online" ? card.online + " / " + card.most : card.state === "offline" ? appRoot.tr("Offline") : ""
    height: 24; radius: 12; color: "#4D000000"
    width: badgeRow.width + (text ? 18 : 10)
    Row {
        id: badgeRow
        anchors.centerIn: parent; spacing: 5
        SymbolImage { anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; symbol: pinBadge.server ? "server.rack" : pinBadge.card.kind === "friend" ? "person.crop.circle" : "globe"; tint: "#E6FFFFFF" }
        Rectangle {
            visible: pinBadge.server && pinBadge.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 6; height: 6; radius: 3; color: pinBadge.card.state === "online" ? "#30D158" : "#FF9F0A"
        }
        GlassText { visible: text.length > 0; anchors.verticalCenter: parent.verticalCenter; text: pinBadge.text; color: "#F2FFFFFF"; font.pixelSize: 11; font.bold: true }
    }
}
