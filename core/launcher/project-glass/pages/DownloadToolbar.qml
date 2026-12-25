// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// The Download page's bar: provider, search, filters, and the round buttons.
ColumnLayout {
    id: downloadToolbar
    // The lower edge of the search row, for the blur under it.
    readonly property real searchBottom: downloadSearchRow.y + downloadSearchRow.height
    // While a list that failed is asked for again by itself, it goes on saying what it said: the
    // line for it coming and going moved the list.
    property string said: ""
    readonly property string error: downloadData.catalogueError || said
    // The list below could not be had: the browse rows and the favorites do not come from it.
    readonly property bool failed: visible && error.length > 0 && !appRoot.downloadShelvesShown && !downloadList.favoritesShown
    function retry(quietly) {
        said = quietly ? error : ""
        downloadData.retryCatalogue()
    }
    // Answered, or broken off for another list.
    Connections { target: downloadData; function onCatalogueBusyChanged() { if (!downloadData.catalogueBusy) downloadToolbar.said = "" } }
    objectName: "downloadToolbar"
    parent: appRoot.contentItem
    x: downloadPage.x; y: downloadPage.y; width: downloadPage.liveWidth
    visible: downloadPage.visible
    z: 72; spacing: 12
    RowLayout {
        id: downloadSearchRow
        opacity: macWindowMetrics.nativeGlassDock ? 0 : 1
        enabled: !macWindowMetrics.nativeGlassDock
        Layout.fillWidth: true
        GlassSelect {
            Layout.preferredWidth: 148
            Layout.preferredHeight: appRoot.downloadControlHeight
            controlHeight: appRoot.downloadControlHeight
            cornerRadius: appRoot.downloadControlRadius
            glassMaterial: true; overArtwork: true
            options: appRoot.downloadProviders
            selected: appRoot.downloadProvider
            onChosen: function(value) { appRoot.downloadProvider = value }
        }
        GlassSelect {
            visible: appRoot.downloadCategoryMenuShown
            Layout.preferredWidth: 150
            Layout.preferredHeight: appRoot.downloadControlHeight
            controlHeight: appRoot.downloadControlHeight
            cornerRadius: appRoot.downloadControlRadius
            glassMaterial: true; overArtwork: true
            options: appRoot.downloadCategories
            selected: appRoot.downloadCategory
            onChosen: function(value) { appRoot.openDownloadCategory(value) }
        }
        Connections {
            target: appRoot
            function onDownloadSearchRequested() {
                if (appRoot.spotlightDownloadSearch) downloadSearchField.field.forceActiveFocus()
                else downloadPlainSearch.forceActiveFocus()
            }
        }
        SearchField {
            id: downloadPlainSearch
            visible: !appRoot.spotlightDownloadSearch
            Layout.fillWidth: true
            Layout.preferredWidth: Math.min(360, downloadPage.width * 0.52)
            Layout.preferredHeight: appRoot.downloadControlHeight
            placeholderText: appRoot.tr("Search ") + appRoot.tr(appRoot.downloadCategory).toLowerCase() + "…"
            text: appRoot.downloadSearch
            onTextEdited: appRoot.downloadSearch = text
            onAccepted: { appRoot.submitDownloadSearch(text); focus=false }
            Keys.onEscapePressed: focus=false
        }
        // Spotlight-style: the categories come out of the field under the pointer.
        SpotlightSearchField {
            id: downloadSearchField
            visible: appRoot.spotlightDownloadSearch
            Layout.fillWidth: true
            Layout.preferredWidth: Math.min(360, downloadPage.width * 0.52)
            Layout.preferredHeight: appRoot.downloadControlHeight
            // The sidebar's category icons (regular or bold with Bold text).
            modes: appRoot.downloadCategories.map(function(c) { return { name: c, symbol: appRoot.sidebarSymbol(appRoot.downloadCategorySymbols[c]) } })
            current: appRoot.downloadCategory
            onModeChosen: function(name) { appRoot.openDownloadCategory(name) }
            placeholderText: appRoot.tr("Search ") + appRoot.tr(appRoot.downloadCategory).toLowerCase() + "…"
            text: appRoot.downloadSearch
            onTextEdited: appRoot.downloadSearch = text
            onAccepted: { appRoot.submitDownloadSearch(text); field.focus = false }
        }
        // Categories live in the sidebar, or come out of the search
        // field: the filters join this row.
        DownloadFilters { visible: appRoot.sidebarDownloadCategories || appRoot.spotlightDownloadSearch || appRoot.downloadCategoryMenuShown; showRefresh: !appRoot.roundDownloadRefresh }
        // With it, Refresh is a round glass button, last in the row.
        ToolbarButton {
            visible: appRoot.roundDownloadRefresh
            symbol: "arrow.clockwise"; hint: appRoot.tr("Refresh")
            ready: !downloadData.catalogueBusy
            turning: downloadData.catalogueBusy || downloadData.shelvesBusy > 0
            onTapped: { downloadData.dropShelves(); appRoot.refreshCatalogue(true) }
        }
        // Top right: cards or rows (Settings › Appearance › Download cards); the
        // density (Comfortable, Compact) stays.
        ToolbarButton {
            visible: !macWindowMetrics.nativeGlassDock
            // Shows the layout a tap switches to.
            symbol: appRoot.downloadCards ? "list.bullet" : "square.grid.2x2"
            hint: appRoot.downloadCards ? appRoot.tr("List") : appRoot.tr("Cards")
            onTapped: appRoot.toggleDownloadCards()
        }
        // Several at once: pick them, then download them together (DownloadBasket.qml).
        ToolbarButton {
            visible: !macWindowMetrics.nativeGlassDock && (basket.possible || basket.open)
            on: basket.open
            symbol: on ? "xmark" : "checkmark.circle"
            name: appRoot.tr("Select"); hint: on ? appRoot.tr("Stop selecting") : appRoot.tr("Select several")
            onTapped: if (basket.open) basket.close(); else basket.begin(null)
        }
        // Favorites: only the projects kept for later, in this category.
        ToolbarButton {
            visible: !macWindowMetrics.nativeGlassDock && appRoot.downloadCategory !== "Versions"
            on: appRoot.downloadFavoritesOnly
            symbol: on ? "star.fill" : "star"
            name: appRoot.tr("Favorites"); hint: on ? appRoot.tr("Show All") : name
            onTapped: appRoot.downloadFavoritesOnly = !on
        }
    }

    RowLayout {
        visible: !appRoot.sidebarDownloadTools && !appRoot.sidebarDownloadCategories && !appRoot.spotlightDownloadSearch && !appRoot.downloadCategoryMenuShown
        opacity: macWindowMetrics.nativeGlassDock ? 0 : 1
        enabled: !macWindowMetrics.nativeGlassDock
        Layout.fillWidth: true
        Layout.preferredHeight: macWindowMetrics.nativeGlassDock ? 44 : 64
        Flickable {
            Layout.fillWidth: true; Layout.minimumWidth: 0
            // The bar insets its capsules by 8 (room for the press
            // lens); pull it back so they line up with the row above.
            Layout.leftMargin: -8
            Layout.preferredHeight: macWindowMetrics.nativeGlassDock ? 44 : 64
            contentWidth: categoryRow.width+16; contentHeight: height
            clip: true; boundsBehavior: Flickable.StopAtBounds
            GlassCategoryBar {
                id: categoryRow
                x: 8; y: 4; width: implicitWidth; height: 56
                options: appRoot.downloadCategories; selected: appRoot.downloadCategory
                foreground: appRoot.ink; accent: appRoot.accentLabel
                // Selected like the Download button: accent tint, bold accent label.
                selectedFill: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.3)
                reducedMotion: glassTuning.reducedMotion
                fusionEnabled: glassTuning.fusionEnabled
                onChosen: function(value) { appRoot.openDownloadCategory(value) }
                material: appRoot.liquidGlass && glassTuning.materialVisible ? categoryMaterial : null
                Component {
                    id: categoryMaterial
                    TunedLiquidGlass {
                        lite: appRoot.performanceMode
                        surface: categoryRow; viewport: contentScene
                        sharpTexture: sceneSharpTexture
                        blurredTexture: glassTuning.needsBlur ? sceneFrostTexture : sceneSharpTexture
                        radius: 20; capsuleCount: categoryRow.options.length
                        capsuleOne: categoryRow.shape(0); capsuleTwo: categoryRow.shape(1)
                        capsuleThree: categoryRow.shape(2); capsuleFour: categoryRow.shape(3); capsuleFive: categoryRow.shape(4)
                        pressedCapsule: categoryRow.lastPressedIndex
                        capsuleFusionProgress: categoryRow.fusionProgress
                        fusionDistance: glassTuning.fusionDistance
                    }
                }
            }
        }
        DownloadFilters {}
    }
    RowLayout {
        visible: downloadToolbar.failed
        Layout.fillWidth: true
        GlassText { text: downloadToolbar.error; Layout.fillWidth: true; wrapMode: Text.WordWrap; color: appRoot.muted }
        ToolbarButton { label: appRoot.tr("Retry"); Layout.preferredWidth: 72; Layout.preferredHeight: 34; radius: 17; onTapped: downloadToolbar.retry(false) }
    }
}
