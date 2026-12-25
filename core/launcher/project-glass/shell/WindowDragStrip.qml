// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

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
    onPressed:function(mouse){
        if(onControl(mouse)){mouse.accepted=false;return}
        appRoot.startSystemMove();mouse.accepted=true
    }
    onDoubleClicked:function(mouse){
        if(onControl(mouse))return
        if(appRoot.visibility===Window.Maximized)appRoot.showNormal();else appRoot.showMaximized()
    }
}
