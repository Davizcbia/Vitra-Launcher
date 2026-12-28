// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// macOS metrics, measured from the native window: 14 pt buttons, 23 pt
// apart centre to centre; the same 9 pt inset from the left and top edges.
Row {
    id: windowButtons
    // Under a finger (iPadOS): the first tap makes them large enough to be hit, the second is meant.
    property bool grown: false
    property real grow: grown ? 1 : 0
    Behavior on grow { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.2; damping: 0.36; epsilon: 0.004 } }
    readonly property real buttonSize: 14 + 20 * grow
    readonly property real inset: 9 + 3 * grow
    Timer { interval: 4000; running: windowButtons.grown; onTriggered: windowButtons.grown = false }
    Connections { target: inputMode; function onDeviceChanged() { windowButtons.grown = false } }
    Connections { target: appRoot; enabled: windowButtons.grown; function onActiveFocusItemChanged() { windowButtons.grown = false } function onActivePageChanged() { windowButtons.grown = false } }
    visible: appRoot.trafficLights
    Pad.skip: true // A controller must not close the window by the way.
    z: 1001
    x: inset; y: inset - appRoot.contentItem.y
    spacing: 9 + 5 * grow
    HoverHandler { id: windowButtonsHover }
    Repeater {
        model: [{kind: "close", name: appRoot.tr("Close"), fill: "#FF5F57", edge: "#E0443E", glyph: "#4D0000"},
                {kind: "minimize", name: appRoot.tr("Minimize"), fill: "#FEBC2E", edge: "#DEA123", glyph: "#995700"},
                {kind: "zoom", name: appRoot.tr("Maximize"), fill: "#28C840", edge: "#1AAB29", glyph: "#006500"}]
        delegate: Rectangle {
            required property var modelData
            readonly property bool lit: appRoot.active || !appRoot.greyInactiveWindowButtons || windowButtonsHover.hovered
            width: windowButtons.buttonSize; height: width; radius: width / 2
            antialiasing: true
            readonly property color base: lit ? modelData.fill : (appRoot.darkMode ? "#4D4D50" : "#D1D1D4")
            color: "transparent"
            Accessible.role: Accessible.Button; Accessible.name: modelData.name
            // Liquid Glass light on a flat colour: a very thin bright line
            // along the top edge and a fainter one along the bottom, both
            // fading out towards the sides (almost none left and right).
            Canvas {
                anchors.fill: parent
                readonly property string signature: String(parent.base) + parent.lit
                onSignatureChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d"), s = width, c = s / 2, line = 0.9, r = c - line / 2 - 0.3
                    ctx.reset()
                    ctx.fillStyle = String(parent.base)
                    ctx.beginPath(); ctx.arc(c, c, c, 0, Math.PI * 2); ctx.fill()
                    function edge(alpha, from, to) {
                        var fade = ctx.createLinearGradient(0, 0, s, 0)
                        fade.addColorStop(0, "rgba(255,255,255,0)")
                        fade.addColorStop(0.5, "rgba(255,255,255," + alpha + ")")
                        fade.addColorStop(1, "rgba(255,255,255,0)")
                        ctx.strokeStyle = fade; ctx.lineWidth = line; ctx.lineCap = "round"
                        ctx.beginPath(); ctx.arc(c, c, r, from, to, false); ctx.stroke()
                    }
                    var lit = parent.lit
                    edge(lit ? 0.75 : 0.4, Math.PI * 1.12, Math.PI * 1.88)  // top
                    edge(lit ? 0.4 : 0.22, Math.PI * 0.12, Math.PI * 0.88)  // bottom
                }
            }
            // Close: ×, minimize: −, zoom: +. Stroked from the exact circle
            // centre; rotated thin rectangles snapped off-centre at
            // fractional display scales.
            Canvas {
                anchors.fill: parent
                visible: windowButtons.grow > 0.3 || (windowButtonsHover.hovered && !inputMode.touch)
                onPaint: {
                    var ctx = getContext("2d"), c = width / 2, h = width * 0.243
                    ctx.reset(); ctx.strokeStyle = modelData.glyph; ctx.lineWidth = 1.4; ctx.lineCap = "round"
                    ctx.beginPath()
                    if (modelData.kind === "close") { ctx.moveTo(c - h * 0.72, c - h * 0.72); ctx.lineTo(c + h * 0.72, c + h * 0.72); ctx.moveTo(c + h * 0.72, c - h * 0.72); ctx.lineTo(c - h * 0.72, c + h * 0.72) }
                    else { ctx.moveTo(c - h, c); ctx.lineTo(c + h, c); if (modelData.kind === "zoom") { ctx.moveTo(c, c - h); ctx.lineTo(c, c + h) } }
                    ctx.stroke()
                }
            }
            // Hit area spans the gaps (no dead space between buttons).
            MouseArea { x: -windowButtons.spacing / 2; y: -7; width: parent.width + windowButtons.spacing; height: parent.height + 14 + (inputMode.touch ? 8 : 0); onClicked: if (inputMode.touch && !windowButtons.grown) windowButtons.grown = true; else { windowButtons.grown = false; appRoot.windowButton(modelData.kind) } }
        }
    }
}
