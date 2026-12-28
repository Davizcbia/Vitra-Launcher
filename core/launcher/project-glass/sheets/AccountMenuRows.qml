// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// The account menu's contents on Windows, straight on the menu panel behind them: who is
// playing, the other accounts to change to, and what belongs to a player.
Item {
    id: accountMenuRows
    objectName: "menuPanelContent"
    implicitHeight: rows.implicitHeight + 16
    readonly property bool offline: prismBridge.offlineMode
    // The ones that are not in use; the rest of a long list is in the accounts' own sheet.
    readonly property var others: (prismBridge.savedAccounts || []).filter(function(a) { return offline || !a.selected }).slice(0, 4)
    function leave(next) { appRoot.accountMenuOpen = false; next() }

    component Line: Item {
        width: parent ? parent.width : 0; height: 9
        Rectangle { x: 8; width: parent.width - 16; height: 1; anchors.verticalCenter: parent.verticalCenter; color: appRoot.darkMode ? "#26FFFFFF" : "#1A000000" }
    }
    Column {
        id: rows
        x: 8; y: 8; width: parent.width - 16
        // Who plays. It leads to all accounts; offline it is the name, which can be changed here.
        Item {
            id: player
            width: parent.width; height: playerName.refused ? 76 : 60
            property bool renaming: false
            readonly property bool lit: !renaming && (playerArea.pressed || (playerArea.containsMouse && inputMode.mouse) || (inputMode.pad && pad.focused === playerArea))
            function rename() {
                renaming = true
                playerName.text = prismBridge.offlineName
                playerName.forceActiveFocus(); playerName.selectAll()
                if (inputMode.pad) { pad.focusItem(playerName); pad.write() }
            }
            Accessible.role: Accessible.MenuItem; Accessible.name: playerTitle.text
            Rectangle { anchors.fill: parent; radius: 12; color: !player.lit ? "transparent" : appRoot.darkMode ? "#26FFFFFF" : "#17000000" }
            Rectangle {
                id: playerPicture
                x: 8; anchors.verticalCenter: parent.verticalCenter
                width: 42; height: 42; radius: 21
                color: appRoot.darkMode ? "#527FA0C4" : "#7D93A8" // Under the default picture, which is white.
                Image { anchors.centerIn: parent; width: 28; height: 28; source: macWindowMetrics.defaultAccountAvatar; fillMode: Image.PreserveAspectFit; visible: !playerFace.visible }
                PlayerFace { id: playerFace }
            }
            Column {
                x: 62; width: parent.width - x - 32
                anchors.verticalCenter: parent.verticalCenter
                spacing: player.renaming ? 9 : 2 // The controller's ring goes round the field.
                Item {
                    width: parent.width; height: 20
                    GlassText {
                        id: playerTitle
                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                        visible: !player.renaming
                        text: accountMenuRows.offline ? prismBridge.offlineName : prismBridge.currentAccountName || appRoot.tr("Not signed in")
                        textFormat: Text.PlainText; elide: Text.ElideRight
                        color: appRoot.ink; font.pixelSize: 15; font.bold: true
                    }
                    TextField {
                        id: playerName
                        // A refused name stays to be corrected; its reason is below it.
                        property bool refused: false
                        function done() {
                            if (!player.renaming) return
                            refused = !prismBridge.renameOffline(text)
                            if (!refused) player.renaming = false
                        }
                        visible: player.renaming
                        x: -6; y: -3; width: parent.width + 12; height: 26
                        leftPadding: 6; rightPadding: 6; topPadding: 0; bottomPadding: 0
                        font.bold: true; font.pixelSize: 15; color: appRoot.ink; selectByMouse: true; maximumLength: 16
                        selectionColor: appRoot.accent; selectedTextColor: "white"
                        background: Rectangle { radius: 7; color: appRoot.fieldFill; border.width: 1; border.color: playerName.refused ? appRoot.warningColor : appRoot.accent }
                        onTextEdited: refused = false
                        onAccepted: done()
                        onActiveFocusChanged: if (!activeFocus && player.renaming) { done(); player.renaming = false; refused = false }
                        Keys.onEscapePressed: { player.renaming = false; refused = false }
                    }
                }
                GlassText {
                    width: parent.width; elide: Text.ElideRight; font.pixelSize: 12; wrapMode: playerName.refused ? Text.Wrap : Text.NoWrap; maximumLineCount: playerName.refused ? 2 : 1
                    color: playerName.refused ? appRoot.warningColor : appRoot.muted
                    text: playerName.refused ? prismBridge.status : accountMenuRows.offline ? appRoot.tr("Offline profile") : prismBridge.currentAccountName ? appRoot.tr("Microsoft account") : appRoot.tr("Sign in to play online")
                }
            }
            SymbolImage {
                visible: !player.renaming
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14; symbol: accountMenuRows.offline ? "pencil" : "chevron.right"
                tint: appRoot.muted
            }
            MouseArea {
                id: playerArea
                anchors.fill: parent; enabled: !player.renaming; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Pad.quiet: true
                onClicked: if (accountMenuRows.offline) player.rename(); else accountMenuRows.leave(function() { accountsPopup.open() })
            }
        }
        Line { }
        Repeater {
            model: accountMenuRows.others
            delegate: AccountMenuRow {
                required property var modelData
                symbol: "person.crop.circle"; title: modelData.name
                onActivated: prismBridge.selectSavedAccount(modelData.id)
            }
        }
        AccountMenuRow {
            symbol: "plus"; title: appRoot.tr("Add Microsoft account…")
            onActivated: accountMenuRows.leave(function() { loginPopup.open(); prismBridge.useMicrosoft() })
        }
        // Offline the head of the menu is the name: the accounts' sheet from here.
        AccountMenuRow {
            visible: accountMenuRows.offline && (prismBridge.savedAccounts || []).length > 0
            symbol: "list.bullet"; title: appRoot.tr("Accounts…")
            onActivated: accountMenuRows.leave(function() { accountsPopup.open() })
        }
        AccountMenuRow {
            visible: !prismBridge.microsoftClientId()
            symbol: "gearshape"; title: appRoot.tr("Account settings…")
            onActivated: accountMenuRows.leave(function() { accountSettingsPopup.open() })
        }
        Line { }
        AccountMenuRow {
            symbol: "paintpalette"; title: appRoot.tr("Skins…")
            onActivated: accountMenuRows.leave(function() { skinSheet.open() })
        }
        AccountMenuRow {
            symbol: "chart.bar"; title: appRoot.tr("Play Time…")
            onActivated: accountMenuRows.leave(function() { playTimeSheet.open() })
        }
        Line { }
        AccountMenuRow {
            symbol: "wifi.slash"; title: appRoot.tr("Play offline")
            Accessible.role: Accessible.CheckBox; Accessible.checked: accountMenuRows.offline
            onActivated: prismBridge.setOfflineMode(!accountMenuRows.offline)
            // The row is what is pressed; it shows the state.
            GlassSwitch {
                anchors.verticalCenter: parent.verticalCenter
                padding: 0; scale: 0.8; transformOrigin: Item.Right
                checked: accountMenuRows.offline
                focusPolicy: Qt.NoFocus; Pad.skip: true
            }
        }
    }
}
