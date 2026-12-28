// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Apple Music-inspired persistent launch bar. While several downloads are picked, or run, the same
// piece of glass is the bar for them (DownloadBasket.qml): it changes its width and its contents.
GlassPane {
    id: bottomDock
    // Used from outside.
    property alias bottomHover: bottomHover
    property alias dockInstanceIcon: dockInstanceIcon
    objectName: "bottomDock"
    primaryGlass: true
    holdsText: true
    color: appRoot.materialTint
    rimColor: appRoot.hairline
    z: 85
    readonly property real room: appRoot.width - appRoot.contentLeft - 48
    // A pinned world or server is chosen: the bar shows that, and starts into it.
    readonly property var pin: appRoot.selectedPin
    // 0 the launch bar, 1 the basket's; a spring, so it can turn round at any moment.
    readonly property bool turned: basket.shown || ((basket.running || prismBridge.batchWaits) && basket.here)
    onTurnedChanged: { if (turned) appRoot.instancePickerOpen = false; turn.set(turned ? 1 : 0, glassTuning.reducedMotion) }
    GlisseSpring { id: turn; stiffness: 320; damping: 36 }
    readonly property real t: Math.max(0, Math.min(1, turn.value))
    width: Math.min(560, room) + (Math.min(430, room) - Math.min(560, room)) * turn.value
    // The bar's own height; the basket's list stands above it, in the same glass.
    readonly property real barHeight: sidebarAccountFooter.height
    readonly property real listHeight: basket.unfolded && basketBar.item ? basketBar.item.listHeight : 0
    onListHeightChanged: grow.set(listHeight, glassTuning.reducedMotion)
    GlisseSpring { id: grow; stiffness: 300; damping: 34 }
    height: barHeight + Math.max(0, grow.value)
    // Center the launch bar in the available content area, not at
    // the sidebar edge. The account panel remains stationary.
    x: appRoot.contentLeft + (appRoot.width - appRoot.contentLeft - width) / 2
    visible: !macWindowMetrics.nativeGlassDock
    anchors.bottom: parent.bottom
    anchors.bottomMargin: sidebarAccountFooter.anchors.bottomMargin
    radius: barHeight / 2 + (Math.min(30, barHeight / 2) - barHeight / 2) * Math.min(1, Math.max(0, grow.value) / 60); emphasized: true
    HoverHandler { id: bottomHover }
    MouseArea {
        objectName: "dockInputShield"
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true; preventStealing: !inputMode.touch
        propagateComposedEvents: false
        scrollGestureEnabled: true
        onPressed: function(mouse) { mouse.accepted = true }
        onDoubleClicked: function(mouse) { mouse.accepted = true }
        onWheel: function(wheel) { wheel.accepted = true }
    }
    // The Launch button sits as far from the dock's end as from its top
    // and bottom; the artwork gets a wider leading inset, as the album art
    // in Apple Music's mini player on iOS.
    Item {
        width: parent.width; height: bottomDock.barHeight; anchors.bottom: parent.bottom
        opacity: Math.max(0, 1 - 2.2 * bottomDock.t); visible: opacity > 0; enabled: !bottomDock.turned
        scale: 1 - 0.05 * bottomDock.t
        Rectangle {
            id: dockInstanceIcon
            x: (bottomDock.barHeight - height) / 2 + 7
            anchors.verticalCenter: parent.verticalCenter
            width: 46; height: 46; radius: 14
            // The opaque tile is drawn by RoundedInstanceImage, in its continuous corners.
            color: "transparent"
            RoundedInstanceImage {anchors.fill:parent;readonly property string own:!bottomDock.pin ? "" : bottomDock.pin.background || (bottomDock.pin.kind==="world" ? String(Qt.resolvedUrl("../assets/version-grass.png")) : "")
                source:own || appRoot.selectedDockArtwork;defaultArtwork:!own && appRoot.selectedDockDefaultArtwork;cornerRadius:14
                backing: appRoot.darkMode ? "#2C2C2E" : "#E5E5EA"
                placement:!own && appRoot.selectedDockCard && appRoot.selectedDockCard.backgroundPlacement || ({})}
            // Open picker: the artwork turns into a close glyph (a chevron in
            // an outlined square), as a macOS Dock stack while it is open.
            Rectangle {
                anchors.fill: parent; radius: parent.radius
                color: appRoot.darkMode ? "#1C1C1E" : "#3A3A3C"
                border.width: 2.5; border.color: "white"
                opacity: appRoot.instancePickerOpen ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: glassTuning.reducedMotion ? 0 : 160 } }
                SymbolImage { anchors.centerIn: parent; anchors.verticalCenterOffset: 2; width: 22; height: 22; symbol: "chevron.down"; tint: "white" }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: appRoot.instancePickerOpen = !appRoot.instancePickerOpen
            }
        }
        Column {
            anchors.left: dockInstanceIcon.right; anchors.leftMargin: 14
            anchors.right: dockLaunchButton.left; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter; spacing: 2
            // As the iPad's playback bar: both lines in pure white (light: black), only the weight differs.
            GlassText { text: bottomDock.pin ? bottomDock.pin.label : appRoot.selectedLabel(); color: appRoot.darkMode ? "white" : "black"; font.bold: true; font.pixelSize: 14; width: parent.width; elide: Text.ElideRight }
            GlassText { text: bottomDock.pin ? bottomDock.pin.version : appRoot.selectedVersion(); color: appRoot.darkMode ? "white" : "black"; font.pixelSize: 13; width: parent.width; elide: Text.ElideRight }
        }
        GlassPane {
            id: dockLaunchButton
            anchors.right: parent.right; anchors.rightMargin: (bottomDock.barHeight - height) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 105; height: 42; radius: 21
            backdropBlur:true
            // On the glass the label is the ink; on Ultra Performance's plain accent what reads on that.
            readonly property color label: appRoot.ultra ? appRoot.accentButtonText : appRoot.ink
            prominent: appRoot.liquidGlass
            color: appRoot.ultra ? appRoot.accent : Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,0.45)
            // Liquid Glass press: the button swells under the finger and
            // springs back (Apple), on top of the material's own response.
            scale: glassTuning.reducedMotion ? 1 : dockLaunchArea.pressed ? 1.1 : dockLaunchArea.containsMouse ? 1.03 : 1
            Behavior on scale { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.002 } }
            // The play symbol at the label's cap height, centred on it (the
            // ▶ character was small and sat low beside the text).
            Row {
                anchors.centerIn: parent
                spacing: 7
                // Drawn, not a symbol image: the image's padding made it tiny.
                // A little taller than the caps, with softly rounded corners.
                Canvas {
                    id: dockLaunchTriangle
                    width: 12; height: 13
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property color fill: dockLaunchButton.label
                    onFillChanged: requestPaint()
                    onPaint: {
                        // Corner radius as on the iOS play symbol.
                        var ctx = getContext("2d"), r = 2.3
                        ctx.reset()
                        ctx.fillStyle = fill
                        ctx.lineJoin = "round"; ctx.lineWidth = r * 2; ctx.strokeStyle = fill
                        ctx.beginPath()
                        ctx.moveTo(r, r); ctx.lineTo(width - r, height / 2); ctx.lineTo(r, height - r); ctx.closePath()
                        ctx.fill(); ctx.stroke()
                    }
                }
                // Measured: the caps sit centred without the optical lift (it
                // put them 1 px above the button's and the triangle's centre).
                GlassText { anchors.verticalCenter: parent.verticalCenter; opticalOffset: 0; text: appRoot.tr("Launch"); color: dockLaunchButton.label; font.bold: true; font.pixelSize: 13 }
            }
            MouseArea { id: dockLaunchArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; preventStealing: true; onClicked: if (bottomDock.pin) { appRoot.launchShowsEditor = false; appRoot.activePage = "Launch"; appRoot.playPin(bottomDock.pin) } else appRoot.launchInstanceKey(appRoot.selectedId) }
        }
    }
    // The list of what is picked stands on the pop-ups' glass, which comes in as the bar grows.
    FrostPanel {
        anchors.fill: parent; radius: bottomDock.radius
        opacity: Math.min(1, Math.max(0, grow.value) / 90); visible: opacity > 0
    }
    Loader {
        id: basketBar
        anchors.fill: parent
        active: bottomDock.t > 0 || bottomDock.turned
        opacity: Math.max(0, 2.2 * bottomDock.t - 1.2); scale: 0.95 + 0.05 * bottomDock.t; enabled: bottomDock.turned
        sourceComponent: BasketBar { }
    }
}
