// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass
import ProjectGlass.Native

// The worlds and servers of one instance, to put them on the Launch page or take them off it.
GlassSheet {
    id: pinSheet
    width: Math.min(460, appRoot.width - 48)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string key: ""
    property var worlds: []
    property var servers: []
    property bool known: false
    readonly property string label: { var record = appRoot.instanceRecord(key); return record ? record.label : "" }
    // One list, a heading before each kind.
    readonly property var rows: {
        var out = []
        if (worlds.length) out.push({ heading: "Worlds" })
        worlds.forEach(function(w) { out.push(Object.assign({ kind: "world" }, w)) })
        if (servers.length) out.push({ heading: "Servers" })
        servers.forEach(function(s) { out.push(Object.assign({ kind: "server" }, s)) })
        // Of friends there are only those that are pinned.
        var friends = appRoot.launchPinList.filter(function(p) { return p.key === key && p.kind === "friend" })
        if (friends.length) out.push({ heading: "Friends" })
        friends.forEach(function(p) { out.push({ kind: "friend", place: p.place, name: p.name, icon: p.face, played: p.played }) })
        return out
    }
    function begin(forKey) { key = forKey; worlds = []; servers = []; known = false; launchPins.list(key); open() }
    Connections {
        target: launchPins
        function onListed(key, worlds, servers) { if (key === pinSheet.key) { pinSheet.worlds = worlds; pinSheet.servers = servers; pinSheet.known = true } }
    }
    contentItem: ColumnLayout {
        spacing: 14
        ColumnLayout {
            Layout.fillWidth: true; spacing: 3
            GlassText { Layout.fillWidth: true; text: appRoot.tr("Pin to the Launch page"); color: appRoot.ink; font.pixelSize: 20; font.bold: true; elide: Text.ElideRight }
            GlassText { Layout.fillWidth: true; text: appRoot.tr("Double-click a pinned card to start “%1” and go straight in.").replace("%1", pinSheet.label); textFormat: Text.PlainText; color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: pinSheet.rows.length ? Math.min(pinRows.implicitHeight + 8, Math.max(200, appRoot.height - 260)) : 96
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"; clip: true
            GlassText {
                visible: pinSheet.known && !pinSheet.rows.length
                anchors.centerIn: parent; width: parent.width - 32; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: appRoot.tr("This instance has no worlds or servers yet. They appear here once they are in the game."); color: appRoot.muted; font.pixelSize: 13
            }
            Flickable {
                anchors.fill: parent; contentHeight: pinRows.implicitHeight + 8
                boundsBehavior: appRoot.listEdge
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: pinRows
                    y: 4; width: parent.width
                    Repeater {
                        model: pinSheet.rows
                        delegate: Item {
                            id: pinRow
                            required property var modelData
                            required property int index
                            readonly property bool heading: !!modelData.heading
                            readonly property bool pinned: !heading && appRoot.isPinned(pinSheet.key, modelData.kind, modelData.place)
                            width: pinRows.width; height: heading ? 34 : 58
                            GlassText { visible: pinRow.heading; x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 6; text: pinRow.heading ? appRoot.tr(pinRow.modelData.heading) : ""; color: appRoot.muted; font.pixelSize: 12; font.bold: true }
                            Rectangle {
                                anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; radius: 12
                                visible: !pinRow.heading && (rowArea.pressed || (rowArea.containsMouse && inputMode.mouse))
                                color: appRoot.darkMode ? "#14FFFFFF" : "#0D000000"
                            }
                            Loader {
                                active: !pinRow.heading; anchors.fill: parent
                                sourceComponent: Item {
                                    Item {
                                        x: 16; anchors.verticalCenter: parent.verticalCenter; width: 38; height: 38
                                        layer.enabled: true; layer.smooth: true
                                        layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
                                        layer.effect: ContinuousClip { radius: 9 }
                                        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#7C8DB0" } GradientStop { position: 1; color: "#4A5775" } } }
                                        Image { id: rowPicture; anchors.fill: parent; source: pinRow.modelData.icon || (pinRow.modelData.kind === "world" ? Qt.resolvedUrl("../assets/version-grass.png") : ""); sourceSize: Qt.size(64, 64); asynchronous: true; smooth: true; mipmap: true }
                                        SymbolImage { anchors.centerIn: parent; width: 20; height: 20; visible: String(rowPicture.source) === ""; symbol: !visible ? "" : pinRow.modelData.kind === "friend" ? "person.crop.circle" : "server.rack"; tint: "white" }
                                    }
                                    Column {
                                        x: 66; width: parent.width - x - 62; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                        GlassText { width: parent.width; text: pinRow.modelData.name || pinRow.modelData.place; textFormat: Text.PlainText; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 14; font.bold: true }
                                        GlassText { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; color: appRoot.muted; font.pixelSize: 12; text: pinRow.modelData.kind === "server" ? pinRow.modelData.place : [appRoot.modeText(pinRow.modelData.mode), appRoot.agoText(pinRow.modelData.played)].filter(function(t) { return t }).join(" · ") }
                                    }
                                    Rectangle {
                                        anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
                                        width: 32; height: 32; radius: 16
                                        color: pinRow.pinned ? appRoot.accent : appRoot.darkMode ? "#1FFFFFFF" : "#12000000"
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        SymbolImage {
                                            anchors.centerIn: parent; width: 18; height: 18; symbol: pinRow.pinned ? "pin.fill" : "pin"; tint: pinRow.pinned ? "white" : appRoot.ink
                                            rotation: pinRow.pinned ? 0 : 40
                                            Behavior on rotation { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 280; easing.type: Easing.OutBack } }
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent; enabled: !pinRow.heading; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                Pad.first: pinRow.index === 1
                                Pad.hint: pinRow.pinned ? "Unpin" : "Pin"
                                onClicked: appRoot.setPinned(pinSheet.key, pinRow.modelData.kind, pinRow.modelData.place, pinRow.modelData.name, !pinRow.pinned)
                            }
                            Accessible.role: heading ? Accessible.StaticText : Accessible.CheckBox
                            Accessible.name: heading ? appRoot.tr(modelData.heading) : modelData.name || modelData.place
                            Accessible.checked: pinned
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            ConnectionButton { enabled: pinSheet.known; text: appRoot.tr("A friend's world…"); onClicked: { var it = pinSheet.key; pinSheet.close(); friendSheet.get().begin(it) } }
            Item { Layout.fillWidth: true }
            ConnectionButton { glass: false; primary: true; enabled: pinSheet.known // The list first, for a controller.
                text: appRoot.tr("Done"); onClicked: pinSheet.close() }
        }
    }
}
