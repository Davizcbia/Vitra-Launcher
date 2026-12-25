// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Java: the runtime, its arguments and the launch commands.
Column {
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { text: appRoot.tr("Java") }
    SettingsSection {
        SettingsRow {
            id: javaRow
            symbol: "cpu"; tileColor: "#FF9F0A"; title: appRoot.tr("Java runtime")
            readonly property var javaOptions: ["Automatic"].concat(appRoot.javaList.map(function(j) { return "Java " + j.version + " · " + j.path }))
            readonly property string currentPath: String(appRoot.core("JavaPath") || "")
            // The search starts a process per Java found: once, when Settings is first
            // looked at, not when the page is built in the background after a start.
            property bool searched: false
            function search() {
                if (searched || !visible) return
                searched = true
                if (!appRoot.javaList.length && !appRoot.javaScanning) prismBridge.refreshJavaInstalls()
            }
            onVisibleChanged: search()
            Component.onCompleted: search()
            GlassSelect {
                width: 260; options: javaRow.javaOptions
                selected: {
                    if (appRoot.core("AutomaticJavaSwitch")) return "Automatic"
                    for (var i = 0; i < appRoot.javaList.length; i++)
                        if (appRoot.javaList[i].path === javaRow.currentPath) return javaRow.javaOptions[i + 1]
                    return javaRow.currentPath.length ? appRoot.tr("Java · ") + javaRow.currentPath : "Automatic"
                }
                onChosen: function(value) {
                    var index = javaRow.javaOptions.indexOf(value)
                    if (index <= 0) { appRoot.setCore("AutomaticJavaSwitch", true); return }
                    appRoot.setCore("JavaPath", appRoot.javaList[index - 1].path)
                    appRoot.setCore("AutomaticJavaSwitch", false)
                }
            }
            // Rescan for installed runtimes.
            CircleGlyphButton {
                // Same height as the pop-up button beside it, centred in
                // the row (a Row only top-aligns its children).
                implicitWidth: 34; implicitHeight: 34
                anchors.verticalCenter: parent.verticalCenter
                glyph: "↻"; enabled: !appRoot.javaScanning
                onClicked: prismBridge.refreshJavaInstalls()
            }
        }
        SettingsRow {
            symbol: "arrow.down.circle"; tileColor: "#0A84FF"; title: appRoot.tr("Download Java automatically")
            GlassSwitch { checked: !!appRoot.core("AutomaticJavaDownload"); onToggled: appRoot.setCore("AutomaticJavaDownload", checked) }
        }
        SettingsRow {
            symbol: "memorychip"; tileColor: "#30D158"; title: appRoot.tr("Garbage collector")
            GlassSelect {
                width: 210; options: ["Default", "G1GC (tuned)", "ZGC", "Shenandoah"]
                selected: appRoot.gcPresetOf(appRoot.core("JvmArgs"))
                onChosen: function(value) { appRoot.applyGcPreset(value) }
            }
        }
        SettingsRow { symbol: "list.bullet"; tileColor: "#8E8E93"; title: appRoot.tr("JVM arguments") }
        SettingsBlock {
            SettingsTextArea {
                width: parent.width; height: Math.max(64, implicitHeight)
                source: String(appRoot.core("JvmArgs") || "")
                placeholderText: "-XX:+UseG1GC …"
                onCommitted: function(value) { appRoot.setCore("JvmArgs", value.trim()) }
            }
        }
        SettingsRow { symbol: "play.fill"; tileColor: "#8E8E93"; title: appRoot.tr("Pre-launch command") }
        SettingsBlock {
            CoreSettingField { key: "PreLaunchCommand"; width: parent.width; placeholderText: appRoot.tr("Runs before the game starts") }
        }
        SettingsRow { symbol: "link"; tileColor: "#8E8E93"; title: appRoot.tr("Wrapper command") }
        SettingsBlock {
            CoreSettingField { key: "WrapperCommand"; width: parent.width; placeholderText: appRoot.tr("Launches the game through this command") }
        }
        SettingsRow { symbol: "xmark"; tileColor: "#8E8E93"; title: appRoot.tr("Post-exit command") }
        SettingsBlock {
            last: true
            CoreSettingField { key: "PostExitCommand"; width: parent.width; placeholderText: appRoot.tr("Runs after the game exits") }
        }
    }
}
