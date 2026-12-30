
<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.png" />
    <img width="256" height="256" alt="VL Logo" src="docs/logo-light.png" />
  </picture>
</div>


# Vitra Launcher

一款采用液态玻璃界面的 Minecraft 启动器，基于 [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher) 开发。在 macOS 27 上设计，同时提供 Windows 版本。代码由 Claude、ChatGPT 等 AI 编写。

**[下载 Windows 版](https://github.com/Davizcbia/Vitra-Launcher/releases/latest)** · [官网，可以在线试玩](https://vitra-launcher.pages.dev/) · [截图](#截图) · [问题和反馈](#问题和反馈) · [English](README.md)

<p align="center"><img src="docs/screenshots/zh/launch.webp" alt="启动页" /></p>
<p align="center"><img src="docs/screenshots/zh/download.webp" alt="下载页" /></p>

## 功能

**游戏**

- 下载 Minecraft 各版本及 Fabric、Forge、NeoForge、Quilt
- Microsoft 账户登录和离线游玩
- 启动前检查重复模组和缺少的前置，崩溃后找出是哪个模组引起的，可以一键停用
- 把世界和服务器固定到启动页，启动后直接进入；朋友用 Essential 托管的世界也能固定（实验性）
- 按周、月、年统计游玩时间，只保存在你的电脑上
- 从任务栏的启动器图标直接启动游戏（Windows）
- 启动前自动备份存档
- 可选：启动游戏前进行内存优化（Windows）

**模组和资源**

- 按分类浏览 Modrinth 和 CurseForge 上的模组、资源包、光影包和整合包，一键安装合适的版本和前置
- 同时选择多个模组、资源包和光影包一起下载，自动选择能一起使用的版本
- 更新模组时也会检查兼容性，更新后可以撤销
- 把实例升级到新的 Minecraft 版本：复制一份，保留存档和模组
- 更新、更换或添加实例的模组加载器
- 把本地 `.mrpack` 或 `.zip` 整合包拖进窗口即可创建实例
- 从官方启动器、HMCL、PCL、MultiMC、Prism Launcher 和 CurseForge 导入实例
- 把实例发给朋友：只需一个很小的文件，对方拖进来就会下载并新建同样的实例
- 把介绍翻译成启动器的语言（使用 Google 翻译）

**皮肤和截图**

- 皮肤：收集皮肤，3D 转着看，选择披风，点一下就换上
- 相册：所有实例的截图放在一起，按日期排列（可选）

**手柄和触屏**

- Xbox、PlayStation、Switch 手柄可以操作整个启动器，还能给游戏装上手柄模组
- 和 iPad 一样的触屏手势：按住出菜单、滑动返回、下拉关闭、双指缩放

**外观**

- 液态玻璃界面：侧边栏、Dock 风格的启动栏，以及仿 iPadOS 设置的设置页
- 用一个滑块调节液态玻璃的通透程度，支持浅色、深色和 HDR 输出（Windows）
- 实例画布：支持分组、自定义卡片大小和背景
- 使用自己的壁纸，或把多张图片做成幻灯片
- 主题（设置 → 外观 → 主题）：内置 Vitra 主题、Prism Bright 和 Dark，以及 Prism 的猫素材（Kitteh、Rory、Rory Flat、Teawie）；可保存自己的主题，导出为 `.vitra-theme.json` 分享（详见 [主题说明](THEMES_中文.md)）

**省资源，设置不丢**

- **性能模式**适合显卡较弱的电脑，**极致性能**的内存占用最低
- 设置和实例信息改了就自动保存
- 自动更新（Windows），有新版本时设置上会显示小红点。更新中途被打断时，会接着完成或退回旧版
- 十种界面语言：English、简体中文、繁體中文、日本語、한국어、Deutsch、Français、Español、Português (Brasil)、Русский。除英文和中文外都是机器翻译，欢迎指正

## 截图

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/pinned.webp" alt="世界和服务器" /><br /><b>世界和服务器</b><br />固定到启动页，双击就启动游戏并直接进入。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/play-time.webp" alt="游玩统计" /><br /><b>游玩统计</b><br />按周、月、年看玩了什么。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/album.webp" alt="相册" /><br /><b>相册</b><br />所有实例的截图，按日期排列。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/skins.webp" alt="皮肤" /><br /><b>皮肤</b><br />3D 查看收藏的皮肤和披风，点一下就换上。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/select.webp" alt="一次下载多个" /><br /><b>一次下载多个</b><br />模组、资源包和光影包可以一起选，自动选择能一起使用的版本。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/upgrade.webp" alt="升级实例" /><br /><b>升级实例</b><br />复制一份升级到新的 Minecraft，升级前先列出哪些模组已有新版本。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/sidebar.webp" alt="侧边栏" /><br /><b>侧边栏</b><br />所有页面和实例都在一处，可随时切换侧边栏或顶部栏。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/light.webp" alt="浅色和深色" /><br /><b>浅色和深色</b><br />可以跟随系统，也可以固定成你喜欢的样子。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/browse-grid.webp" alt="按分类浏览" /><br /><b>按分类浏览</b><br />把一个分类展开成网格，只列出当前实例能用的内容。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/resource-packs.webp" alt="资源包、光影包、整合包" /><br /><b>资源包、光影包、整合包</b><br />用它们自己的图片展示。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/project.webp" alt="项目页" /><br /><b>项目页</b><br />画廊、介绍、更新日志和全部版本。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/instance-mods.webp" alt="实例编辑器" /><br /><b>实例编辑器</b><br />开关、更新模组，也能撤销更新。改动会自动保存。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/liquid-glass.webp" alt="液态玻璃滑块" /><br /><b>液态玻璃滑块</b><br />从通透到着色，预览实时变化。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/ultra.webp" alt="极致性能" /><br /><b>极致性能</b><br />用纯色面板代替玻璃，内存占用最低。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/slideshow.webp" alt="背景幻灯片" /><br /><b>背景幻灯片</b><br />选几张图片或整个文件夹，按顺序或随机播放。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/themes.webp" alt="主题" /><br /><b>主题</b><br />使用内置主题，或保存、分享自己的主题。</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/quick-switch.webp" alt="快速切换" /><br /><b>快速切换</b><br />在启动栏上直接换实例。</td>
    <td width="50%" valign="top"><img src="docs/screenshots/zh/card-menu.webp" alt="卡片菜单" /><br /><b>卡片菜单</b><br />大小、背景、分组、导出和同步。</td>
  </tr>
</table>

## 下载

### Windows

1. 在 [Releases](https://github.com/Davizcbia/Vitra-Launcher/releases) 下载 `VitraLauncher-Windows-MSVC-Portable-<版本号>.zip`。
2. 解压到任意文件夹。
3. 运行 `VitraLauncher.exe`。

需要 64 位 Windows。在 Windows 11 上开发和测试，Windows 10 没有测试过。

程序没有代码签名，第一次运行时 Windows 可能提示“Windows 已保护你的电脑”。如果是从本页下载的，点 **更多信息 → 仍要运行**。

这是便携版：实例、账户和设置都保存在这个文件夹里，其中包含登录信息，请不要把整个文件夹发给别人。1.1.0 及以后的版本会自动更新；1.0.0 需要手动换成新版本一次。

### macOS

Mac 最新版本是 [1.4.1](https://github.com/Davizcbia/Vitra-Launcher/releases/tag/1.4.1)。打开 .dmg 文件，把启动器拖进“应用程序”文件夹。第一次打开时，需要到 系统设置 → 隐私与安全性，点 **仍要打开**。1.5 及以后新增的功能，Mac 版暂时还没有。

## 电脑较慢或内存较小？

两个开关都在 **设置 → 外观** 里，液态玻璃滑块的下面：

- **性能模式**：保留玻璃，但降低绘制精细度。滚动不流畅时可以打开。
- **极致性能**：用纯色面板代替玻璃，只保留当前打开的页面。重启启动器后生效。

## 问题和反馈

欢迎用中文或英文提 [issue](https://github.com/Davizcbia/Vitra-Launcher/issues)。附上诊断报告会很有帮助：**设置 → 更新 → 导出诊断报告…** 会在你的电脑上保存一个 zip，不会发送任何内容。报告不含账户、存档和聊天记录，用户名、密钥、邮箱和服务器地址会被遮住。实例名称会保留，发出前请自己看一眼。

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

1.4.1 之后的版本还没有在 macOS 上编译过。要编译 Mac 版，请从标签 [1.4.1](https://github.com/Davizcbia/Vitra-Launcher/tree/1.4.1) 开始。

## 翻译

界面文字在 `translation/Vitra 界面翻译.xlsx` 中。修改后运行 `python translation/build_translations.py`（需要 `openpyxl`），再重新编译。

## 已知问题

- 尚未在 macOS 26 和 Windows 10 上测试。
- 触屏操作只用模拟的手指测试过，没有在真的触摸屏上试过。
- 强调色设为 **自动** 时，有些壁纸会得到偏灰的颜色，使当前标签不容易看清。可以在 **设置 → 外观** 里换一种强调色。
- Windows 版沿用 macOS 的设计，部分材质效果与 macOS 原生版本不同。

## 许可与致谢

Vitra Launcher 是 [Prism Launcher](https://github.com/PrismLauncher/PrismLauncher) 的修改版本（详见 [UPSTREAM.txt](UPSTREAM.txt)），与其相同，采用 [GNU 通用公共许可证 v3.0](LICENSE)。本项目不是 Prism Launcher 的官方发行版。

Vitra Launcher 与 Mojang、Microsoft、Modrinth、CurseForge 均无关联，也未获得其认可。Minecraft 是 Mojang AB 的商标。
