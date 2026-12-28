// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A controller's button as Apple's symbols draw it: a disc with the sign left open. Which sign
// goes by the place on the controller and by whose it is.
Item {
    id: glyph
    property string button: "accept"
    property string kind: pad.kind
    readonly property bool swapped: appRoot.gamepadSwapped
    readonly property string place: button === "accept" ? (swapped ? "east" : "south") : button === "back" ? (swapped ? "south" : "east") : button === "secondary" ? "west" : button === "search" ? "north" : ""
    // One text, not objects: of several shapes in one expression the compiled code took the wrong one.
    readonly property var signs: ["south", "east", "west", "north", "shoulders", "triggers", "leftstick", "rightstick"]
    readonly property string letters: kind === "switch" ? "B|A|Y|X|L R|ZL ZR|L|R" : kind === "ps" ? "||||L1 R1|L2 R2|L3|R3" : "A|B|X|Y|LB RB|LT RT|L|R"
    readonly property string letter: letters.split("|")[signs.indexOf(place || button)] || ""
    readonly property bool shapes: kind === "ps" && place !== ""
    readonly property bool stick: button === "leftstick" || button === "rightstick"
    width: Math.max(button === "leftright" || button === "menu" || button === "view" ? 26 : 20, letter.length > 2 ? sign.implicitWidth + 14 : 0); height: 20
    Rectangle { anchors.fill: parent; radius: height / 2; color: glyph.stick ? "transparent" : appRoot.ink; border.width: glyph.stick ? 2 : 0; border.color: appRoot.ink; opacity: 0.88 }
    GlassText {
        id: sign
        anchors.centerIn: parent; opticalOffset: 0
        visible: !glyph.shapes && text !== ""
        text: glyph.letter
        color: glyph.stick ? appRoot.ink : appRoot.darkMode ? "#1C1C1E" : "white"; font.pixelSize: text.length > 1 ? 11 : 12; font.bold: true
    }
    Canvas {
        anchors.fill: parent
        visible: glyph.shapes || glyph.letter === ""
        readonly property string made: [glyph.kind, glyph.place, glyph.button, appRoot.darkMode].join()
        onMadeChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d"), c = width / 2, m = height / 2, r = 4.4
            ctx.reset()
            ctx.strokeStyle = appRoot.darkMode ? "#1C1C1E" : "#FFFFFF"; ctx.fillStyle = ctx.strokeStyle
            ctx.lineWidth = 1.7; ctx.lineCap = "round"; ctx.lineJoin = "round"
            ctx.beginPath()
            if (glyph.button === "menu") {
                for (var i = -1; i <= 1; i++) { ctx.moveTo(c - 4.5, m + i * 3.6); ctx.lineTo(c + 4.5, m + i * 3.6) }
                ctx.stroke()
            } else if (glyph.button === "view") {
                ctx.rect(c - 5, m - 4.4, 6.6, 6.2); ctx.rect(c - 1.6, m - 1.6, 6.6, 6.2); ctx.stroke()
            } else if (glyph.button === "leftright") {
                ctx.moveTo(c - 4, m - 3.6); ctx.lineTo(c - 7.6, m); ctx.lineTo(c - 4, m + 3.6)
                ctx.moveTo(c + 4, m - 3.6); ctx.lineTo(c + 7.6, m); ctx.lineTo(c + 4, m + 3.6)
                ctx.stroke()
            } else if (glyph.place === "south") {
                ctx.moveTo(c - r + 0.6, m - r + 0.6); ctx.lineTo(c + r - 0.6, m + r - 0.6); ctx.moveTo(c + r - 0.6, m - r + 0.6); ctx.lineTo(c - r + 0.6, m + r - 0.6); ctx.stroke()
            } else if (glyph.place === "east") {
                ctx.arc(c, m, r, 0, Math.PI * 2); ctx.stroke()
            } else if (glyph.place === "west") {
                ctx.rect(c - r + 0.4, m - r + 0.4, 2 * r - 0.8, 2 * r - 0.8); ctx.stroke()
            } else if (glyph.place === "north") {
                ctx.moveTo(c, m - r); ctx.lineTo(c + r, m + r - 1); ctx.lineTo(c - r, m + r - 1); ctx.closePath(); ctx.stroke()
            }
        }
    }
}
