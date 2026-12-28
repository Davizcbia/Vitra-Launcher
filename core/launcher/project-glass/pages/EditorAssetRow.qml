// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Layouts
import ProjectGlass

Item {
    id: assetRow
    // The file as the bridge lists it (EditorAssetList.qml).
    required property var entry;required property int index
    property string bucket: "mods"
    // Windows: the list spans the pane, so rows keep the pane's 16 pt insets.
    property real inset: 0
    readonly property bool toggles: bucket!=="worlds" && bucket!=="screenshots"
    objectName:"editorGlassControl";property string materialRole:"assetRow"
    // Full width so the trailing buttons line up with the header's.
    width:ListView.view?ListView.view.width:0;height:52
    readonly property var assetData:entry
    readonly property string assetBucket:bucket
    signal nativeToggle(bool enabled)
    signal nativeOpen()
    signal nativeRemove()
    onNativeToggle:function(enabled){editor.toggleAsset(bucket,entry,enabled)}
    onNativeOpen:editor.openAsset(bucket,entry)
    onNativeRemove:editor.removeAsset(bucket,entry)
    RowLayout {anchors.fill:parent;anchors.leftMargin:assetRow.inset;anchors.rightMargin:assetRow.inset;spacing:14;visible:!macWindowMetrics.nativeGlassDock
        // No padding: the switch starts at the title's leading edge.
        GlassSwitch {
            padding:0;visible:assetRow.toggles;checked:assetRow.entry.enabled!==false
            // Refused (the game is running, or the file is in use): back to what the file is.
            onToggled:if(!editor.toggleAsset(bucket,entry,checked))checked=Qt.binding(function(){return assetRow.entry.enabled!==false})
        }
        Image {source:entry.icon || "";Layout.preferredWidth:32;Layout.preferredHeight:32}
        GlassText {text:entry.name+"  "+(entry.version || "");color:appRoot.ink;Layout.fillWidth:true;elide:Text.ElideRight}
        Loader {
            active:bucket==="worlds" && editor.core;visible:active;Layout.preferredWidth:appRoot.editorButtonWidth
            sourceComponent:GroupButton {
                readonly property bool pinned:appRoot.isPinned(editor.instanceKey,"world",entry.fileName)
                text:pinned?appRoot.tr("Unpin"):appRoot.tr("Pin")
                onClicked:appRoot.setPinned(editor.instanceKey,"world",entry.fileName,entry.name,!pinned)
            }
        }
        GroupButton {Layout.preferredWidth:appRoot.editorButtonWidth;text:appRoot.tr("Open");onClicked:editor.openAsset(bucket,entry)}
        GroupButton {Layout.preferredWidth:appRoot.editorButtonWidth;text:appRoot.tr("Remove");onClicked:editor.removeAsset(bucket,entry)}
    }
    // List hairline from the name's leading edge, between rows.
    Rectangle {
        // ListView.view is null while the delegate is being destroyed.
        visible:!macWindowMetrics.nativeGlassDock && !!assetRow.ListView.view && index<assetRow.ListView.view.count-1
        anchors.left:parent.left;anchors.leftMargin:assetRow.inset+(assetRow.toggles?124:46)
        anchors.right:parent.right;anchors.rightMargin:assetRow.inset;anchors.bottom:parent.bottom;anchors.bottomMargin:-4
        height:1;color:appRoot.darkMode?"#24FFFFFF":"#1F000000"
    }
}
