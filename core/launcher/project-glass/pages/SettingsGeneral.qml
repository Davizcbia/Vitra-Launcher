// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings: the header card, a waiting update, language and interface size.
Column {
    // Where the rail's first section starts.
    property alias header: settingsHeaderPane
    width: parent ? parent.width : 0; spacing: 10
    // Header card, as in iPadOS Settings > General.
    GlassPane {
        id: settingsHeaderPane
        width: parent.width; height: settingsHeader.implicitHeight + 48; radius: 28
        subtle: true; edgeGlow: false
        Column {
            id: settingsHeader
            x: 24; y: 24; width: parent.width - 48; spacing: 10
            Rectangle {
                width: 64; height: 64; radius: 15
                gradient: Gradient { GradientStop { position: 0; color: "#9C9CA3" } GradientStop { position: 1; color: "#636369" } }
                SymbolImage { anchors.centerIn: parent; width: 46; height: 46; symbol: "gearshape"; tint: "white" }
            }
            GlassText { text: appRoot.tr("Settings"); color: appRoot.ink; font.pixelSize: 26; font.bold: true }
            GlassText {
                width: parent.width; wrapMode: Text.Wrap
                text: appRoot.tr("Manage the launcher core, appearance, canvas layout, memory and the Liquid Glass material.")
                color: appRoot.muted; font.pixelSize: 15
            }
        }
    }
    Item { width: 1; height: 14 }
    // iPadOS "Software Update Available": first, with the badge.
    SettingsSection {
        visible: appRoot.updatesPending > 0
        SettingsRow {
            symbol: "arrow.down.circle"; tileColor: "#30D158"
            title: appRoot.tr("Update available · Vitra Launcher %1").replace("%1", prismBridge.availableUpdate || "")
            chevron: true; last: true
            onClicked: prismBridge.installAvailableUpdate()
            NotificationBadge { count: appRoot.updatesPending }
        }
    }
    Item { width: 1; height: 14; visible: appRoot.updatesPending > 0 }
    SettingsSection {
        SettingsRow {
            symbol: "cpu"; tileColor: "#0A84FF"; title: appRoot.tr("Launcher core"); value: appRoot.tr("Accounts, Java, logs")
            chevron: true
            onClicked: prismConnection.open()
        }
        // Replaces the core's first-run language page; affects the core's
        // own dialogs. The list arrives with the translations index, so
        // it is re-read whenever Settings opens.
        SettingsRow {
            id: languageRow
            symbol: "list.bullet"; tileColor: "#5E5CE6"; title: appRoot.tr("Core language"); last: true
            property var languages: []
            property int revision: 0
            function reload() { languages = prismBridge.languages() }
            Component.onCompleted: reload()
            Connections { target: appRoot; function onActivePageChanged() { if (appRoot.activePage === "Settings") languageRow.reload() } }
            GlassSelect {
                width: 210
                options: languageRow.languages.map(function(l) { return l.name })
                selected: {
                    languageRow.revision
                    var key = prismBridge.currentLanguage()
                    for (var i = 0; i < languageRow.languages.length; i++) if (languageRow.languages[i].key === key) return languageRow.languages[i].name
                    return key
                }
                onChosen: function(value) {
                    for (var i = 0; i < languageRow.languages.length; i++) if (languageRow.languages[i].name === value) prismBridge.setLanguage(languageRow.languages[i].key)
                    languageRow.revision++
                }
            }
        }
    }

    // Interface size: Qt's scale factor, applied at the next start.
    SettingsSection {
        id: interfaceScaleSection
        property real saved: prismBridge.interfaceScale()
        readonly property real session: prismBridge.sessionInterfaceScale()
        readonly property var values: [0.75, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]
        readonly property bool pending: Math.abs(saved - session) > 0.001
        function label(v) { return Math.round(v * 100) + "%" }
        SettingsRow {
            symbol: "magnifyingglass"; tileColor: "#0A84FF"; title: appRoot.tr("Interface size")
            last: !interfaceScaleSection.pending
            GlassSelect {
                width: 120
                options: interfaceScaleSection.values.map(interfaceScaleSection.label)
                selected: interfaceScaleSection.label(interfaceScaleSection.saved)
                onChosen: function(value) {
                    var v = interfaceScaleSection.values[options.indexOf(value)]
                    prismBridge.setInterfaceScale(v); interfaceScaleSection.saved = v
                }
            }
        }
        SettingsRow {
            visible: interfaceScaleSection.pending
            symbol: "arrow.uturn.backward"; tileColor: "#30D158"; title: appRoot.tr("Restart to apply the new size")
            chevron: true; last: true
            onClicked: {
                const problem = prismBridge.restartLauncher()
                if (problem.length) appRoot.notify(appRoot.tr("Interface size"), problem)
            }
        }
    }
    SettingsSection {
        // Off: the window opens straight to the interface, without the startup animation
        // (stored as startupAnimation, read by Frontend::openSplash at the next start).
        SettingsRow {
            visible: appRoot.customWindowChrome && !appRoot.ultra
            symbol: "sparkles"; tileColor: "#5E5CE6"; title: appRoot.tr("Use startup animation")
            GlassSwitch { checked: appRoot.startupAnimation; onToggled: appRoot.startupAnimation = checked }
        }
        SettingsRow {
            visible: appRoot.customWindowChrome
            symbol: "photo"; tileColor: "#FF9F0A"; title: appRoot.tr("Show the album"); value: appRoot.tr("Screenshots of all instances")
            GlassSwitch { checked: appRoot.albumShown; onToggled: appRoot.albumShown = checked }
        }
        SettingsRow {
            symbol: "questionmark.circle"; tileColor: "#8E8E93"; title: appRoot.tr("Show sidebar guide")
            chevron: true; last: true
            onClicked: appRoot.showSidebarGuide()
        }
    }
}
