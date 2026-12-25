// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

AlertSheet {
    id: saveGlassPresetPopup
    title: appRoot.tr("Save Liquid Glass preset")
    message: appRoot.tr("Saves the current Liquid Glass parameters. While a preset is chosen, themes do not change Liquid Glass.")
    answer: appRoot.tr("Save preset"); ready: !!view && view.ready
    onAccepted: view.save()
    fields: Column {
        id: glassPresetForm
        readonly property string name: glassPresetName.text.trim()
        // The preset list's own two entries, and the mark that stands for "Keep current".
        readonly property bool reserved: ["custom", appRoot.tr("Follow theme"), appRoot.tr("Keep current")].indexOf(name) >= 0
        function begin() { glassPresetName.text = appRoot.glassPresetIndex(appRoot.glassPresetChoice) >= 0 ? appRoot.glassPresetChoice : ""; glassPresetName.forceActiveFocus() }
        readonly property bool ready: name.length > 0 && !reserved
        function save() { if (!name.length || reserved) return; appRoot.saveGlassPreset(name); saveGlassPresetPopup.close() }
        spacing: 10
        GroupField {
            id: glassPresetName; width: parent.width; maximumLength: 60; placeholderText: appRoot.tr("Preset name")
            Keys.onReturnPressed: glassPresetForm.save()
        }
        GlassText {
            width: parent.width; visible: glassPresetForm.reserved || appRoot.glassPresetIndex(glassPresetForm.name) >= 0
            text: glassPresetForm.reserved ? appRoot.tr("This name is already used by the launcher. Choose another one.") : appRoot.tr("A preset with this name exists and will be replaced.")
            color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.Wrap
        }
    }
}
