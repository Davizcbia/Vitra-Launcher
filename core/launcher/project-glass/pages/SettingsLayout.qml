// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Home cards: grouping and how the cards look. The fine tuning is in
// SettingsCardTuning.qml, under a switch of its own.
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
        SettingsRow {
            visible: !appRoot.ultra
            symbol: "sparkles"; tileColor: "#0A84FF"; title: appRoot.tr("Selection glow")
            GlassSwitch { checked: appRoot.selectionGlow; onToggled: appRoot.selectionGlow = checked }
        }
        SettingsRow {
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Vertical instance picker")
            GlassSwitch { checked: appRoot.pickerVertical; onToggled: appRoot.pickerVertical = checked }
        }
        SettingsRow {
            symbol: "gearshape"; tileColor: "#8E8E93"; title: appRoot.tr("Advanced settings")
            GlassSwitch { checked: appRoot.cardTuningVisible; onToggled: appRoot.cardTuningVisible = checked }
        }
        // The fine tuning unfolds from under its switch. Made while it is open, and for the
        // Settings search, which finds what is folded away as well and unfolds it.
        Item {
            id: cardTuning
            property bool atOnce: false
            property real reveal: appRoot.cardTuningVisible ? 1 : 0
            Behavior on reveal { enabled: !glassTuning.reducedMotion && !cardTuning.atOnce; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            function unfold() { atOnce = true; appRoot.cardTuningVisible = true; atOnce = false }
            width: parent.width; height: Math.round(reveal * cardTuningLoader.height)
            clip: reveal < 1; enabled: reveal > 0; opacity: reveal
            Loader {
                id: cardTuningLoader
                width: parent.width
                active: appRoot.cardTuningVisible || cardTuning.reveal > 0 || appRoot.settingsSearchOpen
                asynchronous: !appRoot.cardTuningVisible
                sourceComponent: SettingsCardTuning { }
            }
        }
    }
}
