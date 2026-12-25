// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

GlassSurface {
    objectName: "sidebarGlassControl"
    property color fallbackColor: "transparent"
    property bool nativeSelected: false
    property string nativeRole: "row"
    // On the iPad's material (Windows) a selected row is a flat capsule, white at
    // 6.9 % (recording: (39, 42, 46) on (23, 26, 30)), in light black at 10 %
    // ((204, 207, 213) on (227, 230, 236)): no glass, lift or rim.
    readonly property bool padRow: (sidebar.padMaterial || appRoot.ultra) && nativeRole === "row"
    // Matches the AppKit sidebar: rows gain glass only while selected.
    liquidGlass: !padRow && (nativeSelected || ["panel", "account", "avatar", "field"].indexOf(nativeRole) >= 0)
    selectedGlass: appRoot.liquidGlass && nativeSelected && !padRow
    // Neutral capsule with a rim; the accent stays in the label and icon.
    selectedTint: appRoot.darkMode ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(0, 0, 0, 0.1)
    surfaceLift: nativeSelected && !padRow ? 0.17 : 0
    rimColor: nativeSelected && !padRow ? appRoot.hairline : "transparent"
    color: macWindowMetrics.nativeSidebar ? "transparent"
         : padRow ? (nativeSelected ? (appRoot.darkMode ? "#12FFFFFF" : "#1A000000") : "transparent") : fallbackColor
    // No outline by default: over selected glass it drew a dark box.
    border.width: 0
    onXChanged: if (appRoot) appRoot.queueSidebarMaterials()
    onYChanged: if (appRoot) appRoot.queueSidebarMaterials()
    onChildrenRectChanged: if (appRoot) appRoot.queueSidebarMaterials()
    onWidthChanged: if (appRoot) appRoot.queueSidebarMaterials()
    onHeightChanged: if (appRoot) appRoot.queueSidebarMaterials()
    onVisibleChanged: if (appRoot) appRoot.queueSidebarMaterials()
    onNativeSelectedChanged: if (appRoot) appRoot.queueSidebarMaterials()
    Component.onCompleted: if (appRoot) appRoot.queueSidebarMaterials()
}
