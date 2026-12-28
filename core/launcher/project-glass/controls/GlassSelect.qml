// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import ProjectGlass
import ProjectGlass.Native

ComboBox {
    id: glassSelectRoot
    property var options: []
    property string selected: ""
    property bool accountMaterial: false
    property bool nativeDownloadMaterial: false
    property bool sidebarMaterial: false
    // Windows: glass instead of the flat field fill, for selectors that sit
    // beside glass capsules (download toolbar).
    property bool glassMaterial: false
    property real controlHeight: appRoot.customWindowChrome ? 26 : 34
    property real cornerRadius: appRoot.customWindowChrome ? 8 : 14
    readonly property real rowHeight: inputMode.touch ? 40 : 32
    // The menu opens over cards: a tint keeps its text legible on bright artwork.
    property bool overArtwork: false
    // Without a plate, as a pull-down in iPadOS: only its words and the two arrows, at its right end; a
    // light plate comes up under the pointer. Beside glass capsules, over pictures and as wide as a form it
    // keeps one.
    property bool plate: glassMaterial || overArtwork || accountMaterial || nativeDownloadMaterial || sidebarMaterial
    readonly property bool plain: appRoot.customWindowChrome && !plate
    FontMetrics { id: selectMetrics; font.pixelSize: 13; font.bold: appRoot.boldText; font.family: glassSelectRoot.contentItem.font.family }
    // What of it is seen, for its menu to come out of.
    readonly property real wordsWidth: plain ? Math.min(width, Math.ceil(selectMetrics.advanceWidth(appRoot.tr(selected))) + 12 + 23) : width
    signal chosen(string value)
    // What is there of it: its words turn into the menu and come back out of it (GlassSelectMenu.qml).
    property real labelReveal: 1
    // `popup` makes the menu when it is read. The field reads these instead, and makes
    // the menu as it is pressed: it opens on the release.
    readonly property bool growMenu: appRoot.customWindowChrome
    property bool menuOpen: false
    function makeMenu() { return popup !== null }
    // Pressed while its menu is still on its way back: that opens again.
    property bool again: false
    Component.onDestruction: if (pressed && appRoot) appRoot.pickerPressed = false
    onPressedChanged: {
        appRoot.pickerPressed = pressed
        if (pressed) { makeMenu(); again = menuOpen && popup.leaving } else if (again) { again = false; if (hovered) popup.open() }
    }
    height: controlHeight
    implicitHeight: controlHeight
    model: options
    function syncSelectedIndex() {
        var index = options.indexOf(selected)
        if (index >= 0 && currentIndex !== index) currentIndex = index
    }
    onSelectedChanged: syncSelectedIndex()
    onOptionsChanged: syncSelectedIndex()
    Component.onCompleted: syncSelectedIndex()
    onActivated: function(index) { chosen(options[index]) }

    contentItem: GlassText {
        leftPadding: 12
        rightPadding: glassSelectRoot.plain ? 23 : 30
        // Options stay English values; only their labels are translated.
        text: appRoot.tr(glassSelectRoot.selected)
        horizontalAlignment: glassSelectRoot.plain ? Text.AlignRight : Text.AlignLeft
        color: fieldPlate.item && fieldPlate.item.barTone === true ? appRoot.barInk : appRoot.customWindowChrome ? appRoot.buttonText : appRoot.ink
        font.pixelSize: 13
        // Hands over to the menu's drop as it opens (glisse).
        opacity: glassSelectRoot.growMenu ? glassSelectRoot.labelReveal : 1
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: Loader {
        x:glassSelectRoot.width-width-6; y:(glassSelectRoot.height-height)/2
        width:24; height:24
        active: !appRoot.customWindowChrome; visible: active
        sourceComponent: GlassPane {
            radius:12
            objectName:glassSelectRoot.sidebarMaterial ? "sidebarGlassControl" : ""
            property string nativeRole:"field"
            color:macWindowMetrics.nativeSidebar && glassSelectRoot.sidebarMaterial ? "transparent" : (appRoot.darkMode ? "#20FFFFFF" : "#20000000")
            border.width:0
            edgeGlow:false
            NativeChevron { anchors.centerIn:parent; width:14; height:14; symbol:"appkit.selector" }
            MouseArea {
                anchors.fill:parent
                onPressed:function(mouse) { if(glassSelectRoot.menuOpen)glassSelectRoot.popup.close();else glassSelectRoot.popup.open();mouse.accepted=true }
            }
        }
    }
    background: Item {
        opacity: glassSelectRoot.growMenu ? glassSelectRoot.labelReveal : 1
        Loader { id: fieldPlate; anchors.fill: parent; active: !glassSelectRoot.plain; sourceComponent: platedField }
        Rectangle {
            id: wordsPlate
            visible: glassSelectRoot.plain
            anchors.right: parent.right; anchors.rightMargin: -6; width: glassSelectRoot.wordsWidth + 6; height: parent.height; radius: glassSelectRoot.cornerRadius
            color: glassSelectRoot.pressed ? (appRoot.darkMode ? "#33FFFFFF" : "#24000000") : glassSelectRoot.hovered && inputMode.mouse && !glassSelectRoot.menuOpen ? (appRoot.darkMode ? "#1FFFFFFF" : "#14000000") : appRoot.darkMode ? "#00FFFFFF" : "#00000000"
            Behavior on color { enabled: !glassSelectRoot.menuOpen; ColorAnimation { duration: 110 } }
        }
        NativeChevron { visible: appRoot.customWindowChrome; anchors.right: parent.right; anchors.rightMargin: glassSelectRoot.plain ? 2 : 7; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; symbol: "appkit.selector"; tint: appRoot.ink; opacity: glassSelectRoot.plain ? 0.6 : 1 }
    }
    Pad.shape: plain ? wordsPlate : null
    Component { id: platedField
    GlassSurface {
        objectName: glassSelectRoot.accountMaterial && macWindowMetrics.nativeGlassDock ? "accountGlassControl" : glassSelectRoot.nativeDownloadMaterial && macWindowMetrics.nativeGlassDock ? "editorGlassControl" : (glassSelectRoot.sidebarMaterial ? "sidebarGlassControl" : "")
        property bool nativeSelected: glassSelectRoot.menuOpen
        property bool glassHovered: glassSelectRoot.hovered || glassSelectRoot.menuOpen
        property string nativeRole: "field"
        // Every selector field is native glass on macOS (popup button or
        // a sidebar/account/editor material).
        // On a glass pane: plain blur (GlassSurface.plainBlur).
        liquidGlass: !appRoot.customWindowChrome || glassSelectRoot.glassMaterial || onLiquidPane
        radius: glassSelectRoot.cornerRadius
        color: glassSelectRoot.glassMaterial && appRoot.customWindowChrome ? appRoot.buttonFill(glassSelectRoot.down, glassSelectRoot.hovered) : glassSelectRoot.overArtwork && appRoot.customWindowChrome && !appRoot.darkMode ? (glassSelectRoot.hovered ? "#D9FFFFFF" : "#B3FFFFFF") : appRoot.customWindowChrome ? appRoot.selectFill(glassSelectRoot.down, glassSelectRoot.hovered) : (glassSelectRoot.accountMaterial && macWindowMetrics.nativeGlassDock) || (glassSelectRoot.nativeDownloadMaterial && macWindowMetrics.nativeGlassDock) || (macWindowMetrics.nativeSidebar && glassSelectRoot.sidebarMaterial) ? "transparent" : (appRoot.darkMode ? "#3E57768C" : "#C7EAF4FC")
        border.width: appRoot.customWindowChrome ? 0 : (glassSelectRoot.accountMaterial && macWindowMetrics.nativeGlassDock) || (glassSelectRoot.nativeDownloadMaterial && macWindowMetrics.nativeGlassDock) || (macWindowMetrics.nativeSidebar && glassSelectRoot.sidebarMaterial) ? 0 : 1
        border.color: glassSelectRoot.hovered || glassSelectRoot.menuOpen
                      ? appRoot.accent : appRoot.outline
        Behavior on border.color { ColorAnimation { duration: 150 } }
    }
    }
    delegate: ItemDelegate {
        id: selectorItem
        required property string modelData
        required property int index
        // Rows exist only while the menu does.
        readonly property var menu: glassSelectRoot.popup
        // macOS menu: the item under the pointer (or keyboard) gets an
        // accent highlight with white text; the chosen value has a checkmark.
        readonly property bool chosenItem: modelData === glassSelectRoot.selected
        // Windows (glisse Menu): one plate lights the row under the pointer
        // and slides between rows (see selectorPlate), also while a press
        // drags across them.
        readonly property bool grownMenu: appRoot.customWindowChrome
        readonly property bool lit: !macWindowMetrics.nativeGlassDock
                                    && (menu.dragIndex >= 0 ? menu.dragIndex === index
                                        : hovered || ((!grownMenu || menu.highlightMoved) && glassSelectRoot.highlightedIndex === index))
        onLitChanged: {
            if (!grownMenu) return
            if (lit) menu.litRow = index
            else if (menu.litRow === index) menu.litRow = -1
        }
        width: menu.availableWidth
        height: glassSelectRoot.rowHeight
        highlighted: glassSelectRoot.highlightedIndex === index
        leftPadding: grownMenu ? 32 : 30
        rightPadding: grownMenu ? 12 : 6
        topPadding: 0; bottomPadding: 0
        contentItem: GlassText {
            text: appRoot.tr(modelData)
            color: selectorItem.lit && !selectorItem.grownMenu ? "white" : appRoot.ink
            font.pixelSize: selectorItem.grownMenu ? 14 : 13
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        SymbolImage {
            visible: selectorItem.chosenItem
            x: selectorItem.grownMenu ? 13 : 10; anchors.verticalCenter: parent.verticalCenter
            width: 12; height: 12; symbol: visible ? "checkmark" : ""
            tint: selectorItem.lit && !selectorItem.grownMenu ? "white" : appRoot.ink
        }
        onHoveredChanged: if(menu.visible && macWindowMetrics.nativeGlassDock)macWindowMetrics.setAccountGlass(menu.contentItem,true)
        background: GlassSurface {
            objectName: macWindowMetrics.nativeGlassDock && (selectorItem.chosenItem || parent.hovered) ? "accountGlassControl" : ""
            liquidGlass: macWindowMetrics.nativeGlassDock && (selectorItem.chosenItem || parent.hovered)
            selectedGlass: macWindowMetrics.nativeGlassDock && selectorItem.chosenItem
            solidInPopup: false
            radius: 8
            color: selectorItem.lit && !selectorItem.grownMenu ? appRoot.accent : "transparent"
        }
    }
    popup: GlassSelectMenu { field: glassSelectRoot }
}
