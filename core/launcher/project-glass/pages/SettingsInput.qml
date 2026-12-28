// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Touch and controllers: the controller's switches, and what its buttons and a finger do.
Column {
    id: inputSection
    property alias caption: settingsCaptionInput
    property bool explained: false
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14; visible: appRoot.customWindowChrome }
    SettingsCaption { id: settingsCaptionInput; visible: appRoot.customWindowChrome; text: appRoot.tr("Touch and controllers") }
    SettingsSection {
        visible: appRoot.customWindowChrome
        SettingsRow {
            symbol: "gamecontroller"; tileColor: "#30D158"; title: appRoot.tr("Use a game controller")
            value: !appRoot.gamepadEnabled ? "" : pad.names.length ? pad.names.join(", ") : pad.unknown.length ? appRoot.tr("%1 is not known as a controller").replace("%1", pad.unknown[0]) : appRoot.tr("None connected")
            GlassSwitch { checked: appRoot.gamepadEnabled; onToggled: appRoot.gamepadEnabled = checked }
        }
        SettingsRow {
            visible: appRoot.gamepadEnabled
            symbol: "arrow.uturn.backward"; tileColor: "#5E5CE6"; title: appRoot.tr("Swap confirm and back")
            GlassSwitch { checked: appRoot.gamepadSwapped; onToggled: appRoot.gamepadSwapped = checked }
        }
        SettingsRow {
            visible: appRoot.gamepadEnabled
            symbol: "questionmark.circle"; tileColor: "#8E8E93"; title: appRoot.tr("Show what the buttons do")
            GlassSwitch { checked: appRoot.gamepadHints; onToggled: appRoot.gamepadHints = checked }
        }
        SettingsRow {
            visible: appRoot.gamepadEnabled
            symbol: "puzzlepiece"; tileColor: "#FF9F0A"; title: appRoot.tr("Look for a controller mod before the game starts")
            GlassSwitch { checked: appRoot.checkControllerMod; onToggled: appRoot.checkControllerMod = checked }
        }
        SettingsRow {
            symbol: "hand.tap"; tileColor: "#0A84FF"; title: appRoot.tr("Buttons and gestures"); last: true
            GroupButton { text: inputSection.explained ? appRoot.tr("Hide") : appRoot.tr("Show"); implicitHeight: 26; cornerRadius: 8; plate: true; onClicked: inputSection.explained = !inputSection.explained }
        }
        Loader {
            width: parent.width
            active: inputSection.explained; visible: active
            sourceComponent: SettingsBlock {
                last: true
                Flow {
                    width: parent.width; spacing: 28
                    Column {
                        width: Math.max(240, (parent.width - 28) / 2); spacing: 9
                        GlassText { text: appRoot.tr("Controller"); color: appRoot.ink; font.pixelSize: 13; font.bold: true }
                        Repeater {
                            model: [["accept", "Confirm; on a card, launch"], ["back", "Back"], ["secondary", "What else the item can do"], ["search", "Search"], ["menu", "Menu of the item"],
                                    ["view", "Sidebar"], ["shoulders", "Other page"], ["triggers", "Other section or tab; zoom the canvas"], ["leftstick", "Press: to the launch bar and back"], ["rightstick", "Scroll; move the canvas"]]
                            Row {
                                required property var modelData
                                width: parent.width; spacing: 12
                                Item { width: 58; height: 20; PadGlyph { button: modelData[0]; anchors.right: parent.right } }
                                GlassText { width: parent.width - 70; text: appRoot.tr(modelData[1]); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap; anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                    }
                    Column {
                        width: Math.max(240, (parent.width - 28) / 2); spacing: 9
                        GlassText { text: appRoot.tr("Touch"); color: appRoot.ink; font.pixelSize: 13; font.bold: true }
                        Repeater {
                            model: ["Hold a card or an instance: its menu. Keep the finger down and slide to choose.", "Hold a download: select it. Slide on to select more.", "Swipe in from the left edge: back, or the sidebar.",
                                    "Pull a window down to close it.", "Pull a list down to load it again.", "Two fingers: move and zoom the canvas.", "Tap the top edge: to the beginning of the page.", "Tap the window buttons once to enlarge them."]
                            GlassText { required property string modelData; width: parent.width; text: appRoot.tr(modelData); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
                        }
                    }
                }
            }
        }
    }
    SettingsCaption {
        visible: appRoot.customWindowChrome && appRoot.gamepadEnabled && pad.names.length > 0
        text: appRoot.tr("If one press counts twice, Steam is turning the controller into a mouse as well: switch that off in Steam’s desktop layout.")
    }
}
