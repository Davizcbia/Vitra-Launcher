// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

GlassSheet {
    id: canvasQuickDownload
    width: Math.min(360,appRoot.width-40); height: Math.min(appRoot.height-40,contentItem.implicitHeight+padding*2)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onVisibleChanged: if (visible) downloadData.loadQuickVersions(false)
    contentItem:Column {
        spacing:14
        GlassText {text:appRoot.tr("Quick Download");font.pixelSize:20;font.bold:true;color:appRoot.ink}
        GlassSelect {accountMaterial:true;id:canvasQuickVersionSelect;width:parent.width;controlHeight:36;cornerRadius:12;options:appRoot.quickVersionOptions;selected:appRoot.sidebarQuickVersion;onChosen:function(value){appRoot.sidebarQuickVersion=value}}
        GlassSelect {accountMaterial:true;width:parent.width;controlHeight:36;cornerRadius:12;options:["Vanilla","Fabric","Forge","NeoForge","Quilt"];selected:appRoot.sidebarQuickLoader;onChosen:function(value){appRoot.sidebarQuickLoader=value}}
        GlassText {width:parent.width;text:appRoot.tr("Continue to choose a compatible loader release and install.");wrapMode:Text.WordWrap;color:appRoot.muted;font.pixelSize:11}
        GlassText {
            width:parent.width; visible:downloadData.quickVersionsBusy || !!downloadData.quickVersionsError
            text:downloadData.quickVersionsBusy ? appRoot.tr("Loading Minecraft versions…") : downloadData.quickVersionsError
            color:appRoot.muted;font.pixelSize:11;wrapMode:Text.WordWrap
        }
        ConnectionButton {visible:!!downloadData.quickVersionsError;text:appRoot.tr("Retry versions");onClicked:downloadData.loadQuickVersions(true)}
        RowLayout {
            width:parent.width;spacing:10
            Item {Layout.fillWidth:true}
            ConnectionButton {text:appRoot.tr("Cancel");onClicked:canvasQuickDownload.close()}
            ConnectionButton {primary:true;text:appRoot.tr("Continue");onClicked:{canvasQuickDownload.close();appRoot.beginDownload({category:"Versions",name:appRoot.tr("Minecraft ")+appRoot.sidebarQuickVersion,version:appRoot.sidebarQuickVersion,detail:appRoot.tr("Java Edition")})}}
        }
    }
}
