// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Shapes
import ProjectGlass

// How far one download of a list is: a ring that fills, turns while there is nothing to
// measure, and closes to a check mark (the App Store's).
Item {
    id: ring
    property real value: 0
    // waiting (turns), running, ready, done, kept (nothing had to change), failed
    property string phase: "waiting"
    width: 24; height: 24
    readonly property bool over: phase === "done" || phase === "kept" || phase === "failed"
    property real shown: phase === "running" ? Math.max(0.02, Math.min(1, value)) : phase === "ready" || over ? 1 : 0.25
    Behavior on shown { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Shape {
        id: arc
        anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        opacity: ring.over ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 160 } }
        ShapePath {
            strokeWidth: 2.5; strokeColor: appRoot.darkMode ? "#26FFFFFF" : "#1F000000"; fillColor: "transparent"
            PathAngleArc { centerX: 12; centerY: 12; radiusX: 9; radiusY: 9; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeWidth: 2.5; strokeColor: appRoot.accent; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: 12; centerY: 12; radiusX: 9; radiusY: 9; startAngle: -90; sweepAngle: 360 * ring.shown }
        }
        RotationAnimator on rotation {
            running: ring.phase === "waiting" && ring.visible && !glassTuning.reducedMotion
            from: 0; to: 360; duration: 1100; loops: Animation.Infinite
            onRunningChanged: if (!running) arc.rotation = 0
        }
    }
    Rectangle {
        anchors.centerIn: parent; width: 22; height: 22; radius: 11
        color: ring.phase === "failed" ? "#FF9F0A" : ring.phase === "kept" ? "#8E8E93" : "#34C759"
        scale: ring.over ? 1 : 0.4; opacity: ring.over ? 1 : 0; visible: opacity > 0
        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        Behavior on opacity { NumberAnimation { duration: 140 } }
        SymbolImage { anchors.centerIn: parent; width: 13; height: 13; symbol: ring.phase === "failed" ? "xmark" : "checkmark"; tint: "white" }
    }
    Accessible.role: Accessible.ProgressBar
    Accessible.name: Math.round(shown * 100) + "%"
}
