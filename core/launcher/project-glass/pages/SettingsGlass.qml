// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// Settings › Liquid Glass, after macOS 27 (System Settings > Appearance > Liquid Glass):
// one slider for every Liquid Glass surface, clear to tinted, three notches with the
// default in the middle, under a live preview; and performance mode.
Column {
    width: parent ? parent.width : 0; spacing: 10
    SettingsSection {
        visible: Qt.platform.os === "windows" && appRoot.liquidGlass
        SettingsRow {
            symbol: "sparkles"; tileColor: "#0A84FF"; title: appRoot.tr("Liquid Glass")
            value: glassTuning.glassLevel <= 0.02 ? appRoot.tr("Clear")
                 : glassTuning.glassLevel >= 0.98 ? appRoot.tr("Tinted")
                 : Math.abs(glassTuning.glassLevel - 0.5) <= 0.02 ? appRoot.tr("Default")
                 : Math.round(glassTuning.glassLevel * 100) + "%"
        }
        SettingsBlock {
            last: true
            SettingsGlassPreview { }
            // The slider, between macOS's two marks: clear (outlined) and tinted (filled).
            RowLayout {
                width: parent.width; spacing: 10
                Item {
                    implicitWidth: 15; implicitHeight: 13
                    Repeater {
                        model: 2
                        delegate: Rectangle {
                            required property int index
                            x: index * 4; y: (1 - index) * 4; width: 11; height: 9; radius: 2.5
                            color: "transparent"; border.width: 1.2; border.color: appRoot.muted
                        }
                    }
                }
                GlassSlider {
                    Layout.fillWidth: true; from: 0; to: 1; stepSize: 0.01
                    tickValues: [0, 0.5, 1]
                    value: glassTuning.glassLevel
                    onMoved: glassTuning.glassLevel = snapToTick(value)
                }
                Item {
                    implicitWidth: 15; implicitHeight: 13
                    Repeater {
                        model: 2
                        delegate: Rectangle {
                            required property int index
                            x: index * 4; y: (1 - index) * 4; width: 11; height: 9; radius: 2.5
                            color: appRoot.muted; border.width: 1; border.color: appRoot.darkMode ? "#1C1C1E" : "#FFFFFF"
                        }
                    }
                }
            }
        }
    }
    SettingsSection {
        visible: Qt.platform.os === "windows"
        SettingsRow {
            symbol: "bolt.fill"; tileColor: "#34C759"; title: appRoot.tr("Performance mode")
            visible: !appRoot.ultra // It makes glass cheaper, and there is none.
            GlassSwitch { checked: appRoot.performanceMode; onToggled: appRoot.performanceMode = checked }
        }
        // Otherwise with the fine tuning of the glass, which is hidden then.
        SettingsRow {
            visible: appRoot.ultra
            symbol: "sparkles"; tileColor: "#5E5CE6"; title: appRoot.tr("Reduce motion")
            GlassSwitch { checked: glassTuning.reducedMotion; onToggled: glassTuning.reducedMotion = checked }
        }
        SettingsRow {
            symbol: "bolt.fill"; tileColor: "#FF9F0A"; title: appRoot.tr("Ultra Performance")
            GlassSwitch { checked: appRoot.ultraPerformance; onToggled: appRoot.ultraPerformance = checked }
        }
        SettingsBlock {
            last: !restartRow.visible
            GlassText {
                width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; color: appRoot.muted; font.pixelSize: 13
                text: appRoot.ultra ? appRoot.tr("Settings for glass, glow and HDR are hidden while this is on, and keep their values.")
                                    : appRoot.tr("Uses the least memory: no Liquid Glass, glow, HDR or start-up animation, and only the open page is kept.")
            }
        }
        SettingsRow {
            id: restartRow
            visible: appRoot.ultraPerformance !== appRoot.ultra
            symbol: "arrow.uturn.backward"; tileColor: "#30D158"; title: appRoot.tr("Restart to apply"); chevron: true; last: true
            onClicked: {
                const problem = prismBridge.restartLauncher()
                if (problem.length) appRoot.notify(appRoot.tr("Ultra Performance"), problem)
            }
        }
    }
}
