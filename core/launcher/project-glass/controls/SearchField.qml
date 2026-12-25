// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// macOS search field (Downloads, Settings): a glass capsule with a leading
// magnifying glass. TextField hides its placeholder while an input method
// composes, so pinyin never overlaps it.
TextField {
    id: searchField
    implicitHeight: appRoot.downloadControlHeight
    leftPadding: 38; rightPadding: 14; font.pixelSize: 13
    readonly property bool onBar: !!background && background.barTone === true
    color: onBar ? appRoot.barInk : appRoot.ink
    placeholderTextColor: onBar ? appRoot.barMuted : appRoot.glassMuted
    selectionColor: appRoot.accent; selectedTextColor: "white"
    SymbolImage {
        x: 14; anchors.verticalCenter: parent.verticalCenter
        width: 15; height: 15; symbol: "magnifyingglass"; tint: searchField.placeholderTextColor
    }
    background: GlassPane {
        objectName: "editorGlassControl"
        property string materialRole:"button"
        color: macWindowMetrics.nativeGlassDock ? "transparent" : prominent ? Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,0.24) : (appRoot.darkMode ? "#0CFFFFFF" : "#35FFFFFF")
        border.width: macWindowMetrics.nativeGlassDock ? 0 : 1
        edgeGlow: !macWindowMetrics.nativeGlassDock; radius: appRoot.downloadControlRadius; subtle: true
    }
}
