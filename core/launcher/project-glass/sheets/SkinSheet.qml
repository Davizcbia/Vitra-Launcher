// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import ProjectGlass
import ProjectGlass.Native

// The player's skins: the one that is looked at stands on the left and can be turned with a
// finger or the mouse; on the right are all that were collected here, and the account's capes on
// a page of their own. Nothing is changed at Mojang before "Wear".
LazySheet {
    id: skinSheet
    width: Math.min(800, appRoot.width - 48)
    height: Math.min(560, appRoot.height - 60)
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    property string key: ""
    property string problem: ""
    property string done: ""
    // The capes are looked at from behind.
    property bool capes: false
    onCapesChanged: turnTo(capes)
    signal turnTo(bool back)
    readonly property var current: { for (var i = 0; i < skins.skins.length; i++) if (skins.skins[i].key === key) return skins.skins[i]; return null }
    onAboutToShow: { problem = ""; done = ""; capes = false; skins.open(); choose(true) }
    onClosed: skins.close()
    // The one that is worn, or the first.
    function choose(anew) {
        if (current && !anew) return
        var worn = skins.skins.filter(function(s) { return s.worn })[0] || skins.skins[0]
        key = worn ? worn.key : ""
    }
    function add(files) { done = ""; problem = skins.add(files) }
    signal turned(int way)
    property string padPartHint: "Turn"
    Connections { target: pad; enabled: skinSheet.visible; function onSheetPartRequested(way) { skinSheet.turned(way) } }
    Connections {
        target: skins
        enabled: skinSheet.visible
        function onChanged() { skinSheet.choose(false) }
        function onAdded(key) { skinSheet.key = key }
        function onFinished(error) { skinSheet.problem = error; skinSheet.done = error ? "" : appRoot.tr("Done. Other players see it the next time they meet you.") }
    }
    // Closed before Mojang had answered: what went wrong is still said.
    Connections { target: skins; enabled: !skinSheet.visible; function onFinished(error) { if (error) appRoot.notify(appRoot.tr("Skins"), error) } }
    FileDialog {
        id: skinFiles
        title: appRoot.tr("Choose skins"); fileMode: FileDialog.OpenFiles
        nameFilters: [appRoot.tr("Skins (*.png)")]
        onAccepted: skinSheet.add(selectedFiles)
    }
    body: Item {
        id: view
        // ── The player ──
        Item {
            id: stage
            x: 20; y: 20; width: 250; height: parent.height - 40
            Rectangle { anchors.fill: parent; radius: 22; color: appRoot.darkMode ? "#12FFFFFF" : "#0A000000" }
            SkinView {
                id: player
                x: 0; y: 6; width: parent.width; height: Math.max(120, controls.y - y - 10)
                visible: !!skinSheet.current
                skin: { skins.skins; return skins.texture(skinSheet.key) }
                cape: { skins.capes; return skins.capeTexture(skinSheet.current ? skinSheet.current.cape : "") }
                slim: !!skinSheet.current && skinSheet.current.slim
                yaw: turn.value + turning; pitch: 6 + tilt.value
                property real turning: 0
                readonly property real rest: skinSheet.capes ? 154 : -26 // a little to the side
                GlisseSpring { id: turn; stiffness: 60; damping: 13; value: -26 }
                // The nearest way round to where it rests.
                function settle(at, place) { turn.set(place + 360 * Math.round((at - place) / 360), glassTuning.reducedMotion) }
                GlisseSpring { id: tilt; stiffness: 220; damping: 24 }
                // Another skin: it turns round once and has put it on.
                Connections {
                    target: skinSheet
                    function onKeyChanged() {
                        if (!skinSheet.opened) return // It turns as it comes, below.
                        if (glassTuning.reducedMotion) { turn.set(player.rest, true); return }
                        turn.value = turn.value % 360 - 200 + (skinSheet.capes ? 180 : 0); turn.set(player.rest, false)
                    }
                    function onTurnTo(back) { if (skinSheet.opened) player.settle(turn.value + 1, back ? 154 : -26) } // Always round the same side.
                    function onTurned(way) { turn.set(turn.target + way * 45, glassTuning.reducedMotion) } // The controller's triggers.
                    function onVisibleChanged() { if (skinSheet.visible && !glassTuning.reducedMotion) { turn.value = -200; turn.set(-26, false) } }
                }
                FrameAnimation {
                    running: player.visible && skinSheet.visible && !glassTuning.reducedMotion && appRoot.active
                    onTriggered: player.time += Math.min(0.05, frameTime)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    preventStealing: true
                    property real lastX: 0
                    property real lastY: 0
                    property real lastTime: 0
                    property real speed: 0
                    onPressed: function(mouse) { lastX = mouse.x; lastY = mouse.y; lastTime = Date.now(); speed = 0; turn.set(turn.value, true) }
                    onPositionChanged: function(mouse) {
                        var now = Date.now(), dx = (mouse.x - lastX) * 0.9
                        speed = speed * 0.6 + dx / Math.max(4, now - lastTime) * 1000 * 0.4
                        turn.set(turn.value + dx, true); tilt.set(Math.max(-30, Math.min(40, tilt.value + (mouse.y - lastY) * 0.4)), true)
                        lastX = mouse.x; lastY = mouse.y; lastTime = now
                    }
                    // Let go in a turn, it goes on and comes to rest by itself; upright again.
                    onReleased: { if (Date.now() - lastTime > 80) speed = 0; if (!glassTuning.reducedMotion && Math.abs(speed) > 30) { turn.velocity = speed; turn.set(turn.value + speed * 0.35, false) } tilt.set(0, glassTuning.reducedMotion) }
                    onDoubleClicked: player.settle(turn.value, player.rest)
                }
            }
            GlassText {
                anchors.centerIn: parent; width: parent.width - 40; visible: !skinSheet.current; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: appRoot.tr("No skins yet. Import one, or drop a PNG file here."); color: appRoot.muted; font.pixelSize: 13
            }
            Column {
                id: controls
                x: 14; width: parent.width - 28; y: parent.height - height - 14; spacing: 10; visible: !!skinSheet.current
                GlassSegments {
                    width: parent.width; options: ["Wide arms", "Slim arms"]; selected: skinSheet.current && skinSheet.current.slim ? "Slim arms" : "Wide arms"
                    onChosen: function(value) { skins.setSlim(skinSheet.key, value === "Slim arms") }
                }
            }
        }
        // ── The library ──
        Item {
            id: side
            x: stage.x + stage.width + 20; y: 20; width: parent.width - x - 20; height: parent.height - 40
            GlassText { visible: !pages.visible; height: 34; verticalAlignment: Text.AlignVCenter; text: appRoot.tr("Skins"); color: appRoot.ink; font.pixelSize: 20; font.bold: true }
            // Capes, where the account has any.
            GlassSegments {
                id: pages
                y: 1; width: 190; visible: skins.capes.length > 0
                options: ["Skins", "Capes"]; selected: skinSheet.capes ? "Capes" : "Skins"
                onChosen: function(value) { skinSheet.capes = value === "Capes" }
                onVisibleChanged: if (!visible) skinSheet.capes = false
            }
            Row {
                anchors.right: parent.right; spacing: 8; visible: !skinSheet.capes
                ConnectionButton { text: appRoot.tr("Folder"); onClicked: skins.showFolder() }
                ConnectionButton { text: appRoot.tr("Import…"); onClicked: skinFiles.open() }
            }
            GridView {
                id: grid
                layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: grid }
                visible: !skinSheet.capes
                y: 48; width: parent.width + gap; height: foot.y - y - 12
                readonly property real gap: 10
                readonly property int columns: Math.max(2, Math.floor((width) / 118))
                cellWidth: Math.floor(width / columns); cellHeight: 142
                clip: true; boundsBehavior: appRoot.listEdge
                ScrollBar.vertical: ScrollBar { }
                model: skins.skins.length
                delegate: Item {
                    id: cell
                    required property int index
                    readonly property var skin: skins.skins[index] || ({ key: "", picture: "", worn: false })
                    readonly property bool on: skin.key === skinSheet.key
                    width: grid.cellWidth; height: grid.cellHeight
                    Rectangle {
                        id: plate
                        width: parent.width - grid.gap; height: parent.height - grid.gap; radius: 16
                        color: appRoot.darkMode ? (cellArea.containsMouse && inputMode.mouse ? "#1FFFFFFF" : "#14FFFFFF") : (cellArea.containsMouse && inputMode.mouse ? "#17000000" : "#0D000000")
                        border.width: cell.on ? 2.5 : 0; border.color: appRoot.accent
                        scale: glassTuning.reducedMotion ? 1 : cellArea.pressed || inputMode.resting === cellArea ? 0.96 : 1
                        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Image { anchors.horizontalCenter: parent.horizontalCenter; y: 12; width: 42; height: 84; smooth: false; source: cell.skin.picture }
                        GlassText { x: 8; width: parent.width - 16; y: parent.height - height - 8; horizontalAlignment: Text.AlignHCenter; text: cell.skin.key; textFormat: Text.PlainText; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 12 }
                        // Worn at the moment
                        Rectangle {
                            visible: cell.skin.worn; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8; width: 18; height: 18; radius: 9; color: appRoot.accent
                            SymbolImage { anchors.centerIn: parent; width: 11; height: 11; symbol: "checkmark"; tint: appRoot.accentButtonText }
                        }
                    }
                    MouseArea {
                        id: cellArea
                        anchors.fill: plate; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        Pad.first: cell.on
                        onClicked: function(mouse) {
                            skinSheet.key = cell.skin.key
                            if (mouse.button !== Qt.RightButton) return
                            var at = inputMode.mouse ? mapToItem(appRoot.contentItem, mouse.x, mouse.y) : appRoot.besideItem(plate)
                            skinMenu.show(at.x, at.y)
                        }
                        onDoubleClicked: function(mouse) { if (mouse.button === Qt.LeftButton && skins.signedIn && !cell.skin.worn) skins.wear(cell.skin.key) }
                    }
                    Accessible.role: Accessible.RadioButton; Accessible.name: skin.key; Accessible.checked: on
                }
                GlassText {
                    anchors.centerIn: parent; width: parent.width - 60; visible: grid.count === 0; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    text: appRoot.tr("Skins are PNG pictures of 64 × 64 pixels. Drop one here."); color: appRoot.muted; font.pixelSize: 13
                }
            }
            GridView {
                id: capeGrid
                layer.enabled: contentHeight > height + 1; layer.smooth: true; layer.effect: EdgeFade { view: capeGrid }
                visible: skinSheet.capes
                y: grid.y; width: grid.width; height: grid.height
                cellWidth: grid.cellWidth; cellHeight: grid.cellHeight
                clip: true; boundsBehavior: appRoot.listEdge
                ScrollBar.vertical: ScrollBar { }
                model: skinSheet.capes ? skins.capes.length + 1 : 0
                delegate: Item {
                    id: capeCell
                    required property int index
                    // The first takes it off.
                    readonly property var cape: index > 0 && skins.capes[index - 1] || ({ id: "", name: appRoot.tr("No cape"), picture: "" })
                    readonly property bool on: !!skinSheet.current && skinSheet.current.cape === cape.id
                    width: capeGrid.cellWidth; height: capeGrid.cellHeight
                    Rectangle {
                        id: capePlate
                        width: parent.width - grid.gap; height: parent.height - grid.gap; radius: 16
                        color: appRoot.darkMode ? (capeArea.containsMouse && inputMode.mouse ? "#1FFFFFFF" : "#14FFFFFF") : (capeArea.containsMouse && inputMode.mouse ? "#17000000" : "#0D000000")
                        border.width: capeCell.on ? 2.5 : 0; border.color: appRoot.accent
                        scale: glassTuning.reducedMotion ? 1 : capeArea.pressed ? 0.96 : 1
                        Behavior on scale { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Image { anchors.horizontalCenter: parent.horizontalCenter; y: 14; width: 50; height: 80; smooth: false; source: capeCell.cape.picture; visible: !!capeCell.cape.picture }
                        SymbolImage { anchors.horizontalCenter: parent.horizontalCenter; y: 42; width: 24; height: 24; symbol: "xmark"; tint: appRoot.muted; visible: !capeCell.cape.id }
                        GlassText { x: 8; width: parent.width - 16; y: parent.height - height - 8; horizontalAlignment: Text.AlignHCenter; text: capeCell.cape.name; textFormat: Text.PlainText; elide: Text.ElideRight; color: appRoot.ink; font.pixelSize: 12 }
                        // Worn at the moment
                        Rectangle {
                            visible: skins.wornCape === capeCell.cape.id; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8; width: 18; height: 18; radius: 9; color: appRoot.accent
                            SymbolImage { anchors.centerIn: parent; width: 11; height: 11; symbol: "checkmark"; tint: appRoot.accentButtonText }
                        }
                    }
                    MouseArea {
                        id: capeArea
                        anchors.fill: capePlate; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        Pad.first: capeCell.on
                        onClicked: { skins.setCape(skinSheet.key, capeCell.cape.id); skinSheet.turnTo(true) }
                    }
                    Accessible.role: Accessible.RadioButton; Accessible.name: cape.name; Accessible.checked: on
                }
            }
            Column {
                id: foot
                width: parent.width; y: parent.height - height; spacing: 10
                GlassText {
                    width: parent.width; wrapMode: Text.Wrap; visible: text.length > 0; font.pixelSize: 12
                    color: skinSheet.problem ? appRoot.warningColor : appRoot.muted
                    text: skinSheet.problem ? skinSheet.problem : skinSheet.done ? skinSheet.done
                        : !skins.signedIn ? appRoot.tr("You can collect and look at skins here. To wear one, sign in with a Microsoft account: an offline profile has no skin of its own.") : ""
                }
                Item {
                    width: parent.width; height: 34
                    ConnectionButton { visible: skins.signedIn && !skinSheet.capes; enabled: !skins.busy; text: appRoot.tr("Default skin…"); onClicked: defaultSkinSheet.open() }
                    ConnectionButton { visible: !skins.signedIn; text: appRoot.tr("Sign in…"); onClicked: { skinSheet.close(); loginPopup.open(); prismBridge.useMicrosoft() } }
                    Row {
                        anchors.right: parent.right; spacing: 10
                        ConnectionButton { text: appRoot.tr("Close"); onClicked: skinSheet.close() }
                        ConnectionButton {
                            visible: skins.signedIn; primary: true
                            // The one that is worn can still get another cape or other arms.
                            enabled: !skins.busy && !!skinSheet.current
                            text: skins.busy ? appRoot.tr("Putting it on…") : appRoot.tr("Wear")
                            onClicked: { skinSheet.problem = ""; skinSheet.done = ""; skins.wear(skinSheet.key) }
                        }
                    }
                }
            }
        }
        DropArea {
            anchors.fill: parent
            keys: ["text/uri-list"]
            onDropped: function(drop) { drop.accept(Qt.CopyAction); skinSheet.add(drop.urls) }
            Rectangle { anchors.fill: parent; anchors.margins: 6; radius: 26; color: Qt.rgba(appRoot.accent.r, appRoot.accent.g, appRoot.accent.b, 0.12); border.width: 2; border.color: appRoot.accent; visible: parent.containsDrag }
        }
        GlassMenu {
            id: skinMenu
            parent: appRoot.contentItem
            GlassMenuItem { text: appRoot.tr("Wear"); enabled: skins.signedIn && !skins.busy; onTriggered: skins.wear(skinSheet.key) }
            GlassMenuItem { text: appRoot.tr("Rename…"); onTriggered: renameSkinSheet.get().begin(skinSheet.key) }
            GlassMenuSeparator { }
            GlassMenuItem { text: appRoot.tr("Delete…"); destructive: true; enabled: !!skinSheet.current && !skinSheet.current.worn; onTriggered: deleteSkinSheet.open() }
        }
        OnDemand {
            id: deleteSkinSheet
            sourceComponent: AlertSheet {
                title: appRoot.tr("Delete this skin?"); message: appRoot.tr("“%1” goes to the Recycle Bin.").replace("%1", skinSheet.key)
                answer: appRoot.tr("Delete"); destructive: true
                onAccepted: { skinSheet.done = ""; skinSheet.problem = skins.remove(skinSheet.key); close() }
            }
        }
        OnDemand {
            id: defaultSkinSheet
            sourceComponent: AlertSheet {
                title: appRoot.tr("Back to the default skin?"); message: appRoot.tr("Mojang’s own skin for your account is worn again. Your skins here stay.")
                answer: appRoot.tr("Use default")
                onAccepted: { skinSheet.problem = ""; skinSheet.done = ""; skins.wearDefault(); close() }
            }
        }
        OnDemand {
            id: renameSkinSheet
            sourceComponent: AlertSheet {
                id: renaming
                property string key: ""
                property string wrong: ""
                function begin(k) { key = k; wrong = ""; open() }
                title: appRoot.tr("Rename skin"); message: wrong; answer: appRoot.tr("Rename"); ready: !!view && view.text.trim().length > 0
                fields: GroupField {
                    function begin() { text = renaming.key; forceActiveFocus(); selectAll() }
                    color: appRoot.ink; maximumLength: 60; onAccepted: renaming.agree()
                }
                onAccepted: {
                    var name = view.text
                    wrong = skins.rename(key, name)
                    if (wrong) return
                    var made = skins.skins.filter(function(s) { return s.key.toLowerCase() === name.trim().toLowerCase() })[0]
                    if (made) skinSheet.key = made.key
                    close()
                }
            }
        }
    }
}
