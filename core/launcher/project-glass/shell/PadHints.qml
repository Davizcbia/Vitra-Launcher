// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What the buttons do at this moment, in the window's corner beside the launch bar. Only what
// can be done here is named, in the signs of the controller that was last used.
Item {
    id: padHints
    readonly property var hints: pad.hints
    readonly property bool asked: appRoot.gamepadHints && inputMode.pad
    // Beside the launch bar where there is room, else above it.
    readonly property real beside: bottomDock.visible ? bottomDock.x + bottomDock.width : 0
    readonly property bool low: appRoot.width - 18 - width > beside + 14
    x: appRoot.width - width - 18
    y: appRoot.height - height - (low ? (bottomDock.barHeight - height) / 2 + bottomDock.anchors.bottomMargin : bottomDock.barHeight + bottomDock.anchors.bottomMargin + 12)
    width: row.width + 26; height: 36
    opacity: asked && entries.length > 0 ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 160 } }
    Behavior on y { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    // What the triggers go through on this page.
    readonly property string part: appRoot.activePage === "Settings" ? "Section" : appRoot.activePage === "Instance" ? "Tab"
        : appRoot.activePage === "Launch" ? (appRoot.hasInstanceGroups ? "" : "Zoom") : appRoot.activePage === "Album" ? "" : appRoot.downloadSelection ? "Tab" : "Category"
    readonly property bool roomy: appRoot.width - appRoot.contentLeft > 620
    readonly property var entries: {
        var h = hints, list = []
        if (h.writing) return [["back", appRoot.tr("Done")]]
        // From page to page and through its parts, where a page and no sheet is in front.
        if (!h.sheet && roomy) {
            list.push(["shoulders", appRoot.tr("Page")])
            if (part) list.push(["triggers", appRoot.tr(part)])
        } else if (h.sheet && h.part) list.push(["triggers", appRoot.tr(h.part)])
        if (h.slider) list.push(["leftright", appRoot.tr("Adjust")])
        else if (h.text) list.push(["accept", appRoot.tr("Type")])
        else if (h.accept !== undefined) list.push(["accept", h.accept ? appRoot.tr(h.accept) : appRoot.tr("Select")])
        if (h.more) list.push(["secondary", h.secondary ? appRoot.tr(h.secondary) : appRoot.tr("More")])
        if (h.menu) list.push(["menu", h.menuHint ? appRoot.tr(h.menuHint) : appRoot.tr("Menu")])
        if (h.sheet || h.inner || appRoot.canGoBack) list.push(["back", h.sheet && !h.inner ? appRoot.tr("Close") : appRoot.tr("Back")])
        return list
    }
    FrostPanel { anchors.fill: parent; radius: height / 2 }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 14
        Repeater {
            model: padHints.entries
            Row {
                required property var modelData
                spacing: 6; height: 22
                PadGlyph { button: parent.modelData[0]; anchors.verticalCenter: parent.verticalCenter }
                GlassText { text: parent.modelData[1]; color: appRoot.ink; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
