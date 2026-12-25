// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

AlertSheet {
    id: saveThemePopup
    title: appRoot.tr("Create theme")
    message: appRoot.tr("Adjust Appearance and Liquid Glass in Settings, then save the current look. Wallpapers are included in shared files.")
    answer: appRoot.tr("Save theme"); ready: !!view && view.ready
    onAccepted: view.save()
    fields: Column {
        id: saveThemeForm
        property string saveError: ""
        readonly property bool ready: newThemeName.text.trim().length > 0
        function begin() { saveError=""; newThemeName.text=""; newThemeAuthor.text=""; newThemeGlass.checked=true; newThemeName.forceActiveFocus() }
        function save() {
            var look = appRoot.currentThemeAppearance()
            if (!newThemeGlass.checked) look.glass = {}
            var saved = themeStore.saveTheme({format:"vitra-theme",version:1,name:newThemeName.text,author:newThemeAuthor.text,appearance:look})
            // The theme has the picture shown now; the slideshow goes on.
            if (saved.id) { if (appRoot.backgroundMode !== "Slideshow") appRoot.applyTheme(saved); themeLibraryPopup.get().selectedId=saved.id; saveThemePopup.close() }
            else saveThemeForm.saveError=themeStore.error
        }
        spacing: 10
        GroupField { id: newThemeName; width: parent.width; maximumLength: 80; placeholderText: appRoot.tr("Theme name") }
        GroupField { id: newThemeAuthor; width: parent.width; maximumLength: 80; placeholderText: appRoot.tr("Author (optional)") }
        // Off: the theme carries no Liquid Glass parameters, and applying it leaves them alone.
        RowLayout {
            width: parent.width; spacing: 10
            GlassText { Layout.fillWidth: true; text: appRoot.tr("Include Liquid Glass settings"); color: appRoot.ink; font.pixelSize: 14; elide: Text.ElideRight }
            GlassSwitch { id: newThemeGlass; checked: true }
        }
        GlassText { width: parent.width; text: saveThemeForm.saveError; visible: !!text; color: appRoot.muted; wrapMode: Text.Wrap; font.pixelSize: 12 }
    }
}
