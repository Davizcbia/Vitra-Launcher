// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// Settings › Launch: the game window, options.txt, and checks before launching.
Column {
    property alias caption: settingsCaptionLaunch
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionLaunch; text: appRoot.tr("Launch") }
    SettingsSection {
        SettingsRow {
            symbol: "play.fill"; tileColor: "#30D158"; title: appRoot.tr("After the game starts")
            GlassSelect {
                width: 210; options: ["Stay open", "Minimize", "Minimize until it exits"]
                selected: appRoot.afterLaunch
                onChosen: function(value) { appRoot.afterLaunch = value }
            }
        }
        SettingsRow {
            visible: appRoot.customWindowChrome
            symbol: "cpu"; tileColor: "#FF9F0A"; title: appRoot.tr("Game process priority")
            GlassSelect {
                width: 210; options: ["Below normal", "Normal", "Above normal", "High"]
                selected: options[appRoot.processPriority]
                onChosen: function(value) { appRoot.processPriority = options.indexOf(value) }
            }
        }
        SettingsRow {
            symbol: "square.grid.2x2"; tileColor: "#5E5CE6"; title: appRoot.tr("Game window size")
            GlassSelect {
                width: 210; options: ["Default", "Maximized", "Custom"]
                selected: appRoot.customWindowSize ? "Custom" : appRoot.windowSizeMode
                onChosen: function(value) { appRoot.setWindowSizeMode(value) }
            }
        }
        SettingsBlock {
            visible: appRoot.customWindowSize || appRoot.windowSizeMode === "Custom"
            RowLayout {
                width: parent.width; spacing: 10
                GlassText { text: appRoot.tr("Width"); color: appRoot.ink; font.pixelSize: 13; Layout.fillWidth: true }
                CoreSettingField { key: "MinecraftWinWidth"; fallback: "854"; Layout.preferredWidth: 80; horizontalAlignment: Text.AlignRight; validator: IntValidator { bottom: 1; top: 16384 } }
                GlassText { text: "×"; color: appRoot.muted; font.pixelSize: 13 }
                CoreSettingField { key: "MinecraftWinHeight"; fallback: "480"; Layout.preferredWidth: 80; horizontalAlignment: Text.AlignRight; validator: IntValidator { bottom: 1; top: 16384 } }
                GlassText { text: appRoot.tr("Height"); color: appRoot.ink; font.pixelSize: 13 }
            }
        }
        SettingsRow {
            symbol: "doc.on.doc"; tileColor: "#64D2FF"; title: appRoot.tr("Version text")
            CoreSettingField { key: "CustomVersionType"; width: 210; placeholderText: appRoot.tr("Release") }
        }
        SettingsRow {
            symbol: "bolt.fill"; tileColor: "#FF453A"; title: appRoot.tr("Use discrete graphics")
            GlassSwitch { checked: !!appRoot.core("UseDiscreteGpu"); onToggled: appRoot.setCore("UseDiscreteGpu", checked) }
        }
        SettingsRow {
            visible: appRoot.customWindowChrome && !!appRoot.core("UseDiscreteGpu") !== prismBridge.startedOnDiscreteGraphics()
            symbol: "arrow.uturn.backward"; tileColor: "#30D158"; title: appRoot.tr("Restart to apply"); chevron: true
            onClicked: {
                const problem = prismBridge.restartLauncher()
                if (problem.length) appRoot.notify(appRoot.tr("Use discrete graphics"), problem)
            }
        }
        SettingsRow {
            symbol: "doc.on.doc"; tileColor: "#30B0C7"; title: appRoot.tr("Default options.txt")
            last: !defaultOptionsRow.visible
            GlassSwitch { checked: !!appRoot.core("DefaultOptionsEnabled"); onToggled: appRoot.setCore("DefaultOptionsEnabled", checked) }
        }
        SettingsRow {
            id: defaultOptionsRow
            readonly property string path: String(appRoot.core("DefaultOptionsFile") || "")
            // Re-read when Settings opens: the file can change outside the launcher.
            readonly property bool pageOpen: appRoot.activePage === "Settings"
            readonly property var file: (pageOpen, prismBridge.inspectOptionsFile(path))
            visible: !!appRoot.core("DefaultOptionsEnabled")
            symbol: "doc.on.clipboard"; tileColor: "#8E8E93"; title: appRoot.tr("Options file"); last: true
            value: path.length ? file.name : appRoot.tr("Not selected")
            GroupButton { text: appRoot.tr("Choose…"); implicitHeight: 26; cornerRadius: 8; plate: true; onClicked: defaultOptionsDialog.open() }
        }
    }
    SettingsCaption { text: appRoot.tr("Version text replaces “Release” at the bottom of the title screen. Process priority applies once the game window is starting.") }
    SettingsCaption {
        visible: appRoot.customWindowChrome
        text: appRoot.tr("“Use discrete graphics” is for computers with two graphics cards: the launcher and the game then run on the faster one. This saves memory, but uses more battery on a laptop. Other programs that use the same Java are affected too.")
    }
    SettingsCaption {
        text: appRoot.tr("After you turn this on or choose another file, each instance’s options.txt is replaced with a copy of it once, on its next launch. Changes made in game after that are kept. Turn off “Use default options.txt” in an instance’s settings to skip it.")
    }
    SettingsCaption {
        visible: defaultOptionsRow.visible && defaultOptionsRow.path.length > 0
        text: !defaultOptionsRow.file.exists ? appRoot.tr("This file can’t be found, so nothing will be copied.")
              : !defaultOptionsRow.file.version ? appRoot.tr("This file has no version line. The game will discard it and use its own defaults.")
              : appRoot.tr("%1 · data version %2").replace("%1", defaultOptionsRow.path).replace("%2", defaultOptionsRow.file.version)
    }
    Item { width: 1; height: 14; visible: appRoot.customWindowChrome }
    SettingsSection {
        visible: appRoot.customWindowChrome
        SettingsRow {
            symbol: "menubar.rectangle"; tileColor: "#0A84FF"; title: appRoot.tr("Play from the taskbar"); last: true
            GlassSwitch { checked: appRoot.taskbarMenu; onToggled: appRoot.taskbarMenu = checked }
        }
    }
    SettingsCaption { visible: appRoot.customWindowChrome; text: appRoot.tr("Right-click the launcher on the taskbar to start what you pinned to the Launch page or played last. Anyone who uses this computer can see that list.") }
    Item { width: 1; height: 14 }
    SettingsCaption { text: appRoot.tr("Play Time") }
    SettingsSection {
        SettingsRow {
            symbol: "chart.bar"; tileColor: "#5E5CE6"; title: appRoot.tr("Statistics"); chevron: true
            onClicked: playTimeSheet.open()
        }
        SettingsRow {
            symbol: "arrow.clockwise"; tileColor: "#30D158"; title: appRoot.tr("Record play time")
            GlassSwitch { checked: appRoot.recordPlayTime; onToggled: appRoot.setCore("RecordGameTime", checked) }
        }
        SettingsRow {
            symbol: "xmark"; tileColor: "#FF453A"; title: appRoot.tr("Play history"); last: true
            GroupButton { text: appRoot.tr("Clear…"); implicitHeight: 26; cornerRadius: 8; plate: true; onClicked: clearPlayTimeSheet.open() }
        }
    }
    SettingsCaption { text: appRoot.tr("Kept on this computer only, never sent anywhere. Switched off, nothing more is recorded; what there is stays until you clear it.") }
    Item { width: 1; height: 14 }
    SettingsCaption { text: appRoot.tr("Before launching") }
    SettingsSection {
        SettingsRow {
            symbol: "checkmark"; tileColor: "#30D158"; title: appRoot.tr("Check mods before launching")
            GlassSwitch { checked: appRoot.checkModsBeforeLaunch; onToggled: appRoot.checkModsBeforeLaunch = checked }
        }
        SettingsRow {
            symbol: "folder"; tileColor: "#0A84FF"; title: appRoot.tr("Back up worlds before launching")
            last: !appRoot.backupWorldsBeforeLaunch
            GlassSwitch { checked: appRoot.backupWorldsBeforeLaunch; onToggled: appRoot.backupWorldsBeforeLaunch = checked }
        }
        SettingsRow {
            visible: appRoot.backupWorldsBeforeLaunch
            symbol: "doc.on.doc"; tileColor: "#8E8E93"; title: appRoot.tr("Backups kept per world"); last: true
            GlassSelect {
                width: 120
                options: ["3", "5", "10", "20"]
                selected: String(appRoot.worldBackupsKept)
                onChosen: function(value) { appRoot.worldBackupsKept = Number(value) }
            }
        }
    }
    SettingsCaption {
        text: appRoot.tr("The check looks for mods made for another loader, mods installed twice, required mods that are missing and a Java that does not fit, and offers to fix them. Only worlds changed since their last backup are saved; the instance editor's Worlds › Backups restores them.")
    }
}
