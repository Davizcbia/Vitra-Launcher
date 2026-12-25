// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: removeThemePopup
    width: Math.min(380,appRoot.width-48); height: contentItem.implicitHeight+48
    popupType: Popup.Item; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    body: Column {
        spacing: 18
        GlassText { width: parent.width; text: appRoot.tr("Remove this saved theme?"); color: appRoot.ink; wrapMode: Text.Wrap; font.pixelSize: 20; font.bold: true }
        RowLayout {
            width: parent.width; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: removeThemePopup.close() }
            ConnectionButton {
                primary: true; text: appRoot.tr("Remove")
                onClicked: {
                    var id = themeLibraryPopup.get().selectedId
                    if (themeStore.removeTheme(id)) {
                        if (appRoot.appliedThemeId===id) appRoot.appliedThemeId=""
                        themeLibraryPopup.get().selectedId=themeStore.themes[0].id
                        appRoot.themeMessage=""
                    } else appRoot.themeMessage=themeStore.error
                    removeThemePopup.close()
                }
            }
        }
    }
}
