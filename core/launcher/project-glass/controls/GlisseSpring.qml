// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A value on a damped spring, as glisse's spring.ts: integrated exactly
// each frame; set(target, instant) heads for a new target.
Item {
    id: spring
    visible: false
    property real value: 0
    property real target: 0
    property real velocity: 0
    property real stiffness: 600
    property real damping: 46
    property bool moving: false
    function set(to, instant) {
        target = to
        if (instant) { velocity = 0; moving = false; value = to; return }
        moving = true
    }
    function advance(dt) {
        var x = value - target, v = velocity, half = damping / 2
        var disc = half * half - stiffness
        var nx, nv
        if (Math.abs(disc) < 1e-4) {
            var decay0 = Math.exp(-half * dt), b0 = v + half * x
            nx = decay0 * (x + b0 * dt); nv = decay0 * (v - half * b0 * dt)
        } else if (disc > 0) {
            var root = Math.sqrt(disc), r1 = -half + root, r2 = -half - root
            var a = (v - r2 * x) / (r1 - r2), b = x - a
            nx = a * Math.exp(r1 * dt) + b * Math.exp(r2 * dt)
            nv = a * r1 * Math.exp(r1 * dt) + b * r2 * Math.exp(r2 * dt)
        } else {
            var omega = Math.sqrt(-disc), decay = Math.exp(-half * dt)
            var cs = Math.cos(omega * dt), sn = Math.sin(omega * dt)
            nx = decay * (x * cs + ((v + half * x) / omega) * sn)
            nv = decay * (v * cs - ((half * v + stiffness * x) / omega) * sn)
        }
        if (Math.abs(nx) < 1e-4 && Math.abs(nv) < 1e-3) { nx = 0; nv = 0; moving = false }
        velocity = nv
        value = target + nx
    }
    FrameAnimation {
        running: spring.moving
        onTriggered: spring.advance(Math.min(0.1, Math.max(0, frameTime)))
    }
}
