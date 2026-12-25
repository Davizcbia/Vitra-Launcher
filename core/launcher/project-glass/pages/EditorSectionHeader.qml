// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

Item {
    id: sectionHeader
    // In English: translated where it is shown.
    property string title: ""
    property string actionText: ""
    signal triggered()
    default property alias controls: headerContents.data
    Layout.fillWidth: true
    implicitHeight: 44
    Rectangle {
        objectName: "editorGlassControl"
        property string materialRole: "sectionHeader"
        readonly property string headerTitle: appRoot.tr(sectionHeader.title)
        readonly property string headerActionText: sectionHeader.actionText
        readonly property bool headerLog: sectionHeader.title === "Minecraft Log"
        readonly property bool keepUpdating: editor.logKeepUpdating
        readonly property bool wrapLines: editor.logWrapLines
        signal nativeKeep(bool value)
        signal nativeWrap(bool value)
        signal nativeCopy()
        signal nativeRefresh()
        onNativeKeep: function(value){editor.logKeepUpdating=value}
        onNativeWrap: function(value){editor.logWrapLines=value}
        onNativeCopy: macWindowMetrics.copyText(editor.log)
        onNativeRefresh: editor.refresh()
        signal nativeAction()
        onNativeAction: sectionHeader.triggered()
        // The native mask rounds only the outside top corners.
        x: -16; y: -16; width: parent.width+32; height: parent.height+16
        radius: 24
        // On Windows the enclosing pane's Liquid Glass shows through.
        color: macWindowMetrics.nativeGlassDock || appRoot.liquidGlass ? "transparent" : appRoot.glassStrong
        Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 24; color: parent.color }
    }
    RowLayout {
        id: headerContents
        visible: !macWindowMetrics.nativeGlassDock
        anchors.fill: parent; anchors.bottomMargin: 10; spacing: 12
        GlassText { text: appRoot.tr(sectionHeader.title); color: appRoot.ink; font.pixelSize: 20; font.bold: true; Layout.fillWidth: true }
    }
    // Same insets as the pane content below it.
    Rectangle { visible: !macWindowMetrics.nativeGlassDock; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: appRoot.darkMode ? "#2EFFFFFF" : "#26000000" }
}
