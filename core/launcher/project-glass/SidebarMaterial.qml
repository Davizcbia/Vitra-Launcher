// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// The iPadOS 26 sidebar's glass (Windows rail). Measured on a screen recording of
// Music on an iPad (2026-12-10, dark appearance, 2 px = 1 pt) and fitted over 36
// frames, cards beside the rail and cards scrolling under it, the whole width of
// the rail (residual 2.7 / 255; beside only 1.6):
//
//   over black content   (23, 26, 30)
//   plus, of four Gaussian blurs of the picture behind and beside the rail,
//                        luma x     chroma x
//     sharp   6 pt       0.135      0.125     bent at the edges (below)
//     soft   18 pt       0.136      0.183
//     glow   84 pt across, 105 pt up and down
//                        0.076      0.697     the colour that spreads
//     haze  168 pt       0.108      0.051
//   glow and haze count what is under the rail itself 0.6 (cards beside the rail
//   light it more than cards under it: one gain for both is 3 / 255 worse there)
//   past the screen's edge   the blurs see the picture mirrored (clamped or black
//                            leaves the outer 30 pt 5-10 / 255 too dark)
//   lowest value             8 / 255 (blue under an orange card stops there)
//   edges                    d pt inside the edge the sharp layer shows the content
//                            52 * exp(-d / 5.3) pt further in (the gap between two
//                            cards tracked across the last 20 pt, frames 663-688)
//   no hairline, no shadow, hard edge
//
// Light appearance: its own recording (2026-12-12, 48 frames, residual 2.9 / 255, cards
// beside the rail 1.0-2.8). The same blurs, the same 0.6 (of the difference from the
// white page) and the same edges; over a white page (227, 230, 236), and
//                        luma x     chroma x
//     sharp              0.380      0.592
//     soft               0.259      0.302
//     glow               0.099      0.787
//     haze               -          -
//   less 0.253 x the square of the narrow layers (0.7 sharp + 0.3 soft), channel by
//   channel: an orange card under the rail turns a little yellower, as it does there.
Item {
    id: material
    // The sharp and soft layers' format; the wide ones are always 16-bit.
    property int bufferFormat: ShaderEffectSource.RGBA8
    // A texture of everything behind the rail (the window's content scene) and the
    // scene's size in pt. A texture provider, not the scene item: an item is drawn
    // again, whole, for every pass.
    property Item scene
    property size sceneSize: Qt.size(1, 1)
    // This item in the scene, pt.
    property rect sceneRect: Qt.rect(0, 0, width, height)
    property real radius: 0
    property bool dark: true
    property bool active: true
    // 0..1: how much of the edge refraction (none while it is still the bar).
    property real rail: 1
    property real sharpSigma: 6
    property real softSigma: 18
    property real glowSigmaX: 84
    property real glowSigmaY: 105
    property real hazeSigma: 168
    // Luma and chroma gains: sharp, soft, glow, haze.
    readonly property vector4d measuredLuma: dark ? Qt.vector4d(0.135, 0.136, 0.076, 0.108) : Qt.vector4d(0.380, 0.259, 0.099, 0)
    readonly property vector4d measuredChroma: dark ? Qt.vector4d(0.125, 0.183, 0.697, 0.051) : Qt.vector4d(0.592, 0.302, 0.787, 0)
    property real bow: dark ? 0 : -0.253
    property vector4d lumaGain: measuredLuma
    property vector4d chromaGain: measuredChroma
    // How much the content under the rail itself feeds the glow and the haze.
    property real underWeight: 0.6
    // Edge refraction: pull at the edge and its falloff, pt.
    property real edgePull: 52
    property real edgeFalloff: 5.3
    // Light: what the glass shows over a white page, less the four terms.
    readonly property real whitePage: lumaGain.x + lumaGain.y + lumaGain.z + lumaGain.w + bow
    // neutral: the same lightness without the recording's blue cast (23, 26, 30).
    property bool neutral: false
    readonly property color base: dark ? (neutral ? Qt.rgba(25.4 / 255, 25.7 / 255, 26.2 / 255, 1) : Qt.rgba(23 / 255, 26 / 255, 30 / 255, 1))
        : Qt.rgba(227 / 255 - whitePage, 230 / 255 - whitePage, 236 / 255 - whitePage, 1)
    property url blurShader: "qrc:/pgshaders/sidebarblur.frag.qsb"
    property url shader: "qrc:/pgshaders/sidebarmaterial.frag.qsb"
    visible: active

    readonly property real sceneW: Math.max(1, sceneSize.width)
    readonly property real sceneH: Math.max(1, sceneSize.height)
    // Each blur starts from the one before it (variances add) and covers the whole
    // scene, so the rail can sit anywhere in it (it starts as the tab bar). Sharp at
    // half a pixel per pt, soft at a quarter, glow and haze at a sixteenth: the taps
    // of each are 1.1, 3.2, 15-19 and 25-27 pt apart.
    function part(divisor) {
        return Qt.size(Math.max(1, Math.ceil(sceneW / divisor)), Math.max(1, Math.ceil(sceneH / divisor)))
    }
    function beyond(sigma, from) { return Math.sqrt(Math.max(0.01, sigma * sigma - from * from)) }
    function across(sigma) { return Qt.vector2d(sigma * 3 / 16 / sceneW, 0) }
    function down(sigma) { return Qt.vector2d(0, sigma * 3 / 16 / sceneH) }
    readonly property size sharpSize: part(2)
    readonly property size softSize: part(4)
    readonly property size wideSize: part(16)
    readonly property vector4d sceneUv: Qt.vector4d(sceneRect.x / sceneW, sceneRect.y / sceneH,
                                                    sceneRect.width / sceneW, sceneRect.height / sceneH)
    readonly property vector4d nowhere: Qt.vector4d(0, 0, 0, 0)
    readonly property bool running: active && scene !== null && width > 0 && height > 0

    component Pass: ShaderEffect {
        property var source
        property vector2d tapStep
        property vector4d dimRect: material.nowhere
        property real dimGain: 1
        property real dimTo: material.dark ? 0 : 1
        visible: false
        fragmentShader: material.blurShader
    }
    component Kept: ShaderEffectSource {
        live: material.running; hideSource: true; visible: false; smooth: true
        format: material.bufferFormat
    }

    Pass {
        id: sharpAcross
        width: material.sharpSize.width; height: material.sharpSize.height
        source: material.scene; tapStep: material.across(material.sharpSigma)
    }
    Kept { id: sharpAcrossTexture; sourceItem: sharpAcross; textureSize: material.sharpSize }
    Pass {
        id: sharpDown
        width: material.sharpSize.width; height: material.sharpSize.height
        source: sharpAcrossTexture; tapStep: material.down(material.sharpSigma)
    }
    Kept { id: sharpTexture; sourceItem: sharpDown; textureSize: material.sharpSize }

    Pass {
        id: softAcross
        width: material.softSize.width; height: material.softSize.height
        source: sharpTexture; tapStep: material.across(material.beyond(material.softSigma, material.sharpSigma))
    }
    Kept { id: softAcrossTexture; sourceItem: softAcross; textureSize: material.softSize }
    Pass {
        id: softDown
        width: material.softSize.width; height: material.softSize.height
        source: softAcrossTexture; tapStep: material.down(material.beyond(material.softSigma, material.sharpSigma))
    }
    Kept { id: softTexture; sourceItem: softDown; textureSize: material.softSize }

    // The glow weighs down what is under the rail as it reads the soft layer; the
    // haze, blurred from the glow, inherits that.
    Pass {
        id: glowAcross
        width: material.wideSize.width; height: material.wideSize.height
        source: softTexture; tapStep: material.across(material.beyond(material.glowSigmaX, material.softSigma))
        dimRect: Qt.vector4d(material.sceneUv.x, material.sceneUv.y,
                             material.sceneUv.x + material.sceneUv.z, material.sceneUv.y + material.sceneUv.w)
        dimGain: material.underWeight
    }
    Kept { id: glowAcrossTexture; sourceItem: glowAcross; textureSize: material.wideSize; format: ShaderEffectSource.RGBA16F }
    Pass {
        id: glowDown
        width: material.wideSize.width; height: material.wideSize.height
        source: glowAcrossTexture; tapStep: material.down(material.beyond(material.glowSigmaY, material.softSigma))
    }
    Kept { id: glowTexture; sourceItem: glowDown; textureSize: material.wideSize; format: ShaderEffectSource.RGBA16F }

    Pass {
        id: hazeAcross
        width: material.wideSize.width; height: material.wideSize.height
        source: glowTexture; tapStep: material.across(material.beyond(material.hazeSigma, material.glowSigmaX))
    }
    Kept { id: hazeAcrossTexture; sourceItem: hazeAcross; textureSize: material.wideSize; format: ShaderEffectSource.RGBA16F }
    Pass {
        id: hazeDown
        width: material.wideSize.width; height: material.wideSize.height
        source: hazeAcrossTexture; tapStep: material.down(material.beyond(material.hazeSigma, material.glowSigmaY))
    }
    Kept { id: hazeTexture; sourceItem: hazeDown; textureSize: material.wideSize; format: ShaderEffectSource.RGBA16F }

    ShaderEffect {
        anchors.fill: parent
        property var sharp: sharpTexture
        property var soft: softTexture
        property var glow: glowTexture
        property var haze: hazeTexture
        property vector2d itemSize: Qt.vector2d(Math.max(1, material.width), Math.max(1, material.height))
        property vector4d sceneRect: material.sceneUv
        property real radius: Math.min(material.radius, material.width / 2, material.height / 2)
        property color base: material.base
        property vector4d lumaGain: material.lumaGain
        property vector4d chromaGain: material.chromaGain
        property real bow: material.bow
        property vector2d limits: Qt.vector2d(8 / 255, 1)
        property vector4d edge: Qt.vector4d(material.edgePull * material.rail, Math.max(0.1, material.edgeFalloff),
                                            material.edgePull * material.rail, 0)
        fragmentShader: material.shader
    }
}
