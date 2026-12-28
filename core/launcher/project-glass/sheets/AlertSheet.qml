// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// A question with two answers, as iOS 26 asks it, measured on its screenshots: the title and a line about
// it 28 in from the left, below them two capsules of one width and one grey, 15 in and 8 apart; only the red
// of the word says what cannot be taken back. It comes as a drop out of what was pressed and goes back
// there, and only an answer closes it. More can stand between (a name to type): `fields`.
GlassSheet {
    id: alertSheet
    property string title: ""
    property string message: ""
    property string answer: ""
    property bool destructive: false
    property bool ready: true
    property Component fields: null
    readonly property Item view: fieldLoader.item
    signal accepted()
    width: Math.min(alertSheet.fields ? 360 : 320, appRoot.width - 48)
    padding: 15; topPadding: 24; bottomPadding: 16
    pulls: false
    readonly property bool drops: !drop.still && popupType === Popup.Item
    DropMotion { id: drop; panelWidth: alertSheet.width; panelHeight: alertSheet.height; corner: 36 }
    // (In the coordinates of the window; nothing was pressed: out of its own middle.)
    function aim() {
        var at = inputMode.pressed(), here = parent.mapToItem(null, x, y)
        drop.source = at.x < 0 ? Qt.rect(width / 2 - 12, height / 2 - 12, 24, 24) : Qt.rect(at.x - here.x - 12, at.y - here.y - 12, 24, 24)
    }
    enter: drops ? dropOut : still ? null : comeForward
    exit: drops ? goBack : still ? null : goBackIn
    readonly property Transition dropOut: Transition {
        SequentialAnimation {
            ScriptAction { script: { alertSheet.aim(); drop.begin(true) } }
            NumberAnimation { target: drop; property: "clock"; from: 0; to: 1; duration: drop.openMs }
            ScriptAction { script: drop.settle() }
        }
    }
    readonly property Transition goBack: Transition {
        SequentialAnimation {
            ScriptAction { script: drop.begin(false) }
            NumberAnimation { target: drop; property: "clock"; from: 0; to: 1; duration: drop.closeMs }
            ScriptAction { script: drop.settle() }
        }
    }
    background: MenuPanel { open: alertSheet.visible; radius: 36; bloom: drop }
    // Its fields are made when it first opens.
    property bool made: false
    onAboutToShow: made = true
    onVisibleChanged: if (visible && view && view.begin) view.begin() // Not onOpened: that waits for the animation.
    function agree() { if (ready && !leaving) accepted() }
    contentItem: ColumnLayout {
        spacing: 5
        opacity: drop.busy ? drop.clear : 1
        transform: Matrix4x4 { matrix: drop.matrixAt(alertSheet.leftPadding, alertSheet.topPadding) }
        layer.enabled: drop.busy; layer.smooth: true
        layer.effect: DropMotion.Contents { bloom: drop; atX: alertSheet.leftPadding; atY: alertSheet.topPadding }
        GlassText { Layout.fillWidth: true; Layout.leftMargin: 13; Layout.rightMargin: 13; text: alertSheet.title; color: appRoot.ink; font.pixelSize: 18; font.bold: true; wrapMode: Text.Wrap }
        GlassText { visible: text.length > 0; Layout.fillWidth: true; Layout.leftMargin: 13; Layout.rightMargin: 13; text: alertSheet.message; color: appRoot.ink; opacity: 0.66; font.pixelSize: 15; lineHeight: 1.12; wrapMode: Text.Wrap }
        Loader { id: fieldLoader; visible: alertSheet.fields !== null; active: alertSheet.made && alertSheet.fields !== null; Layout.fillWidth: true; Layout.topMargin: 8; sourceComponent: alertSheet.fields }
        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: 15; spacing: 8; uniformCellSizes: true
            AlertButton { text: appRoot.tr("Cancel"); onClicked: alertSheet.close() }
            AlertButton { text: alertSheet.answer; enabled: alertSheet.ready; destructive: alertSheet.destructive; onClicked: alertSheet.agree() }
        }
    }
}
