// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Updates.
Column {
    property alias caption: settingsCaptionUpdates
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionUpdates; text: appRoot.tr("Updates") }
    SettingsSection {
        id: updateSection
        // Re-read the updater after each change.
        property int revision: 0
        // The updater starts shortly after the interface; re-read then.
        readonly property bool available: { revision; return prismBridge.updaterAvailable() }
        Connections { target: prismBridge; function onUpdateStateChanged() { updateSection.revision++ } }
        SettingsRow {
            symbol: "sparkles"; tileColor: "#BF5AF2"; title: appRoot.tr("Vitra Launcher")
            value: prismBridge.launcherVersion()
        }
        // The project's repository: source, releases and issues.
        SettingsRow {
            symbol: "link"; tileColor: "#1D1D1F"; title: "GitHub"
            value: "Davizcbia/Vitra-Launcher"
            chevron: true
            last: !updateSection.available
            onClicked: Qt.openUrlExternally("https://github.com/Davizcbia/Vitra-Launcher")
        }
        SettingsRow {
            visible: updateSection.available
            symbol: "arrow.down.to.line"; tileColor: "#0A84FF"; title: appRoot.tr("Check for updates automatically")
            GlassSwitch {
                checked: { updateSection.revision; return prismBridge.autoUpdateChecks() }
                onToggled: { prismBridge.setAutoUpdateChecks(checked); updateSection.revision++ }
            }
        }
        SettingsRow {
            visible: updateSection.available
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Check")
            GlassSelect {
                readonly property var hours: [0, 1, 6, 24, 168]
                width: 210; options: ["On launch", "Every hour", "Every 6 hours", "Every day", "Every week"]
                enabled: { updateSection.revision; return prismBridge.autoUpdateChecks() }
                selected: { updateSection.revision; var i = hours.indexOf(prismBridge.updateCheckHours()); return options[i < 0 ? 3 : i] }
                onChosen: function(value) { prismBridge.setUpdateCheckHours(hours[options.indexOf(value)]); updateSection.revision++ }
            }
        }
        // Off: an automatic check that finds an update opens no
        // dialog; the Settings badge shows it.
        SettingsRow {
            visible: updateSection.available
            symbol: "questionmark.circle"; tileColor: "#FF9F0A"; title: appRoot.tr("Show update alerts")
            GlassSwitch {
                checked: { updateSection.revision; return prismBridge.updateAlerts() }
                onToggled: { prismBridge.setUpdateAlerts(checked); updateSection.revision++ }
            }
        }
        SettingsRow {
            visible: updateSection.available
            symbol: "arrow.down.circle"; tileColor: "#30D158"; title: appRoot.tr("Check for Updates Now")
            value: prismBridge.checkingUpdates ? appRoot.tr("Checking for updates…") : ""
            chevron: !prismBridge.checkingUpdates; last: true
            onClicked: prismBridge.checkForUpdates()
        }
    }
    SettingsCaption {
        visible: !updateSection.available
        text: appRoot.tr("This build has no updater. Install a release build to receive updates.")
    }
    SettingsSection {
        SettingsRow {
            symbol: "doc.on.clipboard"; tileColor: "#8E8E93"; title: appRoot.tr("Export diagnostic report…")
            value: diagnostics.busy ? appRoot.tr("Preparing…") : ""
            chevron: true; last: true; enabled: !diagnostics.busy
            onClicked: { reportDialog.selectedFile = diagnostics.suggestedName(); reportDialog.open() }
        }
    }
    SettingsCaption {
        text: appRoot.tr("For finding a fault: the launcher's logs and settings, this computer's graphics and memory, and which card pictures can be read. Names, addresses and keys are left out, and so are accounts, worlds and pictures. It is only saved on this computer; nothing is sent.")
    }
}
