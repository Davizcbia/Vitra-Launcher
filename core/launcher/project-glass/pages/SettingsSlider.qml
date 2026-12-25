// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// A setting with a slider: its row with the value, and the slider under it, its
// ends named (macOS Accessibility style). `ticks` are the values it snaps to.
Column {
    id: settingsSlider
    property alias symbol: sliderRow.symbol
    property alias tileColor: sliderRow.tileColor
    property alias title: sliderRow.title
    property alias valueText: sliderRow.value
    property string lowLabel: ""
    property string highLabel: ""
    property real from: 0
    property real to: 1
    property real stepSize: 0.01
    property var ticks: []
    property real value: 0
    property bool last: false
    signal moved(real value)
    // The block below sees no sibling after it: whether a separator follows is known here.
    readonly property bool settingsGroupContinues: !last && appRoot.settingsContentFollows(settingsSlider)
    width: parent ? parent.width : 0
    SettingsRow { id: sliderRow }
    SettingsBlock {
        last: settingsSlider.last
        RowLayout {
            width: parent.width; spacing: 12
            GlassText { visible: text.length > 0; text: settingsSlider.lowLabel; color: appRoot.muted; font.pixelSize: 12 }
            GlassSlider {
                Layout.fillWidth: true; from: settingsSlider.from; to: settingsSlider.to; stepSize: settingsSlider.stepSize
                tickValues: settingsSlider.ticks
                value: settingsSlider.value
                onMoved: settingsSlider.moved(snapToTick(value))
            }
            GlassText { visible: text.length > 0; text: settingsSlider.highLabel; color: appRoot.muted; font.pixelSize: 12 }
        }
    }
}
