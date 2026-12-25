// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

GlassPane {
    id:resizeDoneButton
    objectName:"editorGlassControl";materialRole:"button"
    visible:appRoot.cardSizeEditing && appRoot.activePage==="Launch"
    // In the top corner with the other toolbar items, not over the cards:
    // sidebar, left of the search button; compact, beside the account
    // button (top right, or top left under Windows window buttons). The
    // Groups button, when shown, stays next to its anchor.
    readonly property bool sidebarPlace:appRoot.sidebarProgress>=0.5
    readonly property bool groupsShown:groupManagerButton.visible
    readonly property bool accountOnLeft:appRoot.captionWidth>0
    x:sidebarPlace ? (groupsShown ? groupManagerButton.x : searchDock.x)-width-10
      : accountOnLeft ? compactAccountButton.x+compactAccountButton.width+10
      : (groupsShown ? groupManagerButton.x : compactAccountButton.x)-width-10
    y:sidebarPlace ? searchDock.y+(searchDock.rowHeight-height)/2
      : compactAccountButton.y+(compactAccountButton.height-height)/2
    width:Math.max(120,resizeDoneLabel.implicitWidth+40);height:36;radius:18;z:76
    // Accent Liquid Glass, like the dock's Launch button.
    liquidGlass:true
    prominent:appRoot.liquidGlass
    scale:glassTuning.reducedMotion ? 1 : resizeDoneTap.pressed ? 1.06 : resizeDoneTap.containsMouse ? 1.02 : 1
    Behavior on scale { enabled:!glassTuning.reducedMotion; SpringAnimation { spring:4.5; damping:0.32; epsilon:0.002 } }
    color:macWindowMetrics.nativeGlassDock?"transparent":Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,resizeDoneTap.pressed?0.65:0.45)
    border.width:0;edgeGlow:false
    GlassText {id:resizeDoneLabel;anchors.centerIn:parent;text:appRoot.tr("Done resizing");color:"white";font.pixelSize:13;font.bold:true}
    MouseArea {id:resizeDoneTap;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.PointingHandCursor;onClicked:appRoot.cardSizeEditing=false}
}
