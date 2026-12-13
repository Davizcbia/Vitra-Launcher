# Windows: ship the shaders as Direct3D bytecode (fxc at build time). With
# HLSL source only, every first start after an update, a driver update or a
# cleared Qt pipeline cache compiled them at run time (about 0.5 s).
if(WIN32)
    set(PG_SHADER_PRECOMPILE PRECOMPILE)
else()
    set(PG_SHADER_PRECOMPILE)
endif()
find_package(Qt6 6.8 REQUIRED GLOBAL COMPONENTS Qml Quick QuickControls2 ShaderTools)
target_compile_definitions(Launcher_logic PRIVATE PROJECTGLASS_NATIVE_FRONTEND)
# windows.h must not define min/max: Qt headers follow it in the moc bundle.
target_compile_definitions(${Launcher_Name} PRIVATE $<$<PLATFORM_ID:Windows>:NOMINMAX>)
target_sources(${Launcher_Name} PRIVATE Frontend.cpp PrismBridge.h InstanceSync.h SyncFiles.h ThemeStore.h ThemeStore.cpp InstanceEditorFiles.h ModrinthInstallTask.h ResourceUpdates.h ModpackDrop.h MacWindowMetrics.h ScreenColorPicker.h PgTranslate.h MemoryOptimizer.h LaunchDiagnosis.h InterfaceFont.h InterfaceFontInstall.h ModScan.h WorldBackups.h ForeignInstances.h HdrOutput.h HdrOutput.cpp SceneRect.h StartupWarmup.h)
target_include_directories(${Launcher_Name} PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
# SceneRect.h listens to ancestor geometry changes (QQuickItemChangeListener).
find_package(Qt6 REQUIRED COMPONENTS QuickPrivate)
target_link_libraries(${Launcher_Name} PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::QuickPrivate)
if(APPLE)
    target_sources(${Launcher_Name} PRIVATE MacWindow.mm NativeCanvas.inc NativePages.inc NativeDownloadRow.inc)
    set_source_files_properties(MacWindow.mm PROPERTIES COMPILE_FLAGS "-fobjc-arc")
    target_link_libraries(${Launcher_Name} PRIVATE "-framework Cocoa" "-framework QuartzCore")
endif()
qt_add_qml_module(${Launcher_Name} URI ProjectGlass VERSION 1.0 RESOURCE_PREFIX /qt/qml NO_GENERATE_QMLTYPES
    QML_FILES Main.qml Splash.qml StartupScene.qml RoundedPanel.qml ThemeGallery.qml ContinuousClip.qml SidebarGlow.qml SidebarMaterial.qml GlassNavigation.qml GlassCategoryBar.qml LiquidGlass.qml GlassText.qml CardArtwork.qml GlassTuning.qml GlassLab.qml TranslationService.qml DownloadData.qml DownloadLogic.js CanvasLayout.js InstanceData.js)

# Windows Liquid Glass: the same shader the Glass Lab hot-reloads from shaders/.
if(WIN32)
    # DWM corner/border attributes for the frameless window chrome (Frontend.cpp).
    target_link_libraries(${Launcher_Name} PRIVATE dwmapi)
    # HDR output (HdrOutput.h): QDxgiHdrInfo reports the display's HDR state and SDR white level.
    find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)
    target_link_libraries(${Launcher_Name} PRIVATE Qt6::GuiPrivate)
    qt_add_shaders(${Launcher_Name} pg_liquid_glass
        PREFIX "/pgshaders" BASE "shaders" ${PG_SHADER_PRECOMPILE}
        FILES shaders/liquidglass.frag shaders/frostedglass.frag shaders/scrolledge.frag shaders/variableblur.frag shaders/hdroutput.frag)
endif()

qt_add_shaders(${Launcher_Name} pg_contours
    PREFIX "/pgshaders" BASE "shaders" ${PG_SHADER_PRECOMPILE}
    FILES shaders/continuousclip.frag shaders/continuousring.frag shaders/buttonrim.frag shaders/sidebarglow.frag shaders/sidebarblur.frag shaders/sidebarmaterial.frag shaders/menumorph.frag shaders/liquidunion.frag shaders/cardseam.frag shaders/cardfooter.frag shaders/startup.frag)

if(APPLE)
    target_compile_options(${Launcher_Name} PRIVATE "$<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>")
endif()

qt_add_resources(${Launcher_Name} project_glass_art PREFIX "/qt/qml/ProjectGlass" FILES
    # Interface translation, built by translation/build_translations.py.
    i18n/projectglass_zh_CN.qm
    i18n/projectglass_zh_TW.qm
    i18n/projectglass_ja.qm
    i18n/projectglass_ko.qm
    i18n/projectglass_ru.qm
    i18n/projectglass_es.qm
    i18n/projectglass_fr.qm
    i18n/projectglass_de.qm
    i18n/projectglass_pt_BR.qm
    assets/version-grass.png
    assets/app-icon-light-16.png
    assets/app-icon-light-24.png
    assets/app-icon-light-32.png
    assets/app-icon-light-48.png
    assets/app-icon-light-64.png
    assets/app-icon-light-256.png
    assets/app-icon-dark-16.png
    assets/app-icon-dark-24.png
    assets/app-icon-dark-32.png
    assets/app-icon-dark-48.png
    assets/app-icon-dark-64.png
    assets/app-icon-dark-256.png
    # Cold start animation (StartupScene.qml).
    assets/logo/vitra-logo-mark.svg
    assets/default-account.svg
    assets/default-fabric.svg
    assets/default-forge.png
    assets/default-neoforge.svg
    assets/default-quilt.svg
    assets/default-vanilla.png
    assets/test-adventure.svg
    assets/test-builders.svg
    assets/test-creative.svg
    assets/test-explorer.svg
    assets/test-fabric.svg
    assets/test-factory.svg
    assets/test-hardcore.svg
    assets/test-legacy.svg
    assets/test-neoforge.svg
    assets/test-quilt.svg
    assets/test-rebirth.svg
    assets/test-redstone.svg
    assets/test-skyblock.svg
    assets/test-vanilla.svg
    # SF Symbols stand-ins for platforms without AppKit (see Frontend.cpp).
    assets/symbols/arrow.down.circle.svg
    assets/symbols/arrow.down.svg
    assets/symbols/arrow.down.to.line.svg
    assets/symbols/chevron.down.svg
    assets/symbols/chevron.right.svg
    assets/symbols/chevron.up.svg
    assets/symbols/chevron.up.chevron.down.svg
    assets/symbols/folder.svg
    assets/symbols/star.svg
    assets/symbols/star.fill.svg
    assets/symbols/gearshape.svg
    assets/symbols/link.svg
    assets/symbols/magnifyingglass.svg
    assets/symbols/person.crop.circle.svg
    assets/symbols/play.fill.svg
    assets/symbols/sidebar.left.svg
    assets/symbols/xmark.svg
    assets/symbols/exclamationmark.triangle.fill.svg
    assets/symbols/arrow.uturn.backward.svg
    assets/symbols/bolt.fill.svg
    assets/symbols/circle.lefthalf.filled.svg
    assets/symbols/cpu.svg
    assets/symbols/doc.on.clipboard.svg
    assets/symbols/doc.on.doc.svg
    assets/symbols/list.bullet.svg
    assets/symbols/memorychip.svg
    assets/symbols/paintpalette.svg
    assets/symbols/photo.svg
    assets/symbols/questionmark.circle.svg
    assets/symbols/sparkles.svg
    assets/symbols/square.grid.2x2.svg
    assets/symbols/checkmark.svg
    assets/symbols/checkmark.round.svg
    assets/symbols/chevron.left.svg
    assets/symbols/stop.fill.svg
    assets/symbols/wifi.slash.svg
    assets/symbols/menubar.rectangle.svg
    assets/symbols/eyedropper.svg
    assets/symbols/checkmark.white.svg
    assets/symbols/control.check.svg
    assets/symbols/control.check.white.svg
    assets/symbols/control.dash.svg
    assets/symbols/control.dash.white.svg
    assets/symbols/control.dot.svg
    assets/symbols/control.dot.white.svg
    assets/symbols/chevron.up.chevron.down.white.svg
    assets/symbols/cube.svg
    assets/symbols/puzzlepiece.svg
    assets/symbols/sun.max.svg
    assets/symbols/shippingbox.svg
    assets/symbols/arrow.clockwise.svg
    assets/symbols/house.sb.svg
    assets/symbols/house.sb.bold.svg
    assets/symbols/sidebar.collapse.sb.svg
    assets/symbols/sidebar.collapse.sb.bold.svg
    assets/symbols/arrow.down.circle.sb.svg
    assets/symbols/arrow.down.circle.sb.bold.svg
    assets/symbols/gearshape.sb.svg
    assets/symbols/gearshape.sb.bold.svg
    assets/symbols/arrow.down.to.line.sb.svg
    assets/symbols/arrow.down.to.line.sb.bold.svg
    assets/symbols/cube.sb.svg
    assets/symbols/cube.sb.bold.svg
    assets/symbols/puzzlepiece.sb.svg
    assets/symbols/puzzlepiece.sb.bold.svg
    assets/symbols/sun.max.sb.svg
    assets/symbols/sun.max.sb.bold.svg
    assets/symbols/checkmark.sb.svg
    assets/symbols/checkmark.sb.bold.svg
    assets/symbols/photo.sb.svg
    assets/symbols/photo.sb.bold.svg
    assets/symbols/shippingbox.sb.svg
    assets/symbols/shippingbox.sb.bold.svg
    assets/symbols/sidebar.left.sb.svg
    assets/symbols/sidebar.left.sb.bold.svg
    assets/symbols/play.fill.sb.svg
    assets/symbols/play.fill.sb.bold.svg
    assets/symbols/paintpalette.sb.svg
    assets/symbols/paintpalette.sb.bold.svg
)
