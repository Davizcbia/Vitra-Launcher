// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

GlassPane {
    id: searchDock
    // Used from outside.
    property alias searchHover: searchHover
    property alias searchToggle: searchToggle
    property alias searchInput: searchInput
    objectName: "launcherSearch"
    primaryGlass: true
    color: macWindowMetrics.nativeGlassDock ? "transparent" : appRoot.materialTint
    edgeGlow: false; border.width: 0
    visible: appRoot.activePage === "Launch" && (appRoot.searchExpanded || appRoot.sidebarProgress > 0.55)
    z: 75
    readonly property bool sidebarDestination: appRoot.sidebarProgress >= 0.5
    opacity: sidebarDestination
             ? Math.max(0, Math.min(1, (appRoot.sidebarProgress - 0.60) / 0.25))
             : Math.max(0, Math.min(1, (0.40 - appRoot.sidebarProgress) / 0.25))
    enabled: opacity > 0.95
    // Grouped layouts have no canvas zoom: the grouping selector and Reset
    // join the search field's row, before Cancel (with and without the sidebar).
    readonly property bool merged: appRoot.searchExpanded && appRoot.groupedLayoutEnabled && !macWindowMetrics.nativeGlassDock
    readonly property real rowHeight: macWindowMetrics.nativeGlassDock ? 40 : 44
    // Selector (≥ 150) + Reset in the row.
    readonly property real inlineWidth: merged ? 206 : 0
    x: sidebarDestination ? appRoot.width-width-22 : (appRoot.width-width)/2
    y: sidebarDestination ? sidebar.contentTop+(42-rowHeight)/2+appRoot.captionInset*0.5 : topBar.y+topBar.height+10
    width: appRoot.searchExpanded ? Math.min(macWindowMetrics.nativeGlassDock ? 568 : 460 + inlineWidth * 0.6,Math.max(macWindowMetrics.nativeGlassDock ? 180 : 240,appRoot.width-appRoot.contentLeft-70-(appRoot.cardSizeEditing?178:0))) : (macWindowMetrics.nativeGlassDock ? 40 : 44)
    height: rowHeight; radius: rowHeight/2
    HoverHandler { id: searchHover }
    PointHandler { id: searchPress; target:null }
    scale: !appRoot.searchExpanded && !glassTuning.reducedMotion ? (searchPress.active ? 1.07 : searchHover.hovered ? 1.025 : 1) : 1
    Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration:180; easing.type:Easing.OutBack; easing.overshoot:0.6 } }
    Behavior on width { enabled: !glassTuning.reducedMotion && !sidebarResizeHandle.pressed && (appRoot.sidebarProgress<=0 || appRoot.sidebarProgress>=1); NumberAnimation { duration:320; easing.type:Easing.OutCubic } }
    // Clicks, double-clicks and wheel on the open pane stay on it: tap
    // handlers do not stop a press, which reached the cards underneath
    // (a double-click there launched an instance).
    MouseArea {
        anchors.fill: parent
        enabled: appRoot.searchExpanded
        acceptedButtons: Qt.AllButtons
        onWheel: function(wheel) { wheel.accepted = true }
    }
    Item {
        id: searchToggle
        x:0; y:0; width:44; height:44
        opacity: macWindowMetrics.nativeGlassDock ? 0 : 1
        SymbolImage { anchors.centerIn:parent; width:21; height:21; symbol:"magnifyingglass" }
        TapHandler { enabled:!appRoot.searchExpanded && !macWindowMetrics.nativeGlassDock; onTapped:appRoot.toggleSearch() }
    }
    TextField {
        id:searchInput
        objectName:"launcherSearchInput"
        visible:appRoot.searchExpanded && !macWindowMetrics.nativeGlassDock
        x:42; y:4; height:36; width:Math.max(0,parent.width-142-searchDock.inlineWidth)
        text:appRoot.searchText; onTextEdited:appRoot.searchText=text
        placeholderText:appRoot.tr("Search instances"); placeholderTextColor:appRoot.muted
        color:appRoot.ink; font.pixelSize:14; background:null; selectByMouse:true
        leftPadding:0; rightPadding:4
        Keys.onEscapePressed:{focus=false;appRoot.searchExpanded=false}
    }
    Item {
        visible:appRoot.searchExpanded && !macWindowMetrics.nativeGlassDock
        x:parent.width-98-searchDock.inlineWidth; width:30; height:44
        SymbolImage { anchors.centerIn:parent; width:13; height:13; symbol:"xmark"; tint:appRoot.muted; visible:appRoot.searchText.length>0 }
        TapHandler { enabled:appRoot.searchText.length>0; onTapped:{appRoot.searchText="";searchInput.forceActiveFocus()} }
    }
    GlassText {
        visible:appRoot.searchExpanded && !macWindowMetrics.nativeGlassDock
        anchors.right:parent.right; anchors.rightMargin:14; y:(searchDock.rowHeight-height)/2
        text:appRoot.tr("Cancel"); color:appRoot.ink; font.pixelSize:13
        TapHandler { onTapped:{appRoot.searchExpanded=false;searchInput.focus=false} }
    }
    GlassPane {
        id:searchAccessories
        objectName:"searchAccessories"
        visible:appRoot.searchExpanded && !macWindowMetrics.nativeGlassDock
        // Its own Liquid Glass pane below the field; merged, it sits in the
        // field's row before Cancel. (Beside the field, not on it: no plain blur.)
        plainBlurOnGlass:false
        liquidGlass:!searchDock.merged
        color:searchDock.merged ? "transparent" : appRoot.glass
        x:searchDock.merged ? parent.width-70-searchDock.inlineWidth : 0
        y:searchDock.merged ? (searchDock.rowHeight-height)/2 : parent.height+8
        width:searchDock.merged ? searchDock.inlineWidth : parent.width; height:searchDock.merged ? 36 : 48; radius:searchDock.merged ? 18 : 24
        border.width:0; edgeGlow:false
        // Outside the dock's own area when separate: block here too.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: function(wheel) { wheel.accepted = true }
        }
        RowLayout {
            anchors.fill:parent; anchors.leftMargin:searchDock.merged ? 0 : 12; anchors.rightMargin:searchDock.merged ? 4 : 14; spacing:8
            GlassSelect {
                id:sortCombo
                // Room for the longest method ("Minecraft version").
                Layout.fillWidth:true; Layout.minimumWidth:150; Layout.preferredHeight:32; controlHeight:32
                options:["Off","Smart","Minecraft version","Mod loader","Installed status","Custom"]
                selected:appRoot.groupingMethod; onChosen:function(value){appRoot.groupingMethod=value}
            }
            // Canvas zoom only: grouped layouts do not zoom.
            GlassSlider {
                id:zoomSlider
                visible:!appRoot.groupedLayoutEnabled
                Layout.fillWidth:true; Layout.minimumWidth:90; Layout.maximumWidth:170; Layout.preferredWidth:170; Layout.preferredHeight:32
                thumbScale:0.6; from:0.55; to:1.65; value:appRoot.zoom; onMoved:appRoot.zoom=value
            }
            // Double-click to type a zoom (55–165 %).
            Item {
                visible:!appRoot.groupedLayoutEnabled
                Layout.preferredWidth:40; Layout.preferredHeight:32
                GlassText {
                    anchors.fill:parent; visible:!zoomInput.visible
                    horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter
                    text:Math.round(appRoot.zoom*100)+"%"; color:appRoot.ink; font.pixelSize:11
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onDoubleClicked: { zoomInput.text=String(Math.round(appRoot.zoom*100)); zoomInput.visible=true; zoomInput.forceActiveFocus(); zoomInput.selectAll() }
                    }
                }
                TextField {
                    id:zoomInput
                    visible:false
                    anchors.verticalCenter:parent.verticalCenter; width:parent.width; height:24
                    leftPadding:4; rightPadding:4; topPadding:0; bottomPadding:0
                    horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter
                    color:appRoot.ink; font.pixelSize:11; selectByMouse:true
                    validator:IntValidator { bottom:1; top:999 }
                    inputMethodHints:Qt.ImhDigitsOnly
                    background:Rectangle { radius:6; color:appRoot.darkMode ? "#26FFFFFF" : "#26000000"; border.width:1; border.color:appRoot.accent }
                    function apply() {
                        var value=parseInt(text)
                        if(!isNaN(value))appRoot.zoom=Math.max(0.55,Math.min(1.65,value/100))
                        visible=false
                    }
                    onAccepted: apply()
                    onActiveFocusChanged: if(!activeFocus && visible)apply()
                    Keys.onEscapePressed: visible=false
                }
            }
            GlassText { text:appRoot.tr("Reset"); color:appRoot.ink; font.pixelSize:12; MouseArea { anchors.fill:parent; anchors.margins:-6; cursorShape:Qt.PointingHandCursor; onClicked:{appRoot.resetCanvas();appRoot.searchText=""} } }
        }
    }
}
