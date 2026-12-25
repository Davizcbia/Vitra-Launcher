// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// Original account card in a window popup: same QML layout, above native views.
Popup {
    id: accountPopup
    // The card itself, made when the menu first opens; used from outside.
    readonly property Item accountMenu: accountCard.item
    property bool made: false
    onAboutToShow: made = true
    parent: appRoot.contentItem
    popupType: macWindowMetrics.nativeGlassDock ? Popup.Window : Popup.Item
    visible: appRoot.accountMenuOpen
    modal: false
    dim: false
    focus: true
    padding: 0
    margins: 12
    // Windows: a macOS menu that stays inside the sidebar, above the
    // account footer, sized to its rows.
    readonly property bool inSidebar: appRoot.sidebarProgress>0.9
    width: appRoot.customWindowChrome && inSidebar ? sidebar.width-24 : Math.min(appRoot.customWindowChrome?280:340,appRoot.width-24)
    height: appRoot.customWindowChrome ? accountCard.implicitHeight : 216
    x: Math.max(12,Math.min(appRoot.width-width-12,inSidebar?sidebar.x+(appRoot.customWindowChrome?12:22):compactAccountButton.x+compactAccountButton.width-width))
    y: Math.max(12,Math.min(appRoot.height-height-12,inSidebar?sidebarAccountFooter.y-height-(appRoot.customWindowChrome?6:10):compactAccountButton.y+compactAccountButton.height+10))
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onOpened: if (macWindowMetrics.nativeGlassDock) macWindowMetrics.setAccountGlass(accountMenu, true)
    onClosed: {
        appRoot.accountMenuOpen = false
        macWindowMetrics.setAccountGlass(accountMenu, false)
    }
    background: Item {
        Rectangle {
            anchors.fill: parent
            visible: !appRoot.customWindowChrome
            radius: 24
            color: macWindowMetrics.nativeAccountGlass ? "transparent" : "#3D000000"
        }
        MenuPanel {
            anchors.fill: parent
            visible: appRoot.customWindowChrome
            open: appRoot.customWindowChrome && accountPopup.visible
        }
    }
    contentItem: Loader { id: accountCard; active: accountPopup.made; sourceComponent: card }
    Component {
        id: card
        // Windows: the rows sit straight on the menu panel behind them.
        GlassPane {
            id: accountMenu
            objectName: "menuPanelContent"
            color: macWindowMetrics.nativeAccountGlass || appRoot.customWindowChrome ? "transparent" : appRoot.glassStrong
            border.width: macWindowMetrics.nativeAccountGlass || appRoot.customWindowChrome ? 0 : 1
            border.color: appRoot.outline
            edgeGlow: !macWindowMetrics.nativeAccountGlass && !appRoot.customWindowChrome
            radius: appRoot.customWindowChrome ? 13 : 24
            emphasized: true
            clip: !appRoot.customWindowChrome
            solidInPopup: false
            implicitHeight: accountMenuColumn.implicitHeight + 16
            Column {
                id: accountMenuColumn
                anchors.fill: parent
                anchors.margins: appRoot.customWindowChrome ? 8 : 16
                spacing: appRoot.customWindowChrome ? 4 : 12
                Row {
                    width: parent.width
                    height: appRoot.customWindowChrome ? 52 : 46
                    leftPadding: appRoot.customWindowChrome ? 8 : 0
                    spacing: appRoot.customWindowChrome ? 10 : 12
                    GlassSurface {
                        TapHandler {onTapped:{appRoot.accountMenuOpen=false;accountsPopup.open()}}
                        objectName: "accountGlassControl"
                        solidInPopup: false
                        anchors.verticalCenter: parent.verticalCenter
                        width: appRoot.customWindowChrome ? 36 : 44; height: width; radius: width / 2
                        color: macWindowMetrics.nativeAccountGlass ? "transparent" : (appRoot.darkMode ? "#527FA0C4" : "#9ED5EBFC")
                        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: width / 2; visible: appRoot.customWindowChrome && !appRoot.darkMode; color: "#7D93A8" } // the default picture is white
                        Image { anchors.centerIn: parent; width: parent.width * 0.68; height: width; source: macWindowMetrics.defaultAccountAvatar; fillMode: Image.PreserveAspectFit }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: appRoot.customWindowChrome ? 2 : 4
                        TextField {
                            id: profileName
                            // Not while it is typed in: the bridge signals on every step of an install.
                            Binding on text { when: profileName.readOnly; value: prismBridge.offlineMode ? prismBridge.offlineName : (prismBridge.currentAccountName || appRoot.tr("Not signed in")); restoreMode: Binding.RestoreNone }
                            width: accountMenu.width-(appRoot.customWindowChrome?80:112); height:appRoot.customWindowChrome?22:26; padding:0;leftInset:0;rightInset:0;leftPadding:0;rightPadding:0
                            readOnly: true; selectByMouse: !readOnly
                            font.bold:true;font.pixelSize:appRoot.customWindowChrome?14:15
                            color:readOnly?"transparent":appRoot.ink
                            GlassText {visible:profileName.readOnly;x:0;anchors.verticalCenter:parent.verticalCenter;width:parent.width;text:profileName.text;color:appRoot.ink;font:profileName.font;elide:Text.ElideRight}
                            background:Rectangle {color:profileName.readOnly?"transparent":appRoot.glassSoft;radius:6}
                            MouseArea {anchors.fill:parent;z:10;preventStealing:true;enabled:profileName.readOnly;onDoubleClicked:{if(!prismBridge.offlineMode)return;profileName.readOnly=false;profileName.forceActiveFocus();profileName.selectAll()}}
                            // Editing starts only offline. A refused name stays to be corrected; its reason is below it.
                            property bool refused: false
                            onTextEdited: refused=false
                            onAccepted: { if(readOnly)return; refused=!prismBridge.renameOffline(text); if(refused)return; readOnly=true;focus=false }
                            onEditingFinished: if(!readOnly && !activeFocus){prismBridge.renameOffline(text);refused=false;readOnly=true}
                            Keys.onEscapePressed: { refused=false;readOnly=true;focus=false }
                        }
                        GlassText { text: profileName.refused ? prismBridge.status : prismBridge.offlineMode ? appRoot.tr("Offline profile") : (prismBridge.currentAccountName?appRoot.tr("Microsoft account"):appRoot.tr("Not signed in")); font.pixelSize: appRoot.customWindowChrome ? 12 : 11; color: appRoot.muted; width: accountMenu.width - (appRoot.customWindowChrome ? 80 : 112); elide: Text.ElideRight }
                    }
                }
                // macOS menu separator: inset hairline.
                Rectangle {
                    x: appRoot.customWindowChrome ? 8 : 0
                    width: parent.width - 2 * x; height: 1
                    color: appRoot.customWindowChrome ? (appRoot.darkMode ? "#26FFFFFF" : "#1A000000") : appRoot.outline
                }
                // Windows menu rows: leading symbol, left-aligned title, accent
                // highlight with white text under the pointer.
                AccountMenuRow {
                    visible: appRoot.customWindowChrome
                    symbol: "person.crop.circle"; title: appRoot.tr("Add Microsoft account…")
                    onActivated: { appRoot.accountMenuOpen = false; loginPopup.open(); prismBridge.useMicrosoft() }
                }
                AccountMenuRow {
                    visible: appRoot.customWindowChrome && !prismBridge.microsoftClientId()
                    symbol: "gearshape"; title: appRoot.tr("Account settings…")
                    onActivated: { appRoot.accountMenuOpen = false; accountSettingsPopup.open() }
                }
                Item {
                    visible: appRoot.customWindowChrome
                    width: parent.width; height: 40
                    SymbolImage { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; symbol: "wifi.slash"; tint: appRoot.ink }
                    GlassText { x: 36; anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr("Play offline"); color: appRoot.ink; font.pixelSize: 13 }
                    GlassSwitch {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        padding: 0; scale: 0.8; transformOrigin: Item.Right
                        checked: prismBridge.offlineMode; onToggled: prismBridge.setOfflineMode(checked)
                        Accessible.name: appRoot.tr("Play offline")
                    }
                }
                GlassSurface {
                    visible: !appRoot.customWindowChrome
                    objectName: "accountGlassControl"
                    property bool glassHovered: microsoftHover.hovered
                    width: parent.width; height: 40; radius: 16
                    color: macWindowMetrics.nativeAccountGlass ? "transparent" : microsoftHover.hovered ? (appRoot.darkMode ? "#4D719BC3" : "#A5D5ECFC") : "#24FFFFFF"
                    border.width: macWindowMetrics.nativeAccountGlass ? 0 : 1; border.color: appRoot.outline
                    HoverHandler { id: microsoftHover }
                    GlassText {
                        anchors.centerIn: parent
                        text: appRoot.tr("＋  Add Microsoft account")
                        color: appRoot.ink
                        font.pixelSize: 13
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            appRoot.accountMenuOpen = false
                            loginPopup.open();prismBridge.useMicrosoft()
                        }
                    }
                }
                RowLayout {
                    visible:!appRoot.customWindowChrome
                    width:parent.width;spacing:8
                    Row {
                        spacing:8
                        // AppKit places its NSSwitch over this marker; QML paths use GlassSwitch.
                        Rectangle {
                            visible:macWindowMetrics.nativeAccountGlass
                            objectName:"accountGlassControl"
                            width:56;height:36;radius:18
                            property string nativeKind:"switch"
                            property bool nativeChecked:prismBridge.offlineMode
                            signal nativeActivated()
                            onNativeActivated:prismBridge.setOfflineMode(!prismBridge.offlineMode)
                            color:macWindowMetrics.nativeAccountGlass ? "transparent" : prismBridge.offlineMode ? Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,0.38) : appRoot.glassSoft
                            border.width:macWindowMetrics.nativeAccountGlass?0:1;border.color:appRoot.outline
                            Accessible.role:Accessible.CheckBox;Accessible.name:appRoot.tr("Play offline");Accessible.checked:prismBridge.offlineMode
                            activeFocusOnTab:true
                            Keys.onSpacePressed:prismBridge.setOfflineMode(!prismBridge.offlineMode)
                            Rectangle {visible:!macWindowMetrics.nativeAccountGlass;objectName:"accountGlassControl";width:22;height:22;radius:11;y:7;x:prismBridge.offlineMode?31:3;color:macWindowMetrics.nativeAccountGlass?"#60FFFFFF":"white";Behavior on x {NumberAnimation {duration:160}}}
                            TapHandler {onTapped:prismBridge.setOfflineMode(!prismBridge.offlineMode)}
                        }
                        GlassSwitch {
                            visible:!macWindowMetrics.nativeAccountGlass;padding:4
                            anchors.verticalCenter:parent.verticalCenter
                            checked:prismBridge.offlineMode;onToggled:prismBridge.setOfflineMode(checked)
                            Accessible.name:appRoot.tr("Play offline")
                        }
                        GlassText {text:appRoot.tr("Offline");color:appRoot.ink;font.pixelSize:12;anchors.verticalCenter:parent.verticalCenter}
                    }
                    Item {Layout.fillWidth:true}
                    GlassSurface {
                        objectName:"accountGlassControl";visible:!prismBridge.microsoftClientId();width:96;height:36;radius:18
                        property string nativeKind:"button"
                        signal nativeActivated()
                        onNativeActivated:{appRoot.accountMenuOpen=false;accountSettingsPopup.open()}
                        color:macWindowMetrics.nativeAccountGlass?"transparent":appRoot.glassSoft
                        border.width:macWindowMetrics.nativeAccountGlass?0:1;border.color:appRoot.outline
                        GlassText {visible:!macWindowMetrics.nativeAccountGlass;anchors.centerIn:parent;text:appRoot.tr("Settings");color:appRoot.ink;font.pixelSize:12}
                        TapHandler {onTapped:{appRoot.accountMenuOpen=false;accountSettingsPopup.open()}}
                    }
                }
            }
        }
    }
}
