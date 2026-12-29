// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

GlassMenu {
    id: canvasAppearanceMenu
    onAboutToShow: freeVisibilityMenu.used=true
    // Later: the item that closes the menu is still at work. It can be open again by then.
    onClosed: Qt.callLater(function(){if(!canvasAppearanceMenu.visible)freeVisibilityMenu.used=false})
    GlassMenuItem {text:appRoot.cardSizeEditing?appRoot.tr("Finish editing card sizes"):appRoot.tr("Edit card sizes…");checkable:true;checked:appRoot.cardSizeEditing;onTriggered:appRoot.cardSizeEditing=!appRoot.cardSizeEditing}
    GlassMenuItem { text:appRoot.tr("Free mode");checkable:true;checked:appRoot.freeCanvasActive;enabled:!appRoot.hasInstanceGroups;onTriggered:appRoot.freeCanvasEnabled=!appRoot.freeCanvasEnabled }
    GlassMenu {
        id:freeVisibilityMenu;title:appRoot.tr("Visible cards")
        // Its items, one per instance, are there only while the menu is open.
        property bool used:false
        Instantiator {
            active:freeVisibilityMenu.used || appRoot.macNativeGlue
            model:appRoot.sortedCards
            delegate:GlassMenuItem { required property var modelData;text:modelData.label;checkable:true;checked:appRoot.freeHidden.indexOf(modelData.key)<0;onTriggered:appRoot.setCardsVisible([modelData.key],appRoot.freeHidden.indexOf(modelData.key)>=0) }
            onObjectAdded:function(i,o){freeVisibilityMenu.insertItem(i,o)}
            onObjectRemoved:function(i,o){freeVisibilityMenu.removeItem(o)}
        }
    }
    GlassMenuItem { text:appRoot.tr("Prevent overlap");enabled:appRoot.freeCanvasActive;checkable:true;checked:appRoot.freeAvoidOverlap;onTriggered:appRoot.freeAvoidOverlap=!appRoot.freeAvoidOverlap }
    // The checks of a choice look at the menu too: choosing what is chosen already changes nothing
    // but the item's own check, which is then put right when the menu opens again.
    GlassMenu {
        id:freeGapMenu;title:appRoot.tr("Minimum gap");enabled:appRoot.freeCanvasActive && appRoot.freeAvoidOverlap
        Instantiator {
            model:[8,16,24,32,48,64]
            delegate:GlassMenuItem {required property int modelData;text:modelData+appRoot.tr(" pt");checkable:true;checked:canvasAppearanceMenu.visible && appRoot.freeMinimumGap===modelData;onTriggered:appRoot.freeMinimumGap=modelData}
            onObjectAdded:function(i,o){freeGapMenu.insertItem(i,o)}
            onObjectRemoved:function(i,o){freeGapMenu.removeItem(o)}
        }
    }
    GlassMenuItem { text:appRoot.tr("Recenter canvas");onTriggered:appRoot.resetCanvas() }
    GlassMenuItem { text:appRoot.tr("Pin a World or Server…");visible:!appRoot.macNativeGlue;enabled:appRoot.selectedId.indexOf("prism:")===0;onTriggered:pinSheet.get().begin(appRoot.selectedId) }
    GlassMenuItem { text:appRoot.tr("Play Time…");onTriggered:playTimeSheet.open() }
    GlassMenuItem { text:appRoot.tr("Launcher core…");onTriggered:prismConnection.open() }
    GlassMenuSeparator { }
    parent: appRoot.contentItem
    GlassMenuItem { text: appRoot.tr("Use groups"); checkable: true; checked: appRoot.groupedLayoutEnabled; onTriggered: appRoot.groupedLayoutEnabled=!appRoot.groupedLayoutEnabled }
    GlassMenuItem { text:appRoot.tr("Quick Download…");onTriggered:canvasQuickDownload.open() }
    // Same import as dropping a pack on the window.
    GlassMenuItem { text:appRoot.tr("Import from file…");enabled:!prismBridge.importingLocalPack;onTriggered:modpackFileDialog.open() }
    GlassMenuItem { text:appRoot.tr("Import from launcher…");enabled:!prismBridge.installing;onTriggered:importSheet.get().begin() }
    GlassMenuItem { text:appRoot.tr("Sync from a code…");onTriggered:instanceSyncPopup.get().begin("receive","") }
    GlassMenuItem { text: appRoot.tr("Show Quick Download cards"); checkable: true; checked: appRoot.quickCards; onTriggered: appRoot.quickCards=!appRoot.quickCards }
    GlassMenuSeparator { }
    GlassMenu {
        id: canvasGroupingMenu; title: appRoot.tr("Group by")
        Instantiator {
            model: ["Off", "Smart", "Minecraft version", "Mod loader", "Installed status", "Custom"]
            delegate: GlassMenuItem {
                required property string modelData
                text: appRoot.tr(modelData); checkable: true; checked: canvasAppearanceMenu.visible && appRoot.groupingMethod===modelData
                onTriggered: appRoot.groupingMethod=modelData
            }
            onObjectAdded: function(index,object) { canvasGroupingMenu.insertItem(index,object) }
            onObjectRemoved: function(index,object) { canvasGroupingMenu.removeItem(object) }
        }
    }
    GlassMenu {
        id: canvasBackgroundMenu; title: appRoot.tr("Background")
        Instantiator {
            model: ["Auto", "White", "Gray", "Black", "Custom", "Slideshow", "Custom color"]
            delegate: GlassMenuItem {
                required property string modelData
                text: modelData === "Custom" ? appRoot.tr("Current custom wallpaper") : modelData === "Custom color" ? appRoot.tr("Current custom color") : appRoot.tr(modelData)
                enabled: modelData==="Custom" ? appRoot.backgroundImage.length>0 : modelData!=="Slideshow" || wallpapers.chosen
                checkable: true; checked: canvasAppearanceMenu.visible && appRoot.backgroundMode===modelData
                onTriggered: appRoot.chooseBackground(modelData)
            }
            onObjectAdded: function(index,object) { canvasBackgroundMenu.insertItem(index,object) }
            onObjectRemoved: function(index,object) { canvasBackgroundMenu.removeItem(object) }
        }
    }
    GlassMenuItem { text: appRoot.tr("Next background"); visible: appRoot.backgroundMode === "Slideshow"; onTriggered: wallpapers.next() }
}
