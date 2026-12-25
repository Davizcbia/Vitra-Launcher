// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Liquid Glass, the fine tuning: every parameter of the material. Shown by
// the switch in the preview's hidden page (SettingsGlassPreview.openHiddenPage), or
// while Liquid Glass is off, which only the fine tuning can turn back on. Elsewhere
// than on Windows only the first section exists.
Column {
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14; visible: appRoot.showGlassSettings }
    SettingsCaption { visible: appRoot.showGlassSettings; text: appRoot.tr("Liquid Glass") }
    SettingsSection {
        visible: Qt.platform.os !== "windows" || appRoot.showGlassSettings
        // On Windows this is the Liquid Glass frost (Glass Lab "雾化").
        SettingsSlider {
            symbol: "circle.lefthalf.filled"; tileColor: "#5E5CE6"; title: appRoot.tr("Glass appearance")
            valueText: Math.round((appRoot.liquidGlass ? glassTuning.frost : appRoot.glassOpacity) * 100) + "%"
            lowLabel: appRoot.tr("Clear"); highLabel: appRoot.tr("Frosted")
            value: appRoot.liquidGlass ? glassTuning.frost : appRoot.glassOpacity
            last: !appRoot.liquidGlass
            onMoved: function(value) { if (appRoot.liquidGlass) glassTuning.frost = value; else appRoot.glassOpacity = value }
        }
        // Liquid Glass brightness (Glass Lab "brightness"), Dark ↔ Light,
        // with a snap tick at the neutral default.
        SettingsSlider {
            visible: appRoot.liquidGlass
            symbol: "circle.lefthalf.filled"; tileColor: "#8E8E93"; title: appRoot.tr("Glass tone")
            valueText: glassTuning.brightness < 0.97 ? appRoot.tr("Darker") : glassTuning.brightness > 1.03 ? appRoot.tr("Lighter") : appRoot.tr("Neutral")
            lowLabel: appRoot.tr("Dark"); highLabel: appRoot.tr("Light")
            to: 2; ticks: [1]
            value: glassTuning.brightness
            last: true
            onMoved: function(value) { glassTuning.brightness = value }
        }
    }
    SettingsSection {
        visible: appRoot.showGlassSettings
        SettingsRow {
            symbol: "sparkles"; tileColor: "#BF5AF2"; title: appRoot.tr("Liquid Glass")
            GlassSwitch { checked: glassTuning.glassEnabled; onToggled: glassTuning.glassEnabled = checked }
        }
        SettingsRow {
            symbol: "sparkles"; tileColor: "#BF5AF2"; title: appRoot.tr("Material style")
            GlassSelect {
                width: 210; options: ["Custom", "Regular", "Clear", "Tinted", "Identity"]
                selected: options[glassTuning.materialVariant]
                onChosen: function(value) { glassTuning.materialVariant = options.indexOf(value) }
            }
        }
        SettingsRow {
            symbol: "sparkles"; tileColor: "#BF5AF2"; title: appRoot.tr("Frosted Glass")
            GlassSwitch { checked: glassTuning.frostedMode; onToggled: glassTuning.frostedMode = checked }
        }
        SettingsRow {
            symbol: "sparkles"; tileColor: "#BF5AF2"; title: appRoot.tr("Button fusion")
            GlassSwitch { checked: glassTuning.fusionEnabled; onToggled: glassTuning.fusionEnabled = checked }
        }
        SettingsSlider {
            symbol: "sparkles"; tileColor: "#64D2FF"; title: appRoot.tr("Fusion distance")
            valueText: Math.round(glassTuning.fusionDistance) + appRoot.tr(" pt")
            from: 1; to: 100; stepSize: 1
            value: glassTuning.fusionDistance
            onMoved: function(value) { glassTuning.fusionDistance = value }
        }
        SettingsSlider {
            symbol: "sparkles"; tileColor: "#FF9F0A"; title: appRoot.tr("Lens text refraction range")
            valueText: Math.round(glassTuning.lensLabelRange) + appRoot.tr(" pt")
            from: 8; to: 32; stepSize: 1
            value: glassTuning.lensLabelRange
            onMoved: function(value) { glassTuning.lensLabelRange = value }
        }
    }
    // Built only when shown: these are many controls.
    Repeater {
        model: appRoot.showGlassSettings ? appRoot.glassParameterGroups : []
        delegate: Column {
            id: glassGroup
            required property var modelData
            width: parent ? parent.width : 0
            spacing: parent ? parent.spacing : 0
            Item { width: 1; height: 14 }
            SettingsCaption { text: appRoot.tr(glassGroup.modelData.caption) }
            SettingsSection {
                Repeater {
                    model: glassGroup.modelData.parameters
                    delegate: Column {
                        id: glassParameter
                        required property var modelData
                        required property int index
                        readonly property var range: glassTuning.ranges[modelData.key]
                        readonly property string unit: modelData.unit ? appRoot.tr(modelData.unit) : ""
                        // Separator after this setting unless it ends the group.
                        readonly property bool settingsGroupContinues: index < glassGroup.modelData.parameters.length - 1
                        width: parent ? parent.width : 0
                        SettingsRow {
                            symbol: glassGroup.modelData.symbol; tileColor: glassGroup.modelData.tile
                            title: appRoot.tr(glassParameter.modelData.title)
                            value: glassTuning[glassParameter.modelData.key].toFixed(glassParameter.modelData.step >= 1 ? 0 : glassParameter.modelData.step >= 0.01 ? 2 : 3) + glassParameter.unit
                        }
                        SettingsBlock {
                            last: glassParameter.index === glassGroup.modelData.parameters.length - 1
                            GlassSlider {
                                width: parent.width; from: glassParameter.range[0]; to: glassParameter.range[1]; stepSize: glassParameter.modelData.step
                                value: glassTuning[glassParameter.modelData.key]
                                onMoved: glassTuning[glassParameter.modelData.key] = value
                            }
                        }
                        // Under Reflection strength: keep the reflection still.
                        SettingsRow {
                            visible: glassParameter.modelData.key === "glare"
                            symbol: glassGroup.modelData.symbol; tileColor: glassGroup.modelData.tile
                            title: appRoot.tr("Reflection does not follow the pointer")
                            GlassSwitch { checked: glassTuning.staticReflection; onToggled: glassTuning.staticReflection = checked }
                        }
                    }
                }
            }
        }
    }
    Item { width: 1; height: 14; visible: appRoot.showGlassSettings }
    SettingsCaption { visible: appRoot.showGlassSettings; text: appRoot.tr("Accessibility") }
    SettingsSection {
        visible: appRoot.showGlassSettings
        Repeater {
            model: appRoot.glassAccessibilityFlags
            delegate: SettingsRow {
                required property var modelData
                required property int index
                symbol: "sparkles"; tileColor: "#5E5CE6"; title: appRoot.tr(modelData.title)
                last: index === appRoot.glassAccessibilityFlags.length - 1
                GlassSwitch { checked: glassTuning[modelData.key]; onToggled: glassTuning[modelData.key] = checked }
            }
        }
    }
    Item { width: 1; height: 14; visible: appRoot.showGlassSettings }
    SettingsCaption { visible: appRoot.showGlassSettings; text: appRoot.tr("Sidebar") }
    SettingsSection {
        visible: appRoot.showGlassSettings
        SettingsSlider {
            visible: !sidebar.padMaterial
            symbol: "sidebar.left"; tileColor: "#64D2FF"; title: appRoot.tr("Sidebar blur")
            valueText: Math.round(glassTuning.sidebarFrost * 100) + "%"
            value: glassTuning.sidebarFrost
            onMoved: function(value) { glassTuning.sidebarFrost = value }
        }
        // In light the sidebar's glow is fixed to the recording.
        SettingsSlider {
            visible: appRoot.darkMode || !sidebar.padMaterial
            symbol: "circle.lefthalf.filled"; tileColor: "#FF375F"; title: appRoot.tr("Sidebar glow")
            valueText: Math.round(glassTuning.sidebarGlow * 100) + "%"
            value: glassTuning.sidebarGlow
            onMoved: function(value) { glassTuning.sidebarGlow = value }
        }
        SettingsSlider {
            visible: !sidebar.padMaterial
            symbol: "sidebar.left"; tileColor: "#64D2FF"; title: appRoot.tr("Glow reach from right edge")
            valueText: Math.round(glassTuning.sidebarGlowCoverage * 100) + "%"
            from: 0.2; to: 0.65
            value: glassTuning.sidebarGlowCoverage
            onMoved: function(value) { glassTuning.sidebarGlowCoverage = value }
        }
        SettingsSlider {
            visible: !sidebar.padMaterial
            symbol: "sparkles"; tileColor: "#BF5AF2"; title: appRoot.tr("Glow sampling width")
            valueText: Math.round(glassTuning.sidebarGlowWidth) + appRoot.tr(" pt")
            from: 80; to: 600; stepSize: 10
            value: glassTuning.sidebarGlowWidth
            onMoved: function(value) { glassTuning.sidebarGlowWidth = value }
        }
        SettingsSlider {
            visible: !sidebar.padMaterial
            symbol: "sparkles"; tileColor: "#64D2FF"; title: appRoot.tr("Glow softness")
            valueText: Math.round(glassTuning.sidebarGlowBlur * 100) + "%"
            value: glassTuning.sidebarGlowBlur
            onMoved: function(value) { glassTuning.sidebarGlowBlur = value }
        }
        SettingsSlider {
            visible: !sidebar.padMaterial
            symbol: "paintpalette"; tileColor: "#FF9F0A"; title: appRoot.tr("Glow saturation")
            valueText: Math.round(glassTuning.sidebarGlowSaturation * 100) + "%"
            value: glassTuning.sidebarGlowSaturation
            onMoved: function(value) { glassTuning.sidebarGlowSaturation = value }
        }
        // Glass Lab interface: parameters copied with the lab's "复制参数" paste
        // here, and "Copy parameters" goes back into "导入参数".
        SettingsRow {
            symbol: "doc.on.clipboard"; tileColor: "#0A84FF"; title: appRoot.tr("Paste from Glass Lab"); chevron: true
            onClicked: appRoot.importGlassTuning()
        }
        SettingsRow {
            symbol: "doc.on.doc"; tileColor: "#8E8E93"; title: appRoot.tr("Copy parameters"); chevron: true
            onClicked: { macWindowMetrics.copyText(JSON.stringify(glassTuning.parameters(), null, 2)); appRoot.glassTuningStatus = appRoot.tr("Parameters copied") }
        }
        SettingsRow {
            symbol: "arrow.uturn.backward"; tileColor: "#FF453A"; title: appRoot.tr("Default parameters"); last: true
            // Liquid Glass button (Glass Lab press), like the other page actions.
            GroupButton {
                glass: true
                text: appRoot.tr("Reset")
                onClicked: pageContent.resetGlass()
            }
        }
    }
    SettingsCaption {
        visible: appRoot.showGlassSettings
        topPadding: 6
        text: (appRoot.glassTuningStatus.length ? appRoot.glassTuningStatus + ". " : "")
              + appRoot.tr("Uses the Glass Lab JSON format: copy parameters in the lab (复制参数), then paste them here.")
        font.pixelSize: 12
    }
}
