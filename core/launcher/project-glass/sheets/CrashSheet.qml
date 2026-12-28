// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// ---- Crash sheet: why the game stopped, with what can be fixed from here (LaunchDiagnosis.h) ----
GlassSheet {
    id: crashSheet
    property var sheet: ({})
    readonly property var fileActions: (sheet.actions || []).filter(function(a) { return ["openReport", "openLog", "openNative"].indexOf(a.id) >= 0 })
    readonly property var fixActions: (sheet.actions || []).filter(function(a) { return ["openReport", "openLog", "openNative"].indexOf(a.id) < 0 })
    width: Math.min(600, appRoot.width - 48)
    function show(found) { sheet = found; appRoot.missingModStatus = ""; appRoot.bringWindowForward(); open() }
    function run(action) {
        if (action.id === "installMods") { appRoot.installMissingMods(sheet.key, action.mods || []); return }
        if (action.id === "retry") { close(); appRoot.startGame(sheet.key, appRoot.startTargets[sheet.key]); return }
        // Started again into the world or server it was started for.
        prismBridge.applyLaunchFix(sheet.key, Object.assign({ target: appRoot.startTargets[sheet.key] || {} }, action))
        if (action.relaunch) close()
        else sheet = Object.assign({}, sheet, { actions: sheet.actions.filter(function(a) { return a !== action && a.id !== action.id }) }) // Done, once.
    }
    contentItem: ColumnLayout {
        spacing: 16
        RowLayout {
            Layout.fillWidth: true; spacing: 14
            Rectangle {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 40; Layout.preferredHeight: 40; radius: 10
                color: "#FF9F0A"
                SymbolImage { anchors.centerIn: parent; width: 22; height: 22; symbol: "exclamationmark.triangle.fill"; tint: "white" }
            }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 3
                GlassText { Layout.fillWidth: true; text: crashSheet.sheet.title || ""; wrapMode: Text.Wrap; color: appRoot.ink; font.pixelSize: 20; font.bold: true }
                GlassText {
                    Layout.fillWidth: true; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 13
                    text: [crashSheet.sheet.instance || "", ((crashSheet.sheet.loader === "Vanilla" ? "Minecraft" : crashSheet.sheet.loader || "") + " " + (crashSheet.sheet.game || "")).trim()].filter(function(s) { return s.length }).join(" · ")
                }
            }
        }
        // The explanation and the game's own words, selectable for copying.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(crashDetail.implicitHeight + 28, Math.max(120, appRoot.height - 380))
            radius: 16; color: appRoot.darkMode ? "#14FFFFFF" : "#0A000000"
            Flickable {
                anchors.fill: parent
                topMargin: 14; bottomMargin: 14
                contentHeight: crashDetail.implicitHeight; clip: true
                boundsBehavior: appRoot.listEdge
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Column {
                    id: crashDetail
                    x: 14; width: parent.width - 36; spacing: 10
                    TextEdit {
                        width: parent.width; readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap
                        text: crashSheet.sheet.message || ""; color: appRoot.ink; font.pixelSize: 14
                        selectionColor: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.4)
                    }
                    TextEdit {
                        visible: !!text
                        width: parent.width; readOnly: true; selectByMouse: true; wrapMode: TextEdit.WrapAnywhere
                        text: ["unknown", "modLoading", "mixin", "modCode"].indexOf(crashSheet.sheet.kind) >= 0 && crashSheet.sheet.message !== crashSheet.sheet.exception ? (crashSheet.sheet.exception || "") : ""
                        color: appRoot.muted; font.pixelSize: 12; font.family: "Consolas"
                        selectionColor: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.4)
                    }
                }
            }
        }
        GlassText {
            visible: !!text; Layout.fillWidth: true; wrapMode: Text.Wrap
            text: appRoot.missingModBusy || appRoot.missingModStatus ? appRoot.missingModStatus : ""
            color: appRoot.muted; font.pixelSize: 13
        }
        // The fixes, most likely first.
        Flow {
            visible: crashSheet.fixActions.length > 0
            Layout.fillWidth: true; spacing: 10
            Repeater {
                model: crashSheet.fixActions
                delegate: ConnectionButton {
                    required property var modelData
                    glass: false; primary: !!modelData.primary
                    text: modelData.label
                    enabled: !prismBridge.installing && !appRoot.missingModBusy
                    onClicked: crashSheet.run(modelData)
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Repeater {
                model: crashSheet.fileActions
                delegate: ConnectionButton { required property var modelData; glass: false; text: modelData.label; onClicked: prismBridge.applyLaunchFix(crashSheet.sheet.key, modelData) }
            }
            ConnectionButton { glass: false; text: appRoot.tr("Mods folder"); onClicked: prismBridge.applyLaunchFix(crashSheet.sheet.key, { id: "openMods" }) }
            Item { Layout.fillWidth: true }
            ConnectionButton { glass: false; text: appRoot.tr("Close"); onClicked: crashSheet.close() }
            ConnectionButton { glass: false; text: appRoot.tr("Start Again"); enabled: !prismBridge.installing && !appRoot.missingModBusy; onClicked: crashSheet.run({ id: "retry" }) }
        }
    }
}
