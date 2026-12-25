// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass

// The preview, after iOS 27 (Settings > Appearance > Liquid Glass): what is behind the glass
// stands still, the user's own background picture or a plain wallpaper (PreviewWallpaper.qml),
// and a row of instance cards scrolls over it, under the navigation bar and the launch bar.
// Past its end is the hidden page.
Item {
    id: levelPreview
    width: parent.width; height: Math.round(Math.min(320, width * 0.5))
    // Drawn only while Settings is the page shown.
    readonly property bool running: appRoot.activePage === "Settings" && appRoot.liquidGlass && visible
    readonly property bool dark: appRoot.darkMode
    readonly property color cardColor: dark ? "#1C1C1E" : "#EBEBEB"
    readonly property color pageInk: dark ? "#F5F5F7" : "#1D1D1F"
    readonly property color pageMuted: dark ? "#8E8E93" : "#6E6E73"
    readonly property color artColor: dark ? "#2C2C2E" : "#DCDCE1"
    readonly property var cards: [["Fabric 26.3", "default-fabric.svg"], ["Forge 1.20.1", "default-forge.png"], ["NeoForge 1.20.1", "default-neoforge.svg"], ["Quilt 1.20.1", "default-quilt.svg"]]
    // Scrolling: the wheel, or a drag. `scrollTarget` is where it is going.
    property real scrollTarget: 0
    property real scrollY: scrollTarget
    property bool scrollAnimated: true
    Behavior on scrollY { enabled: levelPreview.scrollAnimated && !glassTuning.reducedMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    readonly property real dockRoom: 62
    readonly property real scrollMax: Math.max(0, levelPage.height - (pageOpen ? 0 : pullReach) + dockRoom - height)
    onScrollMaxChanged: scrollTarget = Math.min(scrollTarget, scrollMax)
    // The hidden page, as iOS's hidden picture: at the end of the page, keep
    // pulling, and the page with the presets and the fine tuning's switch is
    // added below. `pull` is how far, 0 to 1. With the wheel it takes 12 notches
    // (it falls back 0.5 s after the last); with a drag, 200 pt past the end, held
    // for 0.7 s. Scrolling the Settings page across the preview does not count:
    // the preview takes the wheel only once the page is at rest. The page stays
    // until Settings is left, and for as long as the fine tuning is shown.
    property bool unlocked: false
    readonly property bool pageOpen: unlocked || appRoot.glassSettingsVisible
    property real pull: 0
    readonly property real pullReach: 78
    readonly property real pullOffset: pullReach * (1 - (1 - pull) * (1 - pull))
    property double pageMovedAt: 0
    Connections { target: settingsFlick; function onContentYChanged() { levelPreview.pageMovedAt = Date.now() } }
    Connections {
        target: appRoot
        function onActivePageChanged() { if (appRoot.activePage !== "Settings") { levelPreview.unlocked = false; levelPreview.scrollTarget = 0 } }
    }
    Timer { id: levelPullIdle; interval: 500; onTriggered: levelPullBack.start() }
    NumberAnimation { id: levelPullBack; target: levelPreview; property: "pull"; to: 0; duration: 420; easing.type: Easing.OutCubic }
    Timer { id: levelPullHold; interval: 700; onTriggered: if (levelPreview.pull >= 1) levelPreview.openHiddenPage() }
    function pullBy(amount) {
        if (pageOpen) return
        levelPullBack.stop()
        pull = Math.max(0, Math.min(1, pull + amount))
        levelPullIdle.restart()
        if (pull >= 1) openHiddenPage()
    }
    function openHiddenPage() {
        levelPullIdle.stop(); levelPullHold.stop(); levelPullBack.stop()
        scrollAnimated = true
        unlocked = true
        pull = 0
        // After the page has its height: scroll its first rows into view.
        Qt.callLater(showHiddenPage)
    }
    function showHiddenPage() { scrollTarget = Math.min(scrollMax, levelHidden.y - 56) }
    layer.enabled: true
    layer.effect: ContinuousClip { radius: 14 }
    Item {
        id: levelScene
        anchors.fill: parent
        clip: true
        PreviewWallpaper { anchors.fill: parent; darkMode: levelPreview.dark; visible: !levelPicture.visible }
        NetPicture {
            id: levelPicture
            anchors.fill: parent
            visible: status === Image.Ready
            address: appRoot.wallpaper; edge: 1000
            fillMode: Image.PreserveAspectCrop; retainWhileLoading: true
        }
        // Under the page: a drag or the wheel anywhere the page's own controls do not take it.
        MouseArea {
            anchors.fill: parent
            preventStealing: true
            property real pressY: 0
            property real pressScroll: 0
            onPressed: function(mouse) {
                levelPullBack.stop(); levelPullIdle.stop()
                levelPreview.scrollAnimated = false
                pressY = mouse.y; pressScroll = levelPreview.scrollTarget
            }
            onPositionChanged: function(mouse) {
                var to = pressScroll + pressY - mouse.y, past = to - levelPreview.scrollMax
                levelPreview.scrollTarget = Math.max(0, Math.min(levelPreview.scrollMax, to))
                if (levelPreview.pageOpen) return
                levelPreview.pull = Math.max(0, Math.min(1, past / 200))
                if (levelPreview.pull < 1) levelPullHold.stop()
                else if (!levelPullHold.running) levelPullHold.start()
            }
            onReleased: { levelPullHold.stop(); levelPreview.scrollAnimated = true; levelPullBack.start() }
            onCanceled: { levelPullHold.stop(); levelPreview.scrollAnimated = true; levelPullBack.start() }
            onWheel: function(wheel) {
                var delta = wheel.angleDelta.y
                // The Settings page is being scrolled, or the preview has nothing further that way: the page's.
                if (delta === 0 || Date.now() - levelPreview.pageMovedAt < 350
                        || (delta > 0 && levelPreview.scrollTarget <= 0 && levelPreview.pull <= 0)) { wheel.accepted = false; return }
                if (delta < 0 && levelPreview.scrollTarget >= levelPreview.scrollMax) levelPreview.pullBy(-delta / 120 / 12)
                else if (delta > 0 && levelPreview.pull > 0) levelPreview.pullBy(-delta / 120 / 12)
                else levelPreview.scrollTarget = Math.max(0, Math.min(levelPreview.scrollMax, levelPreview.scrollTarget - delta / 120 * 60))
            }
        }
        Column {
            id: levelPage
            y: -levelPreview.scrollY - levelPreview.pullOffset
            width: parent.width
            // The cards start between the bars and scroll up under the navigation bar.
            Item {
                width: parent.width; height: 366
                Row {
                    x: 16; y: 104; spacing: 10
                    Repeater {
                        model: levelPreview.cards
                        delegate: Rectangle {
                            required property var modelData
                            width: (levelPage.width - 62) / 4; height: 118
                            radius: 16; color: levelPreview.cardColor
                            Rectangle {
                                x: 6; y: 6; width: parent.width - 12; height: 76; radius: 11; color: levelPreview.artColor
                                Image { anchors.centerIn: parent; width: 38; height: 38; sourceSize: Qt.size(76, 76); source: "../assets/" + modelData[1]; fillMode: Image.PreserveAspectFit }
                            }
                            GlassText {
                                x: 10; y: 90; width: parent.width - 20; elide: Text.ElideRight
                                text: modelData[0]; color: levelPreview.pageInk; font.pixelSize: 12; font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
            // The hidden page: presets, the default parameters, and the switch that
            // shows the fine tuning under this card.
            Item {
                id: levelHidden
                visible: levelPreview.pageOpen
                width: parent.width; height: 40
                GlassText { x: 16; y: 14; text: appRoot.tr("Liquid Glass"); color: levelPreview.pageInk; font.pixelSize: 15; font.weight: Font.DemiBold }
            }
            Rectangle {
                visible: levelPreview.pageOpen
                x: 16; width: parent.width - 32; height: levelHiddenRows.implicitHeight
                radius: 14; color: levelPreview.cardColor
                Column {
                    id: levelHiddenRows
                    width: parent.width
                    SettingsRow {
                        symbol: "sparkles"; tileColor: "#8E8E93"; title: appRoot.tr("Show Liquid Glass settings")
                        GlassSwitch { checked: appRoot.glassSettingsVisible; onToggled: appRoot.glassSettingsVisible = checked }
                    }
                    // Liquid Glass presets: kept apart from themes.
                    SettingsRow {
                        id: glassPresetRow
                        symbol: "sparkles"; tileColor: "#FF9F0A"; title: appRoot.tr("Liquid Glass preset")
                        readonly property var choices: [""].concat(["custom"], appRoot.glassPresets.map(function(p) { return p.name }))
                        function label(choice) { return choice === "" ? appRoot.tr("Follow theme") : choice === "custom" ? appRoot.tr("Keep current") : choice }
                        GlassSelect {
                            width: 190
                            options: glassPresetRow.choices.map(glassPresetRow.label)
                            selected: glassPresetRow.label(appRoot.glassPresetChoice)
                            onChosen: function(value) { appRoot.chooseGlassPreset(glassPresetRow.choices[options.indexOf(value)]) }
                        }
                    }
                    SettingsRow {
                        symbol: "doc.on.doc"; tileColor: "#30D158"; title: appRoot.tr("Save current as preset…")
                        chevron: true
                        onClicked: saveGlassPresetPopup.open()
                    }
                    SettingsRow {
                        visible: appRoot.glassPresetIndex(appRoot.glassPresetChoice) >= 0
                        symbol: "xmark"; tileColor: "#FF453A"; title: appRoot.tr("Delete preset “%1”").replace("%1", appRoot.glassPresetChoice)
                        chevron: true
                        onClicked: appRoot.deleteGlassPreset(appRoot.glassPresetChoice)
                    }
                    // Back to the defaults: every parameter, and the slider to its middle notch.
                    SettingsRow {
                        symbol: "arrow.uturn.backward"; tileColor: "#FF453A"; title: appRoot.tr("Default parameters"); last: true
                        GroupButton {
                            text: appRoot.tr("Reset")
                            onClicked: { pageContent.resetGlass(); glassTuning.glassLevel = 0.5 }
                        }
                    }
                    Item {
                        width: parent.width; height: levelHiddenNote.implicitHeight + 14
                        GlassText {
                            id: levelHiddenNote
                            x: 18; y: 2; width: parent.width - 36; wrapMode: Text.Wrap
                            color: levelPreview.pageMuted; font.pixelSize: 12
                            text: appRoot.glassPresetLocked
                                ? appRoot.tr("Themes no longer change Liquid Glass. Changes you make are kept") + (appRoot.glassPresetIndex(appRoot.glassPresetChoice) >= 0 ? appRoot.tr(" and saved to this preset.") : ".")
                                : appRoot.tr("Applying a theme also applies its Liquid Glass. Choose a preset or Keep current to keep your own.")
                        }
                    }
                }
            }
            // Past the end: shown only while pulling.
            Item {
                visible: !levelPreview.pageOpen
                width: parent.width; height: levelPreview.pullReach
                opacity: Math.min(1, levelPreview.pull * 3)
                SymbolImage {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 16
                    width: 20; height: 20; symbol: "sparkles"; tint: levelPreview.pageMuted
                    scale: 0.7 + 0.3 * levelPreview.pull
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 46
                    width: 56; height: 4; radius: 2
                    color: levelPreview.dark ? "#3A3A3C" : "#C7C7CC"
                    Rectangle { width: parent.width * levelPreview.pull; height: parent.height; radius: 2; color: appRoot.accent }
                }
            }
        }
    }
    ShaderEffectSource {
        id: levelSharp
        width: levelScene.width; height: levelScene.height
        textureSize: Qt.size(Math.max(1, Math.ceil(width * appRoot.glassPixelRatio)), Math.max(1, Math.ceil(height * appRoot.glassPixelRatio)))
        sourceItem: levelPreview.running ? levelScene : null
        live: levelPreview.running
        hideSource: false; visible: false; smooth: true
    }
    // The same blur as the window's (sceneBlur): half size, blurMax 32.
    MultiEffect {
        id: levelBlur
        width: Math.max(1, Math.ceil(levelScene.width / 2)); height: Math.max(1, Math.ceil(levelScene.height / 2))
        source: levelSharp
        blurEnabled: true; blur: glassTuning.effectiveBlur; blurMax: 32
        autoPaddingEnabled: false; visible: false
    }
    ShaderEffectSource {
        id: levelFrost
        textureSize: Qt.size(levelBlur.width, levelBlur.height)
        sourceItem: levelPreview.running ? levelBlur : null
        live: levelPreview.running
        hideSource: false; visible: false; smooth: true
    }
    // The window buttons, as in the launcher's own window.
    Row {
        x: 14; y: 24; spacing: 6
        Repeater {
            model: ["#FF5F57", "#FEBC2E", "#28C840"]
            delegate: Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: modelData }
        }
    }
    // The navigation bar: a glass capsule at the top.
    Item {
        id: levelNav
        anchors.horizontalCenter: parent.horizontalCenter
        y: 12; width: levelNavRow.implicitWidth + 30; height: 34
        TunedLiquidGlass {
            anchors.fill: parent
            visible: levelPreview.running
            surface: levelNav
            viewport: levelScene
            sharpTexture: levelSharp
            blurredTexture: glassTuning.reducedTransparency ? levelSharp : levelFrost
            radius: height / 2
            tint: "transparent"
        }
        Row {
            id: levelNavRow
            anchors.centerIn: parent
            spacing: 16
            SymbolImage { width: 15; height: 15; symbol: "sidebar.left"; tint: appRoot.ink; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: ["Launch", "Download", "Settings"]
                delegate: GlassText {
                    required property string modelData
                    anchors.verticalCenter: parent.verticalCenter
                    text: appRoot.tr(modelData); font.pixelSize: 13; font.weight: Font.DemiBold
                    color: modelData === "Settings" ? appRoot.accentLabel : appRoot.ink
                }
            }
            SymbolImage { width: 14; height: 14; symbol: "magnifyingglass"; tint: appRoot.ink; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    // The launch bar: a glass capsule at the bottom.
    Item {
        id: levelDock
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - 10
        width: Math.min(300, parent.width - 80); height: 44
        TunedLiquidGlass {
            anchors.fill: parent
            visible: levelPreview.running
            surface: levelDock
            viewport: levelScene
            sharpTexture: levelSharp
            blurredTexture: glassTuning.reducedTransparency ? levelSharp : levelFrost
            radius: height / 2
            tint: "transparent"
        }
        Rectangle {
            x: 9; anchors.verticalCenter: parent.verticalCenter
            width: 28; height: 28; radius: 7
            color: levelPreview.artColor
            Image { anchors.centerIn: parent; width: 18; height: 18; sourceSize: Qt.size(36, 36); source: "../assets/" + levelPreview.cards[0][1]; fillMode: Image.PreserveAspectFit }
        }
        GlassText {
            x: 46; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 46 - 96; elide: Text.ElideRight
            text: levelPreview.cards[0][0]; color: appRoot.ink; font.pixelSize: 13; font.weight: Font.DemiBold
        }
        Rectangle {
            anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter
            width: levelLaunchRow.implicitWidth + 24; height: 30; radius: 15
            color: Qt.alpha(appRoot.accent, levelPreview.dark ? 0.36 : 0.22)
            Row {
                id: levelLaunchRow
                anchors.centerIn: parent; spacing: 6
                SymbolImage { width: 10; height: 10; symbol: "play.fill"; tint: appRoot.ink; anchors.verticalCenter: parent.verticalCenter }
                GlassText { text: appRoot.tr("Launch"); color: appRoot.ink; font.pixelSize: 12; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
