// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ProjectGlass

// Instance editor › Version › Change…: another version of the mod loader the instance has.
GlassSheet {
    id: loaderSheet
    property string key: ""
    property string loader: ""
    property string game: ""
    property string current: ""
    property var versions: []
    property bool loading: false
    property string error: ""
    property string chosen: ""
    readonly property bool busy: appRoot.loaderBusy === key && key.length > 0
    // An instance without a loader: which one is chosen here as well.
    property bool first: false
    function show(instance, name, minecraft, version) {
        key = instance; first = name === "Vanilla"; loader = first ? "Fabric" : name; game = minecraft; current = version; chosen = ""; versions = []
        load(); open()
    }
    function load() {
        var wanted = loader
        loading = true; error = ""
        downloadData.loadLoaderVersions("sheet", loader, game, function(problem, rows) {
            if (loaderSheet.loader !== wanted) return
            loading = false; versions = rows
            error = problem || (rows.length ? "" : appRoot.tr("%1 has no version for Minecraft %2 yet.").replace("%1", wanted).replace("%2", loaderSheet.game))
            if (rows.length && !chosen) chosen = rows[0].loaderVersion
            list.positionViewAtBeginning()
        })
    }
    Connections {
        target: prismBridge
        function onLoaderChanged(instance, name, version, good, reason) {
            if (instance !== loaderSheet.key) return
            loaderSheet.current = version
            if (good) loaderSheet.close(); else loaderSheet.error = appRoot.loaderProblem(name + " " + version, reason)
        }
    }
    width: Math.min(420, appRoot.width - 48)
    height: Math.min(appRoot.height - 60, contentItem.implicitHeight + 2 * padding)
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    contentItem: ColumnLayout {
        spacing: 14
        ColumnLayout {
            Layout.fillWidth: true; spacing: 4
            GlassText { Layout.fillWidth: true; text: loaderSheet.first ? appRoot.tr("Add a mod loader") : appRoot.tr("%1 version").replace("%1", loaderSheet.loader); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
            GlassText { Layout.fillWidth: true; text: "Minecraft " + loaderSheet.game + (loaderSheet.current ? " · " + appRoot.tr("Now %1").replace("%1", loaderSheet.current) : ""); color: appRoot.muted; font.pixelSize: 13; wrapMode: Text.Wrap }
        }
        GlassSelect {
            visible: loaderSheet.first; Layout.fillWidth: true; enabled: !loaderSheet.busy
            options: ["Fabric", "NeoForge", "Forge", "Quilt"]; selected: loaderSheet.loader
            onChosen: function(value) { loaderSheet.loader = value; loaderSheet.versions = []; loaderSheet.chosen = ""; loaderSheet.load() }
        }
        GlassProgress { visible: loaderSheet.loading || loaderSheet.busy; Layout.fillWidth: true; indeterminate: true }
        GlassText { visible: loaderSheet.error.length > 0; Layout.fillWidth: true; text: loaderSheet.error; color: appRoot.warningColor; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: 6; elide: Text.ElideRight }
        ListView {
            id: list
            visible: loaderSheet.versions.length > 0
            Layout.fillWidth: true; Layout.preferredHeight: Math.min(contentHeight, Math.max(140, Math.min(330, appRoot.height - 300)))
            clip: true; boundsBehavior: appRoot.listEdge
            layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: list }
            model: loaderSheet.versions
            ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool on: modelData.loaderVersion === loaderSheet.chosen
                width: list.width; height: 42
                Rectangle {
                    anchors.fill: parent; anchors.rightMargin: 10; radius: 12
                    color: row.on ? Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.3) : appRoot.darkMode ? "#14FFFFFF" : "#0F000000"
                    opacity: row.on || rowHover.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
                GlassText {
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.loaderVersion; color: row.on ? appRoot.accentLabel : appRoot.ink; font.pixelSize: 14; font.bold: row.on
                }
                GlassText {
                    anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.loaderVersion === loaderSheet.current ? appRoot.tr("In use") : row.index === 0 ? appRoot.tr("Newest") : row.modelData.detail
                    color: appRoot.muted; font.pixelSize: 12
                }
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: loaderSheet.chosen = row.modelData.loaderVersion }
                Accessible.role: Accessible.RadioButton; Accessible.name: row.modelData.loaderVersion; Accessible.checked: row.on
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            ConnectionButton { visible: loaderSheet.error.length > 0 && !loaderSheet.versions.length; text: appRoot.tr("Retry"); onClicked: loaderSheet.load() }
            Item { Layout.fillWidth: true }
            ConnectionButton { text: appRoot.tr("Cancel"); onClicked: loaderSheet.close() }
            ConnectionButton {
                primary: true; text: appRoot.tr("Use this version")
                enabled: !!loaderSheet.chosen && loaderSheet.chosen !== loaderSheet.current && !loaderSheet.busy && !prismBridge.installing
                onClicked: { loaderSheet.error = ""; appRoot.changeLoader(loaderSheet.key, loaderSheet.loader, loaderSheet.chosen) }
            }
        }
    }
}
