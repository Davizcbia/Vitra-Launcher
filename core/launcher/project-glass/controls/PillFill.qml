// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Shapes
import ProjectGlass

// Glass Lab thumb outline: a capsule with exact circular ends whose flat
// sides join them continuously (it starts to bend ~0.3 radii before the
// junction and lies up to 1.65 % of the radius inside a plain capsule just
// past it). The same curve as capsuleJunction() in liquidglass.frag.
Shape {
    id: pill
    property color color: "white"
    preferredRendererType: Shape.CurveRenderer
    function outline(w, h) {
        var b = h / 2, a = w / 2, r = Math.min(a, b), flat = a - r
        var gain = .0165 * r * Math.max(0, Math.min(1, flat / (.4 * r))), quarter = [], steps = 16 // 0.1 px off the curve at most; 40 made 100 KB of points for each switch
        function inset(along) { var u = along / r - .14; return gain * Math.exp(-u * u / (u < 0 ? .09 : .06)) }
        // One quarter, from the middle of the top side round to the right end.
        for (var i = 0; i < steps; i++) { var x = flat * i / steps; quarter.push([x, b - inset(x - flat)]) }
        for (var j = 0; j <= steps; j++) { var t = j / steps * Math.PI / 2, rr = r - inset(r * t); quarter.push([flat + rr * Math.sin(t), (b - r) + rr * Math.cos(t)]) }
        var pts = [], n = quarter.length, k
        for (k = 0; k < n; k++) pts.push(Qt.point(a + quarter[k][0], b - quarter[k][1]))
        for (k = n - 1; k >= 0; k--) pts.push(Qt.point(a + quarter[k][0], b + quarter[k][1]))
        for (k = 0; k < n; k++) pts.push(Qt.point(a - quarter[k][0], b + quarter[k][1]))
        for (k = n - 1; k >= 0; k--) pts.push(Qt.point(a - quarter[k][0], b - quarter[k][1]))
        pts.push(pts[0]); return pts
    }
    ShapePath { strokeWidth: -1; fillColor: pill.color; PathPolyline { path: pill.outline(pill.width, pill.height) } }
}
