# Windows 液态玻璃

## 当前窗口与侧栏修正

- 窗口、卡片封面和实例缩略图使用 `ContinuousClip.qml`：三次超椭圆的连续曲线，
  shader 按物理像素导数计算边缘覆盖率，曲线外的 alpha 严格归零，不再阈值化贴图遮罩。
- 红绿灯采用提供的 macOS 27 Sketch 中 `Titlebars/Light/Window Controls/Standard/Active`
  的几何尺寸：直径 14 pt，间隔 9 pt，中心距 23 pt，三个按钮共享水平中线。
- Windows 侧栏整体继续使用取样的液态玻璃。`SidebarGlow.qml` 在其右缘额外叠加少量
  内容颜色，保留对应的纵向位置，颜色向左平滑归零；高精度中间纹理和轻微抖动减轻色带。
  “Glow reach from right edge” 控制范围（默认 48%，限制 20–65%），采样宽度、
  柔和度、饱和度和强度分别调整；参数仍随 GlassTuning JSON 保存。
- 紧凑顶部导航使用 `GlassNavigation.qml` 的单个选中胶囊，接入 Glass Lab 的
  按下放大、拖动拉伸和松手吸附回弹；松手才切页，减少动态效果时只禁用形变与回弹。
- 下载分类使用同一液态玻璃 shader 的平滑融合距离函数；按住按钮时，按钮放大并与相邻
  按钮融合，松开后复原。“Button fusion”和“Fusion distance”也可从调试器 JSON 导入。
- 下载列表在窗口范围内延伸，工具栏位于可采样列表的独立浮层。搜索控件使用单层展开
  胶囊，排序与缩放工具位于下面的独立工具条。

运行 `launcher/project-glass/tests/run_ui_tests.cmd [缩放]`（缩放默认 1，可传 `1.25`、`2`
验证不同 DPI）执行像素覆盖、右缘光晕及真实鼠标拖动测试。脚本先用 `tests/compile_shaders.cmd`
把 `shaders/` 下的源码编译到 `tests/.qsb/`，测试总是使用当前 shader，不依赖 build-win11
里可能过期的产物；`liquid glass test/run_tests.cmd` 对 Glass Lab 测试做同样的事。
后文记录了此前实现；与上述不同的窗口遮罩和侧栏光晕方式以本节为准。

## HDR 与高位深输出

Windows 开启 HDR 时，主窗口改用 16 位浮点 scRGB 交换链（`HdrOutput.h`），10 bit、12 bit
面板拿到的画面不再先被截成 8 bit。Qt Quick 自己不做颜色管理：scRGB 交换链收到的仍是
sRGB 编码值，直接显示会又暗又灰（实测灰 #808080 读回 0.502，应为约 1.29）。因此窗口的
全部内容先画进一个 RGBA16F 图层，最后一遍 `shaders/hdroutput.frag` 解码成线性光并乘以
Windows“SDR 内容亮度”（SDR 白电平 / 80 尼特），每秒随系统设置更新。

- 交换链格式在窗口原生表面创建时（早于首帧）通过窗口属性 `_qt_sg_hdr_format` 设定，
  只作用于主窗口；独立的弹出窗口保持 SDR。显示器未开 HDR 时 Qt 回退到 8 bit，图层不启用，
  渲染与以前完全相同。
- 设置 › 外观：“HDR output”（重启生效，默认开），“SDR content curve”：Gamma 2.2
  （默认，与 SDR 显示器一致，暗部更深）或 sRGB（与 Windows 自己映射 SDR 程序的方式一致）。
- 环境变量 `VITRA_HDR=0` 临时关闭；设置了 `QSG_RHI_HDR` 时让位给 Qt 自己的处理。
- 实测（HDR 开，SDR 白 480 尼特）：sRGB 曲线与 SDR 交换链经 DWM 合成后的结果逐像素一致
  （中位相对误差 0.06%），Gamma 2.2 暗部约深 37%，白色同为 6.0（480 尼特）。

## 下拉菜单（参考 glisse Menu）

Windows 上的 `GlassSelect` 弹出层照 glisse `menu.tsx` 的展开方式实现（macOS 原生路径不变）：

- 卡片盖在选择框上、靠选择框右边缘对齐；下方放不下时从选择框底部向上升（glisse `rises()`）。
- 形变由阻尼弹簧驱动（`GlisseSpring`，打开 600/46；收回见下），按 glisse 的
  FALL / INSET / TILT 三张表：选择框的玻璃先收窄，带着最多约 11° 的倾斜落下，成为
  一滴“上窄下宽”的水滴，再胀成胶囊，最后圆角收到 20 落定成卡片。
- 水滴的椭圆圆角和模糊由 `shaders/menumorph.frag` 在图层上裁出；选择框文字随玻璃
  移动、模糊并淡出（与原文字交叉淡化），选项先放大、模糊，裁在水滴里逐渐清晰。
- 与 glisse 的差别：glisse 的触发器是 40 px 方形图标，这里是宽选择框，所以“先变高”
  从选择框高度起步，向内收的距离也限制在约一个图标宽度。
- 行高 32、字号 14；一块圆角 14 的底板标出指针下的行，首次原地出现，之后在行间滑动。
- 按住：卡片放大约 5 px、略微提亮，并被指针拉动（最多 7 px，带阻尼）；在哪行松手选哪行。
- 减少动态效果时直接显示/隐藏。

- 收回（2026-12-08 按用户反馈改，参考 iOS 菜单收起）：不再倒放打开过程。卡片保持
  直立、不下坠，从卡片的矩形直接插值回选择框的矩形（圆角 20 → 选择框的胶囊），
  弹簧为临界阻尼 380/39，无回弹，约 0.3 s；选项在前半程淡出，玻璃在 t<0.3 时边缩边淡，
  选择框自身的底和文字在同一段淡回；收回时不显示随玻璃移动的选择框文字（避免两层“100%”）。

## 搜索条（参考 macOS Tahoe Spotlight）

下载页搜索条（`SpotlightSearchField`）：指针移到搜索条上（且没有输入文字）时，右端缩回，
从里面“挤出”一滴玻璃，拉成一串后分成 5 个圆形按钮（版本 / 模组 / 光影 / 资源包 / 整合包），
点击切换下载分类；移开（延迟 220 ms）或开始输入时收回。

研究依据：YouTube 上两段 macOS 26 Spotlight 实机录屏（7zrFF4mjcLw、4qqnYJuOrOs），
在浏览器里按 1/30 s 逐帧看：
- 展开约 0.3–0.4 s：搜索条右端先回缩（约 0.13 s 到位）；末端拉出一段带细颈的半透明鼓包，
  细颈断开成一团带波浪边的液滴（约 0.13–0.15 s）；液滴向右拉长成 4 个相连的“珠子”，颈越来越细，
  最后断成独立的圆（约 0.3 s）；图标先模糊后清晰；圆的直径等于搜索条高度，间距约 0.2 倍直径，
  展开后总宽度和原来的搜索条一样。
- 收回约 0.15–0.2 s，无回弹：圆向左挤回条末端，变成一条带波浪边的模糊尾巴，被延长的搜索条吞掉。
- 触发：指针靠近搜索框时出现（视频字幕 “move the pointer up toward the Spotlight search field”），
  开始打字时收回。

实现：
- 一整块和搜索条同材质的玻璃（`GlassPane`，大小 = 整个搜索条）。液态玻璃开启时，形状直接交给
  `liquidglass.frag` 的胶囊链模式（`capsuleConfig.z = -2`，最多 6 个形状：条 + 5 个圆，
  经 `GlassSurface.chain*` 传入）：折射、亮边、高光都沿融合后的形状计算，动画中不会丢高光。
  条和第一个圆之间的融合半径（`chainFirstJoin`）先消失（液滴先脱离），圆和圆之间的
  （`chainJoin`）后消失（后分开）。液态玻璃关闭时退回图层裁剪：`shaders/liquidunion.frag`
  把同一块玻璃裁成平滑并集，条外透明度 0.45→1，切口补一条亮边。
- 整个形状限制在搜索条高度以内：几个圆收在一起时，平滑并集会层层叠加往外胀，
  曾在收回末尾把条顶出一个鼓包、最后突然消失（“卡一下”）。
- 设置 › 外观 “Spotlight-style download search”（聚焦式下载搜索条，默认开，仅 Windows）。
  开且侧边栏收起时：分类行去掉（由搜索条的圆按钮代替），工具栏并成一行——提供方、搜索条、
  圆形 Refresh（加载时图标旋转）、加载器（仅模组）、排序。侧边栏展开
  时用原来的搜索条（分类在侧边栏里），但开关开着时 Refresh 仍是圆形按钮；开关关闭时：
  搜索条、分类行、Refresh 全部恢复原样。
- 圆形按钮（分类、刷新）的悬停提示是液态玻璃小胶囊（`GlassHint`）：悬停约 0.45 s 后在按钮下方
  淡入并轻微放大，移开即消失。
- 两个弹簧（`GlisseSpring`）：条末端 900/60（临界阻尼）；圆 95/14（ζ≈0.72，略回弹），晚 16 ms 出发。
  圆从行内约 1/3 处的一团出发同时散开，越远的越快，形成拉长的链；收回两者都用 900/60。
- 图标随进度从 0.7 倍放大、由模糊（`MenuMorphEffect` 的模糊）变清晰；当前分类的圆带强调色。
- 只在 Windows 自绘窗口上启用；减少动态效果时直接切换。录屏核对过：240 Hz 下逐帧与视频顺序一致。

macOS 上由 AppKit `NSGlassEffectView` 绘制的元素，在 Windows 上改用
`liquid glass test` 调试器里的同一套渲染器：`LiquidGlass.qml` + `shaders/liquidglass.frag`。
调试器直接读取这两个文件，因此在调试器里改 shader 或调参，看到的就是启动器的效果。
macOS 路径不变；其他平台仍使用原有的 QML 回退外观。

## 覆盖范围

`GlassSurface` 是与 `Rectangle` 兼容的表面组件（`color` / `border` / `radius` / `gradient`）。
Windows 上会隐藏原填充，改为绘制 LiquidGlass；文字和交互仍在原控件上。

| macOS 原生玻璃 | Windows |
| --- | --- |
| 顶部导航栏、选中胶囊 | `topBar`，选中页签 |
| 侧边栏及选中行、选择器、头像 | 侧栏背景，`SidebarControl`（规则与 AppKit 相同：选中行或 panel/account/avatar/field） |
| 播放条、Launch 按钮、实例选择 | `bottomDock`、Launch（强调色）、`instancePicker` 及选中行 |
| 搜索按钮/面板、账号按钮、Groups、Done resizing | 对应 `GlassPane` |
| 账号菜单与账号弹窗、选择器弹出菜单 | `accountGlassControl` 控件，弹窗背景 |
| 下载/版本行、Download 按钮、分类、编辑器面板 | `editorGlassControl` 控件，`EditorGlassPane` |
| Quick Download 卡片 | 未安装卡片（已安装卡片被封面完全覆盖，不加玻璃） |

不使用玻璃的部分与 AppKit 保持一致：`content` / `scrollEdge*` 角色（macOS 上是 NSVisualEffectView），
原生开关（Offline），以及位于另一个窗口中的 `Popup.Window`。Windows 上账号相关的对话框
改为窗口内弹出层，以便取样。右键菜单仍使用 Qt 默认样式。

## 开关与滑块

`GlassSwitch` / `GlassSlider` 照搬调试器的玻璃开关和滑块，替换启动器内全部 `Switch` / `Slider`
（含账号菜单的 Offline 开关；macOS 原生路径仍由 AppKit 的 NSSwitch 绘制）。

- 开关：64×28 灰/绿胶囊轨道，白色胶囊滑块 40×24；按下放大到 56×39 并过渡为凸透镜玻璃，
  松开后 OutBack 回弹。点击、拖动、Space/Enter 由 Qt `Switch` 处理。
- 滑块：6 pt 轨道，强调色填充，白色横向胶囊 40×30，按下 50×36 并变为玻璃；`thumbScale`
  用于搜索栏的缩放滑块。手柄占位尺寸固定，取值映射与 Qt `Slider` 一致。
- 按下时的玻璃只取样"壁纸 + 该控件轨道"的小合成纹理，手柄自身不进入纹理；松开后停止取样。
- 减少动态效果时不放大、不回弹；关闭液态玻璃或材质时，手柄保持白色胶囊。

## 窗口外观

Windows 11 的 DWM 只提供 8 px / 4 px / 直角三种窗口圆角，无法设置其他数值。为与 macOS 27
一致（圆角 24 pt、左上角红绿灯），主窗口在 Windows 上以 `FramelessWindowHint` 创建（Qt
因此用逐像素 alpha 合成），`Frontend.cpp` 的 `WindowsChrome` 随后：

- 恢复 `WS_THICKFRAME | WS_CAPTION` 等样式，`WM_NCCALCSIZE` 让整个窗口都是客户区：原生阴影、
  拖边调整大小（`WM_NCHITTEST`，6 px）、贴靠和最大化保留；最大化时内缩边框，不超出屏幕。
- 关闭 DWM 圆角和 1 px 边框线（否则会沿方形边界描边），把框架扩展到整个客户区。
- QML：`contentItem` 以 24 pt 圆角遮罩（最大化/全屏时为 0），左上角绘制关闭/最小化/缩放按钮，
  窗口失活时变灰、悬停显示 × − +。顶部拖动条仍负责移动和双击最大化。

代价：最大化按钮悬停弹出的贴靠布局菜单不再出现（拖到屏幕边缘贴靠仍可用）。macOS 不受影响。

## 侧栏

- 侧栏（含底部账号区）的玻璃比播放条、顶部导航更模糊：雾化 = 调好的雾化 + `sidebarFrost`
  （默认 0.3）。只要侧栏可见，就会启用内容场景的模糊纹理。
- Apple Music 式光晕：取侧栏右边 240 pt 宽的内容，以 16×(高/16) 的极低分辨率采样，
  再做三倍半径模糊、提高饱和度并水平镜像，使最近的内容贴着侧栏边缘；从右向左淡出到 35%。
  强度由 `sidebarGlow` 控制（默认 0.7）。只保留大块颜色，看不出形状和文字。
- 两个参数在 Settings → Liquid Glass 中可调，并随参数 JSON 一起复制/粘贴；调试器会忽略这两个键。

## 设置页

QML 设置页改为 iPadOS / macOS 设置的分组样式：顶部标题卡片（图标、标题、说明），
下方为圆角分组，每行包括彩色图标方块、标题、右侧数值/控件/箭头，分隔线从标题处开始。
组件为 `SettingsSection`、`SettingsRow`、`SettingsBlock`、`SettingsCaption`。
内容列最宽 760 pt，居中。macOS 原生设置页不受影响。

## 图标与卡片

- `macWindowMetrics.symbolIcon(name, color)` 在 macOS 由 SF Symbols 提供；其他平台由
  `Frontend.cpp` 读取 `assets/symbols/<name>.svg` 并着色，返回同样的 PNG data URL。
  这些 SVG 是本项目自绘的同风格图标，不含 Apple 素材。`appkit.disclosure.*` 和
  `appkit.selector` 映射到 chevron 图标。QML 中用 `SymbolImage`，图片未就绪时显示原字符。
- 默认封面（加载器图标）的实例卡片：玻璃底叠加从封面提取的平均色（45%），图标为卡片
  短边的 55%，水平居中、距顶部 10 pt，与 AppKit 卡片一致。自定义封面仍铺满裁切。
- 卡片底部阴影从标题上方 4 pt 开始，最深 70%（原为上方 12 pt、最深 85%）。
- 下载和版本列表在 QML 路径下于列表顶部裁切，不再盖住搜索/分类栏；底部仍延伸到窗口
  底边，在播放条下方滚动。

## 取样结构

- **壁纸**（`backgroundLayer`）：画布卡片和页面内面板取样。
- **内容场景**（`contentScene` = 背景 + 画布 + 页面）：导航、侧栏、播放条、搜索和弹出层取样。

浮层不在 `contentScene` 内，所以不会采到自己。页面 z=12，浮层 z≥40，层级未改变。
每组纹理有清晰和半分辨率模糊两份；只有雾化大于 0 时才生成模糊纹理（当前调好的参数雾化为 0）。

每块玻璃在取样纹理里的位置（`LiquidGlass.sceneRect`）由 C++ 的 `SceneRect`（`SceneRect.h`）算。
它监听 surface 和 viewport 全部祖先的几何、缩放、旋转和父项变化，每帧在 polish 阶段统一算一次，
算出的值在同一帧同步给 shader，所以玻璃不会落后于下面的内容。原先的 QML 绑定会遍历全部祖先，
任何一个祖先变化都要重算一次（JS，每块玻璃都算），滚动和侧栏动画时是主线程最大的开销。

## 滚动边缘（下载页）

下载页的列表滚到浮动工具栏下面时，`ScrollEdgeBlur`（`shaders/scrolledge.frag`）在窗口顶部到工具栏下沿铺一条渐变模糊：
取样页面截图的两级模糊（`sceneFrostTexture` 轻、`sceneSoftTexture` 重），越往上越模糊并略微压暗，
在工具栏下方 28 pt 内淡出到清晰的列表。它在页面之上、导航和工具栏之下（z 45），
所以工具栏玻璃取样的仍是清晰页面。列表在顶部时不显示，开始滚动后 40 pt 内淡入。关闭液态玻璃时退回为窗口底色的渐变遮罩。

## 启动与性能

日志里的 `Startup: first frame N ms after the process started` 记录从进程启动到首帧的耗时。
本机实测从 1.8–2.2 s 降到约 0.9 s，做法如下：

- **页面按需创建**：实例编辑、设置、下载、项目详情四个页面放在 `Loader` 里（`instanceEditorLoader` 等）。
  当前页同步创建；窗口出来约 0.7 s 后（`pagesWarm`），其余页面再用异步 Loader 分帧建好，第一次打开不卡。
  页面外部只通过 `xxxLoader.item` 访问页面内容（例如 `syncEditorFields` 用 `item.nameField`）。
  macOS 的原生材质要读页面里的元素，所以那里仍然一启动就全部创建（`eagerPages`）。
- **实例同步**：`syncPrismInstances` 一次性整批增删行，只 `set` 真正变化的行；第一次同步也复用设置里恢复的行。
  模型每变一次，卡片排序、侧栏和菜单都要整体重算一遍，原来逐行修改时启动要重算 6 次以上。
- **后台预热**（`StartupWarmup.h`，在核心加载设置、实例、账号的同时运行）：
  - 字体：界面字体带中文回退时，Qt 第一次匹配会枚举全部已安装字体（本机 360 个，约 0.3 s）。
  - 显卡驱动：窗口第一次显示时，渲染线程创建 D3D11 设备要加载并打开驱动（约 0.2 s）。
    预热时先建一个临时设备，首帧画完就释放。
  - 预热期间，核心的控制台字体在 Windows 上直接用 “Courier New”，不再去解析字体，免得等预热线程。
- **着色器预编译**（`CMakeLists.txt` 的 `PG_SHADER_PRECOMPILE`）：Windows 上 `qt_add_shaders` 带 `PRECOMPILE`，
  `.qsb` 里直接是 D3D 字节码（DXBC）。原来只有 HLSL 源码，每次更新、显卡驱动更新或 Qt 管线缓存被清后的第一次启动，
  都要在运行时编译，首帧多 0.55 s（`QSG_RHI_DISABLE_DISK_CACHE=1` 可复现）。
- **自动强调色**：`autoAccent` 只在主题为 Auto 时计算；原来每次启动都解码整张自定义壁纸取色（大图约 80 ms）。
- **其他**：`import QtQuick.Controls.Basic` 直接指定样式（编译期解析，少一次运行时样式查找）。
  核心就绪后立即创建界面，不再等 30 ms 轮询。
  `onAfterAnimating`（每帧把几何信息交给 macOS 原生材质）只在 macOS 上连接。

用 `qmlprofiler` 分析时，需要在 `QQmlApplicationEngine` 创建前临时调用 `QQmlDebuggingEnabler::enableDebugging(true)`。

### 性能模式

Settings → **Liquid Glass** → **Performance mode**（`appRoot.performanceMode`，默认关），给弱显卡用：

- **保留液态玻璃**：顶部导航栏和搜索按钮（`navGlassGroup`）、账号按钮、右上角搜索、底部启动条，以及打开时的菜单。
  这些在 `GlassSurface` 上标了 `primaryGlass: true`。
- **其余玻璃改成普通磨砂**（`LiquidGlass.lite`，`shaders/frostedglass.frag`）：输入和色调与液态玻璃相同，
  但没有折射、边缘高光、色散和指针反馈。形状只算一次（液态玻璃为求法线和阴影要算 6 次），模糊背景只采样一次。
  卡片的 `cardStyle`（柔化模糊、亮背景压暗、标题对比）保留。
- **截图与模糊**（`glassCaptureScale`）：页面截图 `sceneSharpTexture` 降到半尺寸，两路模糊在半尺寸上做；
  `glassPixelRatio` 固定为 1，高 DPI 屏不再按屏幕倍率截图。

测量（每帧 GPU 时间；画面滚动时）：

| | 本机独显 | 软件渲染 WARP（模拟弱显卡） |
|---|---|---|
| 液态玻璃（默认） | 0.36 ms | 27–30 ms |
| 性能模式 | 0.33 ms | 13.5 ms |
| 关闭液态玻璃 | 0.06 ms | 3.0 ms |

玻璃的大部分开销在“页面变化时把整个页面（卡片、图片、卡片自己的玻璃）重画进截图”，不在模糊。
强显卡上这一步只是固定开销，像素多少影响不大；弱显卡受填充率限制，截图减半和轻量着色器各省一大块。
测法：`QSG_RHI_PROFILE=1` 打开 D3D11 时间戳，`afterFrameEnd` 里读 `lastCompletedGpuTime()`；
`QSG_RHI_PREFER_SOFTWARE_RENDERER=1` 改用 WARP。

## 参数与调试接口

`GlassTuning.qml` 保存全部参数，格式与调试器的 JSON（version 3）相同。
默认值取自调试器的 `build/lab-settings.ini`。

- 调试器 **复制参数** → 启动器 Settings → **Liquid Glass** → **Paste from Glass Lab**
- 启动器 **Copy parameters** → 调试器 **导入参数**
- **Reset to tuned defaults** 恢复默认；开关可整体关闭液态玻璃（回到原 QML 外观）
- Settings 里的 **Glass appearance** 滑块在 Windows 上控制雾化（Clear = 0）

材质对照模式、减少高亮、提高对比度、减少透明度、减少动态效果和 Frosted 均按调试器的规则生效。
`radius`（圆角）和 `dark` 不导入：圆角由各控件决定，深浅色跟随启动器主题。
参数单独保存在 `ProjectGlassLiquidGlass` 设置分类中。

## 构建

仓库根目录运行 `build_windows.cmd`（`--no-run` 只构建）。vcpkg 位于 `core\cmake\vcpkg`
（提交 `0e5030f`；不存在时改用 `VCPKG_ROOT`）。需要 Qt 6.12 msvc2022_64、VS 2022 和 JDK 17
（Prism 的 Java 辅助程序以 Java 7 为目标，JDK 21 的 javac 会拒绝）。
shader 由 `qt_add_shaders` 编译进 `qrc:/pgshaders/liquidglass.frag.qsb`（性能模式用 `frostedglass.frag.qsb`）。

构建后脚本把 `jars`、Qt 库和 QML 模块部署到 `core\build-win11\Release`，
之后可以直接双击 `prismlauncher.exe` 运行。依赖使用项目自带的静态 triplet，不需要额外 DLL。
