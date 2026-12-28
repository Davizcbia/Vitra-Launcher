// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A hover hint on Liquid Glass (the download toolbar's round buttons): a
// small capsule under its button, in front of everything, after a moment.
Item {
    id: hint
    property Item target: null
    property string text: ""
    property bool wanted: false
    property bool shown: false
    parent: appRoot.contentItem
    z: 500
    width: hintLabel.implicitWidth + 24
    height: 28
    visible: opacity > 0.01
    opacity: shown ? 1 : 0
    scale: shown ? 1 : 0.9
    transformOrigin: Item.Top
    Behavior on opacity { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
    function place() {
        if (!target) return
        var p = target.mapToItem(parent, target.width / 2, target.height)
        x = Math.round(Math.max(8, Math.min(parent.width - width - 8, p.x - width / 2)))
        y = Math.round(p.y + 8)
    }
    onWantedChanged: {
        if (wanted && inputMode.mouse) showDelay.restart()
        else { showDelay.stop(); shown = false }
    }
    // Made by the pointer that wants it (a Loader).
    Component.onCompleted: if (wanted && inputMode.mouse) showDelay.restart()
    Timer { id: showDelay; interval: 450; onTriggered: { hint.place(); hint.shown = true } }
    GlassPane {
        anchors.fill: parent
        objectName: "editorGlassControl"
        property string materialRole: "button"
        color: appRoot.darkMode ? "#1AFFFFFF" : "#59FFFFFF"
        border.width: 1
        radius: height / 2
        subtle: true
    }
    GlassText {
        id: hintLabel
        anchors.centerIn: parent
        text: hint.text
        color: appRoot.ink
        font.pixelSize: 12
    }
}
