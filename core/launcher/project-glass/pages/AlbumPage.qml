// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// Every instance's screenshots by day, the newest first (Album.h).
Item {
    id: albumPage
    parent: contentScene
    z: 12
    visible: appRoot.activePage === "Album"
    x: appRoot.contentLeft + 28
    y: appRoot.pageTop()
    Binding on width { value: appRoot.width - appRoot.contentLeft - 56; when: albumPage.visible; restoreMode: Binding.RestoreNone }
    height: appRoot.height - appRoot.contentItem.y - y
    // Of one instance only: its key.
    property string only: ""
    readonly property var owners: { var seen = {}, list = []; album.shots.forEach(function(s) { if (!seen[s.key]) { seen[s.key] = true; list.push({ key: s.key, name: s.from }) } }); return list }
    readonly property var shown: only ? album.shots.filter(function(s) { return s.key === only }) : album.shots
    readonly property real gap: 10
    readonly property int columns: Math.max(2, Math.floor((width + gap) / (250 + gap)))
    readonly property real cellWidth: Math.floor((width - (columns - 1) * gap) / columns)
    readonly property real cellHeight: Math.round(cellWidth * 9 / 16)
    function dayOf(date) { return date.getFullYear() * 10000 + date.getMonth() * 100 + date.getDate() }
    property int today: 0 // "Today" is another day after midnight.
    // A day's name, then its pictures row by row, each with its place among all of them. By key:
    // a picture that goes or comes changes its own rows, and the list stays where it is.
    readonly property var rows: {
        var keys = [], of = {}, day = 0, row = null, n = 0
        function add(key, content) { keys.push(key); of[key] = content }
        if (today) shown.forEach(function(shot, i) {
            var own = dayOf(new Date(shot.time))
            if (own !== day) { day = own; row = null; n = 0; add("day" + own, { day: appRoot.dayText(shot.time) }) }
            if (!row || row.length === columns) { row = []; add(own + "/" + n++, { shots: row }) }
            row.push({ shot: shot, at: i })
        })
        return { keys: keys, of: of }
    }
    // The picture that is open in front: its place here stays empty.
    property int open: -1
    property var places: ({})
    function placeOf(at) { var item = places[at]; return item && item.visible ? item.mapToItem(null, 0, 0, item.width, item.height) : null }
    function show(at) { viewer.get().show(at) }
    readonly property var front: viewer.item
    onVisibleChanged: if (visible) begin(); else { appRoot.pagePlaces.album = list.contentY; album.forget() }
    Component.onCompleted: if (visible) begin()
    function begin() { today = dayOf(new Date()); album.read() }
    // Left, the list is empty: what was chosen stays.
    onOwnersChanged: if (only && owners.length && !owners.some(function(o) { return o.key === only })) only = ""
    // Taken while it is open: the game was in front.
    Connections { target: appRoot; function onActiveChanged() { if (appRoot.active && albumPage.visible && albumPage.open < 0) albumPage.begin() } }
    // From the menu here; the picture in front says it itself (AlbumViewer.qml).
    Connections { target: album; function onRemoved(file, ok) { if (!ok) appRoot.notify(appRoot.tr("Album"), appRoot.tr("The picture could not be moved to the Recycle Bin.")) } }
    Connections { target: appRoot; function onTopRequested() { if (albumPage.visible) { list.cancelFlick(); list.positionViewAtBeginning() } } }

    ListView {
        id: list
        objectName: "albumList"
        x: 0; y: -albumPage.y - appRoot.contentItem.y
        width: parent.width; height: appRoot.height
        topMargin: albumPage.y + appRoot.contentItem.y
        bottomMargin: bottomDock.barHeight + 44
        boundsBehavior: appRoot.listEdge
        model: KeyModel { keys: albumPage.rows.keys }
        cacheBuffer: 200
        // Back where it was once the pictures are there again.
        onCountChanged: if (count && appRoot.pagePlaces.album !== undefined) { var y = appRoot.pagePlaces.album; delete appRoot.pagePlaces.album; Qt.callLater(function() { list.contentY = Math.max(-list.topMargin, Math.min(y, list.contentHeight + list.bottomMargin - list.height)) }) }
        header: Item {
            width: list.width; height: 64
            BackdropText { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr("Album"); color: appRoot.ink; font.pixelSize: 26; font.bold: true }
            Row {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                BackdropText { anchors.verticalCenter: parent.verticalCenter; visible: albumPage.shown.length > 0; text: appRoot.tr("%1 pictures").replace("%1", albumPage.shown.length); color: appRoot.muted; font.pixelSize: 13 }
                GlassSelect {
                    visible: albumPage.owners.length > 1
                    width: 210
                    readonly property string all: appRoot.tr("All instances")
                    // Two instances can have one name.
                    function nameOf(owner) { return albumPage.owners.filter(function(o) { return o.name === owner.name }).length > 1 ? owner.name + " (" + owner.key.slice(6) + ")" : owner.name }
                    options: [all].concat(albumPage.owners.map(nameOf))
                    selected: { var o = albumPage.owners.find(function(o) { return o.key === albumPage.only }); return o ? nameOf(o) : all }
                    onChosen: function(value) { var o = albumPage.owners.find(function(o) { return nameOf(o) === value }); albumPage.only = o ? o.key : ""; list.positionViewAtBeginning() }
                }
            }
        }
        delegate: Item {
            id: albumRow
            required property string key
            // As text: a row that is as it was keeps its pictures.
            readonly property string facts: JSON.stringify(albumPage.rows.of[key] || {})
            readonly property var modelData: JSON.parse(facts)
            width: list.width; height: modelData.day ? 44 : albumPage.cellHeight + albumPage.gap
            BackdropText { visible: !!albumRow.modelData.day; anchors.bottom: parent.bottom; anchors.bottomMargin: 10; text: albumRow.modelData.day || ""; color: appRoot.ink; font.pixelSize: 16; font.bold: true }
            Row {
                spacing: albumPage.gap
                Repeater {
                    model: albumRow.modelData.shots || []
                    delegate: AlbumThumb {
                        width: albumPage.cellWidth; height: albumPage.cellHeight
                        page: albumPage
                    }
                }
            }
        }
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded; topPadding: list.topMargin; bottomPadding: list.bottomMargin }
    }
    Column {
        visible: !album.busy && !albumPage.shown.length
        anchors.centerIn: parent; width: Math.min(420, parent.width - 40); spacing: 10
        SymbolImage { anchors.horizontalCenter: parent.horizontalCenter; width: 44; height: 44; symbol: "photo"; tint: appRoot.muted }
        GlassText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: appRoot.tr("No screenshots yet"); color: appRoot.ink; font.pixelSize: 18; font.bold: true }
        GlassText { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: appRoot.tr("Press F2 in the game. What you take in any instance appears here."); color: appRoot.muted; font.pixelSize: 14 }
    }
    OnDemand { id: viewer; sourceComponent: AlbumViewer { page: albumPage } }
    OnDemand {
        id: shotMenu
        sourceComponent: GlassMenu {
            parent: appRoot.contentItem
            property var shot: null
            GlassMenuItem { text: appRoot.tr("Copy"); onTriggered: appRoot.copyShot(shotMenu.item.shot) }
            GlassMenuItem { text: appRoot.tr("Show in folder"); onTriggered: prismBridge.showInFolder(shotMenu.item.shot.file) }
            GlassMenuItem { text: appRoot.tr("Use as card picture"); onTriggered: appRoot.useShot(shotMenu.item.shot) }
            GlassMenuSeparator { }
            GlassMenuItem { text: appRoot.tr("Move to Recycle Bin"); destructive: true; onTriggered: album.remove(shotMenu.item.shot.file) }
        }
    }
    function openMenu(shot, x, y) { shotMenu.get().shot = shot; shotMenu.item.show(x, y) }
}
