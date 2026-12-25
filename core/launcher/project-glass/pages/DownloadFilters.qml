// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// Download toolbar filters: refresh, loader (Mods only) and sort.
RowLayout {
    // Off when the Spotlight-style search field has its own round Refresh.
    property bool showRefresh: true
    spacing: 6
    GlassSelect {
        visible: appRoot.downloadCategory === "Mods"
        Layout.preferredWidth: 132
        Layout.preferredHeight: appRoot.downloadControlHeight
        controlHeight: appRoot.downloadControlHeight
        cornerRadius: appRoot.downloadControlRadius
        glassMaterial: true; overArtwork: true
        options: ["All loaders", "Fabric", "Forge", "NeoForge", "Quilt"]
        selected: appRoot.downloadLoaderFilter
        onChosen: function(value) { appRoot.downloadLoaderFilter = value }
    }
    GlassSelect {
        // The browse rows have an order each.
        visible: !appRoot.downloadShelvesShown
        Layout.preferredWidth: 142
        Layout.preferredHeight: appRoot.downloadControlHeight
        controlHeight: appRoot.downloadControlHeight
        cornerRadius: appRoot.downloadControlRadius
        glassMaterial: true; overArtwork: true
        options: ["Featured", "Most Downloaded", "Newest", "Updated"]
        selected: appRoot.downloadSort
        onChosen: function(value) { appRoot.downloadSort = value }
    }
    // Refresh at the far right of the toolbar.
    ToolbarButton {
        visible: parent.showRefresh
        label: appRoot.tr("Refresh"); labelFont.pixelSize: 13
        ready: !downloadData.catalogueBusy
        Layout.preferredWidth: 84
        onTapped: { downloadData.dropShelves(); appRoot.refreshCatalogue(true) }
    }
}
