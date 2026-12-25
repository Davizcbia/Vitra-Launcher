// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// App Store "Get" button: an accent capsule that becomes a determinate
// progress ring with a stop square while prismBridge installs.
Item {
    id: installButton
    property bool ready: true
    readonly property bool busy: prismBridge.installing
    signal install()
    implicitWidth: busy ? 34 : 92
    implicitHeight: 34
    Behavior on implicitWidth { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Accessible.role: Accessible.Button
    Accessible.name: busy ? appRoot.tr("Stop installing, ") + Math.round(prismBridge.installProgress * 100) + "%" : appRoot.tr("Install")
    GlassPane {
        objectName: "editorGlassControl"
        materialRole: "button"
        anchors.fill: parent; radius: height / 2
        opacity: installButton.busy ? 0 : (installButton.ready ? 1 : 0.45)
        Behavior on opacity { NumberAnimation { duration: 160 } }
        color: macWindowMetrics.nativeGlassDock ? "transparent" : appRoot.primaryFill(installTap.pressed, installHover.hovered)
        border.width: 0; edgeGlow: false
        ButtonRim { visible: appRoot.customWindowChrome; primary: true }
        GlassText {
            anchors.centerIn: parent
            text: appRoot.tr("Install")
            color: macWindowMetrics.nativeGlassDock ? appRoot.ink : appRoot.accentButtonText
            font.pixelSize: 13
        }
    }
    Canvas {
        id: installRing
        anchors.right: parent.right; width: height; height: parent.height
        visible: installButton.busy
        readonly property real progress: prismBridge.installProgress
        readonly property color ink: appRoot.accent
        readonly property color track: appRoot.darkMode ? "#33FFFFFF" : "#26000000"
        onProgressChanged: requestPaint()
        onInkChanged: requestPaint()
        onTrackChanged: requestPaint()
        onVisibleChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d"), r = width / 2 - 2
            ctx.reset(); ctx.lineWidth = 3; ctx.lineCap = "round"
            ctx.strokeStyle = track
            ctx.beginPath(); ctx.arc(width / 2, height / 2, r, 0, Math.PI * 2); ctx.stroke()
            if (progress > 0) {
                ctx.strokeStyle = ink
                ctx.beginPath(); ctx.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, progress)); ctx.stroke()
            }
        }
        SymbolImage { anchors.centerIn: parent; width: 14; height: 14; symbol: installButton.busy ? "stop.fill" : ""; tint: appRoot.accent }
    }
    HoverHandler { id: installHover; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        id: installTap
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: if (installButton.busy && prismBridge.batchWaits) batchSheet.open(); else if (installButton.busy) prismBridge.cancelInstall(); else if (installButton.ready) installButton.install()
    }
}
