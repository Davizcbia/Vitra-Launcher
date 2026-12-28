// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The menu of a pinned world, server or friend on the canvas.
GlassMenu {
    id: pinContextMenu
    parent: appRoot.contentItem
    property var card: null
    readonly property bool world: !!card && card.kind === "world"
    readonly property bool friend: !!card && card.kind === "friend"
    readonly property var keys: card ? [card.key] : []
    GlassMenuItem { text: pinContextMenu.world ? appRoot.tr("Play this world") : pinContextMenu.friend ? appRoot.tr("Join this friend") : appRoot.tr("Join this server"); onTriggered: appRoot.playPin(pinContextMenu.card) }
    GlassMenuItem { text: appRoot.tr("Open the instance only"); onTriggered: appRoot.startGame(pinContextMenu.card.owner) }
    GlassMenuSeparator { }
    GlassMenuItem {
        visible: !pinContextMenu.friend
        text: pinContextMenu.world ? appRoot.tr("Show in the instance's worlds") : appRoot.tr("Show in the instance's servers")
        onTriggered: appRoot.editInstance(pinContextMenu.card.owner, pinContextMenu.world ? "Worlds" : "Servers")
    }
    GlassMenuItem { text: appRoot.tr("Copy address"); visible: !pinContextMenu.world && !pinContextMenu.friend; onTriggered: macWindowMetrics.copyText(pinContextMenu.card.place) }
    GlassMenuItem { text: appRoot.tr("Rename…"); visible: pinContextMenu.friend; onTriggered: friendSheet.get().rename(pinContextMenu.card) }
    GlassMenuItem { text: appRoot.tr("Pin a World or Server…"); onTriggered: pinSheet.get().begin(pinContextMenu.card.owner) }
    GlassMenuSeparator { }
    GlassMenu {
        title: appRoot.tr("Layer"); enabled: appRoot.freeCanvasActive
        GlassMenuItem { text: appRoot.tr("Bring to front"); onTriggered: appRoot.reorderFreeLayers(pinContextMenu.keys, "front") }
        GlassMenuItem { text: appRoot.tr("Move forward"); onTriggered: appRoot.reorderFreeLayers(pinContextMenu.keys, "up") }
        GlassMenuItem { text: appRoot.tr("Move backward"); onTriggered: appRoot.reorderFreeLayers(pinContextMenu.keys, "down") }
        GlassMenuItem { text: appRoot.tr("Send to back"); onTriggered: appRoot.reorderFreeLayers(pinContextMenu.keys, "back") }
    }
    GlassMenu {
        title: appRoot.tr("Card size")
        GlassMenuItem { text: appRoot.tr("Custom…"); onTriggered: appRoot.cardSizeEditing = true }
        GlassMenuItem { text: appRoot.tr("Small"); onTriggered: appRoot.setCardPresetSize(pinContextMenu.keys, "Small") }
        GlassMenuItem { text: appRoot.tr("Medium"); onTriggered: appRoot.setCardPresetSize(pinContextMenu.keys, "Medium") }
        GlassMenuItem { text: appRoot.tr("Large"); onTriggered: appRoot.setCardPresetSize(pinContextMenu.keys, "Large") }
    }
    GlassMenuSeparator { }
    // Nothing but the card goes.
    GlassMenuItem { text: appRoot.tr("Unpin"); onTriggered: appRoot.setPinned(pinContextMenu.card.owner, pinContextMenu.card.kind, pinContextMenu.card.place, "", false) }
}
