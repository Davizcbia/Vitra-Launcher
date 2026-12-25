// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// LiquidGlass with every GlassTuning parameter bound; users set geometry,
// textures and per-control extras.
LiquidGlass {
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
