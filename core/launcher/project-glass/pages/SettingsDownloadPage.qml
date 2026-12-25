// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Download page: how it looks, and translation.
Column {
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { text: appRoot.tr("Download page") }
    SettingsSection {
        SettingsRow {
            visible: appRoot.customWindowChrome
            symbol: "magnifyingglass"; tileColor: "#0A84FF"; title: appRoot.tr("Spotlight-style download search")
            GlassSwitch { checked: appRoot.spotlightSearch; onToggled: appRoot.spotlightSearch = checked }
        }
        SettingsRow {
            symbol: "list.bullet"; tileColor: "#30B0C7"; title: appRoot.tr("Download categories as a menu")
            GlassSwitch { checked: appRoot.downloadCategoryMenu; onToggled: appRoot.downloadCategoryMenu = checked }
        }
        SettingsRow {
            visible: !macWindowMetrics.nativeGlassDock
            symbol: "square.grid.2x2"; tileColor: "#30B0C7"; title: appRoot.tr("Download cards")
            GlassSwitch { checked: appRoot.downloadCards; onToggled: appRoot.downloadCards = checked }
        }
        // How the cards will look, at half their size.
        SettingsBlock {
            visible: appRoot.downloadCardOptions
            Item {
                width: parent.width; height: 161; clip: true // Room for the largest cards: the Card size slider below must not move while it is dragged.
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: appRoot.downloadCardGap / 2
                    Repeater {
                        model: [["#3D7A46", "#7FD08A"], ["#4A4E86", "#9AA4F2"], ["#8A5A33", "#F0B679"], ["#2F6F7C", "#7BD0DE"], ["#7A3B62", "#E493C3"], ["#5B5B60", "#B9B9C0"]]
                        Item {
                            id: sampleCard
                            required property var modelData
                            width: Math.round(176 * appRoot.downloadCardScale); height: Math.round(width * 9 / 16)
                            layer.enabled: true; layer.smooth: true
                            layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
                            layer.effect: ContinuousClip { radius: appRoot.downloadCardRadius / 2 }
                            Rectangle {
                                anchors.fill: parent
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: sampleCard.modelData[1] }
                                    GradientStop { position: 0.45; color: sampleCard.modelData[1] }
                                    GradientStop { position: 0.72; color: sampleCard.modelData[0] }
                                }
                            }
                            Column {
                                x: parent.width * 0.64; y: 10; spacing: 4
                                Rectangle { width: sampleCard.width * 0.26; height: 7; radius: 3.5; color: "#F5FFFFFF" }
                                Rectangle { visible: appRoot.downloadCardSummary; width: sampleCard.width * 0.3; height: 4; radius: 2; color: "#9EFFFFFF" }
                                Rectangle { visible: appRoot.downloadCardSummary; width: sampleCard.width * 0.22; height: 4; radius: 2; color: "#9EFFFFFF" }
                            }
                            Rectangle { x: parent.width - width - 9; y: parent.height - height - 9; width: 46; height: 14; radius: 7; color: "#4D000000" }
                        }
                    }
                }
            }
        }
        SettingsSlider {
            visible: appRoot.downloadCardOptions
            symbol: "square.grid.2x2"; tileColor: "#5E5CE6"; title: appRoot.tr("Card corners")
            valueText: appRoot.downloadCardRadius < 0.5 ? appRoot.tr("Square") : Math.round(appRoot.downloadCardRadius) + " pt"
            lowLabel: appRoot.tr("Square"); highLabel: appRoot.tr("Round")
            to: 32; stepSize: 1; ticks: [26]
            value: appRoot.downloadCardRadius
            onMoved: function(value) { appRoot.downloadCardRadius = value }
        }
        SettingsSlider {
            visible: appRoot.downloadCardOptions
            symbol: "square.grid.2x2"; tileColor: "#0A84FF"; title: appRoot.tr("Card size")
            valueText: Math.round(appRoot.downloadCardScale * 100) + "%"
            lowLabel: appRoot.tr("Small"); highLabel: appRoot.tr("Large")
            from: 0.85; to: 1.5; ticks: [1]
            value: appRoot.downloadCardScale
            onMoved: function(value) { appRoot.downloadCardScale = value }
        }
        SettingsSlider {
            visible: appRoot.downloadCardOptions
            symbol: "square.grid.2x2"; tileColor: "#FF9F0A"; title: appRoot.tr("Space between cards")
            valueText: Math.round(appRoot.downloadCardGap) + " pt"
            lowLabel: appRoot.tr("Tight"); highLabel: appRoot.tr("Loose")
            from: 4; to: 36; stepSize: 1; ticks: [16]
            value: appRoot.downloadCardGap
            onMoved: function(value) { appRoot.downloadCardGap = value }
        }
        SettingsRow {
            visible: appRoot.downloadCardOptions
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Rows per section")
            GlassSelect {
                width: 160
                options: ["Automatic", "1", "2", "3"]
                selected: appRoot.downloadShelfRows > 0 ? String(appRoot.downloadShelfRows) : "Automatic"
                onChosen: function(value) { appRoot.downloadShelfRows = Number(value) || 0 }
            }
        }
        SettingsRow {
            visible: appRoot.downloadCardOptions
            symbol: "list.bullet"; tileColor: "#8E8E93"; title: appRoot.tr("Summaries on cards")
            GlassSwitch { checked: appRoot.downloadCardSummary; onToggled: appRoot.downloadCardSummary = checked }
        }
        SettingsRow {
            last: true
            symbol: "list.bullet"; tileColor: "#30B0C7"; title: appRoot.tr("Download list density")
            GlassSelect {
                width: 160
                options: ["Comfortable", "Compact"]
                selected: appRoot.downloadListStyle
                onChosen: function(value) { appRoot.downloadListStyle = value }
            }
        }
    }
    Item { width: 1; height: 14 }
    SettingsCaption { text: appRoot.tr("Translation") }
    SettingsSection {
        SettingsRow {
            symbol: "list.bullet"; tileColor: "#0A84FF"; title: appRoot.tr("Translate descriptions automatically"); last: true
            GlassSwitch { checked: appRoot.autoTranslateDescriptions; onToggled: appRoot.autoTranslateDescriptions = checked }
        }
    }
    SettingsCaption {
        text: appRoot.tr("Project summaries and descriptions on the Download page are translated into the launcher language (Core language) with Google Translate. Translations are cached on this computer.")
    }
}
