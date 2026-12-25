// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Single-line field of a setting. It shows `source` while it is not being typed in,
// and saves what was typed a second after the last key, or at once when it loses the
// focus. A value nobody touched is not written back: the shown one may be a fallback.
GroupField {
    id: settingsField
    property string source: ""
    property bool edited: false
    signal committed(string value)
    function save() {
        saveDelay.stop()
        if (!edited || !acceptableInput) return
        edited = false
        committed(text)
    }
    selectByMouse: true
    onTextEdited: { edited = true; saveDelay.restart() }
    onEditingFinished: save()
    onAccepted: focus = false
    onActiveFocusChanged: if (!activeFocus) { saveDelay.stop(); edited = false }
    Timer { id: saveDelay; interval: 1000; onTriggered: settingsField.save() }
    Binding on text { when: !settingsField.activeFocus; value: settingsField.source; restoreMode: Binding.RestoreNone }
}
