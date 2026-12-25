// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Settings › Appearance › Background › Slideshow (Wallpapers.h).
SettingsBlock {
    id: slideshowOptions
    component Option: Row {
        property string title: ""
        width: parent ? parent.width : 0; spacing: 10
        GlassText { anchors.verticalCenter: parent.verticalCenter; text: parent.title; color: appRoot.ink; font.pixelSize: 14; width: parent.width - 170; elide: Text.ElideRight }
    }
    // What has come or gone in the folder since the last change.
    onVisibleChanged: if (visible) wallpapers.refresh()
    Component.onCompleted: if (visible) wallpapers.refresh()
    Connections {
        target: appRoot
        function onActivePageChanged() { if (appRoot.activePage !== "Settings") appRoot.choosingSlides = false }
    }
    Row {
        width: parent.width; spacing: 10
        GroupButton { id: slideFilesButton; text: appRoot.tr("Choose pictures…"); onClicked: slideFilesDialog.open() }
        GroupButton { id: slideFolderButton; text: appRoot.tr("Choose folder…"); onClicked: slideFolderDialog.open() }
        GlassText {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - slideFilesButton.width - slideFolderButton.width - 20; elide: Text.ElideMiddle; textFormat: Text.PlainText
            text: !wallpapers.chosen ? appRoot.tr("No pictures chosen yet: the background stays as it is.")
                  : wallpapers.source.length ? wallpapers.source : appRoot.tr("%1 pictures").replace("%1", wallpapers.count)
            color: appRoot.muted; font.pixelSize: 12
        }
    }
    Row {
        visible: wallpapers.chosen
        width: parent.width; spacing: 10
        GroupButton { id: previousSlide; text: appRoot.tr("Previous picture"); enabled: wallpapers.count > 1; onClicked: wallpapers.previous() }
        GroupButton { id: nextSlide; text: appRoot.tr("Next picture"); enabled: wallpapers.count > 1; onClicked: wallpapers.next() }
        GlassText {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - previousSlide.width - nextSlide.width - 20; elide: Text.ElideMiddle; textFormat: Text.PlainText
            text: wallpapers.empty ? appRoot.tr("No pictures found here now. The last one stays.")
                  : wallpapers.position ? wallpapers.currentName + " · " + appRoot.tr("%1 of %2").replace("%1", wallpapers.position).replace("%2", wallpapers.count)
                  : wallpapers.currentName
            color: appRoot.muted; font.pixelSize: 12
        }
    }
    Option {
        visible: wallpapers.folderChosen; title: appRoot.tr("Include subfolders")
        Item { width: 160; height: subfolderSwitch.height; GlassSwitch { id: subfolderSwitch; anchors.right: parent.right; checked: wallpapers.subfolders; onToggled: wallpapers.subfolders = checked } }
    }
    Option {
        title: appRoot.tr("Change every")
        GlassSelect {
            readonly property var seconds: [60, 300, 600, 1800, 3600, 21600, 86400, 0]
            width: 160; options: ["1 minute", "5 minutes", "10 minutes", "30 minutes", "1 hour", "6 hours", "1 day", "Each start"]
            selected: options[Math.max(0, seconds.indexOf(wallpapers.interval))]
            onChosen: function(value) { wallpapers.interval = seconds[options.indexOf(value)] }
        }
    }
    Option {
        title: appRoot.tr("Order")
        GlassSelect {
            readonly property var orders: ["Name", "Newest", "Oldest", "Random", "Chosen"]
            readonly property var labels: ["By name", "Newest first", "Oldest first", "Random", "As chosen"]
            width: 160; options: wallpapers.folderChosen ? labels.slice(0, 4) : labels
            selected: labels[Math.max(0, orders.indexOf(wallpapers.order))]
            onChosen: function(value) { wallpapers.order = orders[labels.indexOf(value)] }
        }
    }
    PlacementRow { width: parent.width }
    Option {
        title: appRoot.tr("Pause on battery power")
        Item { width: 160; height: batterySwitch.height; GlassSwitch { id: batterySwitch; anchors.right: parent.right; checked: wallpapers.batteryPause; onToggled: wallpapers.batteryPause = checked } }
    }
}
