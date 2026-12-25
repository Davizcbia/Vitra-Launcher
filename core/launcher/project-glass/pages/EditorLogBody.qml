// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

Flickable {
    id: logViewport
    property string logText: ""
    // Shown while there is no log.
    property string emptyText: ""
    property bool wrapLines: true
    // A log on a hidden tab is not laid out; an empty one is, which frees the text of the last instance.
    readonly property bool wanted: visible || !logText.length
    onLogTextChanged: layOut()
    onEmptyTextChanged: layOut()
    onWantedChanged: layOut()
    Component.onCompleted: layOut()
    property string laidOut: ""
    function layOut() {
        if (!wanted) return
        var next = logText || emptyText
        if (next === laidOut) return
        // A growing log is only added to: laying out half a megabyte each second held up the
        // interface and dropped the selection. Past that size the text is a heading, a cut line
        // and the file's end, so what it shares with the last one is looked for from the third line on.
        var start = next.indexOf("\n", next.indexOf("\n") + 1) + 1
        var shift = laidOut.length < 1000000 ? laidOut.indexOf(next.substr(start, 2000)) : -1
        var shared = shift < 0 ? "" : laidOut.slice(shift)
        if (shared.length >= 2000 && next.startsWith(shared, start)) {
            var added = next.slice(start + shared.length)
            logTextArea.insert(logTextArea.length, added)
            laidOut += added
        } else {
            logTextArea.text = next
            laidOut = next
            // Another text: from its start, not from where the shrinking of the last one had got to.
            cancelFlick(); contentY = -topMargin
        }
    }
    Layout.fillWidth: true; Layout.fillHeight: true
    clip: !macWindowMetrics.nativeGlassDock
    contentWidth: width
    contentHeight: logTextArea.height
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    TextArea {
        id: logTextArea
        width: logViewport.width; height: Math.max(implicitHeight, logViewport.height)
        readOnly: true; color: appRoot.ink
        wrapMode: logViewport.wrapLines ? TextEdit.Wrap : TextEdit.NoWrap
        background: null
    }
}
