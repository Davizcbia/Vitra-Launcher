// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass
import "../DownloadLogic.js" as DownloadLogic

// A project's introduction: the picture, what it is, Get, its screenshots and its description.
Flickable {
    id: introductionFlick
    visible: appRoot.projectIntroduction
    Layout.fillWidth: true; Layout.fillHeight: true
    // Runs under the navigation bar up to the window top (introScroll).
    Layout.topMargin: releasePage.introScroll ? -releasePage.naturalTop : 0
    // 16 pt between the bar and the description panel.
    topMargin: releasePage.introScroll ? releasePage.barReach + 16 : 0
    property real lastTop: 0
    property real held: 0
    onTopMarginChanged: releasePage.keepPlace(introductionFlick)
    // The pictures' sizes by address, so that a picture let go, or built again with the
    // translated text, keeps its place.
    property var sizes: ({})
    Connections { target: releasePage; function onOpenChanged() { if (!releasePage.open) introductionFlick.sizes = {} } }
    // The page may be let go while another one is open. Made again for the same project, it goes
    // back to where it was read (place: not there yet), once the text is that long.
    property bool seen: false
    property real place: 0
    onVisibleChanged: {
        if (visible) seen = true
        else if (seen) appRoot.pagePlaces.introduction = appRoot.downloadSelection ? { of: appRoot.downloadSelection, y: place > 0 ? place : contentY + topMargin, sizes: sizes } : null
    }
    Component.onCompleted: {
        var left = appRoot.pagePlaces.introduction
        if (left && appRoot.downloadSelection && left.of === appRoot.downloadSelection) { sizes = left.sizes; place = left.y }
        if (visible) seen = true
    }
    Connections { target: appRoot; function onDownloadSelectionChanged() { introductionFlick.place = 0 } }
    function restorePlace(asFarAsItGoes) {
        var most = contentHeight - height + topMargin
        if (place <= 0 || (most < place && !asFarAsItGoes)) return
        releasePage.placing = true
        contentY = Math.max(0, Math.min(place, most)) - topMargin
        releasePage.placing = false
        place = 0
    }
    onContentHeightChanged: if (visible) restorePlace(false)
    Timer { interval: 100; running: introductionFlick.visible && introductionFlick.place > 0 && !appRoot.projectBodyBusy; onTriggered: introductionFlick.restorePlace(true) }
    clip: true; contentWidth: width; contentHeight: introductionColumn.implicitHeight + bottomDock.barHeight + 32
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { }
    // The description sits in the same Liquid Glass panel as a
    // Settings group, so it stays legible over any project artwork.
    Column {
        // Lines stay short enough to read on a wide window.
        id: introductionColumn; width: Math.min(parent.width, 1080); x: (parent.width - width) / 2; spacing: 20
        SettingsSection {
            width: parent.width
            // The sidebar's frostier material: long text over busy artwork.
            frosted: true
            Item {
                width: parent.width; height: introductionBody.implicitHeight + 40
                Column {
                    id: introductionBody
                    x: 22; y: 20; width: parent.width - 44; spacing: 16
                    // Translation status (the Translate button is in the header).
                    GlassText {
                        width: parent.width; elide: Text.ElideRight; color: appRoot.muted; font.pixelSize: 12
                        visible: !!text
                        text: appRoot.projectTranslating ? appRoot.tr("Translating…")
                            : appRoot.projectTranslateError ? appRoot.projectTranslateError
                            : appRoot.projectTranslation ? appRoot.tr("Translated by %1").replace("%1", translationService.providerName) : ""
                    }
                    // App Store's header: the picture, what it is, and Get.
                    Item {
                        id: introHead
                        readonly property var project: appRoot.downloadSelection || ({})
                        width: parent.width; height: Math.max(72, introSummary.height)
                        Item {
                            id: introIcon
                            width: visible ? 72 : 0; height: 72
                            visible: introIconImage.status === Image.Ready
                            layer.enabled: visible; layer.smooth: true
                            layer.textureSize: Qt.size(Math.ceil(72 * appRoot.glassPixelRatio), Math.ceil(72 * appRoot.glassPixelRatio))
                            layer.effect: ContinuousClip { radius: 16 }
                            NetPicture {
                                id: introIconImage
                                anchors.fill: parent
                                address: introHead.project.icon || ""; edge: 256
                                // Pixel art stays square-edged; pictures are smoothed.
                                smooth: implicitWidth > 72; mipmap: smooth
                                fillMode: Image.PreserveAspectCrop
                            }
                        }
                        Column {
                            id: introSummary
                            x: introIcon.visible ? 88 : 0; width: Math.max(0, parent.width - x - introGet.width - 20)
                            anchors.verticalCenter: parent.verticalCenter; spacing: 6
                            GlassText { width: parent.width; text: appRoot.projectTranslation && appRoot.projectTranslatedDetail ? appRoot.projectTranslatedDetail : appRoot.downloadSelection ? (appRoot.downloadSelection.detail || "") : ""; textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: appRoot.ink; font.pixelSize: 17 }
                            GlassText {
                                width: parent.width; visible: text.length > 0; textFormat: Text.PlainText; elide: Text.ElideRight
                                color: appRoot.muted; font.pixelSize: 13
                                text: [introHead.project.author || "", introHead.project.downloads > 0 ? appRoot.tr("%1 downloads").replace("%1", Number(introHead.project.downloads).toLocaleString(Qt.locale(), "f", 0)) : "",
                                       introHead.project.updated ? appRoot.tr("Updated %1").replace("%1", String(introHead.project.updated).slice(0, 10)) : ""].filter(function(t) { return t.length }).join(" · ")
                            }
                        }
                        Row {
                            id: introGet
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            Row {
                                visible: introDownload.installed; spacing: 6
                                SymbolImage { width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter; symbol: "checkmark.round"; tint: appRoot.ink }
                                GlassText { text: appRoot.tr("Installed"); color: appRoot.ink; font.pixelSize: 13; font.bold: true }
                            }
                            DownloadGet {
                                id: introDownload
                                visible: !installed && !!appRoot.downloadSelection && (appRoot.canQuickDownload(appRoot.downloadSelection) || !!job)
                                entry: appRoot.downloadSelection; installed: appRoot.isInstalled(appRoot.downloadSelection) || (!!job && job.state === "done")
                                width: 112; height: 36
                                color: Qt.darker(appRoot.accent, pressed ? 1.18 : hovered ? 1.08 : 1)
                            }
                        }
                    }
                    ListView {
                        visible: count > 0
                        width: parent.width; height: count > 0 ? 200 : 0
                        orientation: ListView.Horizontal; spacing: 12; clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: releasePage.open ? appRoot.projectGallery : []
                        ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Item {
                            required property var modelData
                            width: 356; height: 200
                            Rectangle { anchors.fill: parent; radius: 12; color: appRoot.darkMode ? "#14FFFFFF" : "#0F000000" }
                            NetPicture {
                                anchors.fill: parent
                                address: releasePage.picturesKept ? modelData : ""; edge: 1024
                                fillMode: Image.PreserveAspectCrop
                                layer.enabled: status === Image.Ready
                                layer.effect: ContinuousClip { radius: 12 }
                            }
                            TapHandler { onTapped: appRoot.openLink(modelData) }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                        }
                    }
                    // Instead of a description: the project's summary, or why there is none.
                    GlassText { width: parent.width; visible: !!text; text: !releasePage.open ? "" : appRoot.projectBodyBusy ? appRoot.tr("Loading introduction…") : appRoot.projectBodyError || (appRoot.projectTranslation && !appRoot.projectSegments.length ? "" : appRoot.projectBody); wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: appRoot.ink }
                    // Text blocks and the pictures between them.
                    Repeater {
                        model: !releasePage.open || appRoot.projectBodyBusy || appRoot.projectBodyError ? [] : appRoot.projectTranslation ? appRoot.projectTranslatedSegments : appRoot.projectSegments
                        delegate: Item {
                            id: introSegment
                            required property var modelData
                            readonly property bool picture: modelData.kind === "image"
                            width: introductionBody.width
                            // Its own size, as soon as it is known; tiny pictures (icons, spacers)
                            // are left out. Never decided from `visible`: a hidden delegate makes
                            // its children report hidden.
                            property size natural: picture && introductionFlick.sizes[modelData.url] || Qt.size(0, 0)
                            function learn() {
                                if (introImage.status !== Image.Ready || !introImage.implicitWidth || !introImage.implicitHeight) return
                                natural = introductionFlick.sizes[modelData.url] = Qt.size(introImage.implicitWidth, introImage.implicitHeight)
                                Qt.callLater(settle)
                            }
                            // Not from inside the picture's own signals: it may let the picture go.
                            property bool settled: picture && !!introductionFlick.sizes[modelData.url]
                            function settle() { settled = true }
                            readonly property bool pictureShown: natural.width >= 48
                            readonly property bool pictureLoading: picture && natural.width <= 0 && introImage.status === Image.Loading && introImage.attempt === 0
                            // Up to 20 MB each on the graphics card: only the ones near what is read.
                            readonly property bool near: pictureShown && y < introductionFlick.contentY + introductionFlick.height * 2.5
                                                         && y + height > introductionFlick.contentY - introductionFlick.height * 1.5
                            height: picture ? (pictureShown ? Math.round(Math.min(width, natural.width) * natural.height / natural.width) : pictureLoading ? 120 : 0) : introText.implicitHeight
                            visible: height > 0
                            GlassText {
                                id: introText
                                visible: !introSegment.picture
                                readonly property bool html: appRoot.projectBodyHtml && !introSegment.modelData.markdown
                                width: parent.width; text: introSegment.picture ? "" : html ? introSegment.modelData.text : DownloadLogic.inertMarkdown(introSegment.modelData.text)
                                textFormat: html ? Text.RichText : Text.MarkdownText
                                // Long inline code (paths, presets) breaks anywhere rather than overflow.
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere; color: appRoot.ink; linkColor: appRoot.accent
                                onLinkActivated: function(link) { appRoot.openLink(link) }
                            }
                            // Natural size up to the column width, centred.
                            NetPicture {
                                id: introImage
                                visible: introSegment.pictureShown
                                address: introSegment.picture && releasePage.picturesKept && (introSegment.near || !introSegment.settled) ? introSegment.modelData.url : ""
                                // Wider than the column at any scaling, so never enlarged.
                                edge: appRoot.glassPixelRatio > 1 ? 2200 : 1100
                                fillMode: Image.PreserveAspectFit
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: introSegment.pictureShown ? Math.min(parent.width, introSegment.natural.width) : 0
                                height: introSegment.pictureShown ? parent.height : 0
                                onStatusChanged: introSegment.learn()
                                onImplicitWidthChanged: introSegment.learn()
                                onImplicitHeightChanged: introSegment.learn()
                                layer.enabled: introSegment.pictureShown && status === Image.Ready
                                layer.effect: ContinuousClip { radius: 12 }
                            }
                            Rectangle {
                                visible: introSegment.pictureLoading || (introSegment.pictureShown && introImage.status !== Image.Ready)
                                anchors.fill: parent; radius: 12
                                color: appRoot.darkMode ? "#14FFFFFF" : "#0F000000"
                            }
                        }
                    }
                    GroupButton { visible: !!appRoot.projectBodyError; text: appRoot.tr("Retry"); onClicked: appRoot.openProject(appRoot.downloadSelection) }
                }
            }
        }
    }
}
