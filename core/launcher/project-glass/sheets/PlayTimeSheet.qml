// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

// How long was played, and what (iPadOS's Screen Time): a week, a month or a year of bars, the
// average across them, and the instances by their time. A bar that is tapped is looked at alone.
LazySheet {
    id: playTimeSheet
    width: Math.min(620, appRoot.width - 48)
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string unit: "Week"
    property int back: 0
    property int bar: -1
    readonly property var facts: { playStats.revision; return visible && playStats.ready ? playStats.view(unit.toLowerCase(), back, bar) : null }
    onAboutToShow: { back = 0; bar = -1; playStats.open() }
    onClosed: playStats.close()
    function turn(by) { if (by > 0 ? facts && facts.older : back > 0) { bar = -1; back += by } }
    property string padPartHint: "Earlier, later"
    Connections { target: pad; enabled: playTimeSheet.visible; function onSheetPartRequested(way) { playTimeSheet.turn(-way) } }
    function duration(seconds) {
        var minutes = Math.round(seconds / 60), h = Math.floor(minutes / 60), m = minutes % 60
        if (seconds > 0 && minutes === 0) return appRoot.tr("under 1 min")
        return h === 0 ? appRoot.tr("%1 min").replace("%1", m) : m === 0 ? appRoot.tr("%1 h").replace("%1", h) : appRoot.tr("%1 h %2 min").replace("%1", h).replace("%2", m)
    }
    body: Item {
        id: view
        implicitHeight: Math.min(page.implicitHeight, appRoot.height - 60)
        readonly property var shown: playTimeSheet.facts || ({ bars: [], rows: [], seconds: 0, average: 0, before: 0, launches: 0, longest: 0, days: 0 })
        // The axis: three lines at most, at round times.
        readonly property real highest: shown.bars.reduce(function(m, b) { return Math.max(m, b.seconds) }, 0)
        readonly property real gridStep: {
            var steps = [600, 900, 1800, 3600, 7200, 10800, 14400, 21600, 28800, 43200, 86400, 180000, 360000, 720000]
            for (var i = 0; i < steps.length; i++) if (highest <= steps[i] * 3) return steps[i]
            return 1440000
        }
        readonly property real ceiling: Math.max(gridStep, Math.ceil(highest / gridStep) * gridStep)
        function begin() { list.contentY = 0 }
        Flickable {
            id: list
            anchors.fill: parent
            contentWidth: width; contentHeight: page.implicitHeight
            clip: true; boundsBehavior: appRoot.listEdge
            interactive: contentHeight > height + 1
            ScrollBar.vertical: ScrollBar { }
            Column {
                id: page
                x: 24; width: list.width - 48
                topPadding: 24; bottomPadding: 22; spacing: 16
                // Title, unit
                Item {
                    width: parent.width; height: 34
                    GlassText { anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr("Play Time"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
                    GlassSegments {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(280, parent.width - 150)
                        options: ["Week", "Month", "Year"]; selected: playTimeSheet.unit
                        onChosen: function(value) { playTimeSheet.unit = value; playTimeSheet.back = 0; playTimeSheet.bar = -1 }
                    }
                }
                // The span and what it comes to
                Item {
                    width: parent.width; height: 62
                    Column {
                        anchors.verticalCenter: parent.verticalCenter; width: parent.width - 100; spacing: 1
                        GlassText { width: parent.width; text: view.shown.title || " "; color: appRoot.muted; font.pixelSize: 13; elide: Text.ElideRight }
                        GlassText { width: parent.width; text: playTimeSheet.facts ? playTimeSheet.duration(view.shown.seconds) : " "; color: appRoot.ink; font.pixelSize: 30; font.bold: true; elide: Text.ElideRight }
                        GlassText {
                            width: parent.width; color: appRoot.muted; font.pixelSize: 12; elide: Text.ElideRight
                            // Compared only where both are whole, or the week would always be behind.
                            readonly property real change: view.shown.before > 0 ? view.shown.seconds / view.shown.before - 1 : 0
                            text: playTimeSheet.bar >= 0 ? appRoot.tr("Tap the bar again for all of them")
                                : playTimeSheet.back > 0 && view.shown.before > 0 && Math.abs(change) >= 0.005
                                  ? (change > 0 ? appRoot.tr("%1% more than the one before") : appRoot.tr("%1% less than the one before")).replace("%1", Math.round(Math.abs(change) * 100))
                                  : view.shown.average > 0 ? appRoot.tr("%1 a day on average").replace("%1", playTimeSheet.duration(view.shown.average)) : " "
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                        CircleGlyphButton { width: 32; height: 32; glyph: "‹"; enabled: !!view.shown.older; opacity: enabled ? 1 : 0.35; Accessible.name: appRoot.tr("Earlier"); onClicked: playTimeSheet.turn(1) }
                        CircleGlyphButton { width: 32; height: 32; glyph: "›"; enabled: !!view.shown.newer; opacity: enabled ? 1 : 0.35; Accessible.name: appRoot.tr("Later"); onClicked: playTimeSheet.turn(-1) }
                    }
                }
                // The bars
                Item {
                    id: chart
                    width: parent.width; height: 178
                    readonly property real plotWidth: width - 46
                    readonly property real plotHeight: height - 24
                    readonly property int count: Math.max(1, view.shown.bars.length)
                    readonly property real slot: plotWidth / count
                    property int over: -1
                    // The controller has gone on to something else.
                    Connections { target: pad; function onFocusedChanged() { if (inputMode.pad && !(pad.focused && pad.focused.isBar)) chart.over = -1 } }
                    Connections { target: playTimeSheet; function onBackChanged() { chart.over = -1 } function onUnitChanged() { chart.over = -1 } function onVisibleChanged() { chart.over = -1 } }
                    // Drawn sideways by a finger: the week before, or after.
                    DragHandler {
                        target: null; acceptedDevices: PointerDevice.TouchScreen; yAxis.enabled: false
                        property real way: 0
                        onCentroidChanged: if (active) way = centroid.scenePosition.x - centroid.scenePressPosition.x + centroid.velocity.x * 0.15
                        onActiveChanged: { if (!active && Math.abs(way) > 60) playTimeSheet.turn(way > 0 ? 1 : -1); way = 0 }
                    }
                    Repeater {
                        model: view.highest > 0 ? Math.round(view.ceiling / view.gridStep) + 1 : 1
                        Item {
                            required property int index
                            y: chart.plotHeight - index * view.gridStep / view.ceiling * chart.plotHeight; width: chart.width; height: 1
                            Rectangle { width: chart.plotWidth; height: 1; color: appRoot.ink; opacity: index === 0 ? 0.22 : 0.1 }
                            GlassText {
                                // The average's own label goes before one that it would touch.
                                visible: index > 0 && !(average.visible && Math.abs(average.y - parent.y) < 13)
                                anchors.right: parent.right; y: -height / 2
                                readonly property real at: index * view.gridStep
                                text: at < 3600 || view.gridStep < 3600 ? appRoot.tr("%1 min").replace("%1", at / 60) : appRoot.tr("%1 h").replace("%1", at / 3600)
                                color: appRoot.muted; font.pixelSize: 10
                            }
                        }
                    }
                    Repeater {
                        model: view.shown.bars.length
                        Item {
                            id: column
                            required property int index
                            readonly property var value: view.shown.bars[index] || ({ seconds: 0, label: "", name: "" })
                            readonly property bool lit: chart.over === index || playTimeSheet.bar === index
                            x: index * chart.slot; width: chart.slot; height: chart.height
                            // Round where it ends, square on the line it stands on.
                            Item {
                                id: stem
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.max(3, Math.min(24, chart.slot - (chart.count > 20 ? 4 : 10)))
                                property real tall: view.highest > 0 ? column.value.seconds / view.ceiling * chart.plotHeight : 0
                                Behavior on tall { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 380; easing.type: Easing.OutQuint } }
                                height: column.value.seconds > 0 ? Math.max(2, tall) : tall
                                y: chart.plotHeight - height; clip: true
                                opacity: playTimeSheet.bar >= 0 && playTimeSheet.bar !== column.index ? 0.35 : 1
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                                Rectangle { width: parent.width; height: parent.height + radius; radius: Math.min(4, parent.width / 2); color: column.lit ? Qt.lighter(appRoot.accent, appRoot.darkMode ? 1.2 : 1.1) : appRoot.accent }
                            }
                            GlassText {
                                anchors.horizontalCenter: parent.horizontalCenter; y: chart.plotHeight + 7
                                text: column.value.label; color: column.value.ahead ? Qt.rgba(appRoot.muted.r, appRoot.muted.g, appRoot.muted.b, 0.5) : appRoot.muted; font.pixelSize: 11
                            }
                            MouseArea {
                                anchors.fill: parent; hoverEnabled: true
                                enabled: !column.value.ahead
                                readonly property bool isBar: true
                                cursorShape: column.value.seconds > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                Pad.onEntered: chart.over = column.index
                                onEntered: chart.over = column.index
                                onExited: if (chart.over === column.index) chart.over = -1
                                onClicked: if (column.value.seconds > 0) playTimeSheet.bar = playTimeSheet.bar === column.index ? -1 : column.index
                            }
                            Accessible.role: Accessible.StaticText
                            Accessible.name: value.name + ": " + playTimeSheet.duration(value.seconds)
                        }
                    }
                    // The average, across them all.
                    Item {
                        id: average
                        visible: playTimeSheet.bar < 0 && playTimeSheet.unit !== "Year" && view.shown.average > 0 && view.shown.days > 1
                        y: chart.plotHeight - view.shown.average / view.ceiling * chart.plotHeight; width: chart.width; height: 1
                        Behavior on y { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 380; easing.type: Easing.OutQuint } }
                        Row { spacing: 4; clip: true; width: chart.plotWidth; height: 2; y: -1; Repeater { model: Math.max(0, Math.ceil(chart.plotWidth / 10)); Rectangle { width: 6; height: 1.5; color: appRoot.ink; opacity: 0.6 } } }
                        Rectangle {
                            anchors.right: parent.right; y: -height / 2; width: averageLabel.implicitWidth + 8; height: 15; radius: 7.5
                            color: appRoot.darkMode ? "#3A3A3C" : "#E9E9EB"
                            GlassText { id: averageLabel; anchors.centerIn: parent; text: appRoot.tr("avg."); color: appRoot.ink; font.pixelSize: 10 }
                        }
                    }
                    // What the bar under the pointer says.
                    Rectangle {
                        readonly property var value: chart.over >= 0 ? view.shown.bars[chart.over] : null
                        visible: opacity > 0; opacity: value ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 110 } }
                        Behavior on x { enabled: parent.over >= 0 && !glassTuning.reducedMotion; NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        property string first: ""
                        property string second: ""
                        onValueChanged: if (value) { first = playTimeSheet.duration(value.seconds); second = value.name }
                        width: tipText.width + 20; height: 40; radius: 10
                        x: Math.max(0, Math.min(chart.width - width, (chart.over + 0.5) * chart.slot - width / 2))
                        y: Math.max(-14, (value && view.highest > 0 ? chart.plotHeight * (1 - value.seconds / view.ceiling) : chart.plotHeight) - height - 6)
                        color: appRoot.darkMode ? "#F23A3A3C" : "#F2FFFFFF"; border.width: 1; border.color: appRoot.darkMode ? "#26FFFFFF" : "#1A000000"
                        Column {
                            id: tipText
                            anchors.centerIn: parent
                            GlassText { text: parent.parent.first; color: appRoot.ink; font.pixelSize: 13; font.bold: true }
                            GlassText { text: parent.parent.second; color: appRoot.muted; font.pixelSize: 11 }
                        }
                    }
                    GlassText {
                        anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        visible: !!playTimeSheet.facts && view.highest === 0
                        text: !view.shown.empty ? appRoot.tr("Nothing was played here.") : appRoot.recordPlayTime ? appRoot.tr("Nothing recorded yet. It begins with the next game you start.") : appRoot.tr("Recording is switched off in Settings › Launch.")
                        color: appRoot.muted; font.pixelSize: 14
                    }
                }
                // Three numbers
                Row {
                    width: parent.width; spacing: 10; visible: view.shown.seconds > 0
                    Repeater {
                        model: [[appRoot.tr("Times played"), String(view.shown.launches), ""],
                                [appRoot.tr("Longest session"), playTimeSheet.duration(view.shown.longest), view.shown.longestName || ""],
                                [appRoot.tr("Days played"), String(view.shown.days), ""]]
                        Rectangle {
                            required property var modelData
                            width: (page.width - 20) / 3; height: 58; radius: 14
                            color: appRoot.darkMode ? "#14FFFFFF" : "#0D000000"
                            Column {
                                x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24; spacing: 2
                                GlassText { width: parent.width; text: modelData[0]; color: appRoot.muted; font.pixelSize: 11; elide: Text.ElideRight }
                                GlassText { width: parent.width; text: modelData[1]; color: appRoot.ink; font.pixelSize: 17; font.bold: true; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 12; elide: Text.ElideRight }
                            }
                        }
                    }
                }
                // By instance
                Column {
                    width: parent.width; spacing: 2; visible: view.shown.rows.length > 0
                    GlassText { text: appRoot.tr("Most played"); color: appRoot.ink; font.pixelSize: 15; font.bold: true; bottomPadding: 6 }
                    Repeater {
                        model: view.shown.rows.length
                        Item {
                            id: row
                            required property int index
                            readonly property var value: view.shown.rows[index] || ({ key: "", name: "", seconds: 0, launches: 0, gone: false })
                            readonly property var card: appRoot.cardOf[value.key] || null
                            width: page.width; height: 48
                            RoundedInstanceImage {
                                anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; cornerRadius: 9; opacity: row.value.gone ? 0.5 : 1
                                defaultArtwork: !row.card || !row.card.background
                                source: row.card ? row.card.background || appRoot.defaultCardArt(row.card) : appRoot.defaultCardArt({})
                                placement: row.card ? row.card.backgroundPlacement : ({})
                                backing: appRoot.darkMode ? "#2C2C2E" : "#E5E5EA"
                            }
                            GlassText {
                                x: 46; y: 6; width: parent.width - x - rowTime.width - 14; elide: Text.ElideRight
                                text: row.value.name + (row.value.gone ? "  ·  " + appRoot.tr("deleted") : ""); textFormat: Text.PlainText; color: appRoot.ink; font.pixelSize: 14
                            }
                            GlassText { id: rowTime; anchors.right: parent.right; y: 6; text: playTimeSheet.duration(row.value.seconds); color: appRoot.ink; font.pixelSize: 14 }
                            Rectangle { x: 46; y: 31; width: parent.width - x - 74; height: 6; radius: 3; color: appRoot.darkMode ? "#1AFFFFFF" : "#12000000"
                                Rectangle {
                                    height: parent.height; radius: 3; color: appRoot.accent
                                    width: Math.max(6, parent.width * row.value.seconds / Math.max(1, view.shown.rows[0] ? view.shown.rows[0].seconds : 1))
                                    Behavior on width { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 380; easing.type: Easing.OutQuint } }
                                }
                            }
                            GlassText { anchors.right: parent.right; y: 27; text: appRoot.tr("%1×").replace("%1", row.value.launches); visible: row.value.launches > 0; color: appRoot.muted; font.pixelSize: 11 }
                        }
                    }
                }
                Item {
                    width: parent.width; height: Math.max(34, footNote.implicitHeight)
                    GlassText {
                        id: footNote
                        anchors.verticalCenter: parent.verticalCenter; width: parent.width - closeButton.width - 16; wrapMode: Text.Wrap
                        text: appRoot.tr("Kept on this computer only.") + (view.shown.since ? " " + appRoot.tr("Recorded since %1.").replace("%1", view.shown.since) : "")
                        color: appRoot.muted; font.pixelSize: 11
                    }
                    ConnectionButton { id: closeButton; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: appRoot.tr("Close"); onClicked: playTimeSheet.close() }
                }
            }
        }
    }
}
