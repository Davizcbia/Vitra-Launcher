// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

BackdropText {
    width: parent ? parent.width : 0
    leftPadding: 18; rightPadding: 18
    color: appRoot.muted; font.pixelSize: 13
    wrapMode: Text.Wrap
}
