// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Shapes
import ProjectGlass

// How far one thing is: macOS 27's round progress (a ring 5 of 32 wide), its spinner while there is nothing to
// measure, and a tick at the end.
Item {
    id: ring
    property real value: 0
    // waiting (turns), running, ready, done, kept (nothing had to change), failed; "" nothing
    property string phase: "waiting"
    width: 24; height: 24
    readonly property bool over: phase === "done" || phase === "kept" || phase === "failed"
    readonly property bool measured: phase === "running" || phase === "ready"
    readonly property real line: width * 5 / 32
    readonly property alias drawn: glide.shown
    Accessible.role: Accessible.ProgressBar
    Accessible.name: Math.round(glide.target * 100) + "%"
    ProgressGlide { id: glide; target: ring.measured ? (ring.phase === "ready" ? 1 : Math.max(0, Math.min(1, ring.value || 0))) : ring.over ? 1 : 0; still: glassTuning.reducedMotion || !ring.visible }
    Spinner {
        anchors.centerIn: parent; size: ring.width * 0.86; running: ring.phase === "waiting"
        opacity: ring.phase === "waiting" ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }
    Shape {
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        opacity: ring.measured ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        ShapePath {
            strokeWidth: ring.line; strokeColor: appRoot.darkMode ? "#1AFFFFFF" : "#14000000"; fillColor: "transparent"
            PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: (ring.width - ring.line) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeWidth: ring.line; strokeColor: appRoot.accent; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            // At nothing, a dot of its own width, as the bar.
            PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: (ring.width - ring.line) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: Math.max(0.5, 360 * Math.min(1, glide.shown)) }
        }
    }
    Rectangle {
        anchors.centerIn: parent; width: ring.width * 0.92; height: width; radius: width / 2
        color: ring.phase === "failed" ? "#FF9F0A" : ring.phase === "kept" ? "#8E8E93" : "#34C759"
        opacity: ring.over ? 1 : 0; visible: opacity > 0; scale: ring.over ? 1 : 0.4
        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        Behavior on opacity { NumberAnimation { duration: 140 } }
        SymbolImage { anchors.centerIn: parent; width: ring.width * 0.54; height: width; symbol: ring.phase === "failed" ? "xmark" : "checkmark"; tint: "white" }
    }
}
