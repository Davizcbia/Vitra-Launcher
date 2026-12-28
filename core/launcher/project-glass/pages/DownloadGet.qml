// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// What a card's or row's Download button shows and does (downloadPressed): the label, or a
// stop square, the progress and a fill behind them while it installs.
GlassPane {
    id: getButton
    property var entry: null
    property bool installed: false
    property color labelColor: "white"
    property color fill: "#40FFFFFF"
    property real fontSize: 13
    property alias pressed: getTap.pressed
    property alias hovered: getHover.hovered
    readonly property var job: appRoot.quickJob(entry)
    readonly property bool working: !!job && job.state === "installing"
    liquidGlass: false; border.width: 0; edgeGlow: false
    radius: height / 2
    Rectangle {
        visible: getButton.working
        height: parent.height; radius: height / 2; color: getButton.fill
        width: Math.max(height, parent.width * (getButton.working ? getButton.job.progress : 0))
        Behavior on width { enabled: getButton.working && !glassTuning.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    Row {
        anchors.centerIn: parent; spacing: 5
        SymbolImage { visible: getButton.working; width: 9; height: 9; anchors.verticalCenter: parent.verticalCenter; symbol: "stop.fill"; tint: getButton.labelColor }
        GlassText {
            text: getButton.working ? Math.round(getButton.job.progress * 100) + "%"
                  : getButton.job && (getButton.job.state === "waiting" || getButton.job.state === "finding") ? appRoot.tr("Waiting…")
                  : getButton.job && getButton.job.state === "failed" ? appRoot.tr("Retry")
                  : getButton.installed ? appRoot.tr("Version…") : appRoot.tr("Download")
            color: getButton.labelColor; font.pixelSize: getButton.fontSize; font.bold: true
        }
    }
    HoverHandler { id: getHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: getTap; margin: inputMode.touch ? 9 : 0; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: appRoot.downloadPressed(getButton.entry, getButton.installed) }
    // Made only when there is something to say: a hint per card made every card heavier.
    Loader {
        active: !!getButton.job && getButton.job.state === "failed"
        sourceComponent: GlassHint { target: getButton; text: getButton.job ? getButton.job.message : ""; wanted: getHover.hovered && getButton.visible }
    }
    Accessible.role: Accessible.Button
    Accessible.name: getButton.working ? appRoot.tr("Stop installing, ") + Math.round(getButton.job.progress * 100) + "%" : getButton.installed ? appRoot.tr("Version…") : appRoot.tr("Download")
}
