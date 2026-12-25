// SPDX-License-Identifier: GPL-3.0-only
import QtQuick

// Text, optically centred as the Apple HIG asks: Latin on its cap height,
// Chinese on its em box. Segoe UI's ascent leaves room for accents above the
// capitals, so text centred on its line box sits about 0.06 em low (Microsoft
// YaHei's ideographs about 0.03 em), i.e. 1 px at interface sizes. The glyphs
// move up by that amount in whole pixels (native text stays crisp); geometry,
// implicit size and layouts are unchanged. Inter and MiSans (the Apple-style font,
// InterfaceFont.h) are centred as they come: capitals and ideographs within 0.02 em.
Text {
    id: glassText
    // Icon fonts centre their own glyphs; set 0 for those.
    property real opticalOffset: font.family === "Segoe Fluent Icons" || font.family === "Inter" ? 0
                                 : fontInfo.pixelSize >= 9 ? Math.max(1, Math.round(fontInfo.pixelSize * 0.06)) : 0
    transform: Translate { y: -opticalOffset }
    // Names come from mods, servers and other computers: as rich text one could name a picture,
    // and Qt would fetch it, also from a share on the network.
    textFormat: Text.PlainText
    // Settings › Bold text (as Apple's): every text at least bold. The launcher
    // window carries the switch (boldText); a popup window asks the one it belongs to.
    readonly property var hostWindow: Window.window
    readonly property bool boldText: !!hostWindow && (hostWindow.boldText === true
        || (!!hostWindow.transientParent && hostWindow.transientParent.boldText === true))
    // Both: a use that binds font.bold (a section index's current entry) would
    // otherwise set the weight back when it changes. Off, the uses' own bindings return.
    // Not read from `font` (the bindings below change it: a binding loop). Icon glyphs
    // (Windows caption buttons) set keepWeight.
    property bool keepWeight: false
    readonly property bool forceBold: boldText && !keepWeight
    Binding on font.weight { when: glassText.forceBold; value: Font.Bold }
    Binding on font.bold { when: glassText.forceBold; value: true }
}
