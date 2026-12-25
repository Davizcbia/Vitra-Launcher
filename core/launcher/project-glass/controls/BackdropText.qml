// SPDX-License-Identifier: GPL-3.0-only
import QtQuick
import QtQuick.Effects
import ProjectGlass

// Text standing on the wallpaper (section titles, captions, the Settings
// rail, page titles): a small soft shadow, like the instance picker's, so
// it reads over busy wallpapers. Dark: a dark shadow under light text;
// light: a light halo around dark text. Text inside glass stays plain.
// Strength: Settings › Layout › Text shadow.
GlassText {
    // Not `visible`: with every change of page all of them were taken down and made again, half of
    // the time it took to open Settings (2026-12-24).
    layer.enabled: !appRoot.ultra && text.length > 0 && appRoot.textShadow > 0.01
    // Ultra Performance: an outline, only over a picture, which costs no texture.
    style: appRoot.ultra && appRoot.pictured && appRoot.textShadow > 0.01 ? Text.Outline : Text.Normal
    styleColor: appRoot.darkMode ? Qt.rgba(0, 0, 0, 0.85 * appRoot.textShadow) : Qt.rgba(1, 1, 1, 0.85 * appRoot.textShadow)
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: appRoot.darkMode ? "black" : "white"
        shadowOpacity: Math.min(1, appRoot.textShadow * (appRoot.darkMode ? 1 : 1.1))
        shadowBlur: 0.6; blurMax: 24
        shadowVerticalOffset: appRoot.darkMode ? 1 : 0
    }
}
