// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// Cold start animation, drawn by shaders/startup.frag (described there): a drop of glass
// swells on the desktop with the logo in it and becomes the application icon, the desktop
// leans in around it while the interface loads, and then a wave sweeps the interface out
// from under it. The same item is used twice with the same size, so both draw the same
// picture:
//
//   Splash.qml   parts one and two. A light, see-through window that shows
//                within the first frames, while Main.qml is still being built.
//                play(0) starts the clock.
//   Main.qml     part three, as the layer effect of the window's content (in
//                place of ContinuousClip, whose clip it also draws), so the
//                interface is its "source". It draws nothing until play(seconds)
//                joins the splash's clock; both windows then show the same
//                icon when the splash goes away, and open() sweeps the
//                interface out.
//
// Only Animators move it: they run on the render thread, so the picture keeps
// moving while the GUI thread is busy creating the interface.
ShaderEffect {
    id: scene
    // Seconds; the same values as T_ONE and T_TWO in startup.frag.
    readonly property real phaseOne: 0.72
    readonly property real phaseTwo: 0.9
    property real time: 0
    property real reveal: 0
    property real iconSize: 148
    // The interface's appearance (appRoot.darkMode): a light logo and the dark
    // icon, or a dark logo and the light icon.
    property bool darkMode: true
    property real dark: darkMode ? 1 : 0
    property color ink: darkMode ? "#F7FAFF" : "#172333"
    property vector2d size: Qt.vector2d(width, height)
    // Whole pixels, so the icon's edges are as sharp in both windows.
    property vector2d center: Qt.vector2d(Math.round(width / 2), Math.round(height / 2))
    // The desktop behind the block, for the glass to refract: a square picture
    // of backdropSize logical pixels centred on center (Frontend.cpp takes it
    // before the splash opens).
    property url backdropSource: ""
    property real backdropSize: 240
    // Main.qml: the interface and the window's clip. As a layer effect the
    // layer sets source; elsewhere give it any picture (it is not drawn while
    // interfaceOn is 0). No default here: a binding would replace the layer's.
    property var source
    property real interfaceOn: 0
    property real radius: 0
    property real rimWidth: 0
    property color rimColor: "transparent"
    // The wave's colours: a small picture of the interface's background (any
    // size; four places on it are read), and the colour used instead where
    // that background has no colour of its own.
    property var tints: icon
    property color accent: "#2F7BFF"
    // False: draws nothing at all.
    property bool showing: true
    property real shown: showing ? 1 : 0
    // Main.qml, while the splash is still above it: the see-through parts (the
    // lean) are left to the splash, or they would show twice as strong.
    property bool underSplash: false
    property real covered: underSplash ? 1 : 0
    property var icon: Image {
        parent: scene; visible: false; smooth: true
        source: scene.darkMode ? "assets/app-icon-dark-256.png" : "assets/app-icon-light-256.png"
    }
    // How far each point is from the letters' outline (tools/logo_field.py).
    property var field: Image { parent: scene; visible: false; smooth: true; source: "assets/logo/vitra-logo-field.png" }
    property var backdrop: Image {
        parent: scene; visible: false; smooth: true; cache: false
        source: scene.backdropSource
    }
    fragmentShader: "qrc:/pgshaders/startup.frag.qsb"

    signal revealed()
    function play(seconds) { clock.from = seconds; clock.to = seconds + 600; clock.start() }
    function open() { opening.start() }
    // Runs on past phaseOne: the desktop leans in until the interface is ready.
    UniformAnimator { id: clock; target: scene; uniform: "time"; from: 0; to: 600; duration: 600000 }
    UniformAnimator {
        id: opening; target: scene; uniform: "reveal"
        from: 0; to: scene.phaseTwo; duration: scene.phaseTwo * 1000
        onFinished: scene.revealed()
    }
}
