// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

// Settings › Appearance: themes, colours, fonts, HDR and the background.
Column {
    property alias caption: settingsCaptionAppearance
    width: parent ? parent.width : 0; spacing: 10
    Item { width: 1; height: 14 }
    SettingsCaption { id: settingsCaptionAppearance; text: appRoot.tr("Appearance") }
    SettingsSection {
        SettingsRow {
            symbol: "paintpalette"; tileColor: "#8B5CF6"; title: appRoot.tr("Themes")
            value: appRoot.appliedThemeId ? themeStore.theme(appRoot.appliedThemeId).name || appRoot.tr("Custom") : appRoot.tr("Custom")
            chevron: true; onClicked: themeLibraryPopup.open()
        }
        SettingsRow {
            symbol: "circle.lefthalf.filled"; tileColor: "#636366"; title: appRoot.tr("Appearance mode")
            GlassSelect { width: 210; options: ["Auto","System","Dark","Light"]; selected: appRoot.appearanceMode; onChosen: function(value) { appRoot.appearanceMode = value } }
        }
        SettingsRow {
            symbol: "paintpalette"; tileColor: "#FF9F0A"; title: appRoot.tr("Accent color")
            GlassSelect {
                width: 160
                options: ["Auto","System","Blue","Purple","Pink","Red","Orange","Yellow","Green","Custom"]
                selected: appRoot.themeChoice
                onChosen: function(value) { appRoot.themeChoice = value }
            }
            GroupButton { text: appRoot.tr("Choose…"); implicitHeight: 26; cornerRadius: 8; plate: true; onClicked: appRoot.pickColor(appRoot.customAccent, function(value) { appRoot.customAccent = value; appRoot.themeChoice = "Custom" }, appRoot.tr("Accent Color")) }
        }
        SettingsRow {
            symbol: "paintpalette"; tileColor: "#BF5AF2"; title: appRoot.tr("Switches use accent color")
            GlassSwitch { checked: appRoot.accentSwitches; onToggled: appRoot.accentSwitches = checked }
        }
        SettingsRow {
            symbol: "doc.on.doc"; tileColor: "#5E5CE6"; title: appRoot.tr("Bold text")
            GlassSwitch { checked: appRoot.boldText; onToggled: appRoot.boldText = checked }
        }
        SettingsRow {
            id: systemFontRow
            symbol: "doc.on.doc"; tileColor: "#0A84FF"; title: Qt.platform.os === "windows" ? appRoot.tr("Apple-style font (Inter + MiSans)") : appRoot.tr("macOS system font (SF Pro)")
            // The font actually in use (set at startup) vs. the switch.
            readonly property bool inUse: appRoot.systemFontFamily.length > 0 && Qt.application.font.family === appRoot.systemFontFamily
            // Windows: turning it on downloads the files first when they are missing;
            // the setting itself changes once they are there (onInterfaceFontInstalled).
            readonly property bool missing: appRoot.systemFontFamily.length === 0
            readonly property bool downloads: missing && Qt.platform.os === "windows"
            value: prismBridge.interfaceFontInstalling ? ""
                   : downloads ? appRoot.tr("%1 MB download").arg(prismBridge.interfaceFontDownloadSize())
                   : missing ? appRoot.tr("Not installed")
                   : appRoot.useSystemFont !== inUse ? appRoot.tr("Restart to apply") : ""
            GlassProgress {
                visible: prismBridge.interfaceFontInstalling; anchors.verticalCenter: parent.verticalCenter
                width: 200; indeterminate: prismBridge.interfaceFontProgress <= 0; value: prismBridge.interfaceFontProgress
            }
            GlassSwitch {
                enabled: !systemFontRow.missing || systemFontRow.downloads
                checked: systemFontRow.missing ? prismBridge.interfaceFontInstalling : appRoot.useSystemFont
                onToggled: {
                    if (!systemFontRow.missing) appRoot.useSystemFont = checked
                    else if (checked) prismBridge.installInterfaceFont()
                    else prismBridge.cancelInterfaceFont()
                }
            }
        }
        SettingsBlock {
            visible: systemFontRow.downloads && prismBridge.interfaceFontError.length > 0
            GlassText {
                width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                text: prismBridge.interfaceFontError; color: appRoot.muted; font.pixelSize: 13
            }
        }
        SettingsRow {
            id: hdrOutputRow
            visible: appRoot.hdrState !== null && appRoot.hdrState.supported
            symbol: "sparkles"; tileColor: "#FF375F"; title: appRoot.tr("HDR output")
            value: !appRoot.hdrState ? ""
                   : appRoot.hdrOutputEnabled !== appRoot.hdrState.requested ? appRoot.tr("Restart to apply")
                   : appRoot.hdrState.active ? appRoot.tr("HDR · 16-bit · SDR white %1 nits").arg(Math.round(appRoot.hdrState.whiteNits))
                   : appRoot.hdrOutputEnabled && appRoot.hdrState.displayHdr ? appRoot.tr("Restart to apply")
                   : appRoot.hdrOutputEnabled ? appRoot.tr("HDR is off in Windows") : ""
            GlassSwitch { checked: appRoot.hdrOutputEnabled; onToggled: appRoot.hdrOutputEnabled = checked }
        }
        SettingsRow {
            visible: hdrOutputRow.visible && appRoot.hdrState.active
            symbol: "circle.lefthalf.filled"; tileColor: "#FF375F"; title: appRoot.tr("SDR content curve")
            GlassSelect {
                width: 160; options: ["Gamma 2.2", "sRGB"]
                selected: appRoot.hdrGamma22 ? "Gamma 2.2" : "sRGB"
                onChosen: function(value) { appRoot.hdrGamma22 = value === "Gamma 2.2" }
            }
        }
        SettingsRow {
            symbol: "photo"; tileColor: "#32ADE6"; title: appRoot.tr("Background")
            id: backgroundRow
            readonly property string mode: appRoot.choosingSlides ? "Slideshow" : appRoot.backgroundMode
            last: ["Auto", "White", "Gray", "Black"].indexOf(mode) >= 0
            GlassSelect {
                width: 160; options: ["Auto", "White", "Gray", "Black", "Custom", "Slideshow", "Custom color"]
                selected: backgroundRow.mode
                onChosen: function(value) { appRoot.chooseBackground(value) }
            }
        }
        SettingsBlock {
            visible: backgroundRow.mode === "Custom"
            last: true
            Row {
                width: parent.width; spacing: 10
                GroupButton { text: appRoot.tr("Choose image…"); onClicked: backgroundFileDialog.open() }
                GlassText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 140; elide: Text.ElideMiddle
                    text: /\/themes\/wallpapers\/[0-9a-f]{64}\.(png|jpg)$/.test(appRoot.backgroundImage) ? appRoot.tr("Theme wallpaper") : appRoot.backgroundImage.length ? decodeURIComponent(appRoot.backgroundImage.split("/").pop()).replace(/^[0-9a-f]{12}-/, "") : appRoot.tr("No image selected")
                    color: appRoot.muted; font.pixelSize: 12
                }
            }
            PlacementRow { width: parent.width }
        }
        SlideshowOptions { visible: backgroundRow.mode === "Slideshow"; last: true }
        SettingsBlock {
            visible: backgroundRow.mode === "Custom color"
            last: true
            // Apple form rows: label leading, control trailing.
            RowLayout {
                width: parent.width
                GlassText { text: appRoot.tr("Style"); color: appRoot.ink; font.pixelSize: 13; Layout.fillWidth: true }
                GlassSelect {
                    Layout.preferredWidth: 160; options: ["Solid","Gradient"]
                    selected: appRoot.customGradient ? "Gradient" : "Solid"
                    onChosen: function(value) { appRoot.customGradient = value === "Gradient" }
                }
            }
            RowLayout {
                visible: !appRoot.customGradient; width: parent.width
                GlassText { text: appRoot.tr("Color"); color: appRoot.ink; font.pixelSize: 13; Layout.fillWidth: true }
                ColorHexField {
                    Layout.preferredWidth: 160
                    value: appRoot.customColorStart.toString()
                    onPicked: function(value) { appRoot.customColorStart = value }
                }
            }
            Repeater {
                // Counted model: moving a stop rewrites gradientStopsJson, and
                // an array model would rebuild the row (and drop the slider's
                // press) on every step.
                model: appRoot.customGradient ? appRoot.gradientStops.length : 0
                delegate: RowLayout {
                    required property int index
                    readonly property var stop: appRoot.gradientStops[index] || ({color: "#000000", position: 0})
                    width: parent.width; spacing: 12
                    ColorHexField {
                        Layout.preferredWidth: 130; value: stop.color
                        onPicked: function(value) { appRoot.updateGradientStop(index, value) }
                    }
                    GlassSlider { Layout.fillWidth: true; from: 0; to: 1; value: stop.position; onMoved: appRoot.updateGradientStop(index, "", value) }
                    // macOS list remove button: small round minus.
                    CircleGlyphButton { glyph: "−"; enabled: appRoot.gradientStops.length > 2; onClicked: appRoot.removeGradientStop(index) }
                }
            }
            ConnectionButton { visible: appRoot.customGradient; text: appRoot.tr("Add Color Stop"); onClicked: appRoot.addGradientStop() }
            RowLayout {
                visible: appRoot.customGradient; width: parent.width; spacing: 12
                GlassText { text: appRoot.tr("Angle"); color: appRoot.ink; font.pixelSize: 13 }
                GlassSlider {
                    Layout.fillWidth: true; from: 0; to: 360
                    // Common angles every 45°, with macOS tick snapping.
                    tickValues: [0, 45, 90, 135, 180, 225, 270, 315, 360]
                    value: appRoot.customGradientAngle
                    onMoved: appRoot.customGradientAngle = snapToTick(value)
                }
                SettingsField {
                    Layout.preferredWidth: 64
                    horizontalAlignment: Text.AlignRight; rightPadding: 22
                    validator: IntValidator { bottom: 0; top: 360 }
                    source: String(Math.round(appRoot.customGradientAngle))
                    onCommitted: function(value) { appRoot.customGradientAngle = Number(value) }
                    Keys.onEscapePressed: focus = false
                    GlassText { anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter; text: "°"; color: appRoot.muted }
                }
            }
        }
    }
}
