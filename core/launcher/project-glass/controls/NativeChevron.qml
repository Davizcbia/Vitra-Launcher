// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

Image {
    property string symbol: "chevron.down"
    property color tint: appRoot.muted
    readonly property bool disclosure: symbol === "chevron.down" || symbol === "chevron.right" || symbol === "chevron.up"
    width:16; height:16
    source:{ var revision=macWindowMetrics.symbolRevision; return macWindowMetrics.symbolIcon(disclosure ? (symbol === "chevron.right" ? "appkit.disclosure.closed" : "appkit.disclosure.open") : symbol,tint.toString()) }
    // The AppKit cell is centered in a padded canvas at its natural size.
    // Explicit raster size avoids treating Retina pixels as logical points.
    sourceSize.width:32; sourceSize.height:32
    fillMode:Image.PreserveAspectFit
}
