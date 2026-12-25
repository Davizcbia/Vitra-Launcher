// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: saveThemePopup
    width: Math.min(440,appRoot.width-48); height: contentItem.implicitHeight+48
    popupType: Popup.Item; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    body: Column {
        id: saveThemeForm
        property string saveError: ""
        function begin() { saveError=""; newThemeName.text=""; newThemeAuthor.text=""; newThemeGlass.checked=true; newThemeName.forceActiveFocus() }
        spacing: 14
        GlassText { text: appRoot.tr("Create theme"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText { width: parent.width; text: appRoot.tr("Adjust Appearance and Liquid Glass in Settings, then save the current look. Wallpapers are included in shared files."); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        GroupField { id: newThemeName; width: parent.width; maximumLength: 80; placeholderText: appRoot.tr("Theme name") }
        GroupField { id: newThemeAuthor; width: parent.width; maximumLength: 80; placeholderText: appRoot.tr("Author (optional)") }
        // Off: the theme carries no Liquid Glass parameters, and applying it leaves them alone.
        RowLayout {
            width: parent.width; spacing: 10
            GlassText { Layout.fillWidth: true; text: appRoot.tr("Include Liquid Glass settings"); color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight }
            GlassSwitch { id: newThemeGlass; checked: true }
        }
        GlassText { width: parent.width; text: saveThemeForm.saveError; visible: !!text; color: appRoot.muted; wrapMode: Text.Wrap; font.pixelSize: 12 }
        RowLayout {
            width: parent.width; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: saveThemePopup.close() }
            ConnectionButton {
                primary: true; text: appRoot.tr("Save theme"); enabled: newThemeName.text.trim().length > 0
                onClicked: {
                    var look = appRoot.currentThemeAppearance()
                    if (!newThemeGlass.checked) look.glass = {}
                    var saved = themeStore.saveTheme({format:"vitra-theme",version:1,name:newThemeName.text,author:newThemeAuthor.text,appearance:look})
                    // The theme has the picture shown now; the slideshow goes on.
                    if (saved.id) { if (appRoot.backgroundMode !== "Slideshow") appRoot.applyTheme(saved); themeLibraryPopup.get().selectedId=saved.id; saveThemePopup.close() }
                    else saveThemeForm.saveError=themeStore.error
                }
            }
        }
    }
}
