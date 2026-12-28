// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native

// A colour track (opacity, red/green/blue): a capsule gradient, checkered
// under translucent colours, with the iOS ring thumb.
Item {
    id: colorTrack
    property real value: 0
    property color from: "black"
    property color to: "white"
    property color thumbColor: "white"
    property bool checker: false
    signal moved(real value)
    height: 30
    // The track: semicircular ends, a little inside the thumb, so the
    // thumb's ring stays visible over the pale end.
    Canvas {
        readonly property real inset: 3
        x: inset; y: inset
        width: colorTrack.width - inset * 2; height: colorTrack.height - inset * 2
        readonly property string signature: String(colorTrack.from) + String(colorTrack.to) + colorTrack.checker
        onSignatureChanged: requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d"), r = height / 2, cell = 6
            ctx.reset()
            ctx.save()
            ctx.beginPath()
            ctx.arc(r, r, r, Math.PI / 2, Math.PI * 1.5, false)
            ctx.arc(width - r, r, r, Math.PI * 1.5, Math.PI / 2, false)
            ctx.closePath()
            ctx.clip()
            if (colorTrack.checker)
                for (var y = 0; y < height; y += cell)
                    for (var x = 0; x < width; x += cell) {
                        ctx.fillStyle = (Math.round((x + y) / cell)) % 2 === 0 ? "#FFFFFF" : "#C8C8C8"
                        ctx.fillRect(x, y, cell, cell)
                    }
            var gradient = ctx.createLinearGradient(0, 0, width, 0)
            gradient.addColorStop(0, colorTrack.from)
            gradient.addColorStop(1, colorTrack.to)
            ctx.fillStyle = gradient
            ctx.fillRect(0, 0, width, height)
            ctx.restore()
        }
    }
    Rectangle {
        readonly property real travel: colorTrack.width - colorTrack.height
        x: Math.max(0, Math.min(1, colorTrack.value)) * travel
        width: colorTrack.height; height: colorTrack.height; radius: height / 2
        color: "transparent"; border.width: 3; border.color: "white"
        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: height / 2; color: colorTrack.thumbColor }
    }
    MouseArea {
        anchors.fill: parent; preventStealing: true
        Pad.atStart: colorTrack.value <= 0
        Pad.atEnd: colorTrack.value >= 1
        Pad.onStepped: function(steps) { colorTrack.moved(Math.max(0, Math.min(1, colorTrack.value + steps * 0.02))) }
        function pick(mouse) { colorTrack.moved(Math.max(0, Math.min(1, (mouse.x - colorTrack.height / 2) / Math.max(1, colorTrack.width - colorTrack.height)))) }
        onPressed: function(mouse) { pick(mouse) }
        onPositionChanged: function(mouse) { if (pressed) pick(mouse) }
    }
}
