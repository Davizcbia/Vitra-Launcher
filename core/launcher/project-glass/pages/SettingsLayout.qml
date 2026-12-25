// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Home cards: grouping and how the cards look.
Column {
    id: settingsLayout
    property alias caption: settingsCaptionLayout
    width: parent ? parent.width : 0; spacing: 10
    function share(value) { return value < 0.01 ? appRoot.tr("Off") : Math.round(value * 100) + "%" }
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionLayout; text: appRoot.tr("Home cards") }
    SettingsSection {
        SettingsRow {
            symbol: "square.grid.2x2"; tileColor: "#0A84FF"; title: appRoot.tr("Grouped layout")
            GlassSwitch { checked: appRoot.groupedLayoutEnabled; onToggled: appRoot.groupedLayoutEnabled = checked }
        }
        SettingsRow {
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Group by")
            GlassSelect {
                width: 190
                options: ["Off", "Smart", "Minecraft version", "Mod loader", "Installed status", "Custom"]
                selected: appRoot.groupingMethod
                onChosen: function(value) { appRoot.groupingMethod = value }
            }
        }
        SettingsRow {
            symbol: "bolt.fill"; tileColor: "#FF9F0A"; title: appRoot.tr("Quick cards")
            GlassSwitch { checked: appRoot.quickCards; onToggled: appRoot.quickCards = checked }
        }
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "sparkles"; tileColor: "#FFD60A"; title: appRoot.tr("Card glow")
            valueText: settingsLayout.share(appRoot.cardGlow)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            ticks: [0.85]
            value: appRoot.cardGlow
            onMoved: function(value) { appRoot.cardGlow = value }
        }
        // Default for cards whose Liquid Glass is tinted (an instance
        // can set its own in Edit › Background).
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "paintpalette"; tileColor: "#BF5AF2"; title: appRoot.tr("Card glass tint")
            valueText: Math.round(appRoot.cardGlassTintOpacity * 100) + "%"
            lowLabel: appRoot.tr("Faint"); highLabel: appRoot.tr("Strong")
            from: 0.05; ticks: [0.6]
            value: appRoot.cardGlassTintOpacity
            onMoved: function(value) { appRoot.cardGlassTintOpacity = value }
        }
        // Section titles, captions and other text on the wallpaper.
        SettingsSlider {
            symbol: "circle.lefthalf.filled"; tileColor: "#3A3A3C"; title: appRoot.tr("Text shadow")
            valueText: settingsLayout.share(appRoot.textShadow)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            ticks: [0.85]
            value: appRoot.textShadow
            onMoved: function(value) { appRoot.textShadow = value }
        }
        SettingsRow {
            visible: !appRoot.ultra
            symbol: "sparkles"; tileColor: "#0A84FF"; title: appRoot.tr("Selection glow")
            GlassSwitch { checked: appRoot.selectionGlow; onToggled: appRoot.selectionGlow = checked }
        }
        // How far a selected card lifts on its spring.
        SettingsSlider {
            symbol: "arrow.down.to.line"; tileColor: "#30D158"; title: appRoot.tr("Selection lift")
            valueText: appRoot.selectionLift < 0.001 ? appRoot.tr("Off") : "+" + Math.round(appRoot.selectionLift * 100) + "%"
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            to: 0.08; stepSize: 0.005; ticks: [0.03]
            value: appRoot.selectionLift
            onMoved: function(value) { appRoot.selectionLift = value }
        }
        // Liquid Glass cards (quick download, glass backgrounds); frost,
        // blur and dimming also apply to Settings panes and the sidebar.
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "sparkles"; tileColor: "#64D2FF"; title: appRoot.tr("Card glass frost")
            valueText: Math.round(appRoot.cardGlassFrost * 100) + "%"
            lowLabel: appRoot.tr("Clear"); highLabel: appRoot.tr("Frosted")
            ticks: [0.75]
            value: appRoot.cardGlassFrost
            onMoved: function(value) { appRoot.cardGlassFrost = value }
        }
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "sparkles"; tileColor: "#64D2FF"; title: appRoot.tr("Card glass blur")
            valueText: appRoot.cardGlassBlur < 0.5 ? appRoot.tr("Off") : Math.round(appRoot.cardGlassBlur) + " px"
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            to: 48; stepSize: 1; ticks: [22]
            value: appRoot.cardGlassBlur
            onMoved: function(value) { appRoot.cardGlassBlur = value }
        }
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "circle.lefthalf.filled"; tileColor: "#5E5CE6"; title: appRoot.tr("Card glass dimming")
            valueText: settingsLayout.share(appRoot.cardGlassDimming)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            to: 0.7; ticks: [0.4]
            value: appRoot.cardGlassDimming
            onMoved: function(value) { appRoot.cardGlassDimming = value }
        }
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "list.bullet"; tileColor: "#8E8E93"; title: appRoot.tr("Card glass caption contrast")
            valueText: settingsLayout.share(appRoot.cardGlassCaption)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            to: 0.6; ticks: [0.3]
            value: appRoot.cardGlassCaption
            onMoved: function(value) { appRoot.cardGlassCaption = value }
        }
        // The dark shade under a card's name and version.
        SettingsSlider {
            symbol: "circle.lefthalf.filled"; tileColor: "#636366"; title: appRoot.tr("Caption shade")
            valueText: settingsLayout.share(appRoot.cardCaptionShade)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            to: 1.4; ticks: [1]
            value: appRoot.cardCaptionShade
            onMoved: function(value) { appRoot.cardCaptionShade = value }
        }
        SettingsRow {
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Vertical instance picker")
            GlassSwitch { checked: appRoot.pickerVertical; onToggled: appRoot.pickerVertical = checked }
        }
        // Behind the dock's instance fan.
        SettingsSlider {
            visible: !appRoot.ultra
            symbol: "circle.lefthalf.filled"; tileColor: "#64D2FF"; title: appRoot.tr("Instance picker blur")
            valueText: settingsLayout.share(appRoot.pickerBlurAmount)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            ticks: [0.8]
            value: appRoot.pickerBlurAmount
            onMoved: function(value) { appRoot.pickerBlurAmount = value }
        }
        SettingsSlider {
            symbol: "circle.lefthalf.filled"; tileColor: "#8E8E93"; title: appRoot.tr("Instance picker shadow")
            valueText: settingsLayout.share(appRoot.pickerShadowAmount)
            lowLabel: appRoot.tr("Off"); highLabel: appRoot.tr("Strong")
            ticks: [0.5]
            value: appRoot.pickerShadowAmount
            last: true
            onMoved: function(value) { appRoot.pickerShadowAmount = value }
        }
    }
}
