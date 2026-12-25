// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: themeLibraryPopup
    width: Math.min(780,appRoot.width-48)
    height: Math.min(appRoot.height-48, contentItem.implicitHeight)
    padding: 0
    background: Item {} // Its own, which the bars blur with the gallery.
    popupType: Popup.Item; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string selectedId: ""
    // Only while the sheet is open: the gallery decodes every theme's wallpaper.
    readonly property var themes: visible ? themeStore.themes : []
    readonly property var selectedTheme: { for (var i = 0; i < themes.length; ++i) if (themes[i].id === selectedId) return themes[i]; return {} }
    onAboutToShow: {
        selectedId = appRoot.appliedThemeId || (themeStore.themes.length ? themeStore.themes[0].id : "")
        appRoot.themeMessage = ""
    }
    // Like a Download page: the gallery scrolls under a blurred title bar
    // and a blurred button bar, each with a hairline, to the sheet's edges.
    body: Item {
        // Bars, the gallery between them with 16 pt above and below.
        implicitHeight: themeSheetHeader.height + 16 + themeGallery.implicitHeight + themeSheetFooter.height
        function begin() { themeLibraryScroll.contentY = -themeLibraryScroll.topMargin }
        layer.enabled: true; layer.smooth: true
        layer.effect: ContinuousClip { radius: 30; rimWidth: appRoot.customWindowChrome ? 1 : 0; rimColor: appRoot.darkMode ? "#1FFFFFFF" : "#14000000" }
        // What the bars blur.
        Item {
            anchors.fill: parent
            Item {
                id: themeSheetScene
                anchors.fill: parent
                FrostPanel { anchors.fill: parent; visible: appRoot.customWindowChrome; radius: 30 }
                Flickable {
                    id: themeLibraryScroll
                    anchors.fill: parent
                    // The gallery runs to the sheet's bottom edge, under the
                    // button bar; the last row can scroll clear of it.
                    topMargin: themeSheetHeader.height + 16; bottomMargin: themeSheetFooter.height
                    contentHeight: themeGallery.implicitHeight; contentWidth: width
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { topPadding: themeSheetHeader.height + 4; bottomPadding: themeSheetFooter.height + 4 }
                    ThemeGallery {
                        id: themeGallery; x: 24; width: themeLibraryScroll.width - 48; height: implicitHeight
                        themes: themeLibraryPopup.themes; selectedId: themeLibraryPopup.selectedId
                        ink: appRoot.ink; muted: appRoot.muted; accent: appRoot.accent; accentInk: appRoot.accentButtonText; dark: appRoot.darkMode
                        catImageFor: function(id) { return themeStore.catImage(id) }
                        onSelected: function(themeId) { themeLibraryPopup.selectedId = themeId }
                    }
                }
            }
            SheetBar { source: themeSheetScene; width: parent.width; height: themeSheetHeader.height; hairlineAtBottom: true }
            SheetBar { source: themeSheetScene; y: parent.height - height; width: parent.width; height: themeSheetFooter.height; hairlineAtBottom: false }
        }
        // Title bar: 24 pt insets, everything on one centre line.
        Item {
            id: themeSheetHeader
            width: parent.width; height: 72
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 24; anchors.rightMargin: 24
                spacing: 10
                GlassText { text: appRoot.tr("Themes"); color: appRoot.ink; font.pixelSize: 22; font.bold: true; Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter }
                ConnectionButton { text: appRoot.tr("Create theme…"); onClicked: saveThemePopup.open() }
                ConnectionButton { text: appRoot.tr("Import…"); onClicked: themeImportDialog.open() }
            }
        }
        // The buttons, 24 pt from the sheet's sides and bottom.
        Item {
            id: themeSheetFooter
            y: parent.height - height
            width: parent.width; height: themeSheetFooterColumn.implicitHeight + 32
            Column {
                id: themeSheetFooterColumn
                x: 24; y: 16; width: parent.width - 48; spacing: 10
                // What went wrong with an import, an export or a theme.
                GlassText { width: parent.width; visible: text.length > 0; text: appRoot.themeMessage; color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
                RowLayout {
                    width: parent.width; spacing: 10
                    ConnectionButton {
                        text: appRoot.tr("Export…"); enabled: !!themeLibraryPopup.selectedTheme.id
                        onClicked: { themeExportDialog.themeId = themeLibraryPopup.selectedId; themeExportDialog.open() }
                    }
                    ConnectionButton { text: appRoot.tr("Remove"); visible: !!themeLibraryPopup.selectedTheme.id && !themeLibraryPopup.selectedTheme.builtIn; onClicked: removeThemePopup.open() }
                    Item { Layout.fillWidth: true }
                    ConnectionButton { text: appRoot.tr("Close"); onClicked: themeLibraryPopup.close() }
                    ConnectionButton { primary: true; text: appRoot.tr("Use theme"); enabled: !!themeLibraryPopup.selectedTheme.id; onClicked: appRoot.applyTheme(themeLibraryPopup.selectedTheme) }
                }
            }
        }
    }
}
