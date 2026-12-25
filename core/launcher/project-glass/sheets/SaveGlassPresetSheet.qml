// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

LazySheet {
    id: saveGlassPresetPopup
    width: Math.min(440,appRoot.width-48); height: contentItem.implicitHeight+48
    popupType: Popup.Item; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    body: Column {
        id: glassPresetForm
        readonly property string name: glassPresetName.text.trim()
        // The preset list's own two entries, and the mark that stands for "Keep current".
        readonly property bool reserved: ["custom", appRoot.tr("Follow theme"), appRoot.tr("Keep current")].indexOf(name) >= 0
        function begin() { glassPresetName.text = appRoot.glassPresetIndex(appRoot.glassPresetChoice) >= 0 ? appRoot.glassPresetChoice : ""; glassPresetName.forceActiveFocus() }
        function save() { if (!name.length || reserved) return; appRoot.saveGlassPreset(name); saveGlassPresetPopup.close() }
        spacing: 14
        GlassText { text: appRoot.tr("Save Liquid Glass preset"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
        GlassText { width: parent.width; text: appRoot.tr("Saves the current Liquid Glass parameters. While a preset is chosen, themes do not change Liquid Glass."); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        GroupField {
            id: glassPresetName; width: parent.width; maximumLength: 60; placeholderText: appRoot.tr("Preset name")
            Keys.onReturnPressed: glassPresetForm.save()
        }
        GlassText {
            width: parent.width; visible: glassPresetForm.reserved || appRoot.glassPresetIndex(glassPresetForm.name) >= 0
            text: glassPresetForm.reserved ? appRoot.tr("This name is already used by the launcher. Choose another one.") : appRoot.tr("A preset with this name exists and will be replaced.")
            color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.Wrap
        }
        RowLayout {
            width: parent.width; spacing: 10
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: saveGlassPresetPopup.close() }
            ConnectionButton { primary: true; text: appRoot.tr("Save preset"); enabled: glassPresetForm.name.length > 0 && !glassPresetForm.reserved; onClicked: glassPresetForm.save() }
        }
    }
}
