// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native

// A choice of a few, side by side (iPadOS's segmented control): the plate slides to what is
// tapped, and follows a finger or the pointer that drags it.
Item {
    id: segments
    property var options: []            // English; shown translated
    property string selected: ""
    signal chosen(string value)
    readonly property int index: Math.max(0, options.indexOf(selected))
    readonly property real step: (width - 4) / Math.max(1, options.length)
    implicitHeight: 32; implicitWidth: 78 * options.length + 4
    Rectangle { anchors.fill: parent; radius: height / 2; color: appRoot.darkMode ? "#1FFFFFFF" : "#14000000" }
    GlisseSpring { id: place; stiffness: 420; damping: 36; value: 0 }
    onIndexChanged: if (!area.dragging) place.set(index, glassTuning.reducedMotion)
    Component.onCompleted: place.set(index, true)
    Rectangle {
        x: 2 + place.value * segments.step; y: 2; width: segments.step; height: parent.height - 4; radius: height / 2
        color: appRoot.darkMode ? "#59FFFFFF" : "white"
        scale: area.pressed && !glassTuning.reducedMotion ? 0.96 : 1
        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    }
    Repeater {
        model: segments.options
        GlassText {
            required property string modelData
            required property int index
            x: 2 + index * segments.step; width: segments.step; height: segments.height
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: appRoot.tr(modelData); color: appRoot.ink; font.pixelSize: 13; elide: Text.ElideRight
            font.weight: index === segments.index ? Font.DemiBold : Font.Normal
            Accessible.role: Accessible.RadioButton; Accessible.name: text; Accessible.checked: index === segments.index
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        property bool dragging: false
        property real from: 0
        function at(x) { return Math.max(0, Math.min(segments.options.length - 1, Math.floor((x - 2) / segments.step))) }
        onPressed: function(mouse) { dragging = false; from = mouse.x }
        onPositionChanged: function(mouse) {
            if (!dragging && (Math.abs(mouse.x - from) < 6 || at(from) !== segments.index)) return
            dragging = true
            place.set(Math.max(0, Math.min(segments.options.length - 1, (mouse.x - 2) / segments.step - 0.5)), true)
        }
        onReleased: function(mouse) {
            var to = at(mouse.x)
            dragging = false
            if (to !== segments.index) segments.chosen(segments.options[to])
            place.set(segments.index, glassTuning.reducedMotion)
        }
        onCanceled: { dragging = false; place.set(segments.index, glassTuning.reducedMotion) }
        onClicked: {} // A controller finds what is clicked.
        Pad.onActivated: {}
        Pad.atStart: segments.index === 0
        Pad.atEnd: segments.index === segments.options.length - 1
        Pad.onStepped: function(steps) { var to = Math.max(0, Math.min(segments.options.length - 1, segments.index + (steps > 0 ? 1 : -1))); if (to !== segments.index) segments.chosen(segments.options[to]) }
    }
}
