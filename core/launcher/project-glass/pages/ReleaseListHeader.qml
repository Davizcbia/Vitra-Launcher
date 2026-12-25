// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// Above the versions: the install outcome, then required dependencies, each
// with its own Download, as one inset block like a release group.
// In the list's header so they scroll with the releases.
Column {
    width: releaseList.width
    spacing: 0
    // Says so before any row does: nothing here fits this instance.
    Item {
        visible: appRoot.releasesAllIncompatible
        width: parent.width; height: visible ? incompatibleNotice.height + 16 : 0
        // The cards' Liquid Glass (frost, soft blur, dimming), tinted amber.
        GlassPane {
            id: incompatibleNotice
            objectName: "editorGlassControl"
            width: parent.width; height: incompatibleText.implicitHeight + 24; radius: 16
            edgeGlow: false
            cardStyle: appRoot.panelGlassStyle
            glassTint: Qt.rgba(1, 0.62, 0.04, 1)
            // Without Liquid Glass: the amber fill and outline as before.
            color: Qt.rgba(1, 0.62, 0.04, 0.16)
            border.width: liquidActive ? 0 : 1; border.color: Qt.rgba(1, 0.62, 0.04, 0.4)
            Rectangle { anchors.fill: parent; radius: parent.radius; visible: parent.liquidActive; color: Qt.rgba(1, 0.62, 0.04, 0.10) }
            SymbolImage { x: 16; y: 14; width: 22; height: 22; symbol: "exclamationmark.triangle.fill"; tint: appRoot.warningColor }
            Column {
                id: incompatibleText
                x: 50; y: 12; width: parent.width - 66; spacing: 2
                GlassText { width: parent.width; text: appRoot.tr("Not compatible with this instance"); color: appRoot.ink; font.pixelSize: 14; font.bold: true; wrapMode: Text.WordWrap }
                GlassText {
                    width: parent.width; color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.WordWrap
                    text: appRoot.tr("No version of %1 works with %2. Choose another instance or project.").replace("%1", appRoot.downloadSelection ? appRoot.downloadSelection.name : "").replace("%2", appRoot.selectedVersion())
                }
            }
        }
    }
    // The navigation bar has no subtitle; the target leads the list.
    BackdropText {
        visible: releasePage.barMode && !releasePage.game
        width: parent.width; leftPadding: 18; rightPadding: 18; bottomPadding: 6
        text: releasePage.targetText; elide: Text.ElideRight
        color: appRoot.muted; font.pixelSize: 13
    }
    Row {
        visible: releasePage.barScroll && appRoot.releaseNotice
        x: 18; spacing: 12; topPadding: 8; bottomPadding: 8
        GlassText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, releaseList.width - 130); wrapMode: Text.WordWrap; color: appRoot.muted
            text: downloadData.releaseBusy ? appRoot.tr("Loading versions…") : downloadData.releaseError || appRoot.tr("No versions listed for this selection. Try another loader or project.")
        }
        GroupButton { visible: !downloadData.releaseBusy; text: appRoot.tr("Retry"); onClicked: downloadData.retryReleases() }
    }
    GlassText {
        visible: appRoot.releaseOutcomeVisible
        width: parent.width; bottomPadding: 10
        text: prismBridge.status
        color: appRoot.muted; font.pixelSize: 12; wrapMode: Text.WordWrap
        Accessible.role: Accessible.StaticText
    }
    Row {
        visible: !releasePage.game && (downloadData.dependencyBusy || downloadData.dependencies.length > 0)
        x: 18; height: 32; spacing: 6
        GlassText { anchors.bottom: parent.bottom; anchors.bottomMargin: 8; text: appRoot.tr("Required Dependencies"); color: appRoot.muted; font.pixelSize: 13 }
        GlassText {
            anchors.bottom: parent.bottom; anchors.bottomMargin: 8; color: appRoot.muted; font.pixelSize: 12; opacity: 0.7
            text: downloadData.dependencyBusy ? appRoot.tr("Loading…") : appRoot.downloadSelection && appRoot.downloadSelection.category === "Mods" ? appRoot.tr("Also installed automatically with this mod") : ""
        }
    }
    Rectangle {
        visible: downloadData.dependencies.length > 0
        width: parent.width; height: dependencyRows.implicitHeight; radius: 24
        color: appRoot.darkMode ? "#D91C1C1F" : "#E6FFFFFF"
        Column {
            id: dependencyRows
            width: parent.width
            Repeater {
                model: downloadData.dependencies
                delegate: Item {
                    id: dependencyRow
                    readonly property bool installed: appRoot.isInstalled(modelData)
                    required property var modelData
                    required property int index
                    width: dependencyRows.width; height: 58
                    Rectangle {
                        anchors.fill: parent; anchors.margins: 4; radius: 20
                        color: dependencyRowHover.hovered ? (appRoot.darkMode ? "#0FFFFFFF" : "#0A000000") : "transparent"
                    }
                    HoverHandler { id: dependencyRowHover }
                    // Rounded like the catalogue's icon tiles.
                    Item {
                        id: dependencyIcon
                        x: 18; anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30
                        layer.enabled: true; layer.smooth: true
                        layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
                        layer.effect: ContinuousClip { radius: 8 }
                        Rectangle { anchors.fill: parent; color: appRoot.darkMode ? "#355B7890" : "#A3DEECF8" }
                        NetPicture {
                            id: dependencyImage
                            anchors.fill: parent
                            address: dependencyRow.modelData.icon || ""; edge: 68; mipmap: false
                            fillMode: Image.PreserveAspectCrop
                        }
                        GlassText { visible: dependencyImage.address === "" || dependencyImage.hopeless; anchors.centerIn: parent; text: appRoot.tr("MOD"); color: appRoot.accent; font.pixelSize: 10; font.bold: true }
                    }
                    Column {
                        x: 62; anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - 194 - (dependencyRow.installed ? 24 : 0)); spacing: 3
                        GlassText { width: parent.width; text: dependencyRow.modelData.name; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 15 }
                        GlassText { width: parent.width; text: appRoot.shownSummary(dependencyRow.modelData.detail || ""); elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12 }
                    }
                    SymbolImage {
                        visible: dependencyRow.installed
                        x: parent.width - 96 - 16 - width - 12; anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16; symbol: "checkmark.round"; tint: appRoot.ink
                    }
                    // Opens the dependency's own version list; Back returns here.
                    Rectangle {
                        x: parent.width - width - 16; anchors.verticalCenter: parent.verticalCenter
                        width: 96; height: 28; radius: 14
                        color: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, dependencyGetTap.pressed ? 0.5 : dependencyGetHover.hovered ? 0.4 : 0.3)
                        GlassText { anchors.centerIn: parent; text: dependencyRow.installed ? appRoot.tr("Version…") : appRoot.tr("Download"); color: appRoot.accentLabel; font.pixelSize: 13; font.bold: true }
                        HoverHandler { id: dependencyGetHover }
                        MouseArea { id: dependencyGetTap; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: appRoot.openDependency(dependencyRow.modelData) }
                    }
                    Rectangle {
                        visible: dependencyRow.index < downloadData.dependencies.length - 1
                        anchors.left: parent.left; anchors.leftMargin: 62; anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom
                        height: 1; color: appRoot.darkMode ? "#33FFFFFF" : "#26000000"
                    }
                }
            }
        }
    }
}
