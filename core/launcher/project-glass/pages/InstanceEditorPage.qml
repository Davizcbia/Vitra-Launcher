// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import ProjectGlass
import "../DownloadLogic.js" as DownloadLogic

Item {
    id: instanceEditorPage
    // Filled and saved by EditorState.
    readonly property var fields: ({name: editInstanceName, notes: instanceNotes, javaPath: instanceJava, javaArgs: instanceJavaArgs})
    readonly property Item logControlsArea: nativeLog.item ? nativeLog.item.controlsArea : null
    property alias memoryArea: instanceMemoryNativeArea
    function dropFocus() { for (var name in fields) fields[name].focus = false; serverAddress.focus = false }
    // Values still held back: a slider being dragged, a number being typed.
    function flush() { instanceMemory.finish(); backgroundPane.finish() }
    Component.onCompleted: editor.page = instanceEditorPage
    // A field's name, and why its text is not in force.
    component FieldTitle: RowLayout {
        id: fieldTitle
        property string text: ""
        property string field: ""
        Layout.fillWidth: true; spacing: 10
        GlassText { text: fieldTitle.text; color: appRoot.ink }
        GlassText { Layout.fillWidth: true; text: editor.note(fieldTitle.field); color: appRoot.accent; font.pixelSize: 11; elide: Text.ElideRight }
    }
    component SavedNote: GlassText {
        text: appRoot.tr("Saved"); color: appRoot.muted; font.pixelSize: 11
        opacity: editor.saved ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
    parent: contentScene
    visible: appRoot.activePage==="Instance"
    z: 12
    x: appRoot.contentLeft+28; y: appRoot.pageTop()
    // Hidden, a page keeps its width: its layouts were re-arranged every frame of a sidebar slide.
    Binding on width { value: appRoot.width - appRoot.contentLeft - 56; when: appRoot.activePage === "Instance"; restoreMode: Binding.RestoreNone }
    height: appRoot.panelHeight(y)
    ColumnLayout {
        anchors.fill: parent; spacing: 14
        RowLayout {
            Layout.preferredHeight:36+6*appRoot.sidebarProgress
            GroupButton { text: appRoot.tr("‹ Back"); onClicked: appRoot.activePage="Launch" }
            GlassText { text: editor.record?editor.record.label:appRoot.tr("Instance"); color: appRoot.ink; font.pixelSize: 24; font.bold: true; Layout.fillWidth: true }
            GroupButton {visible:editor.core;text:appRoot.tr("Refresh");onClicked:editor.refresh()}
        }
        GlassText {visible:!!editor.details.error;Layout.fillWidth:true;text:editor.details.error || "";color:appRoot.accent;wrapMode:Text.Wrap}
        GlassText {visible:!editor.core;Layout.fillWidth:true;text:appRoot.tr("This card is not linked to installed game files. Open an installed instance to manage its files.");color:appRoot.muted;wrapMode:Text.Wrap}
        GlassText {visible:editor.core;Layout.fillWidth:true;text:prismBridge.status;color:appRoot.muted;font.pixelSize:11;wrapMode:Text.Wrap}
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 14
            EditorGlassPane {
                Layout.preferredWidth: 184; Layout.fillHeight: true
                Flickable {
                    anchors.fill: parent; anchors.margins: 8; clip: !macWindowMetrics.nativeGlassDock
                    contentHeight: editorNavigation.implicitHeight; contentWidth: width
                    Column {
                        id: editorNavigation; width: parent.width; spacing: 4
                        Repeater {
                            model: appRoot.editorTabs
                            delegate: Rectangle {
                                required property string modelData
                                width: editorNavigation.width; height: 36; radius: 12
                                color: editor.tab===modelData?"#28FFFFFF":"transparent"
                                GlassText { anchors.fill: parent; anchors.leftMargin: 10; verticalAlignment: Text.AlignVCenter; text: appRoot.tr(modelData); color: editor.tab===modelData?appRoot.navigationSelectedText:appRoot.navigationText; font.bold: editor.tab===modelData; font.pixelSize: 12; elide: Text.ElideRight }
                                MouseArea { anchors.fill: parent; onClicked: editor.tab=modelData }
                            }
                        }
                    }
                }
            }
            StackLayout {
                Layout.fillWidth: true; Layout.fillHeight: true
                currentIndex: appRoot.editorTabs.indexOf(editor.tab)
                EditorGlassPane {
                    ColumnLayout { anchors.fill:parent; anchors.margins:16; spacing:12
                        EditorSectionHeader { title: "Overview" }
                        GlassText { text:editor.record?editor.record.label:""; color:appRoot.ink; font.pixelSize:18; Layout.fillWidth:true; elide:Text.ElideRight }
                        GlassText { text:editor.record?editor.record.version:""; color:appRoot.muted; Layout.fillWidth:true; wrapMode:Text.Wrap }
                        Rectangle { Layout.fillWidth:true; height:1; color:appRoot.outline; opacity:0.3 }
                        GlassText { text:editor.record?appRoot.tr("Played: ")+appRoot.playedText(editor.record.hours,editor.record.launches):"";color:appRoot.muted }
                        GlassText { text:appRoot.tr("Memory · ") + appRoot.effectiveMemoryMiB(editor.instanceKey) + appRoot.tr(" MiB · ") + (editor.details.useDefaultMemory!==false?appRoot.tr("Global default"):appRoot.tr("Instance override"));color:appRoot.muted;Layout.fillWidth:true;wrapMode:Text.Wrap }
                        GlassText { text:((editor.details.mods||[]).length)+appRoot.tr(" mods · ")+((editor.details.resourcePacks||[]).length)+appRoot.tr(" resource packs · ")+((editor.details.shaderPacks||[]).length)+appRoot.tr(" shader packs");color:appRoot.muted;Layout.fillWidth:true;wrapMode:Text.Wrap }
                        Flow { Layout.fillWidth:true; spacing:12
                            GroupButton { text:appRoot.tr("Edit details");onClicked:editor.tab="Version" }
                            GroupButton { text:appRoot.tr("Runtime settings");onClicked:editor.tab="Settings" }
                        }
                        Item { Layout.fillHeight:true }
                    }
                }
                EditorGlassPane {
                    // macOS: header and log below each other.
                    Loader {
                        id: nativeLog
                        active: !appRoot.customWindowChrome
                        anchors.fill: parent; anchors.margins: 16
                        sourceComponent: ColumnLayout {
                            property alias controlsArea: logControlsNativeArea
                            EditorSectionHeader { title: "Minecraft Log" }
                            Item { id: logControlsNativeArea; visible:false; Layout.preferredHeight:0 }
                            EditorLogBody { logText: editor.log; emptyText: appRoot.tr("No Minecraft log available"); wrapLines: editor.logWrapLines }
                        }
                    }
                    // Windows: the log runs the full pane height and scrolls up
                    // under the header, which shows it blurred (macOS scroll
                    // edge effect); the sharp text fades out beneath it.
                    Item {
                        id: logPage
                        visible: appRoot.customWindowChrome
                        anchors.fill: parent
                        readonly property real headerHeight: 64
                        // The blur reaches a little under the header's button.
                        readonly property real edgeHeight: 72
                        property bool copied: false
                        Timer { id: logCopiedTimer; interval: 1500; onTriggered: logPage.copied = false }
                        EditorLogBody {
                            id: windowsLogBody
                            visible: logPage.visible
                            anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; anchors.bottomMargin: 12
                            topMargin: logPage.headerHeight
                            logText: editor.log; emptyText: appRoot.tr("No Minecraft log available"); wrapLines: editor.logWrapLines
                            layer.enabled: logPage.visible
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: logFadeMask; maskThresholdMin: 0.5 }
                        }
                        // Mask for the sharp log: it starts where the progressive blur above reaches nothing.
                        Item {
                            id: logFadeMask
                            width: windowsLogBody.width; height: windowsLogBody.height
                            visible: false; layer.enabled: true
                            Rectangle { anchors.fill: parent; anchors.topMargin: logPage.edgeHeight; color: "white" }
                        }
                        // The log lines under the header: a progressive blur toward the
                        // pane's top edge, inside the pane's top corners. The capture spans
                        // the pane's whole width (the 16 pt side margins sample as empty).
                        PaneEdgeBlur {
                            visible: logPage.visible
                            width: parent.width; height: logPage.edgeHeight
                            listItem: windowsLogBody.contentItem
                            listRect: Qt.rect(-16, windowsLogBody.contentY, width, height)
                        }
                        RowLayout {
                            x: 20; width: parent.width - 36; height: logPage.headerHeight
                            spacing: 10
                            GlassText { text: appRoot.tr("Minecraft Log"); color: appRoot.ink; font.pixelSize: 20; font.bold: true; Layout.fillWidth: true }
                            GroupButton {
                                glass: true
                                text: logPage.copied ? appRoot.tr("Copied") : appRoot.tr("Copy")
                                enabled: !!editor.log
                                onClicked: { macWindowMetrics.copyText(editor.log); logPage.copied = true; logCopiedTimer.restart() }
                            }
                        }
                    }
                }
                EditorGlassPane {
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16; spacing: 12
                        EditorSectionHeader { title: "Version" }
                        FieldTitle { text: appRoot.tr("Instance name"); field: "name" }
                        GroupField { id: editInstanceName; Layout.fillWidth: true; readOnly: !editor.core; onTextEdited: editor.edit({name: text}); onEditingFinished: editor.save() }
                        GlassText { text: appRoot.tr("Minecraft / loader"); color: appRoot.ink }
                        RowLayout {
                            id: loaderRow
                            Layout.fillWidth: true; spacing: 10
                            readonly property var target: { var record = editor.record; return record ? appRoot.instanceTarget(editor.instanceKey) : { loader: "Vanilla", game: "" } }
                            readonly property string version: {
                                var uid = DownloadLogic.components[target.loader], list = editor.details.components || []
                                for (var i = 0; i < list.length; i++) if (list[i].uid === uid) return list[i].version
                                return ""
                            }
                            readonly property bool possible: editor.core && target.loader !== "Vanilla" && version.length > 0
                            // Looked up when the page is seen; the answer is kept for a while (DownloadData.qml).
                            property string newest: ""
                            function look() {
                                newest = ""
                                if (!possible || !visible) return
                                var key = editor.instanceKey
                                downloadData.loadLoaderVersions("editor", target.loader, target.game, function(error, rows) { if (key === editor.instanceKey && rows.length) loaderRow.newest = rows[0].loaderVersion })
                            }
                            onPossibleChanged: look()
                            onVisibleChanged: look()
                            onVersionChanged: look()
                            GroupField { readOnly: true; Layout.fillWidth: true; text: (editor.record ? editor.record.version : "") + (loaderRow.version ? " · " + loaderRow.version : "") }
                            GroupButton {
                                visible: loaderRow.possible && loaderRow.newest.length > 0 && loaderRow.newest !== loaderRow.version
                                enabled: !appRoot.loaderBusy.length && !prismBridge.installing
                                text: appRoot.loaderBusy === editor.instanceKey ? appRoot.tr("Updating…") : appRoot.tr("Update to %1").replace("%1", loaderRow.newest)
                                onClicked: appRoot.changeLoader(editor.instanceKey, loaderRow.target.loader, loaderRow.newest)
                            }
                            GroupButton {
                                visible: editor.core && loaderRow.target.loader === "Vanilla" && loaderRow.target.game.length > 0; enabled: !appRoot.loaderBusy.length && !prismBridge.installing
                                text: appRoot.tr("Add a mod loader…")
                                onClicked: loaderSheet.get().show(editor.instanceKey, "Vanilla", loaderRow.target.game, "")
                            }
                            GroupButton {
                                visible: loaderRow.possible; enabled: !appRoot.loaderBusy.length && !prismBridge.installing
                                text: appRoot.tr("Change…")
                                onClicked: loaderSheet.get().show(editor.instanceKey, loaderRow.target.loader, loaderRow.target.game, loaderRow.version)
                            }
                        }
                        ListView {
                            visible:editor.core;Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                            model:editor.details.components || []
                            delegate:GlassText {required property var modelData;width:ListView.view.width;height:28;text:modelData.name+" · "+modelData.version;color:appRoot.ink;elide:Text.ElideRight}
                        }
                        Flow { Layout.fillWidth:true; spacing:12
                            GroupButton { text: appRoot.tr("Background…"); onClicked: appRoot.chooseBackgroundFor([editor.instanceKey]) }
                            GroupButton { visible: editor.core && loaderRow.target.game.length > 0; enabled: !prismBridge.installing; text: appRoot.tr("Upgrade Minecraft…"); onClicked: upgradeSheet.get().show(editor.instanceKey, loaderRow.target.loader, loaderRow.target.game) }
                            SavedNote { height: 34; verticalAlignment: Text.AlignVCenter }
                        }
                        GlassText { text: editor.record?appRoot.playedText(editor.record.hours,editor.record.launches):""; color: appRoot.muted }
                        Item { Layout.fillHeight: true }
                    }
                }
                // Background: the card picture and how it sits on the card.
                // The preview is a card at 1.25×: drag to move, scroll to resize.
                EditorGlassPane {
                    id: backgroundPane
                    readonly property string instanceKey: editor.instanceKey
                    readonly property string picture: (appRoot.cardMetadata[instanceKey] || {}).background || ""
                    readonly property var placement: appRoot.artworkPlacement(instanceKey)
                    // What is being changed by hand: shown at once, saved once when it is let go (each
                    // save writes a file and rebuilds the cards) and to the instance it was made for.
                    property var draft: null
                    property string draftKey: ""
                    readonly property var shown: draft ? Object.assign({}, placement, draft) : placement
                    readonly property var fitValues: ["fill", "fit", "stretch", "original"]
                    readonly property var fitTitles: ["Fill", "Fit", "Stretch", "Original size"]
                    function preview(patch) { draftTimer.stop(); draft = Object.assign({}, draft, patch); draftKey = instanceKey }
                    function finish() {
                        draftTimer.stop()
                        var patch = draft
                        if (patch) appRoot.setArtworkPlacement(draftKey, patch)
                        draft = null
                    }
                    function commit(patch) { preview(patch); finish() }
                    function slide(held, patch) { preview(patch); if (!held) draftTimer.restart() }
                    // Nothing tells when the wheel is let go.
                    Timer { id: draftTimer; interval: 400; onTriggered: backgroundPane.finish() }
                    onVisibleChanged: if (!visible) finish()
                    onInstanceKeyChanged: {
                        finish()
                        // Ends a drag that is still going on: it was the last instance's.
                        enabled = false; enabled = true
                    }
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16; spacing: 14
                        EditorSectionHeader { title: "Background" }
                        GlassText {
                            visible: !backgroundPane.picture.length
                            Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted
                            text: appRoot.tr("Choose a picture for this instance's card. Then set how it fills the card, its size and position.")
                        }
                        // Without a picture the card shows its loader icon: what sits behind it.
                        RowLayout {
                            visible: !backgroundPane.picture.length
                            Layout.fillWidth: true; spacing: 8
                            readonly property string fill: backgroundPane.shown.iconFill || ""
                            readonly property string mode: fill === "" ? "Automatic" : fill === "transparent" ? "Transparent" : fill.indexOf("glass") === 0 ? "Liquid Glass" : "Custom"
                            function chooseColour() {
                                var key = backgroundPane.instanceKey
                                appRoot.pickColor(fill.charAt(0) === "#" ? fill : "#1F1F1F", function(value) { appRoot.setArtworkPlacement(key, { iconFill: value.toString() }) }, appRoot.tr("Icon background"))
                            }
                            GlassText { Layout.fillWidth: true; text: appRoot.tr("Icon background"); color: appRoot.ink }
                            Rectangle {
                                width: 22; height: 22; radius: 11
                                visible: parent.mode === "Custom"
                                color: visible ? parent.fill : "transparent"
                                border.width: 1; border.color: appRoot.hairline
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.chooseColour() }
                            }
                            GlassSelect {
                                width: 170; options: ["Automatic", "Transparent", "Liquid Glass", "Custom"]
                                selected: parent.mode
                                onChosen: function(value) {
                                    if (value === "Automatic") backgroundPane.commit({ iconFill: "" })
                                    else if (value === "Transparent") backgroundPane.commit({ iconFill: "transparent" })
                                    else if (value === "Liquid Glass") backgroundPane.commit({ iconFill: "glass" })
                                    else parent.chooseColour()
                                    Qt.callLater(syncSelectedIndex)
                                }
                            }
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: 24
                            // Card preview, same proportions and corner as a canvas card.
                            Item {
                                width: 300; height: 210
                                visible: backgroundPane.picture.length > 0
                                // Without a base colour the card is glass, as on the canvas.
                                GlassSurface {
                                    anchors.fill: parent
                                    visible: backgroundPane.shown.color === "glass"
                                    radius: appRoot.cardRadius * 1.25
                                    liquidGlass: true
                                    color: appRoot.glassSoft
                                }
                                Item {
                                    id: backgroundPreview
                                    anchors.fill: parent
                                    layer.enabled: true; layer.smooth: true
                                    layer.effect: ContinuousClip { radius: appRoot.cardRadius * 1.25 }
                                    Rectangle { anchors.fill: parent; color: "#1F1F1F"; visible: backgroundPane.shown.color !== "glass" }
                                    CardArtwork { anchors.fill: parent; source: backgroundPane.picture; placement: backgroundPane.shown }
                                    Rectangle {
                                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: parent.height * 0.45
                                        gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#73000000" } }
                                    }
                                    GlassText {
                                        x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                                        text: editor.record ? editor.record.label : ""; color: "white"; font.pixelSize: 19; font.bold: true
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    property point start
                                    property var origin
                                    onPressed: function(mouse) { backgroundPane.finish(); start = Qt.point(mouse.x, mouse.y); origin = backgroundPane.placement }
                                    onPositionChanged: function(mouse) {
                                        if (!pressed) return
                                        backgroundPane.preview({ x: Math.max(-1, Math.min(1, origin.x + (mouse.x - start.x) / (width / 2))),
                                                                 y: Math.max(-1, Math.min(1, origin.y + (mouse.y - start.y) / (height / 2))) })
                                    }
                                    onReleased: backgroundPane.finish()
                                    onCanceled: backgroundPane.draft = null
                                    onWheel: function(wheel) { backgroundPane.slide(pressed, { scale: Math.max(0.1, Math.min(4, backgroundPane.shown.scale * Math.pow(1.1, wheel.angleDelta.y / 120))) }) }
                                }
                            }
                            ColumnLayout {
                                width: Math.max(260, Math.min(420, backgroundPane.width - 32 - 324)); spacing: 10
                                visible: backgroundPane.picture.length > 0
                                RowLayout {
                                    Layout.fillWidth: true
                                    GlassText { Layout.fillWidth: true; text: appRoot.tr("Fill mode"); color: appRoot.ink }
                                    GlassSelect {
                                        width: 170; options: backgroundPane.fitTitles
                                        selected: backgroundPane.fitTitles[Math.max(0, backgroundPane.fitValues.indexOf(backgroundPane.shown.fit))]
                                        onChosen: function(value) { backgroundPane.commit({ fit: backgroundPane.fitValues[backgroundPane.fitTitles.indexOf(value)] }) }
                                    }
                                }
                                GlassText { text: appRoot.tr("Size") + " · " + Math.round(backgroundPane.shown.scale * 100) + "%"; color: appRoot.ink }
                                GlassSlider {
                                    Layout.fillWidth: true; from: 0.1; to: 4; stepSize: 0.01; tickValues: [1]
                                    value: backgroundPane.shown.scale
                                    onMoved: backgroundPane.slide(pressed, { scale: snapToTick(value) })
                                    onPressedChanged: if (!pressed) backgroundPane.finish()
                                }
                                GlassText { text: appRoot.tr("Horizontal position"); color: appRoot.ink }
                                GlassSlider {
                                    Layout.fillWidth: true; from: -1; to: 1; stepSize: 0.01; tickValues: [0]
                                    value: backgroundPane.shown.x
                                    onMoved: backgroundPane.slide(pressed, { x: snapToTick(value) })
                                    onPressedChanged: if (!pressed) backgroundPane.finish()
                                }
                                GlassText { text: appRoot.tr("Vertical position"); color: appRoot.ink }
                                GlassSlider {
                                    Layout.fillWidth: true; from: -1; to: 1; stepSize: 0.01; tickValues: [0]
                                    value: backgroundPane.shown.y
                                    onMoved: backgroundPane.slide(pressed, { y: snapToTick(value) })
                                    onPressedChanged: if (!pressed) backgroundPane.finish()
                                }
                                // Automatic (the picture's tint), no base (the card's
                                // liquid glass) or a chosen colour.
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    readonly property string mode: !backgroundPane.shown.color ? "Automatic"
                                                                   : backgroundPane.shown.color === "glass" ? "Liquid Glass" : "Custom"
                                    function chooseColour() {
                                        var key = backgroundPane.instanceKey
                                        var current = backgroundPane.shown.color && backgroundPane.shown.color !== "glass" ? backgroundPane.shown.color : "#1F1F1F"
                                        appRoot.pickColor(current, function(value) { appRoot.setArtworkPlacement(key, { color: value.toString() }) }, appRoot.tr("Colour behind the picture"))
                                    }
                                    GlassText { Layout.fillWidth: true; text: appRoot.tr("Colour behind the picture"); color: appRoot.ink }
                                    // The chosen colour; click to change it.
                                    Rectangle {
                                        width: 22; height: 22; radius: 11
                                        visible: parent.mode === "Custom"
                                        color: visible ? backgroundPane.shown.color : "transparent"
                                        border.width: 1; border.color: appRoot.hairline
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.chooseColour() }
                                    }
                                    GlassSelect {
                                        width: 170; options: ["Automatic", "Liquid Glass", "Custom"]
                                        selected: parent.mode
                                        onChosen: function(value) {
                                            if (value === "Automatic") backgroundPane.commit({ color: "" })
                                            else if (value === "Liquid Glass") backgroundPane.commit({ color: "glass" })
                                            else parent.chooseColour()
                                            // Cancelling the colour picker keeps the previous mode shown.
                                            Qt.callLater(syncSelectedIndex)
                                        }
                                    }
                                }
                            }
                        }
                        // A Liquid Glass base (behind the icon, or behind the picture):
                        // its tint and the tint's strength (default from Settings).
                        ColumnLayout {
                            id: glassTintBlock
                            readonly property bool active: backgroundPane.picture.length ? backgroundPane.shown.color === "glass"
                                                                                        : backgroundPane.shown.iconFill === "glass"
                            readonly property string tint: backgroundPane.shown.glassTint || ""
                            readonly property bool useDefault: backgroundPane.shown.tintOpacity < 0
                            readonly property real strength: useDefault ? appRoot.cardGlassTintOpacity : backgroundPane.shown.tintOpacity
                            readonly property var values: ["", "accent", "artwork"]
                            readonly property var titles: ["None", "Theme colour", backgroundPane.picture.length ? "From picture" : "From icon"]
                            visible: active
                            Layout.fillWidth: true; Layout.maximumWidth: 420; spacing: 10
                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                GlassText { Layout.fillWidth: true; text: appRoot.tr("Glass tint"); color: appRoot.ink }
                                GlassSelect {
                                    width: 170; options: glassTintBlock.titles
                                    selected: glassTintBlock.titles[Math.max(0, glassTintBlock.values.indexOf(glassTintBlock.tint))]
                                    onChosen: function(value) { backgroundPane.commit({ glassTint: glassTintBlock.values[glassTintBlock.titles.indexOf(value)] }) }
                                }
                            }
                            RowLayout {
                                visible: glassTintBlock.tint !== ""
                                Layout.fillWidth: true; spacing: 8
                                GlassText { Layout.fillWidth: true; text: appRoot.tr("Use default tint strength"); color: appRoot.ink }
                                GlassSwitch {
                                    checked: glassTintBlock.useDefault
                                    onToggled: backgroundPane.commit({ tintOpacity: checked ? -1 : appRoot.cardGlassTintOpacity })
                                }
                            }
                            GlassText {
                                visible: glassTintBlock.tint !== ""
                                text: appRoot.tr("Tint strength") + " · " + Math.round(glassTintBlock.strength * 100) + "%"
                                color: glassTintBlock.useDefault ? appRoot.muted : appRoot.ink
                            }
                            GlassSlider {
                                visible: glassTintBlock.tint !== ""
                                enabled: !glassTintBlock.useDefault
                                Layout.fillWidth: true; from: 0.05; to: 1; stepSize: 0.01
                                value: glassTintBlock.strength
                                onMoved: backgroundPane.slide(pressed, { tintOpacity: value })
                                onPressedChanged: if (!pressed) backgroundPane.finish()
                            }
                        }
                        GlassText {
                            visible: backgroundPane.picture.length > 0
                            Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 12
                            text: appRoot.tr("Drag the preview to move the picture and scroll over it to resize. For an irregular icon, choose Fit or Original size and a colour behind it.")
                        }
                        Flow {
                            Layout.fillWidth: true; spacing: 12
                            GroupButton { text: appRoot.tr("Background…"); onClicked: appRoot.chooseBackgroundFor([backgroundPane.instanceKey]) }
                            GroupButton {
                                visible: backgroundPane.picture.length > 0
                                text: appRoot.tr("Reset position and size")
                                onClicked: backgroundPane.commit({ fit: "fill", scale: 1, x: 0, y: 0, color: "" })
                            }
                            GroupButton {
                                visible: backgroundPane.picture.length > 0
                                text: appRoot.tr("Remove background")
                                onClicked: { backgroundPane.draft = null; appRoot.removeBackgrounds([backgroundPane.instanceKey]) }
                            }
                            // Back to the loader's own icon on its automatic colour.
                            GroupButton {
                                visible: !appRoot.isDefaultCardArt(backgroundPane.instanceKey) || backgroundPane.draft !== null
                                text: appRoot.tr("Restore default icon")
                                onClicked: { backgroundPane.draft = null; appRoot.restoreDefaultCardArt([backgroundPane.instanceKey]) }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
                EditorAssetList { bucket: "mods" }
                EditorAssetList { bucket: "resourcePacks" }
                EditorAssetList { bucket: "shaderPacks" }
                EditorGlassPane {
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16
                        EditorSectionHeader { title: "Notes"; GlassText { text: editor.note("notes"); color: appRoot.accent; font.pixelSize: 11 } }
                        ScrollView { Layout.fillWidth: true; Layout.fillHeight: true; TextArea { id: instanceNotes; readOnly: !editor.core; onTextEdited: editor.edit({notes: text}); onActiveFocusChanged: if (!activeFocus) editor.save(); color: appRoot.ink; wrapMode: TextEdit.Wrap } }
                        SavedNote { }
                    }
                }
                EditorAssetList { bucket: "worlds" }
                EditorGlassPane {
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16
                        EditorSectionHeader { title: "Servers" }
                        RowLayout {
                            GroupField {
                                id: serverAddress
                                placeholderText: appRoot.tr("Server address"); Layout.fillWidth: true
                                readonly property string instanceKey: editor.instanceKey
                                onInstanceKeyChanged: clear()
                                // Typed and not added yet: it outlasts the page, which may be let go.
                                onTextChanged: if (made) appRoot.pagePlaces.server = { of: instanceKey, text: text }
                                property bool made: false
                                Component.onCompleted: {
                                    var left = appRoot.pagePlaces.server
                                    if (left && left.of === instanceKey) text = left.text
                                    made = true
                                }
                            }
                            GroupButton { text: appRoot.tr("Add"); onClicked: if (editor.addServer(serverAddress.text)) serverAddress.clear() }
                        }
                        ListView {
                            Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 8
                            model: editor.details.servers||[]
                            delegate: RowLayout {
                                required property var modelData
                                width: ListView.view.width
                                GlassText { text: modelData.name; color: appRoot.ink; Layout.fillWidth: true }
                                GroupButton {
                                    readonly property bool pinned: appRoot.isPinned(editor.instanceKey, "server", modelData.address)
                                    visible: editor.core && !!modelData.address && !appRoot.macNativeGlue; Layout.preferredWidth: appRoot.editorButtonWidth
                                    text: pinned ? appRoot.tr("Unpin") : appRoot.tr("Pin")
                                    onClicked: appRoot.setPinned(editor.instanceKey, "server", modelData.address, modelData.name, !pinned)
                                }
                                GroupButton { text: appRoot.tr("Remove"); onClicked:editor.removeServer(modelData) }
                            }
                        }
                    }
                }
                EditorAssetList { bucket: "screenshots" }
                EditorGlassPane {
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16; spacing: 12
                        EditorSectionHeader { title: "Settings" }
                        FieldTitle { text: appRoot.tr("Java path"); field: "javaPath" }
                        GroupField { id: instanceJava; Layout.fillWidth: true; readOnly: !editor.core; onTextEdited: editor.edit({javaPath: text}); onEditingFinished: editor.save() }
                        FieldTitle { text: appRoot.tr("Java arguments"); field: "javaArgs" }
                        GroupField { id: instanceJavaArgs; Layout.fillWidth: true; readOnly: !editor.core; onTextEdited: editor.edit({javaArgs: text}); onEditingFinished: editor.save() }
                        Item {
                            id: instanceMemoryNativeArea
                            Layout.fillWidth: true; Layout.preferredHeight: 176
                            ColumnLayout {
                                anchors.fill: parent; visible: !macWindowMetrics.nativeGlassDock; spacing: 10
                                RowLayout {
                                    FieldTitle { text: appRoot.tr("Maximum memory (MiB)"); field: "memoryMiB" }
                                    GlassSwitch { text: appRoot.tr("Default"); checked: editor.details.useDefaultMemory !== false
                                        onToggled: editor.write(editor.instanceKey, {useDefaultMemory: checked}) }
                                }
                                MemoryAllocation { id: instanceMemory; Layout.fillWidth: true
                                    instanceKey: editor.instanceKey
                                    enabled: editor.details.useDefaultMemory === false
                                    allocation: editor.held("memoryMiB") || appRoot.effectiveMemoryMiB(editor.instanceKey)
                                    onCommitted: function(value, key) { editor.write(key, {memoryMiB: value}) } }
                                GlassText { text: appRoot.memoryStatus; color: appRoot.muted; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            visible: editor.core
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                GlassText { text: appRoot.tr("Use default options.txt"); color: appRoot.ink }
                                GlassText { text: !appRoot.core("DefaultOptionsEnabled") ? appRoot.tr("Default options.txt is turned off in Settings.")
                                                : appRoot.tr("Replaces this instance’s options.txt with the default file once, on its next launch.")
                                    color: appRoot.muted; font.pixelSize: 12; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            }
                            GlassSwitch { checked: editor.details.useDefaultOptions !== false
                                onToggled: editor.write(editor.instanceKey, {useDefaultOptions: checked}) }
                        }
                        SavedNote { }
                        Item { Layout.fillHeight: true }
                    }
                }
                EditorGlassPane {
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 16
                        EditorSectionHeader { title: "Other Logs" }
                        EditorLogBody { logText: editor.otherLogs; emptyText: appRoot.tr("No other logs available") }
                    }
                }
            }
        }
    }
}
