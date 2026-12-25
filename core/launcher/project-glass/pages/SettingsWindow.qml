// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Window (Windows): the window buttons.
Column {
    property alias caption: settingsCaptionWindow
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14; visible: appRoot.customWindowChrome }
    SettingsCaption { id: settingsCaptionWindow; visible: appRoot.customWindowChrome; text: appRoot.tr("Window") }
    SettingsSection {
        visible: appRoot.customWindowChrome
        SettingsRow {
            visible: appRoot.customWindowChrome
            symbol: "square.grid.2x2"; tileColor: "#FF453A"; title: appRoot.tr("macOS window buttons on the left")
            GlassSwitch { checked: appRoot.macWindowControls; onToggled: appRoot.macWindowControls = checked }
        }
        // As on macOS: the window buttons turn grey while another window is active.
        SettingsRow {
            visible: appRoot.trafficLights
            symbol: "circle.lefthalf.filled"; tileColor: "#8E8E93"; title: appRoot.tr("Grey window buttons when inactive")
            GlassSwitch { checked: appRoot.greyInactiveWindowButtons; onToggled: appRoot.greyInactiveWindowButtons = checked }
        }
        SettingsRow {
            last: true
            visible: appRoot.customWindowChrome
            symbol: "circle.lefthalf.filled"; tileColor: "#636366"; title: appRoot.tr("Grey window when inactive")
            GlassSwitch { checked: appRoot.greyInactiveWindow; onToggled: appRoot.greyInactiveWindow = checked }
        }
    }
}
