// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

GlassMenu {
    id: cardContextMenu
    parent: appRoot.contentItem
    property var contextKeys: []
    readonly property bool multiple: contextKeys.length>1
    readonly property var instance: contextKeys.length===1 ? appRoot.instanceRecord(contextKeys[0]) : null
    GlassMenu {
        title:appRoot.tr("Layer");enabled:appRoot.freeCanvasActive
        GlassMenuItem {text:appRoot.tr("Bring to front");onTriggered:appRoot.reorderFreeLayers(cardContextMenu.contextKeys,"front")}
        GlassMenuItem {text:appRoot.tr("Move forward");onTriggered:appRoot.reorderFreeLayers(cardContextMenu.contextKeys,"up")}
        GlassMenuItem {text:appRoot.tr("Move backward");onTriggered:appRoot.reorderFreeLayers(cardContextMenu.contextKeys,"down")}
        GlassMenuItem {text:appRoot.tr("Send to back");onTriggered:appRoot.reorderFreeLayers(cardContextMenu.contextKeys,"back")}
    }
    GlassMenu {
        title:appRoot.tr("Card size")
        GlassMenuItem {text:appRoot.tr("Custom…");onTriggered:appRoot.cardSizeEditing=true}
        GlassMenuItem { text:appRoot.tr("Small");onTriggered:appRoot.setCardPresetSize(cardContextMenu.contextKeys,"Small") }
        GlassMenuItem { text:appRoot.tr("Medium");onTriggered:appRoot.setCardPresetSize(cardContextMenu.contextKeys,"Medium") }
        GlassMenuItem { text:appRoot.tr("Large");onTriggered:appRoot.setCardPresetSize(cardContextMenu.contextKeys,"Large") }
    }
    // Applies to every selected card.
    GlassMenu {
        title:appRoot.tr("Aspect ratio")
        GlassMenuItem { text:appRoot.tr("Default");checkable:true;checked:cardContextMenu.visible && appRoot.cardAspectIs(cardContextMenu.contextKeys,240/168);onTriggered:appRoot.setCardAspect(cardContextMenu.contextKeys,240/168) }
        GlassMenuItem { text:"1:1";checkable:true;checked:cardContextMenu.visible && appRoot.cardAspectIs(cardContextMenu.contextKeys,1);onTriggered:appRoot.setCardAspect(cardContextMenu.contextKeys,1) }
        GlassMenuItem { text:"16:9";checkable:true;checked:cardContextMenu.visible && appRoot.cardAspectIs(cardContextMenu.contextKeys,16/9);onTriggered:appRoot.setCardAspect(cardContextMenu.contextKeys,16/9) }
        GlassMenuItem { text:"4:3";checkable:true;checked:cardContextMenu.visible && appRoot.cardAspectIs(cardContextMenu.contextKeys,4/3);onTriggered:appRoot.setCardAspect(cardContextMenu.contextKeys,4/3) }
    }
    // Card picture for every selected card: the picture itself, how it
    // fills the card and the colour behind it.
    GlassMenu {
        id: cardBackgroundMenu
        title:appRoot.tr("Background")
        readonly property var keys: cardContextMenu.contextKeys
        GlassMenuItem {
            text: cardContextMenu.multiple ? appRoot.tr("Choose picture for selected…") : appRoot.tr("Change background…")
            onTriggered: appRoot.chooseBackgroundFor(cardBackgroundMenu.keys)
        }
        GlassMenuSeparator { }
        GlassMenu {
            title:appRoot.tr("Fill mode")
            GlassMenuItem { text:appRoot.tr("Fill");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"fit","fill");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{fit:"fill"}) }
            GlassMenuItem { text:appRoot.tr("Fit");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"fit","fit");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{fit:"fit"}) }
            GlassMenuItem { text:appRoot.tr("Stretch");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"fit","stretch");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{fit:"stretch"}) }
            GlassMenuItem { text:appRoot.tr("Original size");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"fit","original");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{fit:"original"}) }
        }
        GlassMenu {
            title:appRoot.tr("Colour behind the picture")
            GlassMenuItem { text:appRoot.tr("Automatic");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"color","");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{color:""}) }
            GlassMenuItem { text:appRoot.tr("Liquid Glass");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementMatches(cardBackgroundMenu.keys,{color:"glass",glassTint:""});onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{color:"glass",glassTint:""}) }
            GlassMenuItem { text:appRoot.tr("Liquid Glass, theme colour");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementMatches(cardBackgroundMenu.keys,{color:"glass",glassTint:"accent"});onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{color:"glass",glassTint:"accent"}) }
            GlassMenuItem { text:appRoot.tr("Liquid Glass, picture colour");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementMatches(cardBackgroundMenu.keys,{color:"glass",glassTint:"artwork"});onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{color:"glass",glassTint:"artwork"}) }
            GlassMenuItem {
                text:appRoot.tr("Custom…")
                onTriggered: {
                    var keys=cardBackgroundMenu.keys.slice(), first=appRoot.artworkPlacement(keys[0]).color
                    appRoot.pickColor(first && first!=="glass" ? first : "#1F1F1F",
                        function(value){ appRoot.setArtworkPlacementFor(keys,{color:value.toString()}) },
                        appRoot.tr("Colour behind the picture"))
                }
            }
        }
        // Cards that show the built-in loader icon (no picture).
        GlassMenu {
            title:appRoot.tr("Icon background")
            GlassMenuItem { text:appRoot.tr("Automatic");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"iconFill","");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{iconFill:""}) }
            GlassMenuItem { text:appRoot.tr("Transparent");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementIs(cardBackgroundMenu.keys,"iconFill","transparent");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{iconFill:"transparent"}) }
            GlassMenuItem { text:appRoot.tr("Liquid Glass");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementMatches(cardBackgroundMenu.keys,{iconFill:"glass",glassTint:""});onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{iconFill:"glass",glassTint:""}) }
            GlassMenuItem { text:appRoot.tr("Liquid Glass, theme colour");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementMatches(cardBackgroundMenu.keys,{iconFill:"glass",glassTint:"accent"});onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{iconFill:"glass",glassTint:"accent"}) }
            GlassMenuItem { text:appRoot.tr("Liquid Glass, icon colour");checkable:true;checked:cardContextMenu.visible && appRoot.artworkPlacementMatches(cardBackgroundMenu.keys,{iconFill:"glass",glassTint:"artwork"});onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{iconFill:"glass",glassTint:"artwork"}) }
            GlassMenuItem {
                text:appRoot.tr("Custom…")
                onTriggered: {
                    var keys=cardBackgroundMenu.keys.slice(), first=appRoot.artworkPlacement(keys[0]).iconFill
                    appRoot.pickColor(first && first.charAt(0)==="#" ? first : "#1F1F1F",
                        function(value){ appRoot.setArtworkPlacementFor(keys,{iconFill:value.toString()}) },
                        appRoot.tr("Icon background"))
                }
            }
        }
        GlassMenuSeparator { }
        GlassMenuItem { text:appRoot.tr("Reset position and size");onTriggered:appRoot.setArtworkPlacementFor(cardBackgroundMenu.keys,{fit:"fill",scale:1,x:0,y:0,color:""}) }
        GlassMenuItem { text:appRoot.tr("Remove background");onTriggered:appRoot.removeBackgrounds(cardBackgroundMenu.keys.slice()) }
    }
    // Undoes every picture and icon-background change on the selected cards.
    GlassMenuItem {
        text: appRoot.tr("Restore default icon")
        enabled: cardContextMenu.visible && cardContextMenu.contextKeys.some(function(k){ return !appRoot.isDefaultCardArt(k) })
        onTriggered: appRoot.restoreDefaultCardArt(cardContextMenu.contextKeys.slice())
    }
    GlassMenuItem { text:appRoot.tr("Show on canvas");checkable:true;checked:cardContextMenu.visible && cardContextMenu.contextKeys.every(function(k){return appRoot.freeHidden.indexOf(k)<0});onTriggered:appRoot.setCardsVisible(cardContextMenu.contextKeys,cardContextMenu.contextKeys.some(function(k){return appRoot.freeHidden.indexOf(k)>=0})) }
    GlassMenuItem {
        text: appRoot.tr("Launch"); visible: !cardContextMenu.multiple
        enabled: !!cardContextMenu.instance && cardContextMenu.instance.installed
        onTriggered: appRoot.activateCard(cardContextMenu.instance)
    }
    GlassMenuItem { text:appRoot.tr("Play offline…");visible:!cardContextMenu.multiple;enabled:!!cardContextMenu.instance && cardContextMenu.instance.installed;onTriggered:{prismBridge.promptOffline(cardContextMenu.contextKeys[0])} }
    GlassMenuItem { text: appRoot.tr("Kill"); visible: !cardContextMenu.multiple; enabled: !!cardContextMenu.instance && cardContextMenu.instance.running; onTriggered: prismBridge.killInstance(cardContextMenu.contextKeys[0]) }
    GlassMenuItem { text: appRoot.tr("Pin a World or Server…"); visible: !cardContextMenu.multiple && !appRoot.macNativeGlue; enabled: !!cardContextMenu.instance && cardContextMenu.instance.installed; onTriggered: pinSheet.get().begin(cardContextMenu.contextKeys[0]) }
    GlassMenuItem { text: appRoot.tr("Edit…"); visible: !cardContextMenu.multiple; onTriggered: appRoot.editInstance(cardContextMenu.contextKeys[0]) }
    GlassMenuSeparator { visible: !cardContextMenu.multiple }
    GlassMenuItem { text: cardContextMenu.multiple ? appRoot.tr("Duplicate selected instances") : appRoot.tr("Duplicate"); enabled: !prismBridge.installing && cardContextMenu.contextKeys.some(function(key){return String(key).indexOf("prism:")===0}); onTriggered: appRoot.duplicateCards(cardContextMenu.contextKeys) }
    GlassMenuItem { text: appRoot.tr("Folder"); visible: !cardContextMenu.multiple; onTriggered: appRoot.showInstanceFolder(cardContextMenu.contextKeys[0]) }
    GlassMenu {
        title: appRoot.tr("Export"); rowHidden: cardContextMenu.multiple
        GlassMenuItem { text: appRoot.tr("Instance list for a friend…"); enabled: String(cardContextMenu.contextKeys[0]).indexOf("prism:") === 0; onTriggered: instanceListSheet.get().begin(cardContextMenu.contextKeys[0]) }
        GlassMenuItem { text: appRoot.tr("Instance configuration…"); onTriggered: appRoot.requestExport(cardContextMenu.contextKeys,false) }
        GlassMenuItem { text: appRoot.tr("Mod list…"); onTriggered: appRoot.requestExport(cardContextMenu.contextKeys,true) }
    }
    GlassMenu {
        title: appRoot.tr("Sync to another PC"); rowHidden: cardContextMenu.multiple
        // Quick Download cards are no instances yet: a code creates one.
        GlassMenuItem { text: appRoot.tr("Share this instance…"); enabled: String(cardContextMenu.contextKeys[0]).indexOf("prism:") === 0; onTriggered: instanceSyncPopup.get().begin("share", cardContextMenu.contextKeys[0]) }
        GlassMenuItem { text: appRoot.tr("Sync from a code…"); onTriggered: instanceSyncPopup.get().begin("receive", String(cardContextMenu.contextKeys[0]).indexOf("prism:") === 0 ? cardContextMenu.contextKeys[0] : "") }
        GlassMenuItem { text: appRoot.tr("Sync from a list…"); enabled: String(cardContextMenu.contextKeys[0]).indexOf("prism:") === 0; onTriggered: { instanceListDialog.key = cardContextMenu.contextKeys[0]; instanceListDialog.open() } }
    }
    GlassMenuItem { text: appRoot.tr("Copy"); onTriggered: macWindowMetrics.copyText(appRoot.exportSelection(cardContextMenu.contextKeys)) }
    GlassMenuItem {
        text: appRoot.tr("Delete…"); visible: !cardContextMenu.multiple; destructive: true
        onTriggered: { appRoot.deletionKeys=cardContextMenu.contextKeys.slice();if(!macWindowMetrics.requestDeleteConfirmation())deleteInstanceDialog.open() }
    }
    GlassMenuItem {
        text: appRoot.tr("Create Shortcut…"); visible: !cardContextMenu.multiple
        enabled: String(cardContextMenu.contextKeys[0]).indexOf("prism:") === 0
        onTriggered: prismBridge.createShortcut(cardContextMenu.contextKeys[0])
    }
    GlassMenuSeparator { }
    GlassMenuItem {
        text: appRoot.tr("New group with selection…")
        onTriggered: { groupManagerPopup.get().pendingKeys=cardContextMenu.contextKeys.slice();groupManagerPopup.open() }
    }
    GlassMenu {
        id: moveToGroupMenu
        title: appRoot.tr("Change Group"); enabled: appRoot.instanceGroups.length>0
        Instantiator {
            model: appRoot.instanceGroups
            delegate: GlassMenuItem {
                required property var modelData
                text: modelData.name
                onTriggered: appRoot.moveCardsToGroup(cardContextMenu.contextKeys,modelData.id)
            }
            onObjectAdded: function(index,object){moveToGroupMenu.insertItem(index,object)}
            onObjectRemoved: function(index,object){moveToGroupMenu.removeItem(object)}
        }
    }
    GlassMenuItem { text: appRoot.tr("Remove from group"); onTriggered: appRoot.moveCardsToGroup(cardContextMenu.contextKeys,"") }
}
