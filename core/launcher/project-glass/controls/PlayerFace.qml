// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import ProjectGlass

// The face of the account that is signed in (cut round already, SkinLibrary.cpp), over the
// default picture of an account.
Image {
    anchors.fill: parent
    source: skins.face
    visible: skins.face.length > 0 && !prismBridge.offlineMode && status === Image.Ready
    smooth: true; mipmap: true
}
