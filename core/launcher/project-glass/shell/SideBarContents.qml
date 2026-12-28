// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass

// What stands on the sidebar: title, navigation, instances and quick download. Made when the
// sidebar first opens (PageLoader).
Item {
    id: sidebarBody
    // Used from outside.
    property alias scroll: sidebarScroll
    property alias closeButton: sidebarCloseButton
    property alias rows: instanceRows
    readonly property bool hovered: sidebarHover.hovered
    // This hit-test layer consumes canvas gestures while leaving children interactive.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        hoverEnabled: true
        preventStealing: !inputMode.touch
        propagateComposedEvents: false
        onPressed: function(mouse) { mouse.accepted = true }
        onWheel: function(wheel) { wheel.accepted = true }
    }
    // iPad: the footer is a band 3 % lighter under a 10 % line, 92 pt from the bottom;
    // in light a quarter of the way to white, under a faint dark line.
    Rectangle {
        visible: sidebar.padMaterial
        y: sidebarAccountFooter.y - 4; width: parent.width; height: Math.max(0, parent.height - y)
        color: appRoot.darkMode ? "#08FFFFFF" : "#40FFFFFF"
        Rectangle {
            width: parent.width; height: 1 / appRoot.glassPixelRatio
            color: appRoot.darkMode ? "#1BFFFFFF" : "#0E000000"
        }
    }
    HoverHandler { id: sidebarHover }
    // A row that a finger has lifted (InputMode).
    Connections {
        target: inputMode
        function onCarried(item, at) { if (item.carriedKey) { appRoot.draggedInstanceKey = item.carriedKey; appRoot.updateInstanceDrop(at.y) } }
        function onDropped(item, at) {
            var key = appRoot.draggedInstanceKey, slot = appRoot.instanceDropSlot
            appRoot.endInstanceDrag()
            if (at.y >= 0 && key.length) appRoot.commitInstanceDrop(key, slot) // Else it was taken away from the finger.
        }
    }
    // Scrollable sidebar content is clipped ABOVE the fixed account footer.
    // Keep all navigation/instance/download elements clear of the account area.
    Flickable {
        id: sidebarScroll
        onContentYChanged: appRoot.syncNativeNavigation()
        x: 22
        // Same top with traffic lights or Windows caption buttons: the
        // traffic lights (9 pt inset, 14 pt tall) end at 23, above the title.
        y: sidebar.contentTop
        width: sidebar.width - 44
        height: Math.max(0, sidebarAccountFooter.y - y - 14)
        clip: true
        contentWidth: width
        contentHeight: sidebarContent.implicitHeight + 10
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: appRoot.listEdge
        ScrollBar.vertical: ScrollBar {
            policy: sidebarScroll.contentHeight > sidebarScroll.height
                    ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }
        Column {
            id: sidebarContent
            width: sidebarScroll.width
            spacing: 13
        Row {
            width: parent.width
            height: 42
            spacing: 8
            GlassText {
                text: appRoot.tr("Vitra")
                color: ink
                font.pixelSize: 23
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 46
            }
            // The user's macOS reference (2x crop, measured): a 36 pt disc lifting the
            // background by 13 % white, a 1 pt specular rim bright at the top and bottom
            // and gone at the sides, a dark hairline outside it that is strongest at the
            // sides, a faint sheen 6 pt into the top and bottom, and a pure white glyph
            // 19 pt wide.
            Rectangle {
                id: sidebarCloseButton
                anchors.verticalCenter: parent.verticalCenter
                width: 36; height: 36; radius: width / 2
                opacity: macWindowMetrics.nativeGlassDock ? 0 : 1
                enabled: !macWindowMetrics.nativeGlassDock
                color: appRoot.darkMode ? (sidebarCloseHover.hovered ? "#2EFFFFFF" : "#22FFFFFF")
                                        : (sidebarCloseHover.hovered ? "#80FFFFFF" : "#48FFFFFF") // recording: (235, 238, 244)
                Behavior on color { ColorAnimation { duration: 120 } }
                HoverHandler { id: sidebarCloseHover }
                Canvas {
                    id: sidebarCloseRim
                    anchors.centerIn: parent
                    width: parent.width + 2; height: parent.height + 2
                    readonly property bool dark: appRoot.darkMode
                    onDarkChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d"), c = width / 2, r = parent.width / 2
                        ctx.reset()
                        // Hairline outside the disc: sides dark, top and bottom clear.
                        var shade = ctx.createConicalGradient(c, c, 0)
                        var k = dark ? 0.62 : 0.16
                        shade.addColorStop(0.0, Qt.rgba(0, 0, 0, k)); shade.addColorStop(0.25, Qt.rgba(0, 0, 0, 0))
                        shade.addColorStop(0.5, Qt.rgba(0, 0, 0, k)); shade.addColorStop(0.75, Qt.rgba(0, 0, 0, 0))
                        shade.addColorStop(1.0, Qt.rgba(0, 0, 0, k))
                        ctx.strokeStyle = shade; ctx.lineWidth = 1
                        ctx.beginPath(); ctx.arc(c, c, r + 0.5, 0, 2 * Math.PI); ctx.stroke()
                        // Specular rim just inside: top and bottom bright, sides clear.
                        var rim = ctx.createConicalGradient(c, c, 0)
                        var s = dark ? 0.27 : 0.9
                        rim.addColorStop(0.0, Qt.rgba(1, 1, 1, 0)); rim.addColorStop(0.25, Qt.rgba(1, 1, 1, s))
                        rim.addColorStop(0.5, Qt.rgba(1, 1, 1, 0)); rim.addColorStop(0.75, Qt.rgba(1, 1, 1, s))
                        rim.addColorStop(1.0, Qt.rgba(1, 1, 1, 0))
                        ctx.strokeStyle = rim; ctx.lineWidth = 1.2
                        ctx.beginPath(); ctx.arc(c, c, r - 0.6, 0, 2 * Math.PI); ctx.stroke()
                        // Sheen 6 pt into the top and bottom.
                        var sheen = ctx.createLinearGradient(0, c - r, 0, c + r)
                        var e = dark ? 0.05 : 0.12
                        sheen.addColorStop(0, Qt.rgba(1, 1, 1, e)); sheen.addColorStop(6 / 36, Qt.rgba(1, 1, 1, 0))
                        sheen.addColorStop(30 / 36, Qt.rgba(1, 1, 1, 0)); sheen.addColorStop(1, Qt.rgba(1, 1, 1, e))
                        ctx.fillStyle = sheen
                        ctx.beginPath(); ctx.arc(c, c, r - 1.2, 0, 2 * Math.PI); ctx.fill()
                    }
                }
                // Traced glyph on the whole 1024 canvas (84 % wide): 24 px box = 20 px glyph.
                // Even, like the 36 px button: a 23 px box left 6.5 px a side, and the
                // half pixel was dropped, so the glyph sat 0.5 px left and 0.5 px high.
                SymbolImage { anchors.centerIn: parent; width: 24; height: 24; symbol: appRoot.sidebarSymbol("sidebar.collapse"); tint: appRoot.darkMode ? "white" : appRoot.ink }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: appRoot.sidebarMode = false
                }
            }
        }
        Column {
            visible: appRoot.sidebarProgress > 0.001
            width: parent.width; spacing: 10
            Repeater {
                model: appRoot.pages
                delegate: Column {
                    id: navEntry
                    required property string modelData
                    readonly property bool download: modelData === "Download"
                    width: parent.width; spacing: 8
                    SidebarControl {
                    width: parent.width; height: 42; radius: height / 2
                    // Same selected-glass treatment as the top navigation.
                    fallbackColor: appRoot.activePage === modelData
                           ? (appRoot.darkMode ? "#20FFFFFF" : "#18000000") : "transparent"
                    nativeSelected: appRoot.activePage === modelData
                    border.width: 0
                    border.color: appRoot.darkMode ? "#55D5EDFF" : "#80FFFFFF"
                    Behavior on color { ColorAnimation { duration: appRoot.motionMs } }
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10
                        // Fixed-width icon column aligns every navigation label.
                        Item {
                            width:24; height:parent.height
                            readonly property string symbolName: modelData === "Launch" ? "play.fill" : modelData === "Download" ? "arrow.down.circle" : modelData === "Album" ? "photo" : "gearshape"
                            // SF Symbols on macOS, bundled stand-ins elsewhere (Frontend.cpp),
                            // traced from the macOS sidebar in a 28 pt box (same size there).
                            SymbolImage { id: navSymbol; anchors.centerIn:parent; width:28; height:28
                                symbol: appRoot.sidebarSymbol(parent.symbolName); tint: appRoot.accent }
                            GlassText { anchors.centerIn:parent; visible:navSymbol.status!==Image.Ready
                                text:modelData==="Launch"?"▶":modelData==="Download"?"↓":"⚙"; color:appRoot.accent }
                        }
                        GlassText {
                            height: parent.height
                            verticalAlignment: Text.AlignVCenter
                            text: appRoot.tr(modelData)
                            // As on the iPad: the capsule marks the selected row; its label keeps
                            // the colour and weight of the others.
                            color: appRoot.navigationText
                            font.pixelSize: 14
                        }
                    }
                    // Pending update: the iPadOS badge at the trailing edge of Settings.
                    NotificationBadge {
                        visible: modelData === "Settings" && appRoot.updatesPending > 0
                        count: appRoot.updatesPending
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                    }
                    MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    preventStealing: !inputMode.touch
                    onClicked: function(mouse) {
                        mouse.accepted = true
                        if(modelData === "Download") {
                            if(appRoot.activePage === "Download") appRoot.sidebarDownloadExpanded=!appRoot.sidebarDownloadExpanded
                            else appRoot.sidebarDownloadExpanded=true
                        }
                        appRoot.activePage = modelData
                    }
                }
                    NativeChevron {
                        anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                        visible: modelData === "Download"
                        symbol: appRoot.sidebarDownloadExpanded ? "chevron.down" : "chevron.right"
                    }
                    MouseArea {
                        anchors.right: parent.right; width: 42; height: parent.height
                        visible: modelData === "Download"
                        onClicked: appRoot.sidebarDownloadExpanded=!appRoot.sidebarDownloadExpanded
                    }
                }
                    Item {
                        width: parent.width; height: visible ? (macWindowMetrics.nativeGlassDock ? 236 : sidebarCategoryList.implicitHeight) : 0
                        visible: appRoot.sidebarDownloadExpanded && modelData === "Download" && appRoot.activePage === "Download" && !appRoot.downloadSelection
                                 && (macWindowMetrics.nativeGlassDock || appRoot.sidebarDownloadCategories)
                        Component.onCompleted: if(modelData === "Download") appRoot.sidebarDownloadAnchor = this
                        // Windows: Apple Music style sub-items, indented to the
                        // navigation labels; the current one is a soft capsule
                        // with an accent label.
                        Column {
                            id: sidebarCategoryList
                            visible: !macWindowMetrics.nativeGlassDock
                            width: parent.width; spacing: 2
                            Repeater {
                                model: navEntry.download ? appRoot.downloadCategories : []
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool current: appRoot.downloadCategory === modelData
                                    width: sidebarCategoryList.width; height: 34; radius: height / 2
                                    color: current ? (appRoot.darkMode ? "#1AFFFFFF" : "#12000000")
                                           : categoryHover.hovered ? (appRoot.darkMode ? "#0DFFFFFF" : "#0A000000") : "transparent"
                                    Accessible.role: Accessible.Button; Accessible.name: modelData
                                    SymbolImage {
                                        x: 29; width: 28; height: 28; anchors.verticalCenter: parent.verticalCenter
                                        symbol: appRoot.sidebarSymbol(appRoot.downloadCategorySymbols[modelData] || "cube"); tint: appRoot.accent
                                    }
                                    GlassText {
                                        x: 62; width: parent.width - 70; anchors.verticalCenter: parent.verticalCenter
                                        text: appRoot.tr(modelData); elide: Text.ElideRight; font.pixelSize: 13
                                        color: appRoot.navigationText
                                    }
                                    HoverHandler { id: categoryHover; cursorShape: Qt.PointingHandCursor }
                                    TapHandler { onTapped: appRoot.openDownloadCategory(modelData) }
                                }
                            }
                        }
                    }
                }
            }
            Item { width: parent.width; height: 10 }

            Column {
                visible: !appRoot.sidebarGuideSeen
                width:parent.width; spacing:8; leftPadding:12; rightPadding:12
                GlassText { text:appRoot.tr("Sidebar · ") + (appRoot.sidebarGuideStep+1) + "/3"; color:appRoot.ink; font.pixelSize:12; font.bold:true }
                GlassText { width:parent.width-24; wrapMode:Text.Wrap; color:appRoot.muted; font.pixelSize:12
                    text: [appRoot.tr("Launch keeps your instances and groups together. Select a card, then use the launch bar."),appRoot.tr("Download categories expand below Download. Search and filters stay in the right pane."),appRoot.tr("Settings controls appearance and shared defaults. Drag the sidebar edge to resize it.")][appRoot.sidebarGuideStep] }
                Row { spacing:16
                    GlassText { text:appRoot.tr("Skip"); color:appRoot.muted; font.pixelSize:12; TapHandler { onTapped:appRoot.sidebarGuideSeen=true } }
                    GlassText { text:appRoot.sidebarGuideStep===2?appRoot.tr("Done"):appRoot.tr("Next"); color:appRoot.accent; font.pixelSize:12; font.bold:true
                        TapHandler { onTapped: { if(appRoot.sidebarGuideStep===2)appRoot.sidebarGuideSeen=true;else {appRoot.sidebarGuideStep++;appRoot.activePage=["Launch","Download","Settings"][appRoot.sidebarGuideStep]} } } }
                }
            }
            // Collapsible sidebar instance section. Installed instances follow
            // the exact same Name/Smart ordering used by the canvas.
            SidebarControl {
                width: parent.width
                height: 34
                radius: 12
                fallbackColor: "transparent"
                Row {
                    anchors.fill: parent
                    spacing: 8
                    GlassText {
                        width: parent.width - 28
                        anchors.verticalCenter: parent.verticalCenter
                        text: appRoot.tr("Instances")
                        color: muted
                        font.pixelSize: 13
                        font.letterSpacing: 0
                    }
                    NativeChevron {
                        anchors.verticalCenter: parent.verticalCenter
                        symbol: appRoot.sidebarInstancesExpanded ? "chevron.down" : "chevron.right"
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: appRoot.sidebarInstancesExpanded = !appRoot.sidebarInstancesExpanded
                }
            }

            Column {
                id: instanceRows
                // Where the rows start in the sidebar's list; read again when the list changes height.
                readonly property real listTop: { sidebarScroll.contentHeight; return mapToItem(sidebarScroll.contentItem, 0, 0).y }
                visible: appRoot.sidebarInstancesExpanded
                width: parent.width
                spacing: 3

                Repeater {
                    model: KeyModel { keys: appRoot.sidebarRows.map(function(r) { return r.key }) }
                    // As the Launch page's cards (CardSlot): a row is built when it is
                    // needed, not one per instance while the window starts.
                    delegate: LazySlot {
                        id: rowSlot
                        required property string key
                        required property int index
                        // A group's header, or the instance's card. A header that has just gone is
                        // empty: its item looks once more before it goes.
                        readonly property bool header: key.indexOf("header:") === 0
                        readonly property var group: appRoot.sidebarHeaders[key] || ({groupId: "", label: ""})
                        readonly property var card: header ? null : appRoot.cardOf[key]
                        width: sidebar.width - 44
                        height: header ? 28 : 35
                        // Planned from the index: new rows are not laid out yet.
                        readonly property real rowTop: instanceRows.listTop + index * 38 - sidebarScroll.contentY
                        shown: appRoot.macNativeGlue
                            || (appRoot.sidebarInstancesExpanded && appRoot.sidebarProgress > 0 && rowTop > -600 && rowTop < sidebarScroll.height + 600)
                        near: shown || appRoot.pagesWarm
                        active: built && (header || !!card)
                        sourceComponent: SidebarControl {
                            readonly property bool selected: appRoot.selectedCardKeys.indexOf(rowSlot.key) >= 0
                            radius: height / 2
                            opacity: appRoot.draggedInstanceKey === rowSlot.key ? 0.5 : 1
                            nativeSelected: selected
                            fallbackColor: selected ? (appRoot.darkMode ? "#20FFFFFF" : "#18000000") : "transparent"
                            // Same selected glass as the navigation rows: no outline,
                            // which drew a dark box over the glass.
                            border.width: 0
                            RoundedInstanceImage {
                                visible: !rowSlot.header
                                x: 12; anchors.verticalCenter: parent.verticalCenter
                                width: 24; height: 24
                                defaultArtwork: rowSlot.header || !rowSlot.card.background
                                source: rowSlot.header ? "" : rowSlot.card.background || appRoot.defaultCardArt(rowSlot.card)
                                placement: rowSlot.header ? ({}) : rowSlot.card.backgroundPlacement
                            }
                            GlassText {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: rowSlot.header ? 12 : 46
                                width: parent.width - 58; elide: Text.ElideRight
                                text: rowSlot.header ? appRoot.groupTitle(rowSlot.group.groupId, rowSlot.group.label) : rowSlot.card.label
                                color: rowSlot.header ? appRoot.muted : (parent.selected ? appRoot.accentLabel : appRoot.navigationText)
                                font.bold: rowSlot.header || parent.selected
                                font.pixelSize: rowSlot.header ? 12 : 13
                            }
                            NativeChevron {
                                visible: rowSlot.header
                                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                                symbol: appRoot.collapsedInstanceGroups.indexOf(rowSlot.group.groupId)>=0 ? "chevron.right" : "chevron.down"
                            }
                            // Where a dragged row goes: above or below this one.
                            Rectangle {
                                x: 6; y: -2; width: parent.width - 12; height: 2
                                color: appRoot.accent
                                visible: appRoot.instanceDropSlot >= 0 && !rowSlot.header && appRoot.instanceDropSlot === appRoot.sidebarOrder[rowSlot.key]
                            }
                            Rectangle {
                                x: 6; y: parent.height + 1; width: parent.width - 12; height: 2
                                color: appRoot.accent
                                visible: appRoot.instanceDropSlot >= 0 && !rowSlot.header && appRoot.instanceDropSlot === appRoot.sidebarOrder[rowSlot.key]+1
                            }
                            MouseArea {
                                anchors.fill: parent
                                id: rowPress
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                // A finger scrolls; it moves a row once that has been lifted (InputMode).
                                preventStealing: !rowSlot.header && !inputMode.touch
                                readonly property bool carries: !rowSlot.header
                                readonly property string carriedKey: rowSlot.key
                                cursorShape: rowSlot.header ? Qt.PointingHandCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                property real pressY: 0
                                onPressed: function(mouse) { appRoot.endInstanceDrag(); pressY=mapToItem(null,mouse.x,mouse.y).y }
                                onPositionChanged: function(mouse) {
                                    if(!pressed || !(pressedButtons & Qt.LeftButton) || rowSlot.header || inputMode.touch)return
                                    var point=mapToItem(null,mouse.x,mouse.y)
                                    if(Math.abs(point.y-pressY)>6 || appRoot.draggedInstanceKey.length){appRoot.draggedInstanceKey=rowSlot.key;appRoot.updateInstanceDrop(point.y)}
                                }
                                onReleased: function(mouse) {
                                    if(mouse.button!==Qt.LeftButton)return
                                    var key=appRoot.draggedInstanceKey,slot=appRoot.instanceDropSlot
                                    appRoot.endInstanceDrag()
                                    if(key.length)appRoot.commitInstanceDrop(key,slot)
                                    else if(rowSlot.header)appRoot.toggleSidebarGroup(rowSlot.group.groupId)
                                    else appRoot.selectCanvasCard(rowSlot.card,mouse.modifiers,appRoot.sidebarRows.filter(function(r){return r.type==="instance"}))
                                }
                                onClicked: function(mouse) {
                                    if(mouse.button!==Qt.RightButton || rowSlot.header)return
                                    var point=inputMode.mouse ? mapToItem(appRoot.contentItem,mouse.x,mouse.y) : appRoot.besideItem(rowPress)
                                    appRoot.openCardMenu(rowSlot.card,point.x,point.y)
                                }
                                onDoubleClicked: function(mouse){if(mouse.button===Qt.LeftButton && !rowSlot.header)appRoot.activateCard(rowSlot.card)}
                                onCanceled: appRoot.endInstanceDrag()
                                // Its instance can go while it is dragged, and nothing else then ends the drag.
                                Component.onDestruction: if (appRoot && (pressed || (appRoot.draggedInstanceKey.length && appRoot.draggedInstanceKey === rowSlot.key))) appRoot.endInstanceDrag()
                            }
                        }
                    }
                }
            }

                // Sidebar download remains available with instances collapsed.
                SidebarControl {
                    width: sidebar.width - 44
                    height: 38
                    radius: height / 2
                    nativeSelected: appRoot.sidebarQuickDownloadExpanded
                    fallbackColor: appRoot.sidebarQuickDownloadExpanded ? "#20FFFFFF" : "transparent"
                    // Selected glass like the navigation rows, without the outline.
                    border.width: 0
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10
                        Item {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24; height: 24
                            SymbolImage { id: quickDownloadSymbol; anchors.centerIn: parent; width: 22; height: 22
                                symbol: appRoot.sidebarSymbol("arrow.down.to.line"); tint: appRoot.accent }
                            GlassText { anchors.centerIn: parent; visible: quickDownloadSymbol.status !== Image.Ready
                                text: "↓"; color: appRoot.accent; font.pixelSize: 18 }
                        }
                        GlassText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 64
                            text: appRoot.tr("Quick Download")
                            color: appRoot.navigationText
                            font.pixelSize: 13
                        }
                        NativeChevron {
                            anchors.verticalCenter: parent.verticalCenter
                            symbol: appRoot.sidebarQuickDownloadExpanded ? "chevron.down" : "chevron.right"
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            appRoot.sidebarQuickDownloadExpanded = !appRoot.sidebarQuickDownloadExpanded
                        }
                    }
                }

                SidebarControl {
                    nativeRole: "panel"
                    // Frosted, not Liquid Glass (no refraction or rims); its
                    // selectors and Download button are plain blur too.
                    forcePlainBlur: true
                    visible: appRoot.sidebarQuickDownloadExpanded
                    width: sidebar.width - 44
                    height: quickDownloadFields.implicitHeight + 20
                    radius: 17
                    Column {
                        id: quickDownloadFields
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8
                        GlassSelect {
                            id: sidebarQuickVersionSelect
                            sidebarMaterial: true
                            glassMaterial: true
                            width: parent.width
                            options: appRoot.quickVersionOptions
                            selected: appRoot.sidebarQuickVersion
                            onChosen: function(value) { appRoot.sidebarQuickVersion = value }
                        }
                        GlassSelect {
                            sidebarMaterial: true
                            glassMaterial: true
                            width: parent.width
                            options: ["Vanilla", "Fabric", "Forge", "NeoForge", "Quilt"]
                            selected: appRoot.sidebarQuickLoader
                            onChosen: function(value) { appRoot.sidebarQuickLoader = value }
                        }
                        GlassText {
                            width:parent.width;visible:downloadData.quickVersionsBusy || !!downloadData.quickVersionsError
                            text:downloadData.quickVersionsBusy?appRoot.tr("Loading versions…"):downloadData.quickVersionsError
                            color:appRoot.muted;font.pixelSize:11;wrapMode:Text.WordWrap
                        }
                        SidebarControl {
                            width:parent.width;height:34;radius:15;visible:!!downloadData.quickVersionsError
                            GlassText {anchors.centerIn:parent;text:appRoot.tr("Retry versions");color:appRoot.ink;font.pixelSize:12}
                            MouseArea {anchors.fill:parent;onClicked:downloadData.loadQuickVersions(true)}
                        }
                        // Like the download lists' "Get" capsule (accent tint, bright
                        // accent label, press swell), as frosted glass.
                        GlassSurface {
                            width: parent.width
                            height: 34
                            radius: height / 2
                            liquidGlass: true
                            // Accent glass, like the dock's Launch button.
                            prominent: true
                            border.width: 0
                            color: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, quickDownloadArea.pressed ? 0.5 : quickDownloadArea.containsMouse ? 0.4 : 0.3)
                            scale: glassTuning.reducedMotion ? 1 : quickDownloadArea.pressed ? 1.05 : 1
                            Behavior on scale { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.002 } }
                            Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Download")
                            GlassText {
                                anchors.centerIn: parent
                                text: appRoot.tr("Download")
                                color: appRoot.accentLabel
                                font.pixelSize: 13
                                font.bold: true
                            }
                            MouseArea {
                                id: quickDownloadArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    appRoot.beginDownload({ category: "Versions", name: appRoot.tr("Minecraft ") + appRoot.sidebarQuickVersion, version: appRoot.sidebarQuickVersion })
                                }
                            }
                        }
                    }
                }
        }
        }
    }
}
