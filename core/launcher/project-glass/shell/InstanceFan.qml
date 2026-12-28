// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass
import ProjectGlass.Native

Item {
    id: instancePicker
    z: 95
    anchors.fill: parent
    visible: appRoot.pickerFan > 0 && !macWindowMetrics.nativeGlassDock
    // The fan's origin: the centre of the dock artwork.
    readonly property real originX: bottomDock.x + bottomDock.dockInstanceIcon.x + bottomDock.dockInstanceIcon.width / 2
    readonly property real originY: bottomDock.y + bottomDock.dockInstanceIcon.y + bottomDock.dockInstanceIcon.height / 2
    // Mouse wheel: one instance per notch; trackpads glide by pixels.
    // Up shows the instances higher in the list.
    WheelHandler {
        target: null
        enabled: appRoot.instancePickerOpen
        onWheel: function(event) {
            var delta = event.pixelDelta.y !== 0 ? event.pixelDelta.y / appRoot.pickerStep : event.angleDelta.y / 120
            appRoot.pickerOffset = Math.max(0, Math.min(appRoot.pickerMaxOffset, appRoot.pickerOffset + delta))
        }
    }
    // A finger draws the list along, and it runs on a little.
    DragHandler {
        target: null
        enabled: appRoot.instancePickerOpen
        acceptedDevices: PointerDevice.TouchScreen
        xAxis.enabled: false
        property real from: 0
        property real speed: 0
        onActiveChanged: {
            if (active) { from = appRoot.pickerOffset; return }
            if (inputMode.rested()) speed = 0
            appRoot.pickerOffset = Math.max(0, Math.min(appRoot.pickerMaxOffset, Math.round(appRoot.pickerOffset + speed * 0.25 / appRoot.pickerStep)))
        }
        onCentroidChanged: {
            if (!active) return
            speed = centroid.velocity.y
            appRoot.pickerOffset = Math.max(0, Math.min(appRoot.pickerMaxOffset, from + (centroid.scenePosition.y - centroid.scenePressPosition.y) / appRoot.pickerStep))
        }
    }
    Repeater {
        model: appRoot.pickerRows
        // Only the rows in sight, and one or two on either side for the next step of the wheel.
        delegate: Loader {
            id: fanRow
            required property var modelData
            required property int index
            readonly property real slot: index - appRoot.pickerScroll
            active: slot > -2 && slot < appRoot.pickerSlots + 1
            sourceComponent: Item {
                id: fanItem
                readonly property var card: fanRow.modelData
                readonly property real slot: fanRow.slot
                readonly property bool selected: card.key === appRoot.selectedId
                // Staggered progress, then an OutBack overshoot like the Dock's spring.
                readonly property real local: Math.max(0, Math.min(1, appRoot.pickerFan * (1 + 0.08 * appRoot.pickerSlots) - 0.08 * Math.max(0, slot)))
                readonly property real ease: { var c = 1.4, t = local - 1; return 1 + (c + 1) * t * t * t + c * t * t }
                // Rows scrolled past either end barely travel on (a third of the
                // distance) and fade out within 0.6 slot, so the lowest fades
                // above the dock instead of sliding into it.
                readonly property real past: Math.max(-slot, slot - (appRoot.pickerSlots - 1), 0)
                readonly property real place: slot < 0 ? slot / 3 : slot > appRoot.pickerSlots - 1 ? appRoot.pickerSlots - 1 + (slot - appRoot.pickerSlots + 1) / 3 : slot
                readonly property real edge: Math.max(0, 1 - past / 0.6)
                readonly property real targetX: instancePicker.originX - appRoot.pickerCurve * place * place
                readonly property real targetY: instancePicker.originY - appRoot.pickerLift - place * appRoot.pickerStep
                visible: edge > 0 && local > 0
                opacity: Math.min(1, local * 2) * edge
                x: instancePicker.originX + (targetX - instancePicker.originX) * ease - 24
                y: instancePicker.originY + (targetY - instancePicker.originY) * ease - 24
                width: 58 + fanLabel.width; height: 48
                transformOrigin: Item.Left
                scale: (0.4 + 0.6 * ease) * (0.85 + 0.15 * edge)
                // Each row leans with the arc's tangent.
                rotation: -Math.atan2(2 * appRoot.pickerCurve * place, appRoot.pickerStep) * 180 / Math.PI
                // Soft drop shadow under the icon and its capsule.
                layer.enabled: visible && !appRoot.ultra
                // Room for the selection ring and the hover growth past the bounds.
                layer.sourceRect: Qt.rect(-8, -8, width + 16, height + 16)
                layer.effect: MultiEffect {
                    shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.5 * appRoot.pickerShadowAmount
                    shadowBlur: 0.6; shadowVerticalOffset: 4
                }
                Item {
                    id: fanIcon
                    width: 48; height: 48
                    scale: fanArea.pressed ? 0.92 : fanArea.containsMouse ? 1.08 : 1
                    Behavior on scale { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.002 } }
                    // Opaque tile (the default artwork's tint is translucent): RoundedInstanceImage's backing.
                    RoundedInstanceImage { anchors.fill: parent; source: fanItem.card.background || appRoot.defaultCardArt(fanItem.card); defaultArtwork: !fanItem.card.background; cornerRadius: 12
                        backing: appRoot.darkMode ? "#2C2C2E" : "#E5E5EA"
                        placement: fanItem.card.backgroundPlacement }
                    Rectangle {
                        visible: fanItem.selected
                        anchors.fill: parent; anchors.margins: -3; radius: 15
                        color: "transparent"; border.width: 2; border.color: appRoot.accent
                    }
                }
                // Name capsule beside the icon: the shared Liquid Glass material,
                // so it follows Settings' glass appearance and tone.
                GlassPane {
                    id: fanLabel
                    x: 58; anchors.verticalCenter: parent.verticalCenter
                    width: fanLabelText.width + 24; height: 28; radius: 14
                    emphasized: true
                    frostBoost: 0.2 // a little frostier than the dock
                    selectedGlass: fanArea.containsMouse
                    GlassText {
                        id: fanLabelText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 240); elide: Text.ElideRight
                        text: fanItem.card.label; color: appRoot.ink; font.pixelSize: 13; font.weight: Font.Medium
                    }
                }
                MouseArea {
                    id: fanArea
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    Pad.first: fanItem.selected
                    onClicked: { appRoot.chooseCard(fanItem.card); appRoot.instancePickerOpen = false }
                }
            }
        }
    }
    // Above the top icon: how much of a longer list is shown.
    GlassPane {
        readonly property real local: Math.max(0, Math.min(1, appRoot.pickerFan * (1 + 0.08 * appRoot.pickerSlots) - 0.08 * appRoot.pickerSlots))
        emphasized: true
        frostBoost: 0.2
        visible: appRoot.pickerRows.length > appRoot.pickerSlots || appRoot.pickerRows.length === 0
        opacity: local
        x: instancePicker.originX - 24 - appRoot.pickerCurve * appRoot.pickerSlots * appRoot.pickerSlots
        y: instancePicker.originY - appRoot.pickerLift - (appRoot.pickerRows.length ? appRoot.pickerSlots : 0) * appRoot.pickerStep - height / 2
        width: fanHint.implicitWidth + 24; height: 28; radius: 14
        GlassText {
            id: fanHint
            anchors.centerIn: parent; color: appRoot.muted; font.pixelSize: 12
            text: appRoot.pickerRows.length === 0 ? appRoot.tr("No instances yet")
                  : appRoot.tr("Scroll for more · ") + (Math.round(appRoot.pickerScroll) + 1) + "–" + (Math.round(appRoot.pickerScroll) + appRoot.pickerSlots) + appRoot.tr(" of ") + appRoot.pickerRows.length
        }
    }
}
