// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

Item {
    id: releasePage
    property alias introduction: introductionFlick
    // A page that was left for the list lets go of its texts and pictures; one left for another
    // page only of its pictures, after a while: its place and what it says stay.
    readonly property bool open: appRoot.downloadSelection !== null
    readonly property bool picturesKept: open && appRoot.downloadPicturesKept
    // What can be pressed in the window's bar row (windowDragStrip lies over it).
    readonly property var barControls: visible && inlineBar ? Array.prototype.filter.call(releaseBarRow.children, function(c) { return c !== releaseTitleColumn }) : []
    parent: contentScene
    z: 12
    visible: appRoot.activePage === "Download" && appRoot.downloadSelection !== null
    // Compact mode: the header shares the navigation bar's row (centred on
    // it, 14 + 56 / 2 = 42); with the sidebar it is the sidebar's top.
    x: appRoot.contentLeft + 28
    y: macWindowMetrics.nativeGlassDock ? appRoot.pageTop()
       : (appRoot.navigationTopInset + (appRoot.navigationBarHeight - 36) / 2 - appRoot.contentItem.y) * (1 - appRoot.sidebarProgress)
         // the sidebar's first row is 42 high: on the centre line of its button
         + (appRoot.sidebarPageTop + (42 - 36) / 2) * appRoot.sidebarProgress
    // Hidden, a page keeps its width: its layouts were re-arranged every frame of a sidebar slide.
    Binding on width { value: Math.max(0, appRoot.width - appRoot.contentLeft - 56); when: releasePage.visible; restoreMode: Binding.RestoreNone }
    // To the window bottom, like the catalogue; lists keep a dock-sized footer.
    height: Math.max(0, appRoot.height - y)
    readonly property bool game: appRoot.downloadSelection !== null && appRoot.downloadSelection.category === "Versions"
    // Compact mode: back, title and actions sit in the navigation bar's row,
    // clear of the window buttons and the account button, under one bar.
    readonly property bool inlineBar: !appRoot.sidebarMode && !macWindowMetrics.nativeGlassDock
    readonly property bool barMode: navigationBar || inlineBar
    readonly property real leftReserve: !inlineBar ? 0 : appRoot.trafficLights ? 53 : appRoot.captionWidth > 0 ? 46 : 0
    readonly property real rightReserve: !inlineBar ? 0 : appRoot.captionWidth > 0 ? appRoot.captionWidth - 16 : 46
    // Safari / iOS 26: scrolling down hides the navigation bar, scrolling
    // up (or reaching the top) brings it back. Back and the actions stay.
    property real scrollAnchor: 0
    // Moves a view without counting as scrolling: the navigation bar stays as it is.
    property bool placing: false
    // The room a view leaves for the bar has changed (view.topMargin; the sidebar slides): what is
    // read stays where it is, and a view at its top stays there. view.held is how far it was read:
    // Qt rounds contentY, which a whole slide would add up.
    function keepPlace(view) {
        var top = view.originY - view.topMargin, read = view.contentY + view.lastTop
        var rests = Math.abs(read - view.originY) < 2 || Math.abs(view.contentY - top) < 2
        if (rests) view.held = view.originY
        else if (Math.abs(read - view.held) > 1.5) view.held = read
        view.lastTop = view.topMargin
        placing = true
        view.contentY = view.held - view.topMargin
        placing = false
    }
    function trackScroll(view) {
        if (!inlineBar || !visible || !view.visible) return
        var y = view.contentY
        if (view.atYBeginning) { appRoot.navigationCollapsed = false; scrollAnchor = y; return }
        if (placing || appRoot.sidebarMorphRunning) { scrollAnchor = y; return }
        if (appRoot.navigationCollapsed) {
            if (y > scrollAnchor) scrollAnchor = y
            else if (scrollAnchor - y > 24) { appRoot.navigationCollapsed = false; scrollAnchor = y }
        } else {
            if (y < scrollAnchor) scrollAnchor = y
            else if (y - scrollAnchor > 24) { appRoot.navigationCollapsed = true; scrollAnchor = y }
        }
    }
    onVisibleChanged: appRoot.navigationCollapsed = false
    Connections { target: appRoot; function onProjectIntroductionChanged() { appRoot.navigationCollapsed = false } }
    Connections { target: introductionFlick; function onContentYChanged() { releasePage.trackScroll(introductionFlick) } }
    Connections { target: releaseList; function onContentYChanged() { releasePage.trackScroll(releaseList) } }
    // With the sidebar, an iPadOS Settings navigation bar: back button and a
    // compact title centred on the page; the large title is for compact mode.
    readonly property bool navigationBar: appRoot.sidebarMode
    readonly property string targetText: game ? appRoot.tr("Choose a loader, then choose its version") : appRoot.tr("Target: ") + appRoot.targetText
    // As the Download page: the release list runs under the bar up to the window top,
    // blurred progressively toward it (releaseEdgeBlur), with no line.
    readonly property bool barScroll: barMode && !appRoot.projectIntroduction && !game && !macWindowMetrics.nativeGlassDock
    // The project introduction scrolls up to the window top the same way.
    readonly property bool introScroll: barMode && appRoot.projectIntroduction && !macWindowMetrics.nativeGlassDock
    readonly property bool underBar: barScroll || introScroll
    readonly property Flickable barView: introScroll ? introductionFlick : releaseList
    readonly property real barHeight: releaseHeader.height + 12
    // Where the list and introduction would start without the bar.
    readonly property real naturalTop: windowTop + barHeight
    // Rows scroll up to the window top: the list and its blur start there,
    // above this page's own top.
    readonly property real windowTop: y + appRoot.contentItem.y
    readonly property real barReach: inlineBar ? Math.max(naturalTop, appRoot.compactPageTop * (1 - appRoot.sidebarProgress) + naturalTop * appRoot.sidebarProgress) : naturalTop
    // The bar floats over the scene (as downloadToolbar), so that its glass shows
    // the page scrolled under it; only AppKit's header stays inside the page.
    readonly property bool barFloats: barMode && !macWindowMetrics.nativeGlassDock
    ScrollEdgeBlur {
        id: releaseEdgeBlur
        parent: contentScene
        pageItem: releasePage
        pageRect: Qt.rect(x - releasePage.x, y - releasePage.y, width, height)
        // Fades in over the first 40 pt of scrolling, as on the Download page.
        readonly property var view: releasePage.barView
        opacity: Math.max(0, Math.min(1, (view.contentY - view.originY + view.topMargin) / 40))
        visible: releasePage.visible && releasePage.underBar && opacity > 0
        x: appRoot.contentLeft; y: -appRoot.contentItem.y
        width: appRoot.width - appRoot.contentLeft
        solidHeight: 0
        fadeHeight: releasePage.barReach + 14
        height: fadeHeight
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 12
        Item {
            id: releaseHeader
            z: 2
            // A bar row is the back button's height, so every control in it
            // shares one centre line.
            Layout.preferredHeight: releasePage.barMode ? 36 : Math.max(44,releaseTitleColumn.implicitHeight)+6*appRoot.sidebarProgress
            Layout.fillWidth: true
            Item {
                id: releaseBar
                objectName: "releaseBar"
                parent: releasePage.barFloats ? appRoot.contentItem : releaseHeader
                x: releasePage.barFloats ? releasePage.x : 0; y: releasePage.barFloats ? releasePage.y : 0
                width: releasePage.width; height: releaseHeader.height
                visible: releasePage.visible
                z: 72
                // Centred title: always with the sidebar; in compact mode it takes
                // the navigation bar's place while that is hidden.
                GlassText {
                    visible: releasePage.navigationBar || (releasePage.inlineBar && appRoot.navigationCollapse > 0.01)
                    opacity: releasePage.navigationBar ? 1 : appRoot.navigationCollapse
                    transform: Translate { y: releasePage.navigationBar ? 0 : 8 * (1 - appRoot.navigationCollapse) }
                    width: parent.width; height: 36
                    leftPadding: 150 + Math.max(releasePage.leftReserve, releasePage.rightReserve)
                    rightPadding: leftPadding
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: appRoot.downloadSelection ? appRoot.downloadSelection.name : ""
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    color: appRoot.ink; font.pixelSize: 17; font.bold: true
                }
                // macOS toolbar header: round back button, large title with its
                // subtitle, and an App Store style Install button that turns into a
                // progress ring while installing.
                RowLayout {
                    id: releaseBarRow
                    anchors.fill: parent
                    anchors.leftMargin: releasePage.leftReserve; anchors.rightMargin: releasePage.rightReserve
                    spacing: 14
                    GlassPane {
                        id: releaseBackButton
                        objectName: "editorGlassControl"
                        materialRole: "button"
                        Layout.alignment: Qt.AlignTop
                        color: macWindowMetrics.nativeGlassDock ? "transparent" : (releaseBackTap.pressed ? (appRoot.darkMode ? "#33FFFFFF" : "#30000000") : releaseBackHover.hovered ? (appRoot.darkMode ? "#20FFFFFF" : "#18000000") : (appRoot.darkMode ? "#12FFFFFF" : "#0D000000"))
                        border.width: 0
                        edgeGlow: false
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                        Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Back")
                        // Press grows the glass, as the dock's Launch button.
                        scale: glassTuning.reducedMotion ? 1 : releaseBackTap.pressed ? 1.1 : releaseBackHover.hovered ? 1.03 : 1
                        Behavior on scale { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.002 } }
                        SymbolImage { id: releaseBackSymbol; anchors.centerIn: parent; anchors.horizontalCenterOffset: -1; width: 20; height: 20; symbol: "chevron.left"; tint: appRoot.barInk }
                        GlassText { anchors.centerIn: parent; visible: releaseBackSymbol.status !== Image.Ready; text: "‹"; color: appRoot.ink; font.pixelSize: 22 }
                        HoverHandler { id: releaseBackHover }
                        TapHandler { id: releaseBackTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: appRoot.downloadBack() }
                    }
                    Column {
                        id: releaseTitleColumn
                        Layout.fillWidth: true
                        Layout.alignment: releasePage.inlineBar ? Qt.AlignVCenter : Qt.AlignTop
                        spacing: 3
                        // Compact bar: an inline title beside Back, kept clear of the
                        // centred navigation bar; it moves to the centre as that hides.
                        GlassText {
                            visible: !releasePage.navigationBar
                            width: releasePage.inlineBar ? Math.min(parent.width, Math.max(0, topBar.x - releasePage.x - releasePage.leftReserve - 50 - 16)) : parent.width
                            elide: Text.ElideRight
                            opacity: releasePage.inlineBar ? 1 - appRoot.navigationCollapse : 1
                            transform: Translate { x: releasePage.inlineBar ? -10 * appRoot.navigationCollapse : 0 }
                            text: appRoot.downloadSelection ? appRoot.downloadSelection.name : ""
                            textFormat: Text.PlainText
                            color: appRoot.ink; font.pixelSize: releasePage.inlineBar ? 17 : 24; font.bold: true
                        }
                        BackdropText {
                            visible: !appRoot.projectIntroduction && !releasePage.barMode
                            width: parent.width; elide: Text.ElideRight
                            text: releasePage.targetText
                            color: appRoot.muted; font.pixelSize: 13
                        }
                    }
                    GlassText {
                        // Current step ("Executing task 3 out of 5") beside the ring.
                        visible: prismBridge.installing && !appRoot.projectIntroduction
                        Layout.maximumWidth: 260; Layout.alignment: Qt.AlignVCenter
                        text: prismBridge.status; elide: Text.ElideRight
                        color: appRoot.muted; font.pixelSize: 12
                    }
                    // Project page primary action, trailing in the header like the
                    // App Store's Get button.
                    Row {
                        visible: appRoot.isInstalled(appRoot.downloadSelection) && !appRoot.projectIntroduction
                        Layout.alignment: Qt.AlignVCenter; Layout.leftMargin: 10; Layout.rightMargin: 4
                        spacing: 4
                        SymbolImage { width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter; symbol: "checkmark.round"; tint: appRoot.ink }
                        GlassText { text: appRoot.tr("Installed"); color: appRoot.muted; font.pixelSize: 13; font.bold: true }
                    }
                    // Round, symbol only: the centred title needs the room.
                    GroupButton {
                        id: projectFavorite
                        readonly property bool on: appRoot.isFavorite(appRoot.downloadSelection)
                        visible: !!appRoot.downloadSelection && appRoot.downloadSelection.category !== "Versions"
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: implicitHeight
                        glass: true
                        symbol: on ? "star.fill" : "star"; symbolTint: on ? "#FFD60A" : "transparent"
                        onClicked: appRoot.toggleFavorite(appRoot.downloadSelection)
                        GlassHint { target: projectFavorite; text: projectFavorite.on ? appRoot.tr("Remove from Favorites") : appRoot.tr("Add to Favorites"); wanted: projectFavorite.hovered }
                    }
                    // Translate the description: a language menu, then Show Original.
                    GroupButton {
                        id: translateButton
                        visible: appRoot.projectIntroduction && !appRoot.projectBodyBusy && !appRoot.projectBodyError
                        Layout.alignment: Qt.AlignVCenter
                        glass: true
                        text: appRoot.projectTranslating ? appRoot.tr("Translating…") : appRoot.projectTranslation ? appRoot.tr("Show Original") : appRoot.tr("Translate")
                        enabled: !appRoot.projectTranslating
                        onClicked: if (appRoot.projectTranslation) appRoot.resetProjectTranslation(); else translateMenu.popup(translateButton, 0, translateButton.height + 4)
                        GlassMenu {
                            id: translateMenu
                            Instantiator {
                                model: appRoot.translationLanguages
                                delegate: GlassMenuItem {
                                    required property var modelData
                                    text: modelData.name
                                    onTriggered: appRoot.translateProject(modelData.code)
                                }
                                onObjectAdded: function(index, object) { translateMenu.insertItem(index, object) }
                                onObjectRemoved: function(index, object) { translateMenu.removeItem(object) }
                            }
                        }
                    }
                    GroupButton {
                        visible: appRoot.projectIntroduction
                        Layout.alignment: Qt.AlignVCenter
                        glass: true
                        text: appRoot.tr("Choose a Version…")
                        onClicked: appRoot.projectIntroduction=false
                    }
                    InstallButton {
                        visible: !appRoot.projectIntroduction && (prismBridge.installing || (releasePage.game && appRoot.selectedLoader === "Vanilla"))
                        Layout.alignment: Qt.AlignVCenter
                        ready: !prismBridge.installing && !downloadData.releaseBusy && !downloadData.releaseError && ((releasePage.game && appRoot.selectedLoader === "Vanilla" && downloadData.vanillaValid) || (appRoot.selectedReleaseDetails !== null && appRoot.selectedReleaseDetails.eligible && (releasePage.game || (!!appRoot.downloadSelection && appRoot.downloadSelection.category === "Modpacks") || appRoot.selectedId.indexOf("prism:") === 0)))
                        onInstall: appRoot.installSelectedRelease()
                    }
                }
            }
        }
        ProjectIntroduction { id: introductionFlick }
        // System Settings style inset group; the explanation is its footnote.
        SettingsSection {
            visible: !appRoot.projectIntroduction && releasePage.game
            Layout.fillWidth: true; Layout.preferredHeight: 54; Layout.topMargin: 6
            SettingsRow {
                symbol: "square.grid.2x2"; tileColor: "#0A84FF"; title: appRoot.tr("Mod loader"); last: true
                GlassSelect {
                    nativeDownloadMaterial: true
                    width: 170
                    options: ["Vanilla", "Fabric", "Forge", "NeoForge", "Quilt"]
                    selected: appRoot.selectedLoader
                    onChosen: function(value) { appRoot.selectedLoader = value; appRoot.selectedRelease = "" }
                }
            }
        }
        SettingsCaption {
            visible: !appRoot.projectIntroduction && releasePage.game && appRoot.selectedLoader === "Vanilla"
            Layout.fillWidth: true
            text: appRoot.tr("Vanilla uses the selected Minecraft version; no loader version is needed.")
        }
        RowLayout {
            // Under the scrolling bar this is the list header's first row instead.
            visible: !releasePage.barScroll && appRoot.releaseNotice
            Layout.fillWidth: true
            GlassText {
                Layout.fillWidth: true; wrapMode: Text.WordWrap; color: appRoot.muted
                text: downloadData.releaseBusy ? appRoot.tr("Loading versions…") : downloadData.releaseError || appRoot.tr("No versions listed for this selection. Try another loader or project.")
            }
            ToolbarButton {
                visible: !downloadData.releaseBusy
                label: appRoot.tr("Retry")
                Layout.preferredWidth: 72; Layout.preferredHeight: 34; radius: 17
                onTapped: downloadData.retryReleases()
            }
        }
        ReleaseList { id: releaseList }
        Item { visible: !appRoot.projectIntroduction && releasePage.game && appRoot.selectedLoader === "Vanilla"; Layout.fillHeight: true }
        // Install outcome only ("Installation complete/failed/cancelled");
        // progress lives in the header, and other bridge messages (sign-in,
        // core status) do not belong on this page.
        // With the release list shown, the outcome is its header instead.
        GlassText {
            visible: appRoot.releaseOutcomeVisible && !releaseList.visible
            Layout.fillWidth: true; Layout.bottomMargin: bottomDock.barHeight + 36
            text: prismBridge.status
            color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.WordWrap
            Accessible.role: Accessible.StaticText
        }
    }
}
