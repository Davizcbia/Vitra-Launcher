// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import "../DownloadLogic.js" as DownloadLogic

// Non-native: App Store "Version History" look. Each group is one
// inset rounded block of rows with hairline separators, under a
// small collapsible section header. macOS AppKit rows keep their
// own card geometry.
GlassPane {
    id:releaseCard
    required property var modelData
    required property int index
    objectName: !modelData.heading && macWindowMetrics.nativeGlassDock ? "editorGlassControl" : ""
    liquidGlass: false
    materialRole:"releaseRow"
    readonly property bool nativeReleaseRow:true
    readonly property var nativeRow:({name:modelData.label || "",detail:modelData.detail || "",badge:""})
    readonly property bool downloadEnabled:appRoot.canInstallRelease(modelData)
    readonly property bool grouped: !macWindowMetrics.nativeGlassDock
    readonly property bool firstInGroup: !!modelData.groupFirst
    readonly property bool lastInGroup: !!modelData.groupLast
    readonly property bool chosen: !modelData.heading && appRoot.selectedRelease===modelData.id
    color:"transparent"
    border.width:0;edgeGlow:false
    width:releaseList.width
    // The chosen release opens to its changelog (grouped list).
    readonly property real baseHeight: modelData.heading ? (grouped ? (index === 0 ? 32 : 46) : 36) : (grouped ? 58 : 82)
    readonly property var news: chosen && grouped && modelData.provider ? downloadData.changelogs[downloadData.changelogKey(modelData)] || null : null
    readonly property string changelog: !chosen || !grouped || !modelData.provider ? "" : news ? news.error || news.text : appRoot.tr("Loading changelog…")
    height: baseHeight + (changelog.length ? changelogText.implicitHeight + 16 : 0)
    radius:20
    selectedGlass:!grouped && chosen
    // Group block slice: only the group's outer corners are round.
    Item {
        visible: releaseCard.grouped && !releaseCard.modelData.heading
        anchors.fill: parent; clip: true
        // The group block (Settings section radius) in the cards' Liquid
        // Glass. Each row draws the whole block's shape, extended 24 pt
        // past its own top and bottom unless it starts or ends the
        // group, and is clipped to itself: the rounded corners and the
        // top and bottom rims fall outside the middle rows, so the rows
        // join into one seamless pane with refracting side edges.
        GlassPane {
            id: releaseBlock
            readonly property real r: 24
            x: 0; width: parent.width
            y: releaseCard.firstInGroup ? 0 : -r
            height: parent.height + (releaseCard.firstInGroup ? 0 : r) + (releaseCard.lastInGroup ? 0 : r)
            radius: r
            liquidGlass: true
            edgeGlow: false
            border.width: 0
            cardStyle: appRoot.panelGlassStyle
            // Without Liquid Glass: the near-solid fill as before.
            color: appRoot.darkMode ? "#D91C1C1F" : "#E6FFFFFF"
        }
        // Inset rounded selection, as in macOS inset lists.
        Rectangle {
            anchors.fill: parent; anchors.margins: 4
            radius: 20 // concentric: section 24 − 4 inset
            color: releaseCard.chosen ? Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.28)
                   : releaseRowHover.hovered ? (appRoot.darkMode ? "#0FFFFFFF" : "#0A000000") : "transparent"
        }
        // Separator starts at the title, as in Settings.
        Rectangle {
            visible: !releaseCard.lastInGroup
            anchors.left: parent.left; anchors.leftMargin: 62; anchors.right: parent.right; anchors.rightMargin: 16; anchors.bottom: parent.bottom
            height: 1; color: appRoot.darkMode ? "#33FFFFFF" : "#26000000"
        }
        // Settings symbol tile: green release, orange beta, red alpha; blue loader builds.
        Rectangle {
            readonly property string kind: releaseCard.modelData.versionType || ""
            readonly property bool blocked: !!releaseCard.modelData.issue
            x: 18; y: (releaseCard.baseHeight - height) / 2
            width: 30; height: 30; radius: 8
            color: blocked ? "#FF9F0A" : kind === "beta" ? "#FF9F0A" : kind === "alpha" ? "#FF453A" : kind === "release" ? "#34C759" : "#0A84FF"
            SymbolImage {
                anchors.centerIn: parent; width: 17; height: 17; tint: "white"
                symbol: parent.blocked ? "exclamationmark.triangle.fill" : parent.kind === "beta" ? "bolt.fill" : parent.kind === "alpha" ? "sparkles" : parent.kind === "release" ? "checkmark" : "square.grid.2x2"
            }
        }
    }
    HoverHandler { id: releaseRowHover; enabled: releaseCard.grouped && !releaseCard.modelData.heading }
    GlassText {
        id: changelogText
        visible: releaseCard.changelog.length > 0
        x: 62; y: releaseCard.baseHeight - 6; width: Math.max(0, parent.width - 62 - 20)
        readonly property bool html: releaseCard.modelData.provider === "CurseForge"
        text: html ? releaseCard.changelog : DownloadLogic.inertMarkdown(releaseCard.changelog); textFormat: html ? Text.RichText : Text.MarkdownText
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 16; elide: Text.ElideRight
        color: appRoot.muted; linkColor: appRoot.accent; font.pixelSize: 12
        onLinkActivated: function(link) { appRoot.openLink(link) }
    }
    MouseArea {
        anchors.fill:parent
        onClicked: {
            if (modelData.heading) releaseList.toggleGroup(index, modelData.group)
            // The chosen one again: its changelog, if that could not be had.
            else if (releaseCard.chosen) { if (releaseCard.news && releaseCard.news.error) downloadData.loadChangelog(appRoot.downloadSelection, modelData) }
            else appRoot.selectedRelease = modelData.id
        }
    }
    NativeChevron {visible:!!modelData.heading && !releaseCard.grouped;anchors.verticalCenter:parent.verticalCenter;symbol:appRoot.collapsedReleaseGroups[modelData.group]?"chevron.right":"chevron.down"}
    BackdropText {
        visible:!!modelData.heading && !releaseCard.grouped;anchors.fill:parent;leftPadding:24;verticalAlignment:Text.AlignVCenter
        text:modelData.group + appRoot.tr(" · Newest first");color:appRoot.muted;font.pixelSize:12
    }
    // Settings section header: muted title, then a disclosure chevron.
    Row {
        visible: !!modelData.heading && releaseCard.grouped
        x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
        spacing: 6
        BackdropText { text: modelData.group || ""; color: modelData.issue ? appRoot.warningColor : appRoot.muted; font.pixelSize: 13; font.bold: !!modelData.issue; anchors.verticalCenter: parent.verticalCenter }
        SymbolImage {
            anchors.verticalCenter: parent.verticalCenter
            width: 11; height: 11; tint: appRoot.muted
            symbol: appRoot.collapsedReleaseGroups[modelData.group] ? "chevron.right" : "chevron.down"
        }
    }
    Column {
        visible:!modelData.heading && !macWindowMetrics.nativeGlassDock
        x:62;y:(releaseCard.baseHeight-height)/2;width:Math.max(0,parent.width-194);spacing:3
        GlassText {width:parent.width;text:modelData.label || "";elide:Text.ElideRight;color:modelData.issue?appRoot.muted:appRoot.ink;font.pixelSize:15}
        GlassText {width:parent.width;text:modelData.issue || modelData.detail || "";elide:Text.ElideRight;color:modelData.issue?appRoot.warningColor:appRoot.muted;font.pixelSize:12}
    }
    // App Store "Get" capsule: grey fill, bold accent label.
    GlassPane {
        objectName:"releaseDownloadButton"
        visible:!modelData.heading
        readonly property real w: releaseCard.grouped && !releaseCard.modelData.issue ? 96 : 112
        x:parent.width-w-16;y:(releaseCard.baseHeight-height)/2;width:w;height:releaseCard.grouped?28:36;radius:height/2
        // Disabled stays legible: a fainter fill and grey label
        // instead of fading the whole button.
        // Theme accent: tinted fill, bright accent label. Disabled
        // stays legible: grey fill and label, not a faded button.
        readonly property color label: appRoot.accentLabel
        liquidGlass:false
        color:macWindowMetrics.nativeGlassDock?"transparent":releaseCard.grouped
              ?(!releaseCard.downloadEnabled?(appRoot.darkMode?"#14FFFFFF":"#0A000000")
                :Qt.rgba(appRoot.accent.r,appRoot.accent.g,appRoot.accent.b,releaseGetTap.pressed?0.5:releaseGetHover.hovered?0.4:0.3))
              :appRoot.glassSoft
        edgeGlow:false;border.width:0
        opacity:releaseCard.grouped||releaseCard.downloadEnabled?1:0.4
        GlassText {
            visible:!macWindowMetrics.nativeGlassDock;anchors.centerIn:parent
            text:releaseCard.modelData.issue?appRoot.tr("Incompatible"):releaseCard.grouped?appRoot.tr("Download"):appRoot.tr("↓  Download")
            color:!releaseCard.grouped?appRoot.ink:releaseCard.downloadEnabled?parent.label:appRoot.muted
            font.pixelSize:13;font.bold:true
        }
        HoverHandler { id: releaseGetHover }
        // A MouseArea, not a TapHandler: the row's MouseArea below
        // took the exclusive grab and the tap never fired.
        MouseArea {
            id: releaseGetTap
            anchors.fill:parent;preventStealing:!inputMode.touch
            cursorShape:releaseCard.downloadEnabled?Qt.PointingHandCursor:Qt.ArrowCursor
            onClicked:appRoot.downloadRelease(releaseCard.modelData)
        }
    }
}
