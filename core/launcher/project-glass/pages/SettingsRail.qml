// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native

// Section rail, the page's scroll bar: one bar per section, the thumb
// slides across them with the scroll position. A click jumps to a
// section; dragging scrolls.
Item {
    id: settingsRail
    readonly property real rowHeight: 34
    readonly property int currentIndex: Math.round(pageContent.railPosition)
    readonly property bool floating: !pageContent.railLabels && railHover.hovered
    readonly property bool showLabels: pageContent.railLabels || floating
    readonly property real barX: pageContent.railLabels ? 0 : width - 4
    readonly property real columnRight: settingsColumn.x + settingsColumn.width
    // Outside contentScene, like the dock: the floating labels' glass
    // refracts the settings behind it, which the scene capture holds.
    parent: bottomDock.parent
    Pad.skip: true // A controller has its triggers for the sections.
    visible: pageContent.visible
    opacity: pageContent.opacity
    z: 84
    // Bars only: the bars keep their place as the rail grows to the left.
    x: pageContent.x + (pageContent.railLabels ? columnRight + 16 : columnRight + 14 - width)
    y: pageContent.y + Math.max(0, (appRoot.panelHeight(pageContent.y) - height) / 2)
    // 102 pt at the narrowest gutter that has labels, and what the longest needs when there is room.
    width: pageContent.railLabels ? Math.min(150, (pageContent.width - settingsColumn.width) / 2 + 8) : floating ? 150 : 16
    height: rowHeight * pageContent.railSections.length
    HoverHandler { id: railHover }
    GlassPane {
        visible: settingsRail.floating
        y: -6; width: parent.width + 8; height: parent.height + 12; radius: 22
        color: appRoot.materialTint
        edgeGlow: false
        rimColor: appRoot.hairline
        frostBoost: sceneFrostTexture.active ? 0.55 : 0
        MouseArea { anchors.fill: parent }
    }
    Repeater {
        model: pageContent.railSections
        delegate: Item {
            required property var modelData
            required property int index
            readonly property bool current: settingsRail.currentIndex === index
            readonly property string label: appRoot.tr(modelData.title)
            y: index * settingsRail.rowHeight
            width: settingsRail.width; height: settingsRail.rowHeight
            Accessible.role: Accessible.Button; Accessible.name: label
            Rectangle {
                x: settingsRail.barX; y: 3; width: 4; height: parent.height - 6; radius: 2
                color: appRoot.ink; opacity: 0.2
            }
            BackdropText {
                x: pageContent.railLabels ? 16 : 12
                width: parent.width - (pageContent.railLabels ? x : x + 16)
                anchors.verticalCenter: parent.verticalCenter
                visible: settingsRail.showLabels
                horizontalAlignment: pageContent.railLabels ? Text.AlignLeft : Text.AlignRight
                text: parent.label; elide: Text.ElideRight
                color: parent.current || railRowHover.hovered ? appRoot.ink : appRoot.muted
                font.pixelSize: 13; font.bold: parent.current
            }
            HoverHandler { id: railRowHover }
        }
    }
    Rectangle {
        x: settingsRail.barX
        y: pageContent.railPosition * settingsRail.rowHeight + 3
        width: 4; height: settingsRail.rowHeight - 6; radius: 2
        color: appRoot.ink
        Behavior on y {
            enabled: pageContent.railTarget >= 0 && !glassTuning.reducedMotion
            NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
        }
    }
    // A MouseArea, not a TapHandler: the floating labels cover settings
    // rows, which must not receive the click too.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        property real pressY: 0
        property bool dragging: false
        onPressed: function(mouse) { pressY = mouse.y; dragging = false }
        onPositionChanged: function(mouse) {
            if (!dragging && Math.abs(mouse.y - pressY) < 4) return
            dragging = true
            pageContent.scrollToRail(mouse.y / settingsRail.rowHeight - 0.5)
        }
        onClicked: function(mouse) {
            if (!dragging) pageContent.jumpToSection(Math.max(0, Math.min(pageContent.railSections.length - 1, Math.floor(mouse.y / settingsRail.rowHeight))))
        }
    }
}
