// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// A glass button of the Download and project pages: round with a symbol and a hint, or with a
// label. On macOS AppKit draws the glass.
GlassPane {
    id: toolbarButton
    property string symbol: ""
    property string label: ""
    property alias labelFont: labelText.font
    property string hint: ""
    property string name: label || hint
    // Switched on: filled and drawn in the accent colour.
    property bool on: false
    // Off: a tap does nothing.
    property bool ready: true
    // The symbol turns, as long as something loads.
    property bool turning: false
    signal tapped()
    objectName: "editorGlassControl"
    materialRole: "button"
    color: macWindowMetrics.nativeGlassDock ? "transparent"
           : on ? Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.3)
           : appRoot.darkMode ? "#0CFFFFFF" : "#35FFFFFF"
    border.width: macWindowMetrics.nativeGlassDock ? 0 : 1
    edgeGlow: !macWindowMetrics.nativeGlassDock
    Layout.preferredWidth: appRoot.downloadControlHeight; Layout.preferredHeight: appRoot.downloadControlHeight
    radius: appRoot.downloadControlRadius
    SymbolImage {
        id: glyph
        visible: !!toolbarButton.symbol
        anchors.centerIn: parent
        width: 18; height: 18
        sourceSize.width: 36; sourceSize.height: 36
        symbol: toolbarButton.symbol; tint: toolbarButton.on ? appRoot.accentLabel : appRoot.barInk
        RotationAnimator on rotation {
            running: toolbarButton.turning && toolbarButton.visible && !glassTuning.reducedMotion
            from: 0; to: 360; duration: 900; loops: Animation.Infinite
            onRunningChanged: if (!running) glyph.rotation = 0
        }
    }
    GlassText { id: labelText; visible: !!text; anchors.centerIn: parent; text: toolbarButton.label; color: appRoot.ink }
    HoverHandler { id: hover; enabled: !!toolbarButton.symbol; cursorShape: Qt.PointingHandCursor }
    // Takes the press, ready or not: the cards scrolled on under the bar would get it as well.
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: if (toolbarButton.ready) toolbarButton.tapped() }
    Accessible.role: Accessible.Button
    Accessible.name: toolbarButton.name
    Loader {
        active: !!toolbarButton.hint
        sourceComponent: GlassHint { target: toolbarButton; text: toolbarButton.hint; wanted: hover.hovered && toolbarButton.visible }
    }
}
