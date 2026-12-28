// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The page blurred by 15.7 pt: what the iPad's frosted glass shows (handoff/HANDOFF-ipad-glass.md, fitted to a
// home screen over a known wallpaper). In two steps, at a half and at a quarter of the size, with the
// sidebar's own passes. Its pictures exist only while something looks through it.
Item {
    id: blur
    property var source
    property size area: Qt.size(1, 1)
    property bool active: false
    property real sigma: 15.7
    readonly property real first: 5
    readonly property real wide: Math.sqrt(sigma * sigma - first * first)
    readonly property alias texture: last
    // On the way there: the first step alone. And one much wider, for what bleeds into a menu.
    readonly property alias near: bt
    property bool bleeds: false
    readonly property real bleedWidth: 85
    readonly property alias bleed: ft
    visible: false
    function part(n) { return Qt.size(Math.max(1, Math.ceil(area.width / n)), Math.max(1, Math.ceil(area.height / n))) }
    component Pass: ShaderEffect {
        property var source
        property vector2d tapStep
        property vector4d dimRect: Qt.vector4d(0, 0, 0, 0)
        property real dimGain: 1
        property real dimTo: 0
        visible: false
        fragmentShader: "qrc:/pgshaders/sidebarblur.frag.qsb"
    }
    component Kept: ShaderEffectSource {
        property Item pass
        sourceItem: blur.active && pass ? pass : null
        format: appRoot.bufferFormat
        live: blur.active; hideSource: true; visible: false; smooth: true
    }
    Pass { id: a; width: blur.part(2).width; height: blur.part(2).height; source: blur.source; tapStep: Qt.vector2d(blur.first * 3 / 16 / blur.area.width, 0) }
    Kept { id: at; pass: a; textureSize: blur.part(2) }
    Pass { id: b; width: blur.part(2).width; height: blur.part(2).height; source: at; tapStep: Qt.vector2d(0, blur.first * 3 / 16 / blur.area.height) }
    Kept { id: bt; pass: b; textureSize: blur.part(2) }
    Pass { id: c; width: blur.part(4).width; height: blur.part(4).height; source: bt; tapStep: Qt.vector2d(blur.wide * 3 / 16 / blur.area.width, 0) }
    Kept { id: ct; pass: c; textureSize: blur.part(4) }
    Pass { id: d; width: blur.part(4).width; height: blur.part(4).height; source: ct; tapStep: Qt.vector2d(0, blur.wide * 3 / 16 / blur.area.height) }
    Kept { id: last; pass: d; textureSize: blur.part(4) }
    readonly property real further: Math.sqrt(bleedWidth * bleedWidth - sigma * sigma)
    Pass { id: e; width: blur.part(16).width; height: blur.part(16).height; source: last; tapStep: Qt.vector2d(blur.further * 3 / 16 / blur.area.width, 0) }
    Kept { id: et; pass: blur.bleeds ? e : null; textureSize: blur.part(16) }
    Pass { id: f; width: blur.part(16).width; height: blur.part(16).height; source: et; tapStep: Qt.vector2d(0, blur.further * 3 / 16 / blur.area.height) }
    Kept { id: ft; pass: blur.bleeds ? f : null; textureSize: blur.part(16) }
}
