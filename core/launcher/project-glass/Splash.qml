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
        // Only as large as what it draws (the desktop leaning in ends 116 pt from the middle),
        // around the same pixel as in the main window: the rest would be shaded for nothing.
        width: 512; height: 512
        x: Math.round(splash.width / 2) - 256; y: Math.round(splash.height / 2) - 256
        darkMode: splash.darkMode
        backdropSource: "image://startup/backdrop"
        source: icon
    }
}
