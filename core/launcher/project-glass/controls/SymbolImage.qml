// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// SF Symbol on macOS; bundled stand-in elsewhere (Frontend.cpp). Callers
// keep their glyph fallback visible until status is Image.Ready.
Image {
    property string symbol: ""
    property color tint: appRoot.ink
    source: { var revision=macWindowMetrics.symbolRevision; return symbol ? macWindowMetrics.symbolIcon(symbol,tint.toString()) : "" }
    fillMode: Image.PreserveAspectFit
}
