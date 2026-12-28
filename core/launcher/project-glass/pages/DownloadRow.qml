// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A list row's parts, in its DownloadCard.
Item {
    // Selecting: room for the mark in front of the picture.
    property real shift: basket.shown ? 42 : 0
    Behavior on shift { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    // Fill, picture and outline share one antialiased continuous
    // clip: a thresholded mask left jagged picture corners with
    // the dark fill showing through them.
    Item {
        id: iconTile
        visible: !macWindowMetrics.nativeGlassDock
        objectName: "downloadIconTile"
        x: downloadCard.padding + parent.shift; y: downloadCard.padding
        width: downloadCard.height - 2 * downloadCard.padding; height: width
        readonly property real radius: Math.max(0, downloadCard.radius - downloadCard.padding)
        layer.enabled: true; layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * appRoot.glassPixelRatio), Math.ceil(height * appRoot.glassPixelRatio))
        layer.effect: ContinuousClip { radius: iconTile.radius; rimWidth: 1; rimColor: appRoot.outline }
        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: downloadCard.plateTop } GradientStop { position: 1; color: downloadCard.plateBottom } } }
        NetPicture {
            id: projectIcon
            anchors.centerIn: parent
            width: parent.width * (downloadCard.plated ? 0.86 : 1); height: width
            address: !macWindowMetrics.nativeGlassDock && appRoot.downloadPicturesKept ? String(downloadCard.rowIconSource) : ""
            edge: downloadCard.iconPixels
            fillMode: downloadCard.plated ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        }
        GlassText { visible: downloadCard.letters || projectIcon.hopeless; anchors.centerIn: parent; text: appRoot.tr(downloadCard.modelData.badge); textFormat: Text.PlainText; color: appRoot.accent; font.pixelSize: 12; font.bold: true }
    }
    Column {
        visible: !macWindowMetrics.nativeGlassDock
        x: iconTile.x + iconTile.width + (downloadCard.compact ? 14 : 16)
        y: downloadCard.narrow ? downloadCard.padding : (downloadCard.height - height) / 2
        width: Math.max(0, downloadCard.width - x - downloadCard.padding - (downloadCard.narrow ? 0 : 128 + 42 + (downloadCard.installed ? 84 : 0)))
        spacing: downloadCard.compact ? 4 : 8
        GlassText { width: parent.width; text: downloadCard.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: downloadCard.compact ? 16 : 18; font.bold: true }
        GlassText { width: parent.width; text: appRoot.shownSummary(downloadCard.modelData.detail); textFormat: Text.PlainText; color: appRoot.darkMode ? "#DEFFFFFF" : "#D51C1C1E"; font.pixelSize: 13; wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 16
        y: downloadCard.narrow ? downloadCard.height - height - downloadCard.padding : (downloadCard.height - height) / 2
        spacing: 10
        Row {
            visible: downloadCard.installed && !macWindowMetrics.nativeGlassDock
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            SymbolImage { width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter; symbol: "checkmark.round"; tint: appRoot.ink }
            GlassText { text: appRoot.tr("Installed"); color: appRoot.muted; font.pixelSize: 12; font.bold: true }
        }
        GlassPane {
            id: rowStar
            // Not while several are picked: there a click is for the row.
            visible: downloadCard.modelData.category !== "Versions" && !macWindowMetrics.nativeGlassDock && opacity > 0
            opacity: basket.shown ? 0 : 1; enabled: !basket.shown
            Behavior on opacity { NumberAnimation { duration: 160 } }
            anchors.verticalCenter: parent.verticalCenter
            liquidGlass: false; border.width: 0; edgeGlow: false
            color: rowStarTap.pressed ? (appRoot.darkMode ? "#33FFFFFF" : "#26000000") : rowStarHover.hovered ? (appRoot.darkMode ? "#1FFFFFFF" : "#14000000") : "transparent"
            width: 32; height: 32; radius: 16
            SymbolImage { anchors.centerIn: parent; width: 18; height: 18; symbol: downloadCard.favorite ? "star.fill" : "star"; tint: downloadCard.favorite ? "#FFB800" : appRoot.muted }
            HoverHandler { id: rowStarHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: rowStarTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: appRoot.toggleFavorite(downloadCard.modelData) }
        }
        // Same "Get" capsule as the version list: accent tint,
        // bright accent label, no outline.
        DownloadGet {
            objectName: macWindowMetrics.nativeGlassDock ? "" : "editorGlassControl"
            materialRole: "button"
            entry: downloadCard.modelData; installed: downloadCard.installed
            color: macWindowMetrics.nativeGlassDock ? "transparent" : Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,pressed?0.5:hovered?0.4:0.3)
            labelColor: macWindowMetrics.nativeGlassDock ? "transparent" : appRoot.accentLabel
            fill: Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,0.45)
            width: 104; height: 32
            opacity: basket.shown ? 0 : 1; visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }
    }
}
