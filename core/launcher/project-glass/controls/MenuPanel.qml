// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// What a menu or a question stands on. It floats directly over the page, so it samples it, unless
// its host is inside a popup: that hides the page. `mac`: a context menu, macOS's own glass
// (MacMenuGlass.qml). Otherwise the iPad's (TabletGlass.qml); with a `bloom` it comes out of what was
// pressed as a drop of that glass.
Item {
    id: menuPanel
    property bool open: false
    property Item host: null
    property bool mac: false
    // The context menu whose submenu is open: macOS has the glass of a window not in use for it.
    property bool resting: false
    property real radius: mac ? 12 : 20
    property DropMotion bloom: null
    readonly property bool moves: bloom !== null && bloom.busy
    // Over cards with pictures: darker (in light: lighter), for the text.
    property bool overArtwork: false
    // The light of what was pressed, still in it.
    property bool asks: false
    implicitWidth: 250
    // The window blurs the page for menus while any is open. Counted once, also when an
    // open menu goes away with its row.
    property bool counted: false
    function count(on) { if (on !== counted && appRoot) { counted = on; appRoot.openGlassMenus += on ? 1 : -1; if (mac) appRoot.openContextMenus += on ? 1 : -1 } }
    onOpenChanged: count(open)
    Component.onCompleted: count(open)
    Component.onDestruction: count(false)
    readonly property bool blurred: appRoot.liquidGlass && glassTuning.materialVisible && !glassTuning.reducedTransparency && !glassTuning.increaseContrast && !appRoot.insidePopup(host)
    // Without glass the drop is a plain plate.
    Loader {
        active: !menuPanel.blurred
        x: menuPanel.moves ? menuPanel.bloom.dropX : 0; y: menuPanel.moves ? menuPanel.bloom.dropY : 0
        width: menuPanel.moves ? menuPanel.bloom.dropW : menuPanel.width; height: menuPanel.moves ? menuPanel.bloom.dropH : menuPanel.height
        opacity: menuPanel.moves ? 1 - menuPanel.bloom.bare : 1
        sourceComponent: GlassPane {
            radius: menuPanel.moves ? menuPanel.bloom.dropCorner : menuPanel.radius
            color: appRoot.popupSurface
            border.width: 1
            border.color: appRoot.darkMode ? "#33FFFFFF" : "#26000000"
            edgeGlow: false
        }
    }
    Loader {
        anchors.fill: parent
        active: menuPanel.blurred && menuPanel.open && menuPanel.mac
        sourceComponent: MacMenuGlass { radius: menuPanel.radius; resting: menuPanel.resting }
    }
    Loader {
        anchors.fill: parent
        active: menuPanel.blurred && menuPanel.open && !menuPanel.mac
        sourceComponent: Item {
            Item {
                id: body
                readonly property DropMotion drop: menuPanel.bloom
                readonly property bool moves: menuPanel.moves
                readonly property real room: 14
                x: moves ? Math.min(drop.dropX, drop.knobX - drop.knobW) - room : 0
                y: moves ? Math.min(drop.dropY, drop.knobY - drop.knob) - room : 0
                width: moves ? Math.max(drop.dropX + drop.dropW, drop.knobX + drop.knobW) + room - x : menuPanel.width
                height: moves ? Math.max(drop.dropY + drop.dropH, drop.knobY + drop.knob) + room - y : menuPanel.height
                TabletGlass {
                    anchors.fill: parent
                    surface: body; viewport: contentScene
                    sharpTexture: sceneSharpTexture; blurredTexture: sceneWide.near; soft: sceneWide.texture
                    labels: true; slim: true; dimmed: menuPanel.overArtwork
                    panel: body.moves ? body.drop.shown : 1
                    radius: body.moves ? body.drop.dropCorner : menuPanel.radius
                    fusion: body.moves; fusionDistance: body.moves ? body.drop.neck : 1
                    firstShape: body.moves ? Qt.vector4d(body.drop.dropX - body.x, body.drop.dropY - body.y, body.drop.dropW, body.drop.dropH) : Qt.vector4d(0, 0, width, height)
                    secondShape: body.moves ? Qt.vector4d(body.drop.knobX - body.drop.knobW - body.x, body.drop.knobY - body.drop.knob - body.y, 2 * body.drop.knobW, 2 * body.drop.knob) : Qt.vector4d(0, 0, 0, 0)
                    bare: body.moves ? body.drop.bare : 0
                    calm: body.moves && !body.drop.open && body.drop.low ? bare : 0
                    vanish: body.moves ? body.drop.vanish : 0
                    shadowAmount: (1.2 + 1.8 * panel) * (1 - 0.8 * bare) * (1 - vanish)
                }
            }
        }
    }
}
