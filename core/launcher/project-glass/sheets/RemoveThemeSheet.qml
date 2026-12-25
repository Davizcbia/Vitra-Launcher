// SPDX-License-Identifier: GPL-3.0-only
import ProjectGlass

AlertSheet {
    title: appRoot.tr("Remove this saved theme?")
    message: { var theme = themeLibraryPopup.item ? themeLibraryPopup.item.selectedTheme : null; return theme && theme.name ? theme.name : "" }
    answer: appRoot.tr("Remove"); destructive: true
    onAccepted: {
        var id = themeLibraryPopup.get().selectedId
        if (themeStore.removeTheme(id)) {
            if (appRoot.appliedThemeId === id) appRoot.appliedThemeId = ""
            themeLibraryPopup.get().selectedId = themeStore.themes[0].id
            appRoot.themeMessage = ""
        } else appRoot.themeMessage = themeStore.error
        close()
    }
}
