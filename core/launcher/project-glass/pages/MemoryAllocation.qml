// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import ProjectGlass

ColumnLayout {
    id: memoryControl
    property int allocation: 4096
    // Whose memory this is; empty: the default of all instances.
    property string instanceKey: ""
    signal committed(int value, string key)
    spacing: 10
    // A value being dragged (-1: none) or typed, and whom it was set for. It is committed once, at
    // its end: a commit writes files, and a low value on the way would lower the minimum memory.
    property int dragged: -1
    property string typed: ""
    property string target: ""
    readonly property int shown: dragged >= 0 ? dragged : allocation
    function finish() {
        commitTimer.stop()
        var value = dragged >= 0 ? dragged : typed.length ? appRoot.clampMemory(typed) : -1
        dragged = -1; typed = ""
        if (value >= 0 && appRoot.memoryLimitMiB >= 512) committed(value, target)
    }
    function release() {
        finish()
        memoryField.focus = false
        // Lets go of a slider still held: it belongs to the instance shown before.
        memoryInput.enabled = false; memoryInput.enabled = true
    }
    onInstanceKeyChanged: release()
    onVisibleChanged: if (!visible) release()
    Connections {
        target: appRoot
        function onClosing() { memoryControl.finish() }
    }
    // The first digits of a longer number are not a value yet.
    Timer { id: commitTimer; interval: 800; onTriggered: if (memoryControl.dragged >= 0 || Number(memoryControl.typed) >= 512) memoryControl.finish() }
    // macOS storage bar: a capsule. clip only cuts a rectangle, and the
    // continuous-corner clip did not match the bar's own circular end, so
    // every segment is masked by one capsule shape instead.
    Rectangle {
        id: memoryBar
        Layout.fillWidth: true; Layout.preferredHeight: 16; radius: 8
        color: appRoot.darkMode ? "#33FFFFFF" : "#1F000000"
        layer.enabled: true; layer.smooth: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: memoryBarMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
        Rectangle { id: memoryBarMask; anchors.fill: parent; radius: parent.radius; visible: false; layer.enabled: true }
        readonly property real total: Math.max(1, appRoot.systemMemory.totalMiB || 1)
        Rectangle { height: parent.height; width: parent.width * Math.min(1,(appRoot.systemMemory.usedMiB || 0)/parent.total); color: "#8E8E93" }
        Rectangle { height: parent.height; x: parent.width * Math.min(1,(appRoot.systemMemory.usedMiB || 0)/parent.total)
            width: parent.width * Math.min(appRoot.memoryLimitMiB,memoryControl.shown)/parent.total; color: appRoot.accent }
    }
    RowLayout {
        id: memoryInput
        GlassSlider { Layout.fillWidth: true; enabled: appRoot.memoryLimitMiB >= 512
            from: Math.min(512, appRoot.memoryLimitMiB); to: Math.max(from,appRoot.memoryLimitMiB); stepSize: 128
            value: Math.min(memoryControl.shown,appRoot.memoryLimitMiB)
            onMoved: {
                memoryControl.dragged = appRoot.clampMemory(value); memoryControl.target = memoryControl.instanceKey
                if (pressed) commitTimer.stop(); else commitTimer.restart()
            }
            onPressedChanged: if (!pressed) memoryControl.finish() }
        // The limit follows live free memory, so a plain text binding was
        // re-evaluated mid-typing and reset the field. It follows the
        // slider only while not focused; the value is clamped on commit
        // (not by the validator, whose moving bound rejected keystrokes).
        // Only what was typed is committed: the text itself is clamped to the
        // memory free right now, and leaving the field stored that.
        GroupField { id: memoryField; Layout.preferredWidth: 100; enabled: appRoot.memoryLimitMiB >= 512
            selectByMouse: true
            validator: IntValidator { bottom: 0; top: 1048576 }
            onTextEdited: { memoryControl.typed = text; memoryControl.target = memoryControl.instanceKey; commitTimer.restart() }
            onAccepted: focus=false
            Keys.onEscapePressed: { memoryControl.typed = ""; focus = false }
            onEditingFinished: memoryControl.finish()
            Binding on text { when: !memoryField.activeFocus; value: String(appRoot.clampMemory(memoryControl.shown)); restoreMode: Binding.RestoreNone } }
    }
    // Legend with colour dots, as under the macOS storage bar.
    Row {
        spacing: 14
        Repeater {
            model: [{label: appRoot.tr("Used"), color: "#8E8E93"}, {label: appRoot.tr("Allocation"), color: appRoot.accent}, {label: appRoot.tr("Remaining"), color: appRoot.darkMode ? "#33FFFFFF" : "#1F000000"}]
            delegate: Row {
                required property var modelData
                spacing: 6
                Rectangle { width: 8; height: 8; radius: 4; color: modelData.color; anchors.verticalCenter: parent.verticalCenter }
                GlassText { text: modelData.label; color: appRoot.muted; font.pixelSize: 11 }
            }
        }
    }
}
