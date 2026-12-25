// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// Multi-line field for long values (JVM arguments), styled like GroupField.
// Follows its source while not focused; saves as SettingsField does.
TextArea {
    id: settingsTextArea
    property string source: ""
    signal committed(string value)
    wrapMode: TextEdit.WrapAnywhere
    font.family: "Consolas"; font.pixelSize: 12
    color: appRoot.ink; selectByMouse: true
    leftPadding: 10; rightPadding: 10; topPadding: 8; bottomPadding: 8
    background: Rectangle {
        radius: 10
        color: appRoot.fieldFill
        border.width: 1
        border.color: settingsTextArea.activeFocus ? appRoot.accent : (appRoot.darkMode ? "#0AFFFFFF" : "#1A000000")
    }
    function save() { saveDelay.stop(); if (text !== source) committed(text) }
    onTextChanged: if (activeFocus) saveDelay.restart()
    onEditingFinished: save()
    Timer { id: saveDelay; interval: 1000; onTriggered: settingsTextArea.save() }
    Binding on text { when: !settingsTextArea.activeFocus; value: settingsTextArea.source; restoreMode: Binding.RestoreNone }
}
