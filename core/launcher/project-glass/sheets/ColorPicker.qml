// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

LazySheet {
    id: colorPicker
    padding: 16; topPadding: 12
    popupType: Popup.Item; closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    width: 344
    property var pickCallback: null
    property string title: "Colors"
    // Hidden while the eyedropper captures the screen; the callback and
    // colour stay, so the panel reopens as it was.
    property bool eyedropping: false
    function startEyedropper() {
        eyedropping = true
        close()
    }
    // Gone, and a frame without it drawn.
    onClosed: if (eyedropping) prismBridge.pickScreenColor(100)
    property real hue: 0
    property real saturation: 1
    property real brightness: 1
    property real alpha: 1
    readonly property color current: Qt.hsva(hue, saturation, brightness, alpha)
    readonly property color opaque: Qt.hsva(hue, saturation, brightness, 1)
    readonly property color pureHue: Qt.hsva(hue, 1, 1, 1)
    function setColor(c) {
        if (c.hsvHue >= 0) hue = c.hsvHue
        saturation = c.hsvSaturation; brightness = c.hsvValue; alpha = c.a
    }
    // Keeps the alpha when a swatch or channel sets the colour.
    function setRgb(c) { setColor(Qt.rgba(c.r, c.g, c.b, alpha)) }
    function byte(x) { var h = Math.round(Math.max(0, Math.min(1, x)) * 255).toString(16); return h.length < 2 ? "0" + h : h }
    function rgbHex(c) { return "#" + byte(c.r) + byte(c.g) + byte(c.b) }
    // #RRGGBB when opaque (as before), Qt's #AARRGGBB otherwise.
    function hexOf(c) { return c.a >= 0.999 ? rgbHex(c) : "#" + byte(c.a) + rgbHex(c).slice(1) }
    readonly property var systemColors: ["#30D158", "#FFD60A", "#FF9F0A", "#FF453A", "#BF5AF2", "#0A84FF", "#5E5CE6", "#FF2D55", "#64D2FF"]
    readonly property var savedColors: {
        try { var list = JSON.parse(appRoot.savedPickerColorsJson); if (Array.isArray(list) && list.length) return list } catch (e) {}
        return systemColors
    }
    // The value boxes count when they lose the focus, and a tap on × or + takes none.
    function takeTyped() { if (view) view.forceActiveFocus() }
    function saveCurrent() {
        takeTyped()
        var hex = hexOf(current).toUpperCase()
        var list = savedColors.filter(function(c) { return c.toUpperCase() !== hex })
        appRoot.savedPickerColorsJson = JSON.stringify([hex].concat(list).slice(0, 9))
    }
    // Grid: a grey row, then nine rows of twelve hues from dark to pale.
    readonly property var gridHues: [197, 218, 258, 283, 330, 4, 17, 32, 43, 52, 62, 92]
    function gridColor(row, column) {
        if (row === 0) { var v = 1 - column / 11; return Qt.rgba(v, v, v, 1) }
        var t = (row - 1) / 8
        return Qt.hsla(gridHues[column] / 360, t < 0.75 ? 1 : 1 - (t - 0.75) * 1.2, 0.13 + 0.8 * t, 1)
    }
    // The first cell of the grid with this colour, or -1.
    function gridCell(c) {
        var hex = rgbHex(c)
        for (var i = 0; i < 120; ++i) if (rgbHex(gridColor(Math.floor(i / 12), i % 12)) === hex) return i
        return -1
    }
    function apply() { takeTyped(); if (pickCallback) pickCallback(hexOf(current)); close() }
    Connections {
        target: prismBridge
        function onScreenColorPicked(color) {
            if (color) colorPicker.setRgb(Qt.color(color))
            if (colorPicker.eyedropping) { colorPicker.eyedropping = false; colorPicker.open() }
        }
    }
    body: Column {
        spacing: 14
        // Eyedropper · title · close.
        Item {
            width: 312; height: 34
            Item {
                width: 34; height: 34
                Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Pick a colour from the screen")
                SymbolImage { anchors.centerIn: parent; width: 20; height: 20; symbol: "eyedropper"; tint: appRoot.ink }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: colorPicker.startEyedropper() }
            }
            GlassText { anchors.centerIn: parent; text: colorPicker.title; color: appRoot.ink; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight; width: Math.min(implicitWidth, 220) }
            Item {
                anchors.right: parent.right
                width: 34; height: 34
                Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Done")
                SymbolImage { anchors.centerIn: parent; width: 16; height: 16; symbol: "xmark"; tint: appRoot.ink }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: colorPicker.apply() }
            }
        }
        // Grid / Spectrum / Sliders.
        Rectangle {
            id: pickerModes
            width: 312; height: 32; radius: 9
            color: appRoot.darkMode ? "#1FFFFFFF" : "#14000000"
            readonly property var modes: ["Grid", "Spectrum", "Sliders"]
            readonly property int index: Math.max(0, modes.indexOf(appRoot.colorPickerMode))
            Rectangle {
                x: 2 + pickerModes.index * (pickerModes.width - 4) / 3; y: 2
                width: (pickerModes.width - 4) / 3; height: pickerModes.height - 4; radius: 7
                color: appRoot.darkMode ? "#59FFFFFF" : "white"
                Behavior on x { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
            Row {
                x: 2; y: 2
                Repeater {
                    model: pickerModes.modes
                    delegate: Item {
                        required property string modelData
                        required property int index
                        width: (pickerModes.width - 4) / 3; height: pickerModes.height - 4
                        GlassText { anchors.centerIn: parent; text: appRoot.tr(modelData); color: appRoot.ink; font.pixelSize: 13; font.weight: index === pickerModes.index ? Font.DemiBold : Font.Normal }
                        TapHandler { onTapped: appRoot.colorPickerMode = modelData }
                    }
                }
            }
        }
        // The three ways to choose, in one fixed-height area.
        Item {
            width: 312; height: 240
            // Grid.
            Item {
                anchors.fill: parent
                visible: pickerModes.index === 0
                readonly property real cellWidth: width / 12
                readonly property real cellHeight: height / 10
                Item {
                    anchors.fill: parent
                    layer.enabled: true; layer.smooth: true
                    layer.effect: ContinuousClip { radius: 8 }
                    Repeater {
                        model: 120
                        delegate: Rectangle {
                            required property int index
                            x: (index % 12) * parent.parent.cellWidth; y: Math.floor(index / 12) * parent.parent.cellHeight
                            width: Math.ceil(parent.parent.cellWidth); height: Math.ceil(parent.parent.cellHeight)
                            color: colorPicker.gridColor(Math.floor(index / 12), index % 12)
                        }
                    }
                }
                // The chosen cell, outlined in white.
                Rectangle {
                    readonly property int cell: parent.visible ? colorPicker.gridCell(colorPicker.opaque) : -1
                    visible: cell >= 0
                    x: (cell % 12) * parent.cellWidth - 1; y: Math.floor(cell / 12) * parent.cellHeight - 1
                    width: parent.cellWidth + 2; height: parent.cellHeight + 2; radius: 3
                    color: "transparent"; border.width: 3; border.color: "white"
                }
                MouseArea {
                    anchors.fill: parent; preventStealing: true
                    function pick(mouse) {
                        var column = Math.max(0, Math.min(11, Math.floor(mouse.x / parent.cellWidth)))
                        var row = Math.max(0, Math.min(9, Math.floor(mouse.y / parent.cellHeight)))
                        colorPicker.setRgb(colorPicker.gridColor(row, column))
                    }
                    onPressed: function(mouse) { pick(mouse) }
                    onPositionChanged: function(mouse) { if (pressed) pick(mouse) }
                }
            }
            // Spectrum: saturation (x) / brightness (y) and the hue strip.
            Column {
                anchors.fill: parent
                visible: pickerModes.index === 1
                spacing: 16
                Item {
                    id: svField
                    width: 312; height: 200
                    // Three square layers under one rounded clip: each layer rounding
                    // itself left the hue showing through at the corners.
                    Item {
                        anchors.fill: parent
                        layer.enabled: true; layer.smooth: true
                        layer.effect: ContinuousClip { radius: 8 }
                        Rectangle { anchors.fill: parent; color: colorPicker.pureHue }
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "white" } GradientStop { position: 1; color: "transparent" } }
                        }
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "black" } }
                        }
                    }
                    Rectangle {
                        x: colorPicker.saturation * svField.width - width / 2
                        y: (1 - colorPicker.brightness) * svField.height - height / 2
                        width: 22; height: 22; radius: 11
                        color: colorPicker.opaque; border.width: 3; border.color: "white"
                    }
                    MouseArea {
                        anchors.fill: parent; preventStealing: true
                        function pick(mouse) {
                            colorPicker.saturation = Math.max(0, Math.min(1, mouse.x / width))
                            colorPicker.brightness = 1 - Math.max(0, Math.min(1, mouse.y / height))
                        }
                        onPressed: function(mouse) { pick(mouse) }
                        onPositionChanged: function(mouse) { if (pressed) pick(mouse) }
                    }
                }
                Rectangle {
                    id: hueStrip
                    width: 312; height: 24; radius: 12
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#FF0000" } GradientStop { position: 0.167; color: "#FFFF00" }
                        GradientStop { position: 0.333; color: "#00FF00" } GradientStop { position: 0.5; color: "#00FFFF" }
                        GradientStop { position: 0.667; color: "#0000FF" } GradientStop { position: 0.833; color: "#FF00FF" }
                        GradientStop { position: 1.0; color: "#FF0000" }
                    }
                    Rectangle {
                        x: colorPicker.hue * (hueStrip.width - width); anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 14
                        color: colorPicker.pureHue; border.width: 3; border.color: "white"
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6; preventStealing: true
                        Pad.atStart: colorPicker.hue <= 0
                        Pad.atEnd: colorPicker.hue >= 0.999
                        Pad.onStepped: function(steps) { colorPicker.hue = Math.max(0, Math.min(0.9999, colorPicker.hue + steps * 0.01)) }
                        function pick(mouse) { colorPicker.hue = Math.max(0, Math.min(0.9999, (mouse.x - 6) / hueStrip.width)) }
                        onPressed: function(mouse) { pick(mouse) }
                        onPositionChanged: function(mouse) { if (pressed) pick(mouse) }
                    }
                }
            }
            // Sliders: red, green, blue and the hex value.
            Column {
                anchors.fill: parent
                visible: pickerModes.index === 2
                spacing: 8
                Repeater {
                    model: [{ name: "Red", key: "r" }, { name: "Green", key: "g" }, { name: "Blue", key: "b" }]
                    delegate: Column {
                        id: channelRow
                        required property var modelData
                        spacing: 4
                        readonly property color c: colorPicker.opaque
                        function withChannel(v) { return Qt.rgba(channelRow.modelData.key === "r" ? v : c.r, channelRow.modelData.key === "g" ? v : c.g, channelRow.modelData.key === "b" ? v : c.b, 1) }
                        GlassText { text: appRoot.tr(channelRow.modelData.name).toUpperCase(); color: appRoot.muted; font.pixelSize: 11; font.weight: Font.DemiBold }
                        Row {
                            spacing: 10
                            ColorTrack {
                                width: 238
                                value: channelRow.c[channelRow.modelData.key]
                                from: channelRow.withChannel(0); to: channelRow.withChannel(1)
                                thumbColor: colorPicker.opaque
                                onMoved: function(v) { colorPicker.setRgb(channelRow.withChannel(v)) }
                            }
                            ColorValueBox {
                                id: channelBox
                                validator: IntValidator { bottom: 0; top: 255 }
                                Binding on text { when: !channelBox.activeFocus; value: String(Math.round(channelRow.c[channelRow.modelData.key] * 255)); restoreMode: Binding.RestoreNone }
                                onEditingFinished: { var v = parseInt(text); if (!isNaN(v)) colorPicker.setRgb(channelRow.withChannel(Math.max(0, Math.min(255, v)) / 255)) }
                            }
                        }
                    }
                }
                Row {
                    spacing: 10
                    topPadding: 6
                    GlassText { width: 238; height: 30; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; text: appRoot.tr("Hex colour #"); color: appRoot.muted; font.pixelSize: 13 }
                    ColorValueBox {
                        id: pickerHex
                        width: 64; font.pixelSize: 12; font.family: "Consolas"
                        validator: RegularExpressionValidator { regularExpression: /#?[0-9a-fA-F]{0,6}/ }
                        onEditingFinished: { var t = text.charAt(0) === "#" ? text : "#" + text; if (/^#[0-9a-fA-F]{6}$/.test(t)) colorPicker.setRgb(Qt.color(t)) }
                        Binding on text { when: !pickerHex.activeFocus; value: colorPicker.rgbHex(colorPicker.opaque).slice(1).toUpperCase(); restoreMode: Binding.RestoreNone }
                    }
                }
            }
        }
        // Opacity.
        Column {
            spacing: 6
            GlassText { text: appRoot.tr("Opacity").toUpperCase(); color: appRoot.muted; font.pixelSize: 11; font.weight: Font.DemiBold }
            Row {
                spacing: 10
                ColorTrack {
                    width: 238; checker: true
                    value: colorPicker.alpha
                    from: Qt.rgba(colorPicker.opaque.r, colorPicker.opaque.g, colorPicker.opaque.b, 0); to: colorPicker.opaque
                    thumbColor: colorPicker.current
                    onMoved: function(v) { colorPicker.alpha = v }
                }
                ColorValueBox {
                    id: opacityBox
                    validator: RegularExpressionValidator { regularExpression: /[0-9]{0,3}%?/ }
                    Binding on text { when: !opacityBox.activeFocus; value: Math.round(colorPicker.alpha * 100) + "%"; restoreMode: Binding.RestoreNone }
                    onEditingFinished: { var v = parseInt(text); if (!isNaN(v)) colorPicker.alpha = Math.max(0, Math.min(100, v)) / 100 }
                }
            }
        }
        Rectangle { width: 312; height: 1; color: appRoot.hairline }
        // The current colour and the saved ones; + saves the current colour.
        Row {
            spacing: 24
            Item {
                width: 76; height: 76
                Item {
                    anchors.fill: parent
                    layer.enabled: true; layer.smooth: true
                    layer.effect: ContinuousClip { radius: 12 }
                    Canvas {
                        anchors.fill: parent
                        visible: colorPicker.alpha < 0.999
                        onPaint: {
                            var ctx = getContext("2d"), cell = 8
                            for (var y = 0; y < height; y += cell)
                                for (var x = 0; x < width; x += cell) {
                                    ctx.fillStyle = ((x + y) / cell) % 2 === 0 ? "#FFFFFF" : "#C8C8C8"
                                    ctx.fillRect(x, y, cell, cell)
                                }
                        }
                    }
                    Rectangle { anchors.fill: parent; color: colorPicker.current }
                }
            }
            Grid {
                columns: 5; spacing: 12
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: colorPicker.savedColors
                    delegate: Rectangle {
                        required property string modelData
                        readonly property bool chosen: colorPicker.hexOf(colorPicker.current).toUpperCase() === modelData.toUpperCase()
                        width: 30; height: 30; radius: 15; color: modelData
                        Accessible.role: Accessible.Button; Accessible.name: modelData
                        // Chosen: a ring of the panel's colour inside, as on iOS.
                        Rectangle { anchors.fill: parent; anchors.margins: 3; radius: height / 2; visible: parent.chosen; color: "transparent"; border.width: 2; border.color: appRoot.darkMode ? "#2C2C2E" : "white" }
                        TapHandler { cursorShape: Qt.PointingHandCursor; onTapped: colorPicker.setColor(Qt.color(modelData)) }
                    }
                }
                Rectangle {
                    width: 30; height: 30; radius: 15
                    color: appRoot.darkMode ? "#4DFFFFFF" : "#26000000"
                    Accessible.role: Accessible.Button; Accessible.name: appRoot.tr("Save the current colour")
                    // Drawn, so it is exactly centred (the "+" glyph sat low).
                    Rectangle { anchors.centerIn: parent; width: 14; height: 2.5; radius: 1.25; color: "white" }
                    Rectangle { anchors.centerIn: parent; width: 2.5; height: 14; radius: 1.25; color: "white" }
                    TapHandler { cursorShape: Qt.PointingHandCursor; onTapped: colorPicker.saveCurrent() }
                }
            }
        }
    }
}
