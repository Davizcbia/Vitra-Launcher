// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Liquid Glass as measured on the user's iPad on 2026-12-26, from the clear end of its slider to the
// tinted one, dark and light (handoff/HANDOFF-ipad-glass.md; liquidglass.frag, `pad`).
TunedLiquidGlass {
    id: glass
    // The blurred page (WideBlur.qml).
    property var soft: null
    // With labels on it (a button, a bar): kept away from their colour, and towards the tinted end
    // darker in dark, lighter in light. Without: a folder, the same veil everywhere.
    property bool labels: false
    // Buttons and bars bend in a narrower band than folders and widgets.
    property bool slim: false
    property bool lit: false
    // 0 .. 1: a menu or a question that is open, whatever the slider says.
    property real panel: 0
    // Over pictures: the open panel is darker (in light: lighter), for the text on it.
    property bool dimmed: false
    // 0 .. 1: hardly there, only bending (a label's drop, before it is a menu and after).
    property real bare: 0
    // 0 .. 1: what is behind is not bent.
    property real calm: 0
    // 0 .. 1: not there at all; what is seen through it is still cut to its shape.
    property real vanish: 0
    readonly property real level: Math.max(0, Math.min(1, glassTuning.glassLevel))
    // Gain, offset (of 1), colour; at slider 0, 0.5, 0.75 and 1.
    readonly property var marks: !labels ? [[0, 0.849, 0.118, 1.02], [1, 0.849, 0.118, 1.02]]
        : dark ? [[0, 0.667, 0.131, 0.97], [0.5, 0.620, 0.163, 0.97], [0.75, 0.425, 0.149, 0.62], [1, 0.271, 0.151, 0.42]]
               : [[0, 0.750, 0.294, 1.20], [0.5, 0.646, 0.400, 1.05], [0.75, 0.520, 0.514, 0.80], [1, 0.396, 0.627, 0.60]]
    readonly property vector3d tone: {
        for (var i = 1; i < marks.length - 1 && level > marks[i][0]; ++i) {}
        var a = marks[i - 1], b = marks[i], t = (level - a[0]) / (b[0] - a[0])
        var open = dark ? (dimmed ? [0.30, 0.140, 0.68] : [0.40, 0.140, 0.72]) : (dimmed ? [0.32, 0.665, 0.66] : [0.46, 0.560, 0.76])
        function at(k) { var v = a[k] + (b[k] - a[k]) * t; return v + (open[k - 1] - v) * panel }
        return Qt.vector3d(at(1) + (1 - at(1)) * bare, (at(2) + (lit ? 0.12 : 0)) * (1 - bare) + 0.012 * bare * (1 - vanish), at(3) + (1 - at(3)) * bare)
    }
    // How much of the blurred page: the clear one is still half there at the middle of the slider.
    readonly property real blurred: { var w = 1 - Math.pow(1 - level, dark ? 1.1 : 1.4); return w + (1 - w) * panel }
    readonly property real shortSide: Math.min(width, height)
    // An open panel is thicker: its edge bends in a wider band, the wider the larger it is.
    readonly property real thick: Math.min(24, 6 + 0.16 * shortSide)
    readonly property real band: Math.min((slim ? 12.5 : 19.3) * (1 - panel) + thick * panel, 0.52 * shortSide / 2) * glassTuning.bevelWidth / 16
    capsuleFour: Qt.vector4d(0, panel * (1 - bare) * (1 - calm), 0, 0)
    dark: appRoot.darkMode
    softTexture: soft
    // The settings of the panel for tuning act on it as shares of what was measured.
    capsuleFive: Qt.vector4d(tone.x * glassTuning.brightness / glassTuning.defaults.brightness, tone.y, tone.z * glassTuning.saturation / glassTuning.defaults.saturation, soft ? blurred * (1 - bare) : 0)
    capsuleSix: Qt.vector4d(band, band * (slim ? 2.15 : 2.44) * glassTuning.refraction * (1 - vanish) * (1 - calm), glassTuning.effectiveGlare / glassTuning.defaults.glare * (1 - 0.72 * bare) * (1 - vanish), labels ? -2 + bare : -1)
    strokeWidth: 0; frost: 0; density: 0; interactionStrength: 0
}
