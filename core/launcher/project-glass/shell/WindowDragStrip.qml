// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass
import ProjectGlass.Native

MouseArea {
    id:windowDragStrip;z:1000;x:0;y:-appRoot.contentItem.y;width:appRoot.width
    // Used from outside.
    property alias windowStripHover: windowStripHover
    // With the top bar shown, the whole bar row drags the window except the bar
    // itself and the account button (they lay under the old 24 px minimum: a press
    // on their top edge moved the window; user, 2026-12-11). Sidebar mode keeps
    // the thin strip, clear of the Download toolbar.
    readonly property bool barRow:topBar.visible&&topBar.enabled
    height:barRow?topBar.y+topBar.height+appRoot.contentItem.y:Math.max(24,topBar.y+appRoot.contentItem.y)
    acceptedButtons:Qt.LeftButton;preventStealing:true
    Pad.skip:true // It lies over the bar, and lets a press on that through.
    HoverHandler {id:windowStripHover}
    function over(item,mouse){
        if(!item.visible||!item.enabled||item.opacity<0.05)return false
        var p=item.mapFromItem(windowDragStrip,mouse.x,mouse.y)
        return p.x>=0&&p.y>=0&&p.x<item.width&&p.y<item.height
    }
    // Everything that shares the row: under the strip a press on it moved the window.
    function onControl(mouse){
        var page=releasePageLoader.item
        return [topBar,compactAccountButton,groupManagerButton,resizeDoneButton].some(function(c){return over(c,mouse)})||(!!page&&page.barControls.some(function(c){return over(c,mouse)}))
    }
    // Windows moves a window with the mouse only. Under a finger it is moved here; a tap is to the
    // beginning of the page, as on an iPad.
    property bool finger:false
    property bool moved:false
    property point from:Qt.point(0,0)
    property point place:Qt.point(0,0)
    onPressed:function(mouse){
        if(onControl(mouse)){mouse.accepted=false;return}
        mouse.accepted=true
        finger=inputMode.touch;moved=false
        if(!finger){appRoot.startSystemMove();return}
        from=mapToGlobal(mouse.x,mouse.y);place=Qt.point(appRoot.x,appRoot.y)
    }
    onPositionChanged:function(mouse){
        if(!pressed||!finger)return
        var at=mapToGlobal(mouse.x,mouse.y)
        if(!moved&&Math.abs(at.x-from.x)+Math.abs(at.y-from.y)<12)return
        if(appRoot.visibility===Window.Maximized) {
            // Pulled out of the whole screen, it hangs from the finger.
            if(at.y-from.y<30)return
            var share=mouse.x/width
            appRoot.showNormal()
            place=Qt.point(at.x-appRoot.width*share,at.y-20);from=at
        }
        moved=true
        appRoot.x=place.x+at.x-from.x;appRoot.y=place.y+at.y-from.y
    }
    onReleased:if(finger&&!moved)appRoot.topRequested()
    onDoubleClicked:function(mouse){
        if(onControl(mouse))return
        if(appRoot.visibility===Window.Maximized)appRoot.showNormal();else appRoot.showMaximized()
    }
}
