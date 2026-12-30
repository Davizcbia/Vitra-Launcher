
<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.png" />
    <img width="256" height="256" alt="VL Logo" src="docs/logo-light.png" />
  </picture>
</div>


# Vitra Launcher

A Minecraft launcher with a Liquid Glass interface, built on [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher). Designed on macOS 27; a Windows build is available too. Codes provided by AI like Claude and ChatGPT

**[Download for Windows](https://github.com/Davizcbia/Vitra-Launcher/releases/latest)** · [Website, with a version to try](https://vitra-launcher.pages.dev/en/) · [Screenshots](#screenshots) · [Problems and feedback](#problems-and-feedback) · [简体中文](README_中文.md)

<p align="center"><img src="docs/screenshots/launch.webp" alt="Launch page" /></p>
<p align="center"><img src="docs/screenshots/download.webp" alt="Download page" /></p>

## Features

**Play**

- Download Minecraft versions, Fabric, Forge, NeoForge and Quilt
- Microsoft sign-in and offline play
- Check for duplicate mods and missing dependencies before launch, and after a crash name the mod it came from and offer to switch it off
- Pin worlds and servers to the Launch page and go straight in. A friend's Essential world can be pinned too (experimental)
- Play time by week, month and year, kept on your computer only
- Start games from the launcher's taskbar menu (Windows)
- Back up worlds before launch
- Optional memory optimization before the game starts (Windows)

**Mods and content**

- Browse mods, resource packs, shaders and modpacks from Modrinth and CurseForge by category, and install the matching version with its dependencies in one click
- Select several mods, resource packs and shaders and download them together, in versions that work with each other
- Update mods, with the same check, and undo an update
- Upgrade an instance to a newer Minecraft version, as a copy with its worlds and mods
- Update, change or add the mod loader of an instance
- Drop a local `.mrpack` or `.zip` modpack into the window to create an instance
- Import instances from the official launcher, HMCL, PCL, MultiMC, Prism Launcher and CurseForge
- Send an instance to a friend as a small file, which downloads and builds the same instance
- Translate descriptions into the launcher's language (Google Translate)

**Your things**

- Skins: collect them, turn them in 3D, choose a cape and wear one with a click
- Album: the screenshots of all instances in one place, by day (optional)

**Controller and touch**

- Xbox, PlayStation and Switch controllers work in the whole launcher, and it can add a controller mod to the game
- Touch gestures as on an iPad: hold for a menu, swipe back, pull down to close, two fingers to zoom

**Look**

- Liquid Glass interface: sidebar, dock-style launch bar and an iPadOS Settings-style settings page
- One Liquid Glass slider from clear to tinted, light and dark, and HDR output (Windows)
- Instance canvas with groups, custom card sizes and backgrounds
- Your own wallpaper, or a slideshow of your pictures
- Themes in Settings › Appearance › Themes: Vitra presets, Prism Bright and Dark, and Prism's cat artwork (Kitteh, Rory, Rory Flat, Teawie). Save your own and share it as a `.vitra-theme.json` file ([theme guide, Chinese](THEMES_中文.md))

**Light on your PC, and safe with your settings**

- **Performance mode** for slower graphics, and **Ultra Performance** for the lowest memory use
- Settings and instance details are saved as you change them
- Automatic updates (Windows), with a badge in Settings when a new version is out. An update that is interrupted continues or is undone
- Ten interface languages: English, 简体中文, 繁體中文, 日本語, 한국어, Deutsch, Français, Español, Português (Brasil) and Русский. Apart from English and Chinese they are machine-made; corrections are welcome

## Screenshots

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/pinned.webp" alt="Worlds and servers" /><br /><b>Worlds and servers</b><br />Pinned to the Launch page. One double-click starts the game and goes straight in.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/play-time.webp" alt="Play time" /><br /><b>Play time</b><br />What you played, by week, month or year.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/album.webp" alt="Album" /><br /><b>Album</b><br />The screenshots of all your instances, by day.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/skins.webp" alt="Skins" /><br /><b>Skins</b><br />Your collection in 3D, with capes. Wear one with a click.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/select.webp" alt="Several downloads at once" /><br /><b>Several downloads at once</b><br />Pick mods, resource packs and shaders together. They come in versions that work with each other.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/upgrade.webp" alt="Upgrade an instance" /><br /><b>Upgrade an instance</b><br />Moves a copy to a newer Minecraft, and shows first which mods are ready for it.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/sidebar.webp" alt="Sidebar" /><br /><b>Sidebar</b><br />All pages and instances in one place. Switch between sidebar and top bar at any time.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/light.webp" alt="Light and dark" /><br /><b>Light and dark</b><br />Follows the system, or stays the way you like it.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/browse-grid.webp" alt="Browse by category" /><br /><b>Browse by category</b><br />Open a category as a grid, filtered to what fits your instance.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/resource-packs.webp" alt="Resource packs, shaders, modpacks" /><br /><b>Resource packs, shaders, modpacks</b><br />Shown with their own artwork.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/project.webp" alt="Project pages" /><br /><b>Project pages</b><br />Gallery, description, changelogs and every version.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/instance-mods.webp" alt="Instance editor" /><br /><b>Instance editor</b><br />Turn mods on or off, update them, or undo an update. Changes are saved as you make them.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/liquid-glass.webp" alt="Liquid Glass slider" /><br /><b>Liquid Glass slider</b><br />From clear to tinted, with a live preview.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/ultra.webp" alt="Ultra Performance" /><br /><b>Ultra Performance</b><br />Plain panels instead of glass, for the lowest memory use.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/slideshow.webp" alt="Background slideshow" /><br /><b>Background slideshow</b><br />Your own pictures or a whole folder, in order or shuffled.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/themes.webp" alt="Themes" /><br /><b>Themes</b><br />Use a built-in theme, or save and share your own.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/quick-switch.webp" alt="Quick switch" /><br /><b>Quick switch</b><br />Pick another instance from the launch bar.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/card-menu.webp" alt="Card menu" /><br /><b>Card menu</b><br />Size, background, groups, export and sync.</td>
  </tr>
</table>

## Download

### Windows

1. Download `VitraLauncher-Windows-MSVC-Portable-<version>.zip` from [Releases](https://github.com/Davizcbia/Vitra-Launcher/releases).
2. Unzip it to a folder of your choice.
3. Run `VitraLauncher.exe`.

Needs 64-bit Windows. Made and tested on Windows 11; Windows 10 has not been tested.

The program is not code-signed, so Windows may show "Windows protected your PC" the first time. If you downloaded it from this page, choose **More info › Run anyway**.

This is a portable build: your instances, accounts and settings are stored in that folder. It also holds your sign-in, so do not pass the folder on to others. Version 1.1.0 and later update themselves; 1.0.0 has to be replaced by hand once.

### macOS

The latest Mac version is [1.4.1](https://github.com/Davizcbia/Vitra-Launcher/releases/tag/1.4.1). Open the .dmg file and drag the launcher to the Applications folder. The first time, go to System Settings › Privacy & Security and choose **Open Anyway**. The features added since 1.5 are not in the Mac version yet.

## Slow computer or little memory?

Both switches are in **Settings › Appearance**, below the Liquid Glass slider:

- **Performance mode** keeps the glass but draws it with less detail. Try it if scrolling is not smooth.
- **Ultra Performance** replaces the glass with plain panels and keeps only the open page in memory. It takes effect after a restart.

## Problems and feedback

Please open an [issue](https://github.com/Davizcbia/Vitra-Launcher/issues), in English or Chinese. It helps a lot to attach a report: **Settings › Updates › Export diagnostic report…** saves a zip on your computer and sends nothing. Accounts, worlds and chat are left out, and names, keys, email addresses and server addresses are masked. Instance names stay in it, so have a look before you post it.

## Building from source

### Windows

Requirements: Visual Studio 2022 (C++ desktop workload), Qt 6.12 for MSVC 2022 64-bit (in `C:\Qt`), JDK 17 and vcpkg:

```bat
git clone https://github.com/microsoft/vcpkg core\cmake\vcpkg
build_windows.cmd
```

`build_windows.cmd` builds and starts the launcher; `build_windows.cmd --no-run` only builds it. To make the release zip:

```powershell
powershell -ExecutionPolicy Bypass -File package_windows.ps1
```

CurseForge needs an API key of your own: set `PG_CURSEFORGE_API_KEY` before building, or CurseForge is left out. Never commit the key.

### macOS

```bash
brew install cmake ninja pkg-config extra-cmake-modules qt openjdk@17 cmark libarchive qrencode tomlplusplus zlib
bash build_macos.sh
```

Versions after 1.4.1 have not been built on macOS yet. For a Mac build, start from tag [1.4.1](https://github.com/Davizcbia/Vitra-Launcher/tree/1.4.1).

## Translations

Interface text lives in `translation/Vitra 界面翻译.xlsx`. After editing it, run `python translation/build_translations.py` (needs `openpyxl`) and rebuild.

## Known issues

- Not tested on macOS 26 and Windows 10.
- Touch has been tested with simulated fingers only, not on a real touch screen.
- With the accent color set to **Auto**, some wallpapers give a dull color that makes the current tab hard to read. Choose another accent color in **Settings › Appearance**.
- The Windows build follows the macOS design; some materials look different from the native macOS version.

## License and credits

Vitra Launcher is a modified version of [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher) (see [UPSTREAM.txt](UPSTREAM.txt)) and, like it, is licensed under the [GNU General Public License v3.0](LICENSE). It is not an official Prism Launcher release.

Vitra Launcher is not affiliated with or endorsed by Mojang, Microsoft, Modrinth or CurseForge. Minecraft is a trademark of Mojang AB.
