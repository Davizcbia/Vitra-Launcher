// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

Popup {
    id: groupManagerPopup
    parent: appRoot.contentItem
    popupType: macWindowMetrics.nativeGlassDock ? Popup.Window : Popup.Item
    property var pendingKeys: [] // The cards the new group is for.
    function commitGroup() {
        if (!newGroupName.text.trim().length) return
        appRoot.createInstanceGroup(newGroupName.text,pendingKeys)
        newGroupName.text="";pendingKeys=[]
    }
    x: appRoot.customWindowChrome ? groupManagerButton.x+groupManagerButton.width-width : appRoot.width-width-14
    y: appRoot.customWindowChrome ? groupManagerButton.y+groupManagerButton.height+8 : 120-appRoot.contentItem.y
    width: 350; height: Math.min(440,appRoot.height-150)
    padding: 16; dim: false; focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onClosed: macWindowMetrics.setAccountGlass(contentItem,false)
    background: Item {
        GlassPane {
            anchors.fill: parent
            visible: !appRoot.customWindowChrome
            radius: 24; emphasized: true
            color: macWindowMetrics.nativeAccountGlass ? "transparent" : appRoot.glassStrong
            border.width: macWindowMetrics.nativeAccountGlass ? 0 : 1
            edgeGlow: !macWindowMetrics.nativeAccountGlass
        }
        MenuPanel {
            anchors.fill: parent
            visible: appRoot.customWindowChrome
            open: appRoot.customWindowChrome && groupManagerPopup.visible
            radius: 20
        }
    }
    // Reorder state: rows follow live, the order is saved on release.
    property int dragFrom: -1
    property int dragTo: -1
    property real dragOffset: 0
    readonly property real rowStep: 42
    contentItem: ColumnLayout {
        objectName: "menuPanelContent"
        spacing: 12
        GlassText { text: appRoot.tr("Groups"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        RowLayout {
            Layout.fillWidth: true; spacing: 8
            GroupField {
                id: newGroupName
                Layout.fillWidth: true; placeholderText: appRoot.tr("New group name"); color: appRoot.ink
                onAccepted: groupManagerPopup.commitGroup()
            }
            GroupButton {
                text: appRoot.tr("Add"); implicitHeight: 34; cornerRadius: 10; plate: appRoot.customWindowChrome
                onClicked: groupManagerPopup.commitGroup()
            }
        }
        GlassText { text: appRoot.tr("Right-click a card to move it into a group. Drag a handle to reorder."); color: appRoot.muted; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.WordWrap }
        ScrollView {
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            Column {
                id: groupRows
                width: groupManagerPopup.availableWidth; spacing: 8
                Repeater {
                    // Their number: with the groups themselves a rename made all rows anew, also
                    // the one whose button was being pressed.
                    model: appRoot.instanceGroups.length
                    delegate: RowLayout {
                        id: groupRow
                        required property int index
                        readonly property var group: appRoot.instanceGroups[index] || ({id: "", name: ""})
                        readonly property bool dragged: groupManagerPopup.dragFrom === index
                        readonly property int from: groupManagerPopup.dragFrom
                        readonly property int to: groupManagerPopup.dragTo
                        width: parent.width; height: 34; spacing: 8
                        z: dragged ? 1 : 0
                        transform: Translate {
                            y: groupRow.dragged ? groupManagerPopup.dragOffset
                               : groupRow.from >= 0 && groupRow.from < groupRow.to && groupRow.index > groupRow.from && groupRow.index <= groupRow.to ? -groupManagerPopup.rowStep
                               : groupRow.from > groupRow.to && groupRow.index >= groupRow.to && groupRow.index < groupRow.from ? groupManagerPopup.rowStep : 0
                            Behavior on y { enabled: !groupRow.dragged && groupRow.from >= 0 && !glassTuning.reducedMotion; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                        // List reorder control: three bars.
                        Item {
                            Layout.preferredWidth: 22; Layout.fillHeight: true
                            Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Reorder")
                            Column {
                                anchors.centerIn: parent; spacing: 3
                                Repeater { model: 3; Rectangle { width: 16; height: 2; radius: 1; color: appRoot.muted } }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                preventStealing: true
                                property real pressY: 0
                                onPressed: function(mouse) {
                                    groupRows.forceActiveFocus() // A name being typed is saved before its row moves.
                                    pressY = mapToItem(groupRows, 0, mouse.y).y
                                    groupManagerPopup.dragFrom = groupRow.index; groupManagerPopup.dragTo = groupRow.index; groupManagerPopup.dragOffset = 0
                                }
                                onPositionChanged: function(mouse) {
                                    var offset = mapToItem(groupRows, 0, mouse.y).y - pressY
                                    var last = appRoot.instanceGroups.length - 1
                                    var maxDown = (last - groupRow.index) * groupManagerPopup.rowStep, maxUp = -groupRow.index * groupManagerPopup.rowStep
                                    groupManagerPopup.dragOffset = Math.max(maxUp, Math.min(maxDown, offset))
                                    groupManagerPopup.dragTo = Math.max(0, Math.min(last, groupRow.index + Math.round(groupManagerPopup.dragOffset / groupManagerPopup.rowStep)))
                                }
                                onReleased: {
                                    var from = groupManagerPopup.dragFrom, to = groupManagerPopup.dragTo
                                    groupManagerPopup.dragFrom = -1; groupManagerPopup.dragTo = -1; groupManagerPopup.dragOffset = 0
                                    if (from !== to) appRoot.moveInstanceGroup(from, to)
                                }
                                onCanceled: { groupManagerPopup.dragFrom = -1; groupManagerPopup.dragTo = -1; groupManagerPopup.dragOffset = 0 }
                            }
                        }
                        GroupField {
                            Layout.fillWidth: true; text: groupRow.group.name; color: appRoot.ink
                            onEditingFinished: appRoot.renameInstanceGroup(groupRow.group.id,text)
                        }
                        GroupButton { text: appRoot.tr("Delete"); implicitHeight: 34; cornerRadius: 10; plate: appRoot.customWindowChrome; onClicked: appRoot.deleteInstanceGroup(groupRow.group.id) }
                    }
                }
            }
        }
        GlassText { text: appRoot.tr("Deleting a group keeps its instances."); color: appRoot.muted; font.pixelSize: 11 }
    }
}
