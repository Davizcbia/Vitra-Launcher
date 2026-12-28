// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// How AppKit takes a bar to a new value: half a second, (0.42, 0, 0.58, 1), as measured on macOS 27.
// The moves are added up, as Core Animation does: a value that comes while one is on its way does not stop it.
Item {
    id: glide
    visible: false
    property real target: 0
    property real shown: 0
    property int duration: 500
    property bool still: glassTuning.reducedMotion
    property real last: 0
    property var legs: []
    property bool ready: false
    onTargetChanged: {
        if (!ready || still) { last = target; legs = []; shown = target; return }
        legs.push({ by: last - target, at: 0 }); last = target
        run.running = true
    }
    Component.onCompleted: { last = target; shown = target; ready = true }
    function ease(x) {
        if (x <= 0) return 0
        if (x >= 1) return 1
        for (var t = x, i = 0; i < 6; ++i) {
            var u = 1 - t, d = 3 * u * u * 0.42 + 6 * u * t * 0.16 + 3 * t * t * 0.42
            t -= (3 * u * u * t * 0.42 + 3 * u * t * t * 0.58 + t * t * t - x) / d
        }
        return t * t * (3 - 2 * t)
    }
    function advance(dt) {
        var rest = [], sum = target
        for (var leg of legs) { leg.at += dt * 1000 / duration; if (leg.at < 1) { rest.push(leg); sum += leg.by * (1 - ease(leg.at)) } }
        legs = rest; shown = sum
        if (!rest.length) run.running = false
    }
    FrameAnimation { id: run; running: false; onTriggered: glide.advance(Math.min(0.05, frameTime)) }
}
