// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass

// Glass Lab switch/slider thumb (2026-12-09): a white capsule at rest that
// turns into the lab's "control lens" (liquidglass.frag, flatBevel < 0)
// while pressed: clear glass with a strongly refracting rim, frosted on the
// way in and out, casting a lens-shaped shadow that shows below it only.
// The glass samples `backdrop`, a small composite of the wallpaper and the
// control's own track that never contains the thumb itself; the control makes
// it when it is first touched, and the lens with it. A control nobody has
// touched is its track and the capsule.
Item {
    id: thumb
    property real amount: 0
    property GlassThumbBackdrop backdrop: null
    // Pressed: whatever of the lens is still being made is finished at once.
    property bool held: false
    property real refractionDirection: 1
    property real gain: 1
    // < 1 shrinks what is seen through the lens toward its axis (switch 0.75).
    property real magnificationScale: 1
    // The cast shadow (lab units scaled by the caller): drop, spread, blur, alpha.
    property vector4d shadowStyle: Qt.vector4d(0, 0, 1, 0)
    property point pointer: Qt.point(width / 2, height / 2)
    readonly property bool glassOn: appRoot.liquidGlass && glassTuning.materialVisible && thumb.amount > 0.001
                                    && thumb.backdrop !== null && Window.window === appRoot
    // Stays once made: the blur needs its source wired. Cleared as the lens ended, the
    // effect still drew once without it ("ShaderEffect: Texture t1 is not assigned").
    Loader {
        anchors.fill: parent
        active: thumb.backdrop !== null
        asynchronous: !thumb.held
        sourceComponent: Item {
            RectangularShadow {
                y: thumb.shadowStyle.x; width: thumb.width; height: thumb.height; radius: height / 2
                spread: thumb.shadowStyle.y; blur: thumb.shadowStyle.z
                color: Qt.rgba(0, 0, 0, thumb.shadowStyle.w)
                opacity: thumb.glassOn ? thumb.amount : 0
                visible: opacity > 0.01
            }
            // The lens is frosted on its way in and out: a blurred copy of the backdrop.
            MultiEffect {
                id: thumbBlur
                visible: false
                width: thumb.backdrop.width; height: thumb.backdrop.height
                source: thumb.backdrop.texture
                blurEnabled: true; blur: 0.85; blurMax: 40; autoPaddingEnabled: false
            }
            ShaderEffectSource {
                id: thumbFrost
                format: appRoot.bufferFormat
                sourceItem: thumb.glassOn ? thumbBlur : null
                textureSize: Qt.size(Math.max(1, Math.ceil(thumbBlur.width / 2)), Math.max(1, Math.ceil(thumbBlur.height / 2)))
                live: thumb.glassOn; hideSource: false; visible: false; smooth: true
            }
            Loader {
                anchors.fill: parent
                opacity: thumb.amount
                active: thumb.glassOn
                sourceComponent: TunedLiquidGlass {
                    surface: thumb
                    viewport: thumb.backdrop.scene
                    sharpTexture: thumb.backdrop.texture
                    blurredTexture: thumbFrost
                    radius: Math.min(thumb.width, thumb.height) / 2
                    refractionDirection: thumb.refractionDirection
                    // Clear glass whatever the global density is, as in the reference;
                    // frosted only while it turns from thumb into lens and back.
                    density: 0
                    frost: Math.min(1, 1.3 * (1 - thumb.amount))
                    refraction: 1
                    flatBevel: -Math.max(thumb.amount, 0.002)
                    magnification: glassTuning.magnification * thumb.magnificationScale
                    externalInteractionEnabled: true
                    externalInteraction: Qt.vector4d(thumb.pointer.x, thumb.pointer.y, 1, 1)
                    interactionStrength: glassTuning.interactionStrength * thumb.gain
                }
            }
        }
    }
    PillFill {
        anchors.fill: parent
        // Without Liquid Glass the thumb stays a white capsule.
        opacity: !appRoot.liquidGlass || !glassTuning.materialVisible ? 1 : 1 - thumb.amount
    }
}
