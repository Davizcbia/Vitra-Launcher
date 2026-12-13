// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// Cold start, parts one and two (Frontend.cpp opens this before it loads
// Main.qml). A frameless, see-through window with the main window's geometry
// and nothing in it but the animation (StartupScene.qml): a block of liquid
// glass on the desktop that becomes the application icon. Its first frame is
// on screen long before the interface exists. The main window is then created
// underneath, drawing nothing; once it is ready and shows the same icon, this
// window is simply closed and Main.qml sweeps the interface out.
Window {
    id: splash
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    // As appRoot.darkMode.
    property bool darkMode: true
    function play() { scene.play(0) }
    StartupScene {
        id: scene
        anchors.fill: parent
        darkMode: splash.darkMode
        backdropSource: "image://startup/backdrop"
        source: icon
    }
}
