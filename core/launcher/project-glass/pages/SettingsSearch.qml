// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The Settings search (Apple Settings): a capsule field with a magnifier, a clear
// button while typing, and the matching settings listed below. Choosing one scrolls
// to it and lights it briefly. Closed until the bar's search button opens it: at the
// top of the page, above the header card, sliding down into place (user, 2026-12-10).
Column {
    id: settingsSearch
    property alias slot: settingsSearchSlot
    width: parent ? parent.width : 0; spacing: 10
    property string query: ""
    property int highlighted: 0
    // Not a binding: it would listen to every item of the page.
    property var results: []
    onQueryChanged: { highlighted = 0; results = query.trim().length ? find(query) : [] }
    function find(text) {
        var q = text.trim().toLowerCase(), found = []
        var stops = pageContent.railSections.map(function(section) {
            return {title: appRoot.tr(section.title), y: section.item.mapToItem(settingsContent, 0, 0).y}
        })
        function sectionAt(y) { var t = ""; for (var i = 0; i < stops.length; ++i) if (stops[i].y <= y + 1) t = stops[i].title; return t }
        // What is folded away (SettingsLayout.qml) is where its fold is.
        function visit(item, fold) {
            if (!item.visible || item === settingsSearch) return
            if (item.unfold && item.height === 0) fold = item
            if (item.isSettingsRow === true) {
                var section = sectionAt((fold || item).mapToItem(settingsContent, 0, 0).y)
                if (item.title.length && (item.title.toLowerCase().indexOf(q) >= 0 || section.toLowerCase().indexOf(q) >= 0))
                    found.push({row: item, title: item.title, section: section, symbol: item.symbol, tile: String(item.tileColor)})
                return
            }
            for (var i = 0; i < item.children.length; ++i) visit(item.children[i], fold)
        }
        visit(settingsColumn, null)
        return found.slice(0, 40)
    }
    function reveal(result) {
        if (!result || !result.row) return
        settingsSearchInput.focus = false
        query = ""
        // It may be folded away (SettingsLayout.qml).
        for (var item = result.row.parent; item; item = item.parent) if (item.unfold) item.unfold()
        // After the results list closes, the row has its final place.
        Qt.callLater(pageContent.revealRow, result.row)
    }
    Connections {
        target: appRoot
        function onSettingsSearchOpenChanged() {
            if (appRoot.settingsSearchOpen) {
                pageContent.scrollTo(0)
                settingsSearchInput.forceActiveFocus()
            } else {
                settingsSearch.query = ""
                settingsSearchInput.focus = false
            }
        }
    }
    Item {
        id: settingsSearchSlot
        property real reveal: appRoot.settingsSearchOpen ? 1 : 0
        Behavior on reveal { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        width: parent.width; height: Math.round(reveal * settingsSearchField.height)
        clip: true
        Item {
            id: settingsSearchField
            y: settingsSearchSlot.height - height
            opacity: settingsSearchSlot.reveal
            width: parent.width; height: appRoot.downloadControlHeight
            SearchField {
                id: settingsSearchInput
                anchors.fill: parent
                placeholderText: appRoot.tr("Search")
                rightPadding: clearSearch.visible ? 36 : 14
                text: settingsSearch.query
                onTextEdited: settingsSearch.query = text
                Keys.onEscapePressed: appRoot.closeSettingsSearch()
                Keys.onDownPressed: settingsSearch.highlighted = Math.min(settingsSearch.results.length - 1, settingsSearch.highlighted + 1)
                Keys.onUpPressed: settingsSearch.highlighted = Math.max(0, settingsSearch.highlighted - 1)
                onAccepted: settingsSearch.reveal(settingsSearch.results[settingsSearch.highlighted])
            }
            // Clear: a filled grey circle with a white x, as on iOS.
            Rectangle {
                id: clearSearch
                visible: settingsSearch.query.length > 0
                anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                width: 17; height: 17; radius: 8.5
                color: appRoot.darkMode ? "#99EBEBF5" : "#8C3C3C43"
                SymbolImage { anchors.centerIn: parent; width: 9; height: 9; symbol: "xmark"; tint: appRoot.darkMode ? "#1C1C1E" : "white" }
                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: { settingsSearch.query = ""; settingsSearchInput.forceActiveFocus() } }
            }
        }
    }
    SettingsSection {
        visible: appRoot.settingsSearchOpen && settingsSearch.query.trim().length > 0
        Repeater {
            model: settingsSearch.results
            delegate: Item {
                id: resultRow
                required property var modelData
                required property int index
                readonly property bool lit: index === settingsSearch.highlighted
                width: parent ? parent.width : 0; height: 48
                Rectangle {
                    anchors.fill: parent; anchors.margins: 4; radius: 20
                    color: resultRow.lit || resultHover.hovered ? (appRoot.darkMode ? "#16FFFFFF" : "#10000000") : "transparent"
                }
                Rectangle {
                    visible: resultRow.modelData.symbol.length > 0
                    x: 18; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 7; color: resultRow.modelData.tile
                    SymbolImage { anchors.centerIn: parent; width: 16; height: 16; symbol: resultRow.modelData.symbol; tint: "white" }
                }
                GlassText {
                    x: 56; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - resultSection.implicitWidth - 32
                    text: resultRow.modelData.title; color: appRoot.ink; font.pixelSize: 15
                    elide: Text.ElideRight; textFormat: Text.PlainText
                }
                GlassText {
                    id: resultSection
                    anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                    text: resultRow.modelData.section; color: appRoot.muted; font.pixelSize: 13; textFormat: Text.PlainText
                }
                Rectangle {
                    visible: resultRow.index < settingsSearch.results.length - 1
                    anchors.left: parent.left; anchors.leftMargin: 56
                    anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom
                    height: 1; color: appRoot.darkMode ? "#2EFFFFFF" : "#26000000"
                }
                HoverHandler { id: resultHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: settingsSearch.reveal(resultRow.modelData) }
            }
        }
        GlassText {
            visible: settingsSearch.results.length === 0
            width: parent ? parent.width : 0; height: 64
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: appRoot.tr("No Results for “%1”").replace("%1", settingsSearch.query.trim())
            color: appRoot.muted; font.pixelSize: 15; textFormat: Text.PlainText
        }
    }
}
