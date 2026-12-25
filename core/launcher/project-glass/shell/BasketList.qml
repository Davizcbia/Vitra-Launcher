// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// What is picked, by kind; each can be taken out again. The bar grows up over it (LaunchBar.qml).
ListView {
    id: list
    readonly property var kinds: ["Mods", "Resource packs", "Shaders"]
    readonly property real wanted: contentHeight + topMargin + bottomMargin
    topMargin: 14; bottomMargin: 4
    clip: true; boundsBehavior: Flickable.StopAtBounds
    interactive: wanted > height + 1
    ScrollBar.vertical: ScrollBar { policy: list.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
    // The rows keep their items, so that one that goes can fade and the others close up.
    model: ListModel { id: rows }
    function sync() {
        var wantedRows = []
        kinds.forEach(function(kind) { basket.items.forEach(function(e) { if (e.category === kind) wantedRows.push(e) }) })
        for (var i = rows.count - 1; i >= 0; i--) if (!basket.lookup[rows.get(i).key]) rows.remove(i)
        for (i = 0; i < wantedRows.length; i++) {
            var key = appRoot.favoriteKey(wantedRows[i])
            if (i < rows.count && rows.get(i).key === key) continue
            rows.insert(i, { key: key, name: wantedRows[i].name, icon: wantedRows[i].icon || "", kind: wantedRows[i].category })
        }
    }
    Component.onCompleted: sync()
    Connections { target: basket; function onItemsChanged() { if (basket.open) list.sync() } }
    remove: Transition { enabled: !glassTuning.reducedMotion; ParallelAnimation { NumberAnimation { property: "opacity"; to: 0; duration: 150 } NumberAnimation { property: "scale"; to: 0.94; duration: 150; easing.type: Easing.OutCubic } } }
    add: Transition { enabled: !glassTuning.reducedMotion; NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
    displaced: Transition { enabled: !glassTuning.reducedMotion; NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutCubic } }
    section.property: "kind"
    section.delegate: Item {
        required property string section
        width: list.width; height: 28
        GlassText { x: 22; anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr(parent.section) + " · " + (basket.counts[parent.section] || 0); color: appRoot.muted; font.pixelSize: 12; font.bold: true }
    }
    delegate: Item {
        id: row
        required property string key
        required property string name
        required property string icon
        width: list.width; height: 46
        Rectangle {
            id: tile
            x: 22; anchors.verticalCenter: parent.verticalCenter
            width: 34; height: 34; radius: 9; color: appRoot.darkMode ? "#1AFFFFFF" : "#14000000"
            NetPicture { anchors.fill: parent; address: row.icon; edge: 96; fillMode: Image.PreserveAspectFit }
        }
        GlassText {
            anchors.left: tile.right; anchors.leftMargin: 12; anchors.right: out.left; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
            text: row.name; color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight
        }
        Rectangle {
            id: out
            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32; radius: 16
            color: outTap.pressed ? (appRoot.darkMode ? "#33FFFFFF" : "#26000000") : outHover.hovered ? (appRoot.darkMode ? "#1FFFFFFF" : "#14000000") : "transparent"
            SymbolImage { anchors.centerIn: parent; width: 15; height: 15; symbol: "xmark"; tint: appRoot.muted }
            HoverHandler { id: outHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: outTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: basket.remove(row.key) }
            Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Remove %1").replace("%1", row.name)
        }
    }
}
