// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// How a menu or a question comes out of what was pressed and goes back into it, as in iOS 26: a drop
// that falls out of the button, passes its size a little and is the panel. Fitted frame by frame to
// recordings (liquid glass test/handoff/HANDOFF-popups.md, HANDOFF-switch.md); x, y, width and height each
// follow a spring of their own. Only the numbers: MenuPanel.qml draws the glass, `contents` cuts what
// stands on it. A popup's transitions drive `clock` from 0 to 1, so it stays shown until all is back.
Item {
    id: bloom
    visible: false
    // Where it comes from and what it becomes, in the panel's own coordinates.
    property rect source: Qt.rect(0, 0, 24, 24)
    property real panelWidth: 100
    property real panelHeight: 100
    property real corner: 18
    // "button": round, it falls out with the drop. "label": words, the menu grows over them and does not
    // fall. "point": a place that was pressed; nothing stays there.
    property string kind: "point"
    readonly property bool low: kind === "label"
    readonly property bool button: kind === "button"

    property bool open: false
    property bool busy: false
    readonly property bool still: glassTuning.reducedMotion || appRoot.ultra
    readonly property int openMs: low ? 420 : 520
    readonly property int closeMs: button ? 470 : low ? 250 : 320

    property real pw: 1; property real vw: 0
    property real ph: 1; property real vh: 0
    property real px: 1; property real vx: 0
    property real py: 1; property real vy: 0
    property real clear: 1      // of the contents
    property real seed: 0       // what there is of the button
    property real lift: 0; property real vl: 0 // the button on its way home, below its place, in diameters
    property real lead: 0       // the share of the drop's way the button goes with it
    property real round: 0      // 1 a drop, 0 the panel's own corners
    property real late: 0       // closing: until the push downwards
    property bool home: false
    readonly property real shown: Math.max(0, Math.min(1, pw))

    // ── Time ──
    property real clock: 1
    property int span: 1
    property real done: 0
    onClockChanged: {
        if (!busy) return
        var t = clock * span / 1000
        while (done < t - 1e-6) { var dt = Math.min(0.002, t - done); step(dt); done += dt }
    }
    // From wherever it is: turned round on its way, it keeps its speed.
    function begin(opens) {
        if (still) { open = opens; settle(); return }
        if (opens && !busy) { pw = 0; ph = 0; px = 0; py = 0; vw = 0; vh = 0; vx = 0; vy = low ? 0 : 8; clear = 0; seed = button || low ? 1 : 0; lift = 0; vl = 0; round = 1; lead = button ? 0.36 : 0; home = true }
        if (!opens) { late = 0.008; if (!busy) { vw = 0; vh = 0; vx = 0; vy = 0; seed = 0; lift = 0; vl = 0; lead = 0; home = false } }
        open = opens; busy = true
        done = 0; span = opens ? openMs : closeMs; clock = 0
    }
    function settle() {
        var t = open ? 1 : 0
        busy = false
        pw = t; ph = t; px = t; py = t; vw = 0; vh = 0; vx = 0; vy = 0
        clear = t; seed = open ? 0 : 1; round = 1 - t; lift = 0; vl = 0; lead = 0; home = !open
    }
    function ease(a, b, v) { var t = Math.max(0, Math.min(1, (v - a) / (b - a))); return t * t * (3 - 2 * t) }
    function step(dt) {
        var t = open ? 1 : 0, o = open
        function spring(x, v, w, z) { return v + (w * w * (t - x) - 2 * z * w * v) * dt }
        if (!o && vy === 0 && late > 0 && !low) vy = 6
        late -= dt
        if (o || late <= 0) {
            vw = spring(pw, vw, o ? 20.5 : 15, o ? 0.74 : 0.72); pw += vw * dt
            vh = spring(ph, vh, o ? 17.5 : 16.5, o ? 0.70 : 0.76); ph += vh * dt
            vx = spring(px, vx, o ? 18.5 : 13.5, o ? 0.76 : 0.84); px += vx * dt
        }
        vy = spring(py, vy, o ? 22 : 12.5, o ? 0.65 : 0.70); py += vy * dt
        clear = o ? Math.min(0.15 * ease(0.03, 0.1, pw) + 0.85 * ease(0.15, 1, pw), clear + dt / 0.06) : Math.max(0, clear - dt / 0.115)
        if (o) {
            home = false
            seed += (Math.pow(Math.max(0, 1 - pw / 0.34), 1.3) - seed) * Math.min(1, dt / 0.006)
        } else {
            if (!home && pw < 0.28) { home = true; if (seed < 0.1 && button) { lift = 0.235; vl = -9.06 } }
            if (home && kind !== "point") seed += (1 - seed) * dt / 0.044
        }
        vl += (-15 * 15 * lift - 2 * 0.75 * 15 * vl) * dt; lift += vl * dt
        lead += ((o && button ? 0.36 : 0) - lead) * Math.min(1, dt / 0.03)
        if (o) round = Math.min(round, 1 - ease(0.66, 1, ph))
    }

    // ── The drop ──
    readonly property real diameter: kind === "point" ? 24 : low ? source.height : Math.min(source.width, source.height)
    readonly property real fromX: source.x + source.width / 2
    readonly property real fromY: source.y + source.height / 2
    readonly property real wayX: panelWidth / 2 - fromX
    readonly property real wayY: panelHeight / 2 - fromY
    // The recorded menu hangs 241 pt under its 44 pt button. A shorter one would never come clear of the
    // button, and there would be no neck: while it is small the drop falls as far as that one.
    readonly property real fall: wayY + (button && wayY > 0 ? Math.max(0, 5.2 * diameter - wayY) * (1 - ease(0.35, 0.9, pw)) : 0)
    // On the move it is drawn out along its way, and thinner across it; at rest it is not.
    readonly property real speed: Math.hypot(vx * wayX, vy * fall)
    readonly property real drawn: busy && !low ? (1 - Math.exp(-speed / 1500)) * (1 - ease(0.45, 0.95, pw)) : 0
    readonly property real upright: speed > 1 ? Math.pow(vy * fall / speed, 2) : 0
    readonly property real melt: open ? 1 - 0.28 * (1 - ease(0, 0.2, pw)) : home && button ? 1 - 0.45 * ease(0.74, 0.93, seed) : 1
    readonly property real dropW: Math.max(2, melt * (diameter + (panelWidth - diameter) * pw) * (1 + drawn * (0.30 - 0.46 * upright)))
    readonly property real dropH: Math.max(2, melt * (diameter + (panelHeight - diameter) * ph) * (1 + drawn * (-0.16 + 0.50 * upright)))
    readonly property real dropX: fromX + wayX * px - dropW / 2
    // Over its words, its top stays above them all the way.
    readonly property real dropY: low ? source.y * (1 - ph) : fromY + fall * py + (home && !open ? lift * diameter * ease(0.5, 0.9, seed) : 0) - dropH / 2
    readonly property real dropCorner: corner + (Math.max(corner, Math.min(dropW, dropH) / 2) - corner) * round

    // ── What it hangs from ──
    readonly property real words: !low ? 0 : 1 - ease(0.05, 0.7, pw)
    readonly property real buttonSize: button ? diameter * seed : 0
    readonly property real capWidth: low ? source.width * (open ? Math.max(Math.pow(Math.max(0, seed), 1.6), words * ease(0, 0.15, seed)) : seed) : buttonSize
    readonly property real capX: fromX + wayX * px * lead + (button && !open ? (wayX < 0 ? -1 : 1) * Math.min(1, Math.abs(wayX) / 60) * 0.26 * diameter * (1 - seed) : 0)
    readonly property real capY: fromY + fall * py * lead + lift * diameter
    readonly property bool pointed: !open && !home && button
    readonly property real point: pointed ? 0.2 * Math.min(dropW, dropH) : open && button ? 3 - 9 * ease(0.45, 0.8, pw) : -6
    readonly property real neck: (low ? 14 : !button ? 0 : pointed ? 34 * (1 - ease(0.6, 0.95, pw)) : open ? (48 + 22 * ease(0.15, 0.4, pw)) * (1 - ease(0.5, 0.9, pw)) : 32 * ease(0, 0.05, py) * (1 - ease(0.4, 0.8, pw))) + 0.01
    // Less than nothing once the button is gone: a circle of no size would still be a dot.
    readonly property real knob: Math.max(point, (low ? diameter * seed : buttonSize) / 2 - 6 * (1 - ease(0, 0.08, seed)))
    readonly property real knobX: pointed ? Math.min(fromX, dropX + dropW * 0.64) : capX
    readonly property real knobY: pointed ? dropY + point + 6 * ease(0.6, 0.95, pw) : open && button ? Math.max(capY, dropY - 3 - 0.5 * buttonSize) : capY
    readonly property real knobW: Math.max(knob, capWidth / 2 - ((low ? diameter * seed : buttonSize) / 2 - knob))
    // Words have hardly any glass while they turn into a menu, and none once they are whole again.
    readonly property real bare: !low ? 0 : open ? 1 - ease(0.1, 0.6, pw) : 1 - clear * clear
    readonly property real vanish: low && !open && home ? ease(0.35, 0.8, seed) : 0

    // ── What stands on the panel ──
    // Looked at through the glass, larger than the drop all the way, and cut off by it.
    readonly property real part: !busy ? 1 : open ? (pw < 1 ? 1 - 0.95 * Math.pow(1 - Math.max(0, pw), 1.75) : pw) : Math.min(1, 0.28 + 0.78 * Math.max(0, pw))
    readonly property real sheetX: dropX + (dropW - panelWidth * part) / 2
    readonly property real sheetY: { var over = dropH - panelHeight * part, e = ease(0.9, 1, pw); return dropY + over * (0.17 + 0.33 * e) }
    // For contents that stand at (x, y) on the panel.
    function matrixAt(x, y) {
        if (!busy) return Qt.matrix4x4()
        var s = Math.max(0.001, part)
        return Qt.matrix4x4(s, 0, 0, s * x + sheetX - x, 0, s, 0, s * y + sheetY - y, 0, 0, 1, 0, 0, 0, 0, 1)
    }
    // Their layer's pass: cut to the drop, blurred until it is large.
    component Contents: MenuMorphEffect {
        property DropMotion bloom
        property real atX: 0
        property real atY: 0
        readonly property real s: Math.max(0.001, bloom.part)
        shapeRect: Qt.rect((bloom.dropX - bloom.sheetX) / s - atX, (bloom.dropY - bloom.sheetY) / s - atY, bloom.dropW / s, bloom.dropH / s)
        cornerX: bloom.dropCorner / s; headY: cornerX; footY: cornerX
        blur: 9 * (1 - bloom.clear)
    }
}
