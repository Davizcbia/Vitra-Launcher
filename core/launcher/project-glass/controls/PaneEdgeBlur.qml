// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The same scroll edge inside a glass pane (instance editor lists, the log):
// the list scrolled under the pane's header blurs progressively toward the
// pane's top edge, the radius reaching nothing at this item's bottom, where
// the sharp list (masked out above that line by the caller) continues it.
// Fills the pane's top; listItem / listRect: the Flickable's contentItem and
// this item's rectangle in it. Clipped to the pane's top corners.
Item {
    id: paneEdge
    property Item listItem: null
    property rect listRect: Qt.rect(0, 0, 0, 0)
    property real radius: 24
    clip: true
    Item {
        width: parent.width; height: parent.height + paneEdge.radius + 6
        layer.enabled: paneEdge.visible; layer.smooth: true
        layer.effect: ContinuousClip { radius: paneEdge.radius }
        VariableBlur {
            width: paneEdge.width; height: paneEdge.height
            layerItem: paneEdge.visible ? paneEdge.listItem : null
            layerRect: paneEdge.listRect
            transparentLayer: true
            solidHeight: 0
            fadeHeight: paneEdge.height
        }
        // Dims toward the edge with the blur, as the Download page's.
        Rectangle {
            width: paneEdge.width; height: paneEdge.height
            gradient: Gradient {
                GradientStop { position: 0; color: appRoot.darkMode ? Qt.rgba(0.07, 0.07, 0.08, 0.40) : Qt.rgba(0.97, 0.97, 0.98, 0.36) }
                GradientStop { position: 0.35; color: appRoot.darkMode ? Qt.rgba(0.07, 0.07, 0.08, 0.30) : Qt.rgba(0.97, 0.97, 0.98, 0.27) }
                GradientStop { position: 1; color: appRoot.darkMode ? Qt.rgba(0.07, 0.07, 0.08, 0) : Qt.rgba(0.97, 0.97, 0.98, 0) }
            }
        }
    }
}
