// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// A modal popup's dim, cut to the window's continuous corners (the same
// contour as contentItem's clip). Qt's default dim is a plain rectangle
// over the whole window, which greyed the transparent pixels outside the
// rounded corners.
RoundedPanel { radius: appRoot.windowRadius; color: Qt.rgba(0, 0, 0, 0.5) }
