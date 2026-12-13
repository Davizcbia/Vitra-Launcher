
<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.png" />
    <img width="256" height="256" alt="VL Logo" src="docs/logo-light.png" />
  </picture>
</div>


# Vitra Launcher

一款采用液态玻璃界面的 Minecraft 启动器，基于 [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher) 开发。在 macOS 27 上设计，同时提供 Windows 版本。

[English](README.md)

<p align="center"><img src="docs/screenshots/launch.webp" alt="启动页" /></p>
<p align="center"><img src="docs/screenshots/download.webp" alt="下载页" /></p>

## 功能

- 液态玻璃界面：侧边栏、Dock 风格的启动栏，以及仿 iPadOS 设置的设置页
- 下载 Minecraft 各版本及 Fabric、Forge、NeoForge、Quilt
- 按分类浏览 Modrinth 和 CurseForge 上的模组、资源包、光影包和整合包，一键安装合适的版本和前置
- 启动前检查重复模组和缺少的前置，崩溃后说明可能的原因
- 启动前自动备份存档，模组更新可以撤销
- 从官方启动器、HMCL、PCL、MultiMC、Prism Launcher 和 CurseForge 导入实例
- 实例画布：支持分组、自定义卡片大小和背景
- 把本地 `.mrpack` 或 `.zip` 整合包拖进窗口即可创建实例
- 主题（设置 → 外观 → 主题）：内置 Vitra 主题、Prism Bright 和 Dark，以及 Prism 的猫素材（Kitteh、Rory、Rory Flat、Teawie）；可保存自己的主题，导出为 `.vitra-theme.json` 分享（详见 [主题说明](THEMES_中文.md)）
- 用一个滑块调节液态玻璃的通透程度，支持 HDR 输出，并为低配电脑提供性能模式
- Microsoft 账户登录和离线游玩
- 自动更新（Windows），有新版本时设置上会显示小红点
- 可选：启动游戏前进行内存优化（Windows）
- 英文和简体中文界面

## 截图

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/sidebar.webp" alt="侧边栏" /><br /><b>侧边栏</b><br />所有页面和实例都在一处，可随时切换侧边栏或顶部栏。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/browse-grid.webp" alt="按分类浏览" /><br /><b>按分类浏览</b><br />把一个分类展开成网格，只列出当前实例能用的内容。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/project.webp" alt="项目页" /><br /><b>项目页</b><br />画廊、介绍、更新日志和全部版本。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/resource-packs.webp" alt="资源包、光影包、整合包" /><br /><b>资源包、光影包、整合包</b><br />用它们自己的图片展示。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/instance-mods.webp" alt="实例编辑器" /><br /><b>实例编辑器</b><br />开关、更新模组，也能撤销更新。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/versions.webp" alt="Minecraft 版本" /><br /><b>Minecraft 版本</b><br />可搭配 Fabric、Forge、NeoForge 或 Quilt。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/liquid-glass.webp" alt="液态玻璃滑块" /><br /><b>液态玻璃滑块</b><br />从通透到着色，预览实时变化。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/themes.webp" alt="主题" /><br /><b>主题</b><br />使用内置主题，或保存、分享自己的主题。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/quick-switch.webp" alt="快速切换" /><br /><b>快速切换</b><br />在启动栏上直接换实例。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/card-menu.webp" alt="卡片菜单" /><br /><b>卡片菜单</b><br />大小、背景、分组、导出和同步。</td>
  </tr>
</table>

## 下载

### Windows

1. 在 [Releases](https://github.com/Davizcbia/Vitra-Launcher/releases) 下载 `VitraLauncher-Windows-MSVC-Portable-<版本号>.zip`。
2. 解压到任意文件夹。
3. 运行 `VitraLauncher.exe`。

这是便携版：实例、账户和设置都保存在这个文件夹里。1.1.0 及以后的版本会自动更新；1.0.0 需要手动换成新版本一次。

### macOS

Mac 最新版本是 [1.4.1](https://github.com/Davizcbia/Vitra-Launcher/releases/tag/1.4.1)。下载dmg文件，然后打开之后把启动器图标拖进application文件夹，第一次打开启动器需要进入系统设置-隐私与安全-仍要打开。

## 从源代码编译

### Windows

需要：Visual Studio 2022（“使用 C++ 的桌面开发”）、Qt 6.12 MSVC 2022 64 位版（安装在 `C:\Qt`）、JDK 17，以及 vcpkg：

```bat
git clone https://github.com/microsoft/vcpkg core\cmake\vcpkg
build_windows.cmd
```

`build_windows.cmd` 会编译并启动启动器；加上 `--no-run` 则只编译。打包发布用的 zip：

```powershell
powershell -ExecutionPolicy Bypass -File package_windows.ps1
```

CurseForge 需要你自己的 API Key：编译前设置环境变量 `PG_CURSEFORGE_API_KEY`，否则不包含 CurseForge。不要把 Key 提交到仓库。

### macOS

```bash
brew install cmake ninja pkg-config extra-cmake-modules qt openjdk@17 cmark libarchive qrencode tomlplusplus zlib
bash build_macos.sh
```

## 翻译

界面文字在 `translation/Vitra 界面翻译.xlsx` 中。修改后运行 `python translation/build_translations.py`（需要 `openpyxl`），再重新编译。

## 已知问题

- 尚未在 macOS 26 上测试。
- Windows 版沿用 macOS 的设计，部分材质效果与 macOS 原生版本不同。

## 许可与致谢

Vitra Launcher 是 [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher) 的修改版本（详见 [UPSTREAM.txt](UPSTREAM.txt)），与其相同，采用 [GNU 通用公共许可证 v3.0](LICENSE)。本项目不是 Prism Launcher 的官方发行版。

Vitra Launcher 与 Mojang、Microsoft、Modrinth、CurseForge 均无关联，也未获得其认可。Minecraft 是 Mojang AB 的商标。
