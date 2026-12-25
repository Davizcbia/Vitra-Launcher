// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What the launch bar shows while downloads are picked (Download page › Select), and while
// they run: how many, for which instance, and the button for all of them.
Item {
    id: basketBar
    // As high as its rows, up to about six; then it scrolls.
    readonly property real listHeight: Math.min(all.wanted, 330, appRoot.height - 260)
    Item {
        width: parent.width; height: Math.max(0, parent.height - bar.height); clip: true; visible: height > 0.5
        // It stays where it is and the glass grows over it.
        BasketList { id: all; width: parent.width; height: basketBar.listHeight; anchors.bottom: parent.bottom }
    }
    Item {
        id: bar
        width: parent.width; height: bottomDock.barHeight; anchors.bottom: parent.bottom
        readonly property bool picking: basket.shown
        readonly property int count: picking ? basket.items.length : basket.runningCount
        readonly property var pictures: picking ? basket.pictures : basket.runningPictures
        // Leave without downloading. While it runs there is nothing to leave.
        Rectangle {
            id: leave
            x: (bar.height - height) / 2; anchors.verticalCenter: parent.verticalCenter
            width: 42; height: 42; radius: 21
            opacity: bar.picking ? 1 : 0; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            color: leaveTap.pressed ? (appRoot.darkMode ? "#33FFFFFF" : "#26000000") : leaveHover.hovered ? (appRoot.darkMode ? "#1FFFFFFF" : "#14000000") : "transparent"
            SymbolImage { anchors.centerIn: parent; width: 20; height: 20; symbol: "xmark"; tint: appRoot.darkMode ? "white" : "black" }
            HoverHandler { id: leaveHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: leaveTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: basket.close() }
            Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Stop selecting")
        }
        ProgressRing {
            anchors.centerIn: leave
            opacity: bar.picking ? 0 : 1; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            phase: prismBridge.installProgress > 0 ? "running" : "waiting"; value: prismBridge.installProgress
        }
        // The last few that were picked, one on the other. A tap shows all of them.
        Item {
            id: stack
            scale: glassTuning.reducedMotion ? 1 : stackTap.pressed ? 0.92 : stackHover.hovered ? 1.06 : 1
            Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            HoverHandler { id: stackHover; cursorShape: Qt.PointingHandCursor }
            Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Show what is selected")
            Loader { active: stackHover.hovered && !basket.unfolded; sourceComponent: GlassHint { target: stack; text: appRoot.tr("Show what is selected"); wanted: stackHover.hovered } }
            x: leave.x + leave.width + 8; anchors.verticalCenter: parent.verticalCenter
            width: bar.pictures.length ? 34 + 14 * (bar.pictures.length - 1) : 0; height: 34
            visible: bar.count > 0
            Behavior on width { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Repeater {
                model: bar.pictures
                Rectangle {
                    required property string modelData
                    required property int index
                    x: index * 14; width: 34; height: 34; radius: 9
                    color: appRoot.darkMode ? "#3A3A3C" : "#E5E5EA"; border.width: 1; border.color: appRoot.darkMode ? "#40000000" : "#40FFFFFF"
                    NetPicture { anchors.fill: parent; anchors.margins: 1; address: parent.modelData; edge: 96; fillMode: Image.PreserveAspectFit }
                    NumberAnimation on scale { running: index === bar.pictures.length - 1 && !glassTuning.reducedMotion; from: 0.6; to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 }
                }
            }
        }
        // The words beside it belong to it.
        Item {
            x: stack.x - 6; width: go.x - 8 - x; height: parent.height; enabled: bar.count > 0
            TapHandler { id: stackTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: if (bar.picking) basket.listed = !basket.listed; else batchSheet.open() }
        }
        SymbolImage {
            anchors.right: go.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14; symbol: "chevron.up"; tint: appRoot.darkMode ? "white" : "black"
            opacity: bar.picking && bar.count > 0 ? 0.7 : 0; visible: opacity > 0
            rotation: basket.unfolded ? 180 : 0
            Behavior on rotation { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
        Column {
            anchors.left: stack.visible ? stack.right : leave.right; anchors.leftMargin: 12
            anchors.right: go.left; anchors.rightMargin: 32
            anchors.verticalCenter: parent.verticalCenter; spacing: 2
            GlassText {
                width: parent.width; elide: Text.ElideRight; color: appRoot.darkMode ? "white" : "black"; font.bold: true; font.pixelSize: 14
                text: !bar.picking ? appRoot.tr("Downloading") : bar.count ? appRoot.tr("%1 selected").replace("%1", bar.count) : appRoot.tr("Nothing selected yet")
            }
            GlassText {
                width: parent.width; elide: Text.ElideRight; color: appRoot.darkMode ? "white" : "black"; font.pixelSize: 13
                text: bar.picking ? appRoot.tr("For %1").replace("%1", appRoot.selectedLabel()) : Math.round(prismBridge.installProgress * 100) + "%"
            }
        }
        GlassPane {
            id: go
            anchors.right: parent.right; anchors.rightMargin: (bar.height - height) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: 105; height: 42; radius: 21
            readonly property bool ready: !bar.picking || (bar.count > 0 && !prismBridge.installing)
            readonly property color label: appRoot.ultra ? appRoot.accentButtonText : appRoot.ink
            backdropBlur: true; prominent: appRoot.liquidGlass
            color: appRoot.ultra ? appRoot.accent : Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.45)
            opacity: ready ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: 160 } }
            // As the Launch button in the same place.
            scale: glassTuning.reducedMotion || !ready ? 1 : goArea.pressed ? 1.1 : goArea.containsMouse ? 1.03 : 1
            Behavior on scale { enabled: !glassTuning.reducedMotion; SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.002 } }
            GlassText { anchors.centerIn: parent; opticalOffset: 0; text: bar.picking ? appRoot.tr("Download") : appRoot.tr("Show"); color: go.label; font.bold: true; font.pixelSize: 13 }
            MouseArea { id: goArea; anchors.fill: parent; hoverEnabled: true; cursorShape: go.ready ? Qt.PointingHandCursor : Qt.ArrowCursor; preventStealing: true; onClicked: if (go.ready) { if (bar.picking) basket.download(); else batchSheet.open() } }
            Accessible.role: Accessible.Button; Accessible.name: bar.picking ? appRoot.tr("Download") : appRoot.tr("Show")
        }
    }
}
