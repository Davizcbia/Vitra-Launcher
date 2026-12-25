// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// A question with two answers, as iOS asks it: the title and a line about it on the left, below
// them two buttons of one width. What cannot be taken back is red. More can stand between
// (a name to type): `fields`.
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
    width: Math.min(alertSheet.fields ? 380 : 340, appRoot.width - 48)
    padding: 18
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    // Its fields are made when it first opens.
    property bool made: false
    onAboutToShow: made = true
    onOpened: if (view && view.begin) view.begin()
    contentItem: ColumnLayout {
        spacing: 6
        GlassText { Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12; Layout.topMargin: 6; text: alertSheet.title; color: appRoot.ink; font.pixelSize: 17; font.bold: true; wrapMode: Text.Wrap }
        GlassText { visible: text.length > 0; Layout.fillWidth: true; Layout.leftMargin: 12; Layout.rightMargin: 12; text: alertSheet.message; color: appRoot.muted; font.pixelSize: 14; lineHeight: 1.12; wrapMode: Text.Wrap }
        Loader { id: fieldLoader; visible: alertSheet.fields !== null; active: alertSheet.made && alertSheet.fields !== null; Layout.fillWidth: true; Layout.topMargin: 8; sourceComponent: alertSheet.fields }
        RowLayout {
            Layout.fillWidth: true; Layout.topMargin: 14; spacing: 10; uniformCellSizes: true
            AlertButton { text: appRoot.tr("Cancel"); onClicked: alertSheet.close() }
            AlertButton { text: alertSheet.answer; enabled: alertSheet.ready; destructive: alertSheet.destructive; primary: !alertSheet.destructive; onClicked: alertSheet.accepted() }
        }
    }
}
