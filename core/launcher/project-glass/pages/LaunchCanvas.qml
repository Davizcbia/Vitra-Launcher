// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import "../CanvasLayout.js" as CanvasLayout

// Full-window canvas: the floating controls never divide the background.
Item {
    id: canvas
    // Used from outside.
    property alias world: world
    anchors.fill: parent
    clip: true
    visible: appRoot.activePage === "Launch"
    MouseArea {
        anchors.fill: parent
        acceptedButtons: appRoot.freeCanvasActive ? Qt.LeftButton|Qt.RightButton : Qt.RightButton
        property point lastPoint:Qt.point(0,0)
        onPressed:function(mouse){lastPoint=Qt.point(mouse.x,mouse.y)}
        onPositionChanged:function(mouse){if(appRoot.freeCanvasActive && pressed && (pressedButtons & Qt.LeftButton)){appRoot.panX+=mouse.x-lastPoint.x;appRoot.panY+=mouse.y-lastPoint.y;lastPoint=Qt.point(mouse.x,mouse.y)}}
        onClicked: function(mouse) { if(mouse.button!==Qt.RightButton)return;var point=mapToItem(appRoot.contentItem,mouse.x,mouse.y);canvasAppearanceMenu.get().popup(point.x,point.y) }
    }
    Item {
        id: world
        visible: !appRoot.hasInstanceGroups
        readonly property var currentPanLimits: CanvasLayout.panLimits(Object.values(appRoot.cardPlaces),appRoot.zoom,originX,originY,
            {left:(macWindowMetrics.nativeSidebar?24:appRoot.contentLeft+24)-80,
             top:(appRoot.sidebarProgress>0.5?appRoot.sidebarPageWindowTop:appRoot.compactPageTop)-80,
             right:canvas.width+56,bottom:canvas.height-32},{x:32,y:180})
        onCurrentPanLimitsChanged:canvasBoundsSettle.restart()
        readonly property real originX:(canvas.width+appRoot.contentLeft)/2
        x:originX+appRoot.panX
        readonly property real layoutTop: !appRoot.hasInstanceGroups && appRoot.canvasCards.length ? Math.min.apply(null,CanvasLayout.spread(appRoot.canvasCards.length,24).map(function(rect){return rect.y})) : 0
        readonly property real originY:(canvas.height/2-appRoot.compactContentRise)*(1-appRoot.sidebarProgress)+(appRoot.sidebarPageWindowTop-layoutTop*appRoot.zoom)*appRoot.sidebarProgress
        y:originY+appRoot.panY
        scale: appRoot.zoom
        Repeater {
            model: KeyModel { keys: appRoot.hasInstanceGroups ? [] : appRoot.canvasCards.map(function(c){return c.key}) }
            delegate: CardSlot {
                id: canvasSlot
                readonly property var placement: appRoot.cardPlaces[key] || ({x:0,y:0,width:240,height:168})
                cardLeft: world.x + placement.x * appRoot.zoom; cardTop: world.y + placement.y * appRoot.zoom
                cardRight: cardLeft + placement.width * appRoot.zoom; cardBottom: cardTop + placement.height * appRoot.zoom
                sourceComponent: CanvasCard {
                    parent: world
                    modelData: canvasSlot.card
                    featured: canvasSlot.index === 0
                    x: canvasSlot.placement.x; y: canvasSlot.placement.y; width: canvasSlot.placement.width; height: canvasSlot.placement.height
                    // Cards of one layer stack in their order, whichever was built first.
                    z:(appRoot.freeCanvasActive?appRoot.freeLayer(modelData.key):0)+canvasSlot.index*0.0001
                    cornerGainX:!appRoot.freeCanvasActive && canvasSlot.index===0?0.5:1; cornerGainY:cornerGainX
                }
            }
        }
    }
    Flickable {
        id: groupedPage
        visible: appRoot.hasInstanceGroups
        // Clip only at the window edge. Insets belong to scrollable content.
        x: 0; y: 0
        width: canvas.width
        height: canvas.height
        readonly property real contentInsetLeft: appRoot.contentLeft+28
        readonly property real contentInsetTop: appRoot.compactPageTop * (1-appRoot.sidebarProgress) + appRoot.sidebarPageWindowTop*appRoot.sidebarProgress
        readonly property real contentInsetBottom: bottomDock.barHeight+44
        // The sections with their cards, and by id. One that has just gone is empty: its item looks
        // once more before it goes.
        readonly property var sections: {
            if(!appRoot.hasInstanceGroups)return []
            var groupOf={},cards={}
            appRoot.effectiveInstanceGroups.forEach(function(g){g.keys.forEach(function(key){if(!groupOf[key])groupOf[key]=g.id})})
            appRoot.canvasCards.forEach(function(card){var id=groupOf[card.key] || "ungrouped";(cards[id]=cards[id] || []).push(card)})
            return CanvasLayout.grouped(appRoot.canvasCards,appRoot.effectiveInstanceGroups,appRoot.groupingMethod).sections.map(function(s){return Object.assign({cards:cards[s.id] || []},s)})
        }
        readonly property var sectionOf: { var map={}; sections.forEach(function(s){map[s.id]=s}); return map }
        readonly property var noSection: ({id:"",name:"",y:0,cards:[],cardWidth:240,cardHeight:168})
        contentWidth: width
        contentHeight: contentInsetTop+groupedColumn.implicitHeight+contentInsetBottom
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive:!appRoot.freeCardDragging
        clip: true
        ScrollBar.vertical: ScrollBar { }
        Connections {
            target: appRoot
            function onGroupingMethodChanged() { groupedPage.contentY=0 }
            function onGroupedLayoutEnabledChanged() { groupedPage.contentY=0 }
        }
        Column {
            id: groupedColumn
            y: groupedPage.contentInsetTop
            width: groupedPage.width
            spacing: 36
            Repeater {
                id: groupedSections
                model: KeyModel { keys: groupedPage.sections.map(function(s){return s.id}) }
                delegate: Item {
                    id: groupSection
                    required property string key
                    required property int index
                    readonly property var section: groupedPage.sectionOf[key] || groupedPage.noSection
                    // Where its cards are in the window. Before the column's first layout
                    // every section is at 0: the planned place until then.
                    readonly property real rowTop: groupedPage.contentInsetTop + (index === 0 || y > 0 ? y : section.y) + 40 - groupedPage.contentY
                    readonly property var cards: section.cards
                    property alias rowViewport: groupRow
                    readonly property bool frequent: appRoot.groupingMethod === "Smart" && section.name === "Frequently played"
                    readonly property var rowMetrics:CanvasLayout.shelfSizes(cards.map(function(card){return appRoot.cardSize(card.key,section.cardWidth,section.cardHeight)}),24)
                    readonly property var rowPlaces: { var map={}; cards.forEach(function(card,i){map[card.key]=rowMetrics.positions[i]}); return map }
                    width: groupedColumn.width
                    height: cards.length ? rowMetrics.height+40 : 76
                    BackdropText { height:implicitHeight+(42-implicitHeight)*appRoot.sidebarProgress; verticalAlignment:Text.AlignVCenter; x: groupedPage.contentInsetLeft; text: appRoot.groupTitle(groupSection.key,groupSection.section.name); color: appRoot.ink; font.pixelSize: 22; font.bold: true }
                    GlassText {
                        x: groupedPage.contentInsetLeft; y: 40; visible: !groupSection.cards.length
                        text: appRoot.tr("Right-click a card to add it to this group"); color: appRoot.muted; font.pixelSize: 12
                    }
                    Item {
                        // Beneath the section titles, which the cards' glow
                        // (extending above the row) would otherwise dim.
                        z: -1
                        y: 40; width: parent.width; height: groupSection.rowMetrics.height
                        visible: groupSection.cards.length > 0
                        Flickable {
                            id: groupRow
                            // Room above and below the cards for their glow, which
                            // the row's horizontal clip would otherwise cut flat.
                            readonly property real glowPad: 64
                            anchors.fill: parent; anchors.topMargin: -glowPad; anchors.bottomMargin: -glowPad
                            contentWidth: groupedPage.contentInsetLeft+groupSection.rowMetrics.width+28
                            interactive:!appRoot.freeCardDragging
                            contentHeight: height
                            flickableDirection: Flickable.HorizontalFlick
                            boundsBehavior: Flickable.StopAtBounds
                            clip: true
                            Repeater {
                                model: KeyModel { keys: groupSection.cards.map(function(c){return c.key}) }
                                delegate: CardSlot {
                                    id: groupSlot
                                    readonly property var sizePlacement:groupSection.rowPlaces[key] || ({x:0,width:240,height:168})
                                    cardLeft: groupedPage.contentInsetLeft+sizePlacement.x-groupRow.contentX; cardRight: cardLeft+sizePlacement.width
                                    cardTop: groupSection.rowTop; cardBottom: cardTop+sizePlacement.height
                                    sourceComponent: CanvasCard {
                                        parent: groupRow.contentItem
                                        modelData: groupSlot.card
                                        x: groupedPage.contentInsetLeft+groupSlot.sizePlacement.x; y: groupRow.glowPad
                                        featured: groupSection.frequent
                                        width:groupSlot.sizePlacement.width;height:groupSlot.sizePlacement.height
                                        cornerGainX:groupSlot.index+1
                                    }
                                }
                            }
                        }

                    }
                }
            }
        }
    }
    MouseArea {
        anchors.fill: groupedPage
        visible: appRoot.hasInstanceGroups
        acceptedButtons: Qt.NoButton
        onWheel: function(event) {
            var pixels = event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0
            var dx = pixels ? event.pixelDelta.x : event.angleDelta.x * appRoot.wheelPixelsPerDegree
            var dy = pixels ? event.pixelDelta.y : event.angleDelta.y * appRoot.wheelPixelsPerDegree
            var route = CanvasLayout.routeScroll(dx,dy,!!(event.modifiers & Qt.ShiftModifier))
            if(route.axis === "y") {
                groupedPage.cancelFlick()
                groupedPage.contentY=CanvasLayout.scrollPosition(groupedPage.contentY,route.delta,groupedPage.contentHeight,groupedPage.height)
            } else {
                for(var i=0;i<groupedSections.count;i++) {
                    var section=groupedSections.itemAt(i)
                    if(!section)continue
                    var row=section.rowViewport
                    var point=row.mapToItem(groupedPage,0,0)
                    // The row extends glowPad above and below its cards.
                    if(event.y>=point.y+row.glowPad && event.y<point.y+row.height-row.glowPad) {
                        row.cancelFlick()
                        row.contentX=CanvasLayout.scrollPosition(row.contentX,route.delta,row.contentWidth,row.width)
                        break
                    }
                }
            }
            event.accepted=true
        }
    }
    PinchHandler {
        id: canvasPinch
        target: null
        enabled: !appRoot.hasInstanceGroups && appRoot.activePage === "Launch" && !appRoot.instancePickerOpen
                 && !sidebar.hovered && !topBar.navHover.hovered
                 && !searchDock.searchHover.hovered && !bottomDock.bottomHover.hovered
        // delta, not scale: that one goes on from the pinch before.
        onScaleChanged: function(delta) { if (active) appRoot.changeZoom(delta) }
    }
    DragHandler {
        id: canvasDrag
        target: null
        acceptedButtons: Qt.LeftButton
        // Overlay hover regions disable panning before the gesture begins.
        enabled: !appRoot.hasInstanceGroups && !appRoot.freeCanvasActive && appRoot.activePage === "Launch" && !appRoot.instancePickerOpen && !windowDragStrip.windowStripHover.hovered && !canvasPinch.active && !sidebar.hovered && !topBar.navHover.hovered && !searchDock.searchHover.hovered && !bottomDock.bottomHover.hovered
        onTranslationChanged: {
            appRoot.panX += translation.x - previousTranslation.x
            appRoot.panY += translation.y - previousTranslation.y
            previousTranslation = translation
        }
        property point previousTranslation: Qt.point(0,0)
        onActiveChanged: if(!active)previousTranslation=Qt.point(0,0)
    }
    WheelHandler {
        target: null
        enabled: !appRoot.hasInstanceGroups && appRoot.activePage === "Launch" && !appRoot.instancePickerOpen && !canvasPinch.active
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
            if (appRoot.hasInstanceGroups || appRoot.activePage !== "Launch" || appRoot.instancePickerOpen || sidebar.hovered || topBar.navHover.hovered || searchDock.searchHover.hovered || bottomDock.bottomHover.hovered) return
            if (event.modifiers & Qt.ControlModifier) {
                var dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y
                if (dy !== 0) appRoot.changeZoom(Math.exp(dy * 0.0015))
            } else {
                appRoot.panX += event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.angleDelta.x * appRoot.wheelPixelsPerDegree
                appRoot.panY += event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y * appRoot.wheelPixelsPerDegree
            }
        }
    }
}
