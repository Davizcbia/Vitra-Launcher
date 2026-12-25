// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: prismConnection
    // Windows: dimmed like the other sheets, for readability.
    dim: appRoot.customWindowChrome
    popupType: macWindowMetrics.nativeGlassDock ? Popup.Window : Popup.Item
    width: Math.min(600,appRoot.width-64); height: contentItem.implicitHeight+48
    body: ColumnLayout {
        spacing: 18
        RowLayout {
            Layout.fillWidth: true
            Image { source: macWindowMetrics.symbolIcon("link",appRoot.accent.toString()); Layout.preferredWidth: 28; Layout.preferredHeight: 28; fillMode: Image.PreserveAspectFit }
            GlassText { text: appRoot.tr("Launcher core"); color: appRoot.ink; font.pixelSize: 20; font.weight: Font.DemiBold; Layout.fillWidth: true }
        }
        GlassText { text: appRoot.tr("Built-in authentication, Java and game launch"); color: appRoot.muted; font.pixelSize: 13 }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 8
            GlassText { text: appRoot.tr("Backend"); color: appRoot.ink; font.pixelSize: 13; font.weight: Font.Medium }
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                ConnectionField { id: prismExecutableField; Layout.fillWidth: true; text: prismBridge.executable; readOnly: true }
            }
            Item { Layout.preferredHeight: 4 }
            GlassText { text: appRoot.tr("Data folder"); color: appRoot.ink; font.pixelSize: 13; font.weight: Font.Medium }
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                ConnectionField { id: prismRootField; Layout.fillWidth: true; text: prismBridge.dataRoot; readOnly: true }
            }
            GlassText { text: appRoot.tr("Active data folder. Restart with --dir to use another folder."); color: appRoot.muted; font.pixelSize: 11; wrapMode: Text.Wrap; Layout.fillWidth: true }
        }
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: appRoot.outline; opacity: 0.35 }
        GlassText {
            Layout.fillWidth: true; color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.Wrap
            text: prismBridge.status.indexOf("Launch request sent")===0?appRoot.tr("Launch request sent to Prism. Open Logs for details."):prismBridge.status
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { text: appRoot.tr("Accounts"); onClicked: accountsPopup.open() }
            ConnectionButton { text: appRoot.tr("Core settings"); onClicked: prismBridge.openCoreSettings() }
            ConnectionButton { text: appRoot.tr("Logs"); onClicked: prismBridge.openLogs() }
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Refresh"); onClicked: { prismBridge.configure(prismExecutableField.text,prismRootField.text); appRoot.syncPrismInstances() } }
            ConnectionButton { text: appRoot.tr("Done"); primary: true; onClicked: prismConnection.close() }
        }
    }
}
