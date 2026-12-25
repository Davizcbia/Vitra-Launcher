// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// "Download complete", for a few seconds. It waits for a window that is not
// in front, and while the pointer is on it.
Item {
    id: downloadToast
    objectName: "downloadToast"
    property string name: ""
    property string title: ""
    property bool open: false
    // The timer starts by itself once somebody can see it; one that runs begins again.
    function show(what, heading) { name = what; title = heading || appRoot.tr("Download complete"); open = true; if (toastTimer.running) toastTimer.restart() }
    z: 2002
    x: Math.round(appRoot.noticeCenter - width / 2)
    y: appRoot.noticeTop + (packImportPanel.visible ? packImportPanel.height + 10 : 0) - (glassTuning.reducedMotion ? 0 : 16 * (1 - opacity))
    width: Math.min(appRoot.width - appRoot.contentLeft - 48, 420, toastRow.implicitWidth + 36); height: 60
    opacity: open ? 1 : 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.AlertMessage
    Accessible.name: title + " " + name
    Connections {
        target: prismBridge
        function onDownloadCompleted(name) { if (!batchSheet.shown) downloadToast.show(name) } // The sheet says so itself.
        function onInterfaceFontInstalled() { downloadToast.show(appRoot.tr("Apple-style font (Inter + MiSans)") + " · " + appRoot.tr("Restart to apply")) }
    }
    Timer { id: toastTimer; interval: 4500; running: downloadToast.open && appRoot.active && !toastHover.hovered; onTriggered: downloadToast.open = false }
    FrostPanel { anchors.fill: parent; radius: 20 }
    RowLayout {
        id: toastRow
        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 20; spacing: 12
        Rectangle {
            Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14; color: appRoot.accent
            SymbolImage { anchors.centerIn: parent; width: 15; height: 15; symbol: "checkmark"; tint: appRoot.accentButtonText }
        }
        Column {
            Layout.fillWidth: true; Layout.preferredWidth: Math.ceil(Math.max(toastTitleSize.advanceWidth, toastNameSize.advanceWidth)) + 2; spacing: 2
            TextMetrics { id: toastTitleSize; font: toastTitle.font; text: toastTitle.text }
            TextMetrics { id: toastNameSize; font: toastName.font; text: toastName.text }
            GlassText { id: toastTitle; width: parent.width; text: downloadToast.title; color: appRoot.ink; font.pixelSize: 14; font.weight: Font.DemiBold; elide: Text.ElideRight }
            GlassText { id: toastName; width: parent.width; visible: !!text; text: downloadToast.name; color: appRoot.muted; font.pixelSize: 12; elide: Text.ElideRight; textFormat: Text.PlainText }
        }
    }
    HoverHandler { id: toastHover }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: downloadToast.open = false }
}
