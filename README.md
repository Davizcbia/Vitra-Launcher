
<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.png" />
    <img width="256" height="256" alt="VL Logo" src="docs/logo-light.png" />
  </picture>
</div>


# Vitra Launcher

A Minecraft launcher with a Liquid Glass interface, built on [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher). Designed on macOS 27; a Windows build is available too. Codes provided by AI like Claude and ChatGPT

[简体中文](README_中文.md)

<p align="center"><img src="docs/screenshots/launch.webp" alt="Launch page" /></p>
<p align="center"><img src="docs/screenshots/download.webp" alt="Download page" /></p>

## Features

- Liquid Glass interface: sidebar, dock-style launch bar and an iPadOS Settings-style settings page
- Download Minecraft versions, Fabric, Forge, NeoForge and Quilt
- Browse mods, resource packs, shaders and modpacks from Modrinth and CurseForge by category, and install the matching version with its dependencies in one click
- Check for duplicate mods and missing dependencies before launch, and explain the likely cause after a crash
- Back up worlds before launch and undo mod updates
- Import instances from the official launcher, HMCL, PCL, MultiMC, Prism Launcher and CurseForge
- Instance canvas with groups, custom card sizes and backgrounds
- Drop a local `.mrpack` or `.zip` modpack into the window to create an instance
- Themes in Settings › Appearance › Themes: Vitra presets, Prism Bright and Dark, and Prism's cat artwork (Kitteh, Rory, Rory Flat, Teawie). Save your own and share it as a `.vitra-theme.json` file ([theme guide, Chinese](THEMES_中文.md))
- One Liquid Glass slider from clear to tinted, HDR output, and a performance mode for slower PCs
- Microsoft sign-in and offline play
- Automatic updates (Windows), with a badge in Settings when a new version is out
- Optional memory optimization before the game starts (Windows)
- English and Simplified Chinese interface

## Screenshots

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/sidebar.webp" alt="Sidebar" /><br /><b>Sidebar</b><br />All pages and instances in one place; switch between sidebar and top bar at any time.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/browse-grid.webp" alt="Browse by category" /><br /><b>Browse by category</b><br />Open a category as a grid, filtered to what fits your instance.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/project.webp" alt="Project pages" /><br /><b>Project pages</b><br />Gallery, description, changelogs and every version.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/resource-packs.webp" alt="Resource packs, shaders, modpacks" /><br /><b>Resource packs, shaders, modpacks</b><br />Shown with their own artwork.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/instance-mods.webp" alt="Instance editor" /><br /><b>Instance editor</b><br />Turn mods on or off, update them, or undo an update.</td>
    <td width="50%" valign="top"><img src="docs/screenshots/versions.webp" alt="Minecraft versions" /><br /><b>Minecraft versions</b><br />With Fabric, Forge, NeoForge or Quilt.</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/liquid-glass.webp" alt="Liquid Glass slider" /><br /><b>Liquid Glass slider</b><br />From clear to tinted, with a live preview.</td>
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

This is a portable build: your instances, accounts and settings are stored in that folder. Version 1.1.0 and later update themselves; 1.0.0 has to be replaced by hand once.

### macOS

The latest Mac version is [1.4.1](https://github.com/Davizcbia/Vitra-Launcher/releases/tag/1.4.1). Download the .dmg file and drag the launcher to Application folder. You also need to go to System settings - Privacy and Security - open anyway to open the launcher for the first time.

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

## Translations

Interface text lives in `translation/Vitra 界面翻译.xlsx`. After editing it, run `python translation/build_translations.py` (needs `openpyxl`) and rebuild.

## Known issues

- Not tested on macOS 26.
- The Windows build follows the macOS design; some materials look different from the native macOS version.

## License and credits

Vitra Launcher is a modified version of [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher) (see [UPSTREAM.txt](UPSTREAM.txt)) and, like it, is licensed under the [GNU General Public License v3.0](LICENSE). It is not an official Prism Launcher release.

Vitra Launcher is not affiliated with or endorsed by Mojang, Microsoft, Modrinth or CurseForge. Minecraft is a trademark of Mojang AB.
