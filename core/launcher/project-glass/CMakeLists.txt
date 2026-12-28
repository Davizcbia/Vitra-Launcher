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
target_sources(${Launcher_Name} PRIVATE Frontend.cpp SettingsStore.h SettingsStore.cpp PersistentSettings.h PersistentSettings.cpp LateAnswer.h CardStore.h CardStore.cpp PictureStore.h PictureStore.cpp Wallpapers.h Wallpapers.cpp Diagnostics.h Diagnostics.cpp GraphicsPreference.h GraphicsPreference.cpp PrismBridge.h InstanceSync.h InstanceListFile.h SyncFiles.h ThemeStore.h ThemeStore.cpp InstanceEditorFiles.h ModrinthInstallTask.h ResourceUpdates.h ModpackDrop.h MacWindowMetrics.h ScreenColorPicker.h PgTranslate.h MemoryOptimizer.h LaunchDiagnosis.h ModBlame.h InterfaceFont.h InterfaceFontInstall.h ModScan.h ModJar.h ModSolver.h ModVersions.h BatchInstall.h BatchInstall.cpp RemoteJar.h FolderRead.h WorldBackups.h ForeignInstances.h HdrOutput.h HdrOutput.cpp InputMode.h InputMode.cpp InputScript.h InputScript.cpp ItemTree.h PadInput.h PadInput.cpp PadNavigator.h PadNavigator.cpp PlayStats.h PlayStats.cpp LaunchPins.h LaunchPins.cpp PlayerLookup.h PlayerLookup.cpp Taskbar.h Taskbar.cpp Album.h Album.cpp FaceImage.h SkinLibrary.h SkinLibrary.cpp SkinView.h SkinView.cpp SceneRect.h StartupWarmup.h SymbolImages.h)
target_include_directories(${Launcher_Name} PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
# SceneRect.h listens to ancestor geometry changes (QQuickItemChangeListener).
# PadNavigator.cpp looks at the items and pop-ups on the screen.
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate QuickPrivate QuickTemplates2Private)
target_link_libraries(${Launcher_Name} PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::GuiPrivate Qt6::QuickPrivate Qt6::QuickTemplates2Private)
if(APPLE)
    target_sources(${Launcher_Name} PRIVATE MacWindow.mm NativeCanvas.inc NativePages.inc NativeDownloadRow.inc)
    set_source_files_properties(MacWindow.mm PROPERTIES COMPILE_FLAGS "-fobjc-arc")
    target_link_libraries(${Launcher_Name} PRIVATE "-framework Cocoa" "-framework QuartzCore")
endif()
qt_add_qml_module(${Launcher_Name} URI ProjectGlass VERSION 1.0 RESOURCE_PREFIX /qt/qml NO_GENERATE_QMLTYPES
    QML_FILES
        controls/BackdropText.qml
        controls/EdgeFade.qml
        controls/DropMotion.qml
        controls/AccountFace.qml
        controls/ButtonRim.qml
        controls/ColorHexField.qml
        controls/ColorTrack.qml
        controls/ColorValueBox.qml
        controls/ConnectionButton.qml
        controls/ConnectionField.qml
        controls/GlassCheck.qml
        controls/GlassHint.qml
        controls/GlassMenu.qml
        controls/GlassMenuItem.qml
        controls/GlassMenuSeparator.qml
        controls/GlassPane.qml
        controls/GlassProgress.qml
        controls/GlassSegments.qml
        controls/GlassSelect.qml
        controls/GlassSelectMenu.qml
        controls/GlassSheet.qml
        controls/GlassSlider.qml
        controls/GlassSurface.qml
        controls/GlassSwitch.qml
        controls/GlassThumb.qml
        controls/GlassThumbBackdrop.qml
        controls/GlassTint.qml
        controls/GlisseSpring.qml
        controls/GroupButton.qml
        controls/GroupField.qml
        controls/KeyModel.qml
        controls/LazySheet.qml
        controls/LazySlot.qml
        controls/MenuMorphEffect.qml
        controls/MenuPanel.qml
        controls/MacMenuGlass.qml
        controls/MenuAim.qml
        controls/NativeChevron.qml
        controls/NotificationBadge.qml
        controls/OnDemand.qml
        controls/Still.qml
        controls/PageLoader.qml
        controls/PaneEdgeBlur.qml
        controls/TabletGlass.qml
        controls/AlertButton.qml
        controls/FrostPanel.qml
        controls/PillFill.qml
        controls/ProgressRing.qml
        controls/PlayerFace.qml
        controls/ProgressGlide.qml
        controls/PullToRefresh.qml
        controls/RoundedInstanceImage.qml
        controls/ScrollEdgeBlur.qml
        controls/SearchField.qml
        controls/SheetBackground.qml
        controls/SheetBar.qml
        controls/SheetDim.qml
        controls/SidebarControl.qml
        controls/Spinner.qml
        controls/SpotlightSearchField.qml
        controls/SymbolImage.qml
        controls/TunedLiquidGlass.qml
        controls/VariableBlur.qml
        controls/WideBlur.qml
        pages/AccountMenuRow.qml
        pages/CanvasCard.qml
        pages/CardSlot.qml
        pages/CircleGlyphButton.qml
        pages/CoreSettingField.qml
        pages/DownloadCard.qml
        pages/DownloadFilters.qml
        pages/DownloadGet.qml
        pages/DownloadGrid.qml
        pages/DownloadPage.qml
        pages/DownloadRow.qml
        pages/DownloadShelf.qml
        pages/DownloadShelves.qml
        pages/DownloadTarget.qml
        pages/DownloadToolbar.qml
        pages/EditorAssetList.qml
        pages/EditorAssetRow.qml
        pages/EditorGlassPane.qml
        pages/EditorLogBody.qml
        pages/EditorSectionHeader.qml
        pages/EditorState.qml
        pages/InstallButton.qml
        pages/InstanceEditorPage.qml
        pages/LaunchCanvas.qml
        pages/LoginStep.qml
        pages/MemoryAllocation.qml
        pages/PinBadge.qml
        pages/PinFace.qml
        pages/PlacementRow.qml
        pages/PreviewWallpaper.qml
        pages/ProjectIntroduction.qml
        pages/ProjectPage.qml
        pages/ReleaseList.qml
        pages/ReleaseListHeader.qml
        pages/ReleaseRow.qml
        pages/SettingsAppearance.qml
        pages/SettingsBlock.qml
        pages/SettingsCaption.qml
        pages/SettingsDownloadPage.qml
        pages/SettingsDownloads.qml
        pages/SettingsField.qml
        pages/SettingsGeneral.qml
        pages/SettingsGlass.qml
        pages/SettingsGlassPreview.qml
        pages/SettingsGlassTuning.qml
        pages/SettingsInput.qml
        pages/SettingsJava.qml
        pages/SettingsLaunch.qml
        pages/SettingsCardTuning.qml
        pages/SettingsLayout.qml
        pages/SettingsMemory.qml
        pages/SettingsPage.qml
        pages/SettingsRail.qml
        pages/SettingsRow.qml
        pages/SettingsSearch.qml
        pages/SettingsSection.qml
        pages/SettingsSlider.qml
        pages/SettingsStorage.qml
        pages/SettingsTextArea.qml
        pages/SettingsUpdates.qml
        pages/SettingsWindow.qml
        pages/AlbumPage.qml pages/AlbumThumb.qml pages/AlbumViewer.qml
        pages/SlideshowOptions.qml
        pages/ToolbarButton.qml
        sheets/AccountMenu.qml
        sheets/AccountMenuRows.qml
        sheets/AccountSettingsSheet.qml
        sheets/AccountsSheet.qml
        sheets/CanvasMenu.qml
        sheets/CardMenu.qml
        sheets/ColorPicker.qml
        sheets/CoreSheet.qml
        sheets/CrashSheet.qml
        sheets/DeleteInstanceSheet.qml
        sheets/FriendSheet.qml
        sheets/GroupManagerSheet.qml
        sheets/ImportSheet.qml
        sheets/InstanceListSheet.qml
        sheets/InstanceSyncSheet.qml
        sheets/LaunchCheckSheet.qml
        sheets/LoginSheet.qml
        sheets/AlertSheet.qml sheets/ControllerModSheet.qml
        sheets/BatchSheet.qml
        sheets/RemoveAccountSheet.qml
        sheets/BlockedPackSheet.qml
        sheets/LoaderSheet.qml
        sheets/PinMenu.qml
        sheets/PinSheet.qml
        sheets/PlayTimeSheet.qml
        sheets/QuickDownloadSheet.qml
        sheets/RemoveThemeSheet.qml
        sheets/ResourceUpdateSheet.qml
        sheets/SaveGlassPresetSheet.qml
        sheets/SaveThemeSheet.qml
        sheets/SkinSheet.qml
        sheets/ThemeLibrarySheet.qml
        sheets/UpdateSheet.qml
        sheets/UpgradeSheet.qml
        sheets/WorldBackupSheet.qml
        shell/AccountButton.qml
        shell/CaptionButtons.qml
        shell/BasketBar.qml
        shell/BasketList.qml
        shell/DownloadBasket.qml
        shell/DownloadToast.qml
        shell/InstanceFan.qml
        shell/LaunchBar.qml
        shell/ModpackDropArea.qml
        shell/NoticePanel.qml
        shell/PadGlyph.qml
        shell/PadHints.qml
        shell/PadSupport.qml
        shell/ResizeDoneButton.qml
        shell/SearchDock.qml shell/SettingsSearchButton.qml
        shell/SideBar.qml
        shell/SideBarContents.qml
        shell/SideBarAccount.qml
        shell/TopBar.qml
        shell/TouchSupport.qml
        shell/WindowBackground.qml
        shell/WindowButtons.qml
        shell/WindowDragStrip.qml
        Main.qml NetPicture.qml Splash.qml StartupScene.qml RoundedPanel.qml ThemeGallery.qml ContinuousClip.qml SidebarGlow.qml SidebarMaterial.qml GlassNavigation.qml GlassCategoryBar.qml LiquidGlass.qml GlassText.qml CardArtwork.qml GlassTuning.qml TranslationService.qml DownloadData.qml DownloadLogic.js CanvasLayout.js InstanceData.js)

# Windows Liquid Glass: the same shader the Glass Lab hot-reloads from shaders/.
if(WIN32)
    # DWM corner/border attributes for the frameless window chrome (Frontend.cpp).
    target_link_libraries(${Launcher_Name} PRIVATE dwmapi psapi)
    # Game controllers (PadInput.cpp). DirectInput is only for some old ones: not loaded at the start.
    find_package(SDL3 REQUIRED CONFIG)
    target_link_libraries(${Launcher_Name} PRIVATE SDL3::SDL3 runtimeobject delayimp)
    target_link_options(${Launcher_Name} PRIVATE /DELAYLOAD:DINPUT8.dll)
    # HDR output (HdrOutput.h): QDxgiHdrInfo reports the display's HDR state and SDR white level.
    qt_add_shaders(${Launcher_Name} pg_liquid_glass
        PREFIX "/pgshaders" BASE "shaders" ${PG_SHADER_PRECOMPILE}
        FILES shaders/liquidglass.frag shaders/frostedglass.frag shaders/scrolledge.frag shaders/variableblur.frag shaders/hdroutput.frag)
endif()

qt_add_shaders(${Launcher_Name} pg_contours
    PREFIX "/pgshaders" BASE "shaders" ${PG_SHADER_PRECOMPILE}
    FILES shaders/continuousclip.frag shaders/continuousring.frag shaders/focusring.frag shaders/buttonrim.frag shaders/sidebarglow.frag shaders/sidebarblur.frag shaders/sidebarmaterial.frag shaders/menumorph.frag shaders/menuglass.frag shaders/edgefade.frag shaders/liquidunion.frag shaders/cardseam.frag shaders/cardfooter.frag shaders/startup.frag shaders/previewwall.frag shaders/skin.vert shaders/skin.frag)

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
    assets/logo/vitra-logo-field.png
    assets/default-account.svg
    assets/default-fabric.svg
    assets/default-forge.png
    assets/default-neoforge.svg
    assets/default-quilt.svg
    assets/default-vanilla.png
    # SF Symbols stand-ins for platforms without AppKit (see Frontend.cpp).
    assets/symbols/arrow.down.circle.svg
    assets/symbols/arrow.down.svg
    assets/symbols/arrow.down.to.line.svg
    assets/symbols/chevron.down.svg
    assets/symbols/chevron.right.svg
    assets/symbols/chevron.up.svg
    assets/symbols/chevron.up.chevron.down.svg
    assets/symbols/folder.svg
    assets/symbols/checkmark.circle.svg
    assets/symbols/star.svg
    assets/symbols/star.fill.svg
    assets/symbols/gearshape.svg
    assets/symbols/link.svg
    assets/symbols/magnifyingglass.svg
    assets/symbols/person.crop.circle.svg
    assets/symbols/play.fill.svg
    assets/symbols/sidebar.left.svg
    assets/symbols/xmark.svg
    assets/symbols/chart.bar.svg
    assets/symbols/gamecontroller.svg
    assets/symbols/globe.svg
    assets/symbols/pencil.svg
    assets/symbols/pin.svg
    assets/symbols/pin.fill.svg
    assets/symbols/plus.svg
    assets/symbols/server.rack.svg
    assets/symbols/hand.tap.svg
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
