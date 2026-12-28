// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// LiquidGlass with every GlassTuning parameter bound; users set geometry,
// textures and per-control extras.
LiquidGlass {
    // The bars follow the Liquid Glass slider as on the iPad: clear as they are, tinted into the page's
    // blurred colours. That blur is there already, for the large panes.
    readonly property bool bar: cardStyle.z < -0.5 && cardStyle.z > -2.5 && !lite && !reducedTransparency && !foregroundTexture && viewport === contentScene
    level: bar && sceneSoftTexture.active && glassTuning.glassLevel > 0.001 ? glassTuning.glassLevel : -1
    wideTexture: level >= 0 ? sceneSoftTexture : null
    // A large pane is not dented by a press on a picker of its own: the menu covers the place, and each step
    // of the dent draws the whole page again (14 ms on integrated graphics) while the menu grows.
    still: cardStyle.w > 0.5 && appRoot.pickerPressed
    stroke: glassTuning.strokeColor(appRoot.darkMode)
    strokeWidth: glassTuning.effectiveStrokeWidth
    density: glassTuning.effectiveDensity
    frost: glassTuning.effectiveFrost
    refraction: glassTuning.effectiveRefraction
    glare: glassTuning.effectiveGlare
    refractiveIndex: glassTuning.refractiveIndex
    bevelWidth: glassTuning.bevelWidth
    dispersion: glassTuning.dispersion
    magnification: glassTuning.magnification
    saturation: glassTuning.saturation
    brightness: glassTuning.brightness
    fresnelAmount: glassTuning.fresnelAmount
    specularAmount: glassTuning.effectiveSpecular
    edgeAmount: glassTuning.effectiveEdge
    shadowAmount: glassTuning.shadowAmount
    lightAngle: glassTuning.lightAngle
    interactionStrength: glassTuning.interactionStrength
    interactionRadius: glassTuning.interactionRadius
    responseTime: glassTuning.responseTime
    dark: appRoot.darkMode
    reducedTransparency: glassTuning.reducedTransparency
    reducedMotion: glassTuning.reducedMotion
    staticReflection: glassTuning.staticReflection
    macStyle: glassTuning.macStyle
}
