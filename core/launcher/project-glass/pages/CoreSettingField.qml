// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Single-line field of a core (Prism) setting.
SettingsField {
    property string key: ""
    property string fallback: ""
    source: String(appRoot.core(key) || fallback)
    onCommitted: function(value) { appRoot.setCore(key, value) }
}
