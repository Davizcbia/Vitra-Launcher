// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// ---- Launch check: what would stop the game, found before it starts (ModScan.h) ----
GlassSheet {
    id: launchCheckSheet
    property string key: ""
    property var issues: []
    property bool checking: false
    property bool started: false
    width: Math.min(620, appRoot.width - 48)
    onClosed: if (!started) prismBridge.cancelLaunch()
    function show(forKey, found) {
        key = forKey; issues = found; started = false; checking = false; appRoot.missingModStatus = ""
        appRoot.bringWindowForward(); open()
    }
    Connections {
        target: prismBridge
        function onLaunchCheckUpdated(key, issues) { if (key === launchCheckSheet.key) { launchCheckSheet.issues = issues; launchCheckSheet.checking = false } }
        function onLaunchFixApplied(key, message) { if (key === launchCheckSheet.key && launchCheckSheet.visible) launchCheckSheet.recheck() }
    }
    function recheck() { checking = true; prismBridge.recheckLaunch(key) }
    function start(remember) { started = true; close(); appRoot.afterLaunchStarted(key); prismBridge.continueLaunch(key, remember) }
    function fix(issue) {
        if (issue.kind === "missing") { appRoot.installMissingMods(key, [issue.modId]); return }
        if (issue.kind === "java") { prismBridge.useCompatibleJava(key, issue.required); return }
        if (issue.kind === "loader") prismBridge.disableModFiles(key, [issue.file])
        else if (issue.kind === "duplicate") prismBridge.keepNewestModFiles(key, issue.files)
        recheck()
    }
    function title(issue) {
        if (issue.kind === "java") return appRoot.tr("This game needs Java %1").replace("%1", issue.required)
        if (issue.kind === "loader") return appRoot.tr("%1 is a %2 mod").replace("%1", issue.name).replace("%2", issue.modLoader)
        if (issue.kind === "duplicate") return appRoot.tr("%1 is installed %2 times").replace("%1", issue.name || issue.modId).replace("%2", (issue.files || []).length)
        return appRoot.tr("%1 is missing").replace("%1", issue.modId)
    }
    function detail(issue) {
        if (issue.kind === "java") return appRoot.tr("Java %1 is set for this instance.").replace("%1", issue.current)
        if (issue.kind === "loader") return issue.file
        if (issue.kind === "duplicate") return (issue.files || []).join(", ")
        return appRoot.tr("Needed by %1").replace("%1", (issue.requiredBy || []).join(", "))
    }
    function fixLabel(issue) {
        return issue.kind === "java" ? appRoot.tr("Use Java %1").replace("%1", issue.required)
             : issue.kind === "loader" ? appRoot.tr("Disable")
             : issue.kind === "duplicate" ? appRoot.tr("Keep Newest") : appRoot.tr("Install")
    }
    contentItem: ColumnLayout {
        spacing: 14
        RowLayout {
            Layout.fillWidth: true; spacing: 14
            Rectangle {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 10
                color: launchCheckSheet.issues.length ? "#FF9F0A" : "#34C759"
                SymbolImage { anchors.centerIn: parent; width: 22; height: 22; symbol: launchCheckSheet.issues.length ? "exclamationmark.triangle.fill" : "checkmark"; tint: "white" }
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 3
                GlassText {
                    Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.ink; font.pixelSize: 20; font.bold: true
                    text: launchCheckSheet.issues.length ? appRoot.tr("Check before starting") : appRoot.tr("Ready to start")
                }
                GlassText {
                    Layout.fillWidth: true; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 13
                    text: { var r = appRoot.instanceRecord(launchCheckSheet.key); return r ? r.label + " · " + r.version : "" }
                }
            }
        }
        GlassText {
            Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
            text: launchCheckSheet.issues.length ? appRoot.tr("These would probably stop the game while it loads.") : appRoot.tr("Nothing found that would stop the game.")
        }
        Rectangle {
            visible: launchCheckSheet.issues.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(checkRows.implicitHeight, Math.max(150, appRoot.height - 400))
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"; clip: true
            Flickable {
                anchors.fill: parent; contentHeight: checkRows.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: checkRows
                    width: parent.width
                    Repeater {
                        model: launchCheckSheet.issues
                        delegate: Item {
                            required property var modelData
                            required property int index
                            width: checkRows.width; height: 60
                            Rectangle {
                                visible: index > 0
                                x: 16; width: parent.width - 32; height: 1
                                color: appRoot.darkMode ? "#1FFFFFFF" : "#14000000"
                            }
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 12; spacing: 12
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 2
                                    GlassText { Layout.fillWidth: true; text: launchCheckSheet.title(modelData); elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 14 }
                                    GlassText { Layout.fillWidth: true; text: launchCheckSheet.detail(modelData); elide: Text.ElideMiddle; color: appRoot.muted; font.pixelSize: 12 }
                                }
                                ConnectionButton {
                                    glass: false; text: launchCheckSheet.fixLabel(modelData)
                                    enabled: !launchCheckSheet.checking && !prismBridge.installing && !appRoot.missingModBusy
                                    onClicked: launchCheckSheet.fix(modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
        GlassText {
            visible: !!text; Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12
            text: appRoot.missingModBusy || appRoot.missingModStatus ? appRoot.missingModStatus
                  : launchCheckSheet.issues.length ? appRoot.tr("Start Anyway does not ask again until the mods change.") : ""
        }
        GlassProgress { visible: launchCheckSheet.checking || appRoot.missingModBusy; Layout.fillWidth: true; indeterminate: true }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { glass: false; text: appRoot.tr("Cancel"); onClicked: launchCheckSheet.close() }
            ConnectionButton {
                glass: false; primary: launchCheckSheet.issues.length === 0
                enabled: !launchCheckSheet.checking && !prismBridge.installing && !appRoot.missingModBusy
                text: launchCheckSheet.issues.length ? appRoot.tr("Start Anyway") : appRoot.tr("Start")
                onClicked: launchCheckSheet.start(launchCheckSheet.issues.length > 0)
            }
        }
    }
}
