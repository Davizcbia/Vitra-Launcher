// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Downloads: sources, their speed, and limits.
Column {
    property alias caption: settingsCaptionDownloads
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionDownloads; text: appRoot.tr("Downloads") }
    SettingsSection {
        id: downloadSection
        // Last speed test (bytes/s per source, 0 = unreachable).
        property var speeds: prismBridge.downloadSourceSpeeds()
        property bool testing: prismBridge.testingDownloadSources()
        readonly property bool tested: speeds !== undefined && speeds.gameOfficial !== undefined
        Connections {
            target: prismBridge
            function onDownloadSourcesTesting() { downloadSection.testing = true }
            function onDownloadSourcesTested(speeds) { downloadSection.speeds = speeds; downloadSection.testing = false }
        }
        function speedText(bytesPerSecond) {
            if (!(bytesPerSecond > 0)) return appRoot.tr("Unreachable")
            var mb = bytesPerSecond / 1048576
            return mb >= 1 ? mb.toFixed(1) + " MB/s" : Math.max(1, Math.round(bytesPerSecond / 1024)) + " KB/s"
        }
        function pair(official, mirror) {
            return appRoot.tr("Official %1 · mirror %2").replace("%1", speedText(official)).replace("%2", speedText(mirror))
        }
        SettingsRow {
            id: downloadSourceRow; symbol: "arrow.down.circle"; tileColor: "#30D158"; title: appRoot.tr("Download source")
            // Shown order → DownloadMirror value (net/DownloadMirror.h).
            readonly property var values: [3, 0, 1, 2]
            GlassSelect {
                width: 260
                options: ["Automatic (fastest)", "Official servers", "Mirror first", "Official first, mirror as backup"]
                selected: options[Math.max(0, downloadSourceRow.values.indexOf(Number(appRoot.core("DownloadMirror")) || 0))]
                onChosen: function(value) {
                    var mode = downloadSourceRow.values[options.indexOf(value)]
                    appRoot.setCore("DownloadMirror", mode)
                    if (mode === 3 && !downloadSection.tested) prismBridge.testDownloadSources()
                }
            }
        }
        SettingsRow {
            symbol: "bolt.fill"; tileColor: "#FF9F0A"; title: appRoot.tr("Speed test")
            value: downloadSection.testing ? appRoot.tr("Testing…") : ""
            GroupButton {
                text: appRoot.tr("Start test"); implicitHeight: 26; cornerRadius: 8; plate: true
                enabled: !downloadSection.testing
                onClicked: prismBridge.testDownloadSources()
            }
        }
        SettingsRow {
            visible: downloadSection.tested
            symbol: "square.grid.2x2"; tileColor: "#8E8E93"; title: appRoot.tr("Game files")
            value: downloadSection.tested ? downloadSection.pair(downloadSection.speeds.gameOfficial, downloadSection.speeds.gameMirror) : ""
        }
        SettingsRow {
            visible: downloadSection.tested
            symbol: "square.grid.2x2"; tileColor: "#8E8E93"; title: appRoot.tr("Mod files")
            value: downloadSection.tested ? downloadSection.pair(downloadSection.speeds.modOfficial, downloadSection.speeds.modMirror) : ""
        }
        SettingsRow {
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Simultaneous downloads")
            GlassSelect {
                width: 120
                options: ["2", "4", "6", "8", "12", "16", "24", "32"]
                selected: String(Number(appRoot.core("NumberOfConcurrentDownloads")) || 6)
                onChosen: function(value) { appRoot.setCore("NumberOfConcurrentDownloads", Number(value)) }
            }
        }
        SettingsRow {
            symbol: "puzzlepiece"; tileColor: "#30D158"; title: appRoot.tr("Choose compatible versions")
            GlassSwitch { checked: appRoot.fitDownloads; onToggled: appRoot.fitDownloads = checked }
        }
        SettingsRow {
            symbol: "arrow.down.circle"; tileColor: "#FF9F0A"; title: appRoot.tr("Download required mods")
            GlassSwitch { checked: appRoot.addRequiredMods; onToggled: appRoot.addRequiredMods = checked }
        }
        SettingsRow {
            id: speedLimitRow; symbol: "arrow.down.to.line"; tileColor: "#0A84FF"; title: appRoot.tr("Download speed limit")
            last: true
            // KiB/s; 0 = unlimited (net/DownloadThrottle.h).
            readonly property var limits: [0, 1024, 2048, 5120, 10240, 20480, 51200]
            GlassSelect {
                width: 160
                options: ["Unlimited", "1 MB/s", "2 MB/s", "5 MB/s", "10 MB/s", "20 MB/s", "50 MB/s"]
                selected: {
                    var index = speedLimitRow.limits.indexOf(Number(appRoot.core("DownloadSpeedLimit")) || 0)
                    return index >= 0 ? options[index] : Math.round(Number(appRoot.core("DownloadSpeedLimit")) / 1024) + " MB/s"
                }
                onChosen: function(value) { appRoot.setCore("DownloadSpeedLimit", speedLimitRow.limits[options.indexOf(value)]) }
            }
        }
    }
    SettingsCaption {
        text: appRoot.tr("Compatible versions: mods are compared with each other and with the ones in the instance before they are installed. Where the newest version does not fit, an earlier one is used.")
    }
    SettingsCaption {
        text: appRoot.tr("Game and mod loader files are mirrored by BMCLAPI, mod files from Modrinth and CurseForge by MCIM. Automatic tests both and uses the faster one; whenever a source fails, the other is tried. Changes to simultaneous downloads and the speed limit apply to downloads that start afterwards.")
    }
}
