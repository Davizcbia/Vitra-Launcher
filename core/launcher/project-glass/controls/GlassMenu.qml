// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Context menu. macOS keeps the system menu (Popup.Native); elsewhere the
// menu is an in-window item drawn like the macOS 27 one: a
// 250 pt panel of the blurred page with a 13 pt radius, 5 pt padding, 24 pt
// items with a checkmark column, accent highlight with white text, submenu
// chevrons and hairline separators aligned with the titles.
Menu {
    id: glassMenu
    popupType: Qt.platform.os === "osx" ? Popup.Native : Popup.Item
    padding: 5
    margins: 8
    overlap: 6
    implicitWidth: 250
    // Hides this submenu's row. `visible` would open the menu itself.
    property bool rowHidden: false
    delegate: GlassMenuItem { }
    background: MenuPanel { open: glassMenu.visible }
}
