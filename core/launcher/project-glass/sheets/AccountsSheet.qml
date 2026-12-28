// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: accountsPopup
    width: Math.min(480,appRoot.width-40); height: Math.min(appRoot.height-40,contentItem.implicitHeight+40)
    padding: 20; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    body: Column {
        id: accountManagerColumn; spacing: 12
        GlassText { text: appRoot.tr("Accounts"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        ListView {
            id: accountList
            layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: accountList }
            width: parent.width; height: Math.min(220,count*48); clip: true; spacing: 8
            model: prismBridge.savedAccounts || []
            delegate: RowLayout {
                required property var modelData
                width: accountManagerColumn.width; spacing: 10
                ConnectionButton { Layout.fillWidth: true; text: (modelData.selected?"✓  ":"")+modelData.name; onClicked: prismBridge.selectSavedAccount(modelData.id) }
                ConnectionButton { text: appRoot.tr("Remove"); onClicked: { removeAccountPopup.get().accountId=modelData.id; removeAccountPopup.open() } }
            }
        }
        GlassText { visible: !(prismBridge.savedAccounts || []).length; text: appRoot.tr("No saved Microsoft accounts"); color: appRoot.muted; font.pixelSize: 13 }
        // Trailing buttons, default action last (macOS).
        RowLayout {
            width: parent.width; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Close"); onClicked: accountsPopup.close() }
            ConnectionButton { primary: true; text: appRoot.tr("Add Account…"); onClicked: { accountsPopup.close(); loginPopup.open(); prismBridge.signIn() } }
        }
    }
}
