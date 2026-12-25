// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass.Native

// Shared Liquid Glass tuning for the Windows renderer. Parameters use the
// Glass Lab JSON format (version 3): "复制参数" output pastes here unchanged,
// and parameters() copies back into the lab's "导入参数" dialog.
QtObject {
    id: tuning
    // Project Glass defaults (Glass Lab export, version 3): the tuned look
    // chosen on 2026-11-05 (fixed reflection, clearer lens, lighter stroke), with the
    // user's own values of 2026-12-12 (refractiveIndex, brightness, the sidebar glow).
    readonly property var defaults: ({
        frost: 0.3, refraction: 1, glare: 0.35, density: 0.2, strokeWidth: 0.5,
        refractiveIndex: 1.5, bevelWidth: 16, dispersion: 0.1, magnification: 1, blurSpread: 0.2,
        saturation: 1.1, brightness: 0.88, fresnelAmount: 1, specularAmount: 1, edgeAmount: 1, shadowAmount: 1,
        lightAngle: -120, interactionStrength: 1, interactionRadius: 70, responseTime: 80,
        materialVariant: 0, reduceBrightEffects: false, increaseContrast: false, frostedMode: false,
        reducedMotion: false, reducedTransparency: false, glassEnabled: true, fusionEnabled: true, fusionDistance: 15,
        // Fixed reflection: no pointer-following light, an even macOS-style rim.
        staticReflection: true,
        // macOS match (1 = as measured): fixed reflection top line, bottom line,
        // bottom glow; dark glass lift; opacity of the dark stroke hairline.
        staticTopLight: 0.9, staticBottomLight: 0.7, staticBottomGlow: 1, glassLift: 1, strokeOpacity: 0.5,
        // Launcher only (the lab ignores these): extra frost for the sidebar
        // rail and the strength of its Apple Music-style colour bleed.
        sidebarFrost: 0.45, sidebarGlow: 0.8, sidebarGlowCoverage: 0.44, sidebarGlowWidth: 600, sidebarGlowBlur: 1, sidebarGlowSaturation: 1,
        // Launcher only: how far in from its edge the pressed lens bends labels.
        lensLabelRange: 20
    })
    // Same ranges as the lab. Out-of-range numbers are clamped; an invalid field
    // rejects a pasted payload whole, before a live value changes (see apply).
    readonly property var ranges: ({
        frost: [0, 1], refraction: [0, 1], glare: [0, 1], density: [0, 1], strokeWidth: [0, 3],
        refractiveIndex: [1, 2.5], bevelWidth: [1, 40], dispersion: [0, 0.3], magnification: [0.5, 2], blurSpread: [0, 1],
        saturation: [0, 2.5], brightness: [0, 2], fresnelAmount: [0, 3], specularAmount: [0, 3], edgeAmount: [0, 3],
        shadowAmount: [0, 3], lightAngle: [-180, 180], interactionStrength: [0, 3], interactionRadius: [10, 200],
        fusionDistance: [1, 100], responseTime: [0, 500], materialVariant: [0, 4], sidebarFrost: [0, 1], sidebarGlow: [0, 1], sidebarGlowCoverage: [0.2, 0.65], sidebarGlowWidth: [80, 600], sidebarGlowBlur: [0, 1], sidebarGlowSaturation: [0, 1], lensLabelRange: [8, 32],
        staticTopLight: [0, 2], staticBottomLight: [0, 2], staticBottomGlow: [0, 3], glassLift: [0, 3], strokeOpacity: [0, 1]
    })
    readonly property var flags: ["reduceBrightEffects", "increaseContrast", "frostedMode", "reducedMotion", "reducedTransparency", "glassEnabled", "fusionEnabled", "staticReflection"]

    property real frost: defaults.frost
    property real refraction: defaults.refraction
    property real glare: defaults.glare
    property real density: defaults.density
    property real strokeWidth: defaults.strokeWidth
    property real refractiveIndex: defaults.refractiveIndex
    property real bevelWidth: defaults.bevelWidth
    property real dispersion: defaults.dispersion
    property real magnification: defaults.magnification
    property real blurSpread: defaults.blurSpread
    property real saturation: defaults.saturation
    property real brightness: defaults.brightness
    property real fresnelAmount: defaults.fresnelAmount
    property real specularAmount: defaults.specularAmount
    property real edgeAmount: defaults.edgeAmount
    property real shadowAmount: defaults.shadowAmount
    property real lightAngle: defaults.lightAngle
    property real interactionStrength: defaults.interactionStrength
    property real interactionRadius: defaults.interactionRadius
    property real responseTime: defaults.responseTime
    property int materialVariant: defaults.materialVariant
    property bool reduceBrightEffects: defaults.reduceBrightEffects
    property bool increaseContrast: defaults.increaseContrast
    property bool frostedMode: defaults.frostedMode
    property bool reducedMotion: defaults.reducedMotion
    property bool reducedTransparency: defaults.reducedTransparency
    property bool glassEnabled: defaults.glassEnabled
    property bool fusionEnabled: defaults.fusionEnabled
    property bool staticReflection: defaults.staticReflection
    property real staticTopLight: defaults.staticTopLight
    property real staticBottomLight: defaults.staticBottomLight
    property real staticBottomGlow: defaults.staticBottomGlow
    property real glassLift: defaults.glassLift
    property real strokeOpacity: defaults.strokeOpacity
    readonly property vector4d macStyle: Qt.vector4d(staticTopLight, staticBottomLight, staticBottomGlow, glassLift)
    property real fusionDistance: defaults.fusionDistance
    property real sidebarFrost: defaults.sidebarFrost
    property real sidebarGlow: defaults.sidebarGlow
    property real sidebarGlowCoverage: defaults.sidebarGlowCoverage
    property real sidebarGlowWidth: defaults.sidebarGlowWidth
    property real sidebarGlowBlur: defaults.sidebarGlowBlur
    property real sidebarGlowSaturation: defaults.sidebarGlowSaturation
    property real lensLabelRange: defaults.lensLabelRange

    // Material variants and accessibility switches, mapped as in Lab.qml.
    readonly property real frostProgress: frostedMode ? 1 : 0
    readonly property bool materialVisible: materialVariant !== 4
    // macOS 27's single Liquid Glass slider (System Settings > Appearance): 0 = the
    // clearest glass, 0.5 = the tuned look above as it is (macOS's default, the middle
    // notch), 1 = fully tinted. As in macOS 27's Dock at its three notches: clear
    // shows the backdrop nearly sharp and only lightly shaded; tinted is all but
    // opaque: no refraction, and only a little of the backdrop's colour, fully blurred,
    // comes through (user, 2026-12-12). Every glass surface follows it. Kept out
    // of the parameter JSON, so themes and presets leave it where the user put it.
    property real glassLevel: 0.5
    readonly property real levelClear: Math.max(0, Math.min(1, (0.5 - glassLevel) * 2))
    readonly property real levelTint: Math.max(0, Math.min(1, (glassLevel - 0.5) * 2))
    // Towards clear: v down to clearScale * v. Towards tinted: v up to tintTarget.
    function leveled(v, clearScale, tintTarget) {
        var c = v * (1 - (1 - clearScale) * levelClear)
        return c + Math.max(0, tintTarget - c) * levelTint
    }
    readonly property real baseDensity: increaseContrast ? Math.max(0.65, density)
        : materialVariant === 1 ? Math.max(0.38, density)
        : materialVariant === 2 ? density * 0.35
        : materialVariant === 3 ? Math.max(0.68, density) : density
    readonly property real baseFrost: materialVariant === 2 ? frost * 0.25
        : materialVariant === 1 ? Math.max(0.65, frost)
        : materialVariant === 3 ? Math.max(0.8, frost)
        : frost + (1 - frost) * frostProgress
    // Above 1 the shaders mix the glass towards a solid colour (density - 1, see `solid` there).
    readonly property real effectiveDensity: leveled(baseDensity, 0.4, 0.8) + levelTint * levelTint * 1.2
    readonly property real effectiveFrost: leveled(baseFrost, 0.15, 1)
    readonly property real effectiveRefraction: refraction * (1 - 0.85 * frostProgress) * (1 - levelTint)
    readonly property real effectiveGlare: glare * (1 - 0.65 * frostProgress) * (reduceBrightEffects ? 0.3 : 1)
    readonly property real effectiveSpecular: specularAmount * (reduceBrightEffects ? 0.3 : 1)
    readonly property real effectiveEdge: edgeAmount * (reduceBrightEffects ? 0.4 : 1)
    readonly property real effectiveStrokeWidth: increaseContrast ? Math.max(1, strokeWidth) : strokeWidth
    readonly property real effectiveBlur: leveled(blurSpread + (Math.max(0.95, blurSpread) - blurSpread) * frostProgress, 0.45, 1)
    // The blurred backdrop is only sampled when some frost is mixed in.
    readonly property bool needsBlur: effectiveFrost > 0.001 && !reducedTransparency
    // Sidebar surfaces are frostier than the dock and navigation.
    readonly property real effectiveSidebarFrost: Math.min(1, effectiveFrost + sidebarFrost * (1 - 0.85 * levelClear))
    // The glass stroke is a fine dark hairline, as on macOS (about 0.5 pt;
    // the top and bottom reflections cover it). Increase contrast keeps the
    // brighter outline in dark mode.
    function strokeColor(dark) {
        return increaseContrast ? (dark ? "#B0FFFFFF" : "#A0000000") : Qt.rgba(0, 0, 0, dark ? strokeOpacity : strokeOpacity * 0.5)
    }

    function parameters() {
        var result = {version: 3}
        for (var key in ranges) result[key] = tuning[key]
        for (var i = 0; i < flags.length; ++i) result[flags[i]] = tuning[flags[i]]
        return result
    }
    // Errors shown after "Paste from Glass Lab" (see Main.qml's tr).
    function tr(text) { return qsTranslate("ProjectGlass", text) }
    // problems (optional, a list): each invalid field takes its default and is noted
    // there instead of rejecting the rest.
    function apply(p, problems) {
        if (!p || typeof p !== "object" || Array.isArray(p)) throw new Error(tr("Expected a parameter JSON object"))
        var next = {}
        function invalid(key, reason) {
            if (!problems) throw new Error(reason)
            problems.push(reason)
            return defaults[key]
        }
        for (var key in ranges) {
            var value = p[key] === undefined ? defaults[key] : p[key]
            // 5 was a removed style; clamping would turn it into 4 (Identity).
            if (key === "materialVariant" && value === 5) value = 0
            if (typeof value !== "number" || !isFinite(value)) value = invalid(key, key + tr(" must be a finite number"))
            next[key] = Math.max(ranges[key][0], Math.min(ranges[key][1], value))
        }
        if (Math.floor(next.materialVariant) !== next.materialVariant) next.materialVariant = invalid("materialVariant", tr("materialVariant must be an integer"))
        for (var i = 0; i < flags.length; ++i) {
            var flag = flags[i], on = p[flag] === undefined ? defaults[flag] : p[flag]
            next[flag] = typeof on === "boolean" ? on : invalid(flag, flag + tr(" must be a boolean"))
        }
        for (var name in next) tuning[name] = next[name]
    }
    function reset() {
        apply(defaults)
    }

    // Persist as the same JSON the lab exchanges, independent of launcher settings.
    property bool loaded: false
    property string savedJson: ""
    // The saved text as it was when something in it could not be used.
    property string damagedJson: ""
    readonly property string serialized: JSON.stringify(parameters())
    onSerializedChanged: if (loaded) savedJson = serialized
    property Settings store: Settings {
        category: "ProjectGlassLiquidGlass"
        property alias parametersJson: tuning.savedJson
        property alias parametersJsonDamaged: tuning.damagedJson
        property alias glassLevel: tuning.glassLevel
    }
    Component.onCompleted: {
        if (savedJson.length) {
            var problems = []
            try { apply(JSON.parse(savedJson), problems) }
            catch (e) { problems.push(e.message); reset() }
            if (problems.length) {
                console.warn("Saved Liquid Glass parameters, defaults for:", problems.join("; "))
                damagedJson = savedJson
            }
        }
        loaded = true
        savedJson = serialized
    }
}
