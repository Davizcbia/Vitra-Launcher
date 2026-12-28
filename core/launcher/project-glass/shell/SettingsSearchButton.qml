// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The settings search with the sidebar out: the top bar, whose button opens it otherwise, is not
// there then. The same round button in the same place as on the Launch page (SearchDock.qml).
GlassPane {
    id: settingsSearchButton
    primaryGlass: true
    color: appRoot.materialTint
    edgeGlow: false; border.width: 0
    z: 75
    visible: appRoot.activePage === "Settings" && appRoot.sidebarProgress > 0.6 && !macWindowMetrics.nativeGlassDock
    opacity: Math.max(0, Math.min(1, (appRoot.sidebarProgress - 0.60) / 0.25))
    enabled: opacity > 0.95
    x: appRoot.width - width - 22
    y: sidebar.contentTop - 1 + appRoot.captionInset * 0.5
    width: 44; height: 44; radius: 22
    scale: glassTuning.reducedMotion ? 1 : area.pressed ? 1.07 : area.containsMouse ? 1.025 : 1
    Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }
    // In the accent while the field is open, as in the bar.
    SymbolImage { anchors.centerIn: parent; width: 21; height: 21; symbol: "magnifyingglass"; tint: appRoot.settingsSearchOpen ? appRoot.accent : appRoot.ink }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: appRoot.barSearch() }
    Loader { active: area.containsMouse; sourceComponent: GlassHint { target: settingsSearchButton; text: appRoot.tr("Search"); wanted: area.containsMouse } }
    Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Search")
}
