// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

LazySheet {
    id: accountSettingsPopup
    width: Math.min(540,appRoot.width-40); height: Math.min(appRoot.height-40,contentItem.implicitHeight+40)
    padding: 20; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    body: Column {
        function begin() { Qt.callLater(focusField) }
        function focusField() { clientIdField.forceActiveFocus(Qt.PopupFocusReason) }
        spacing: 12
        GlassText { text: appRoot.tr("Microsoft sign-in"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText { width: parent.width; text: appRoot.tr("Vitra Launcher needs its own registered Microsoft application. Enable personal Microsoft accounts and public client flows, then enter the Application (client) ID. Minecraft API access may also require approval. Never enter a password or client secret here."); wrapMode: Text.WordWrap; color: appRoot.muted }
        ConnectionField {
            id: clientIdField
            readonly property string clientId: text.trim()
            readonly property bool validClientId: /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/.test(clientId)
            width: parent.width; text: prismBridge.microsoftClientId(); placeholderText: appRoot.tr("Microsoft client ID"); activeFocusOnPress: true
        }
        Row {
            spacing: 10
            ConnectionButton { text: appRoot.tr("Register app"); onClicked: Qt.openUrlExternally("https://entra.microsoft.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade") }
            ConnectionButton { text: appRoot.tr("Setup guide"); onClicked: Qt.openUrlExternally("https://learn.microsoft.com/en-us/entra/identity-platform/scenario-desktop-app-registration") }
        }
        GlassText { width: parent.width; visible: clientIdField.text.length>0 && !clientIdField.validClientId; text: appRoot.tr("Enter the Application (client) ID in UUID format."); color: appRoot.muted; wrapMode: Text.WordWrap }
        Row {
            width: parent.width; layoutDirection: Qt.RightToLeft
            ConnectionButton { text: appRoot.tr("Close"); onClicked: accountSettingsPopup.close() }
        }
        ConnectionButton {
            text: appRoot.tr("Save and sign in"); enabled: clientIdField.validClientId
            onClicked: {
                prismBridge.setMicrosoftClientId(clientIdField.text)
                if (prismBridge.microsoftClientId().toLowerCase() !== clientIdField.clientId.toLowerCase()) return
                accountSettingsPopup.close(); loginPopup.open(); prismBridge.signIn()
            }
        }
    }
}
