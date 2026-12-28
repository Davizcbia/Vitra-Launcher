import QtQuick
import QtQuick.Dialogs
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import ProjectGlass.Native
import "CanvasLayout.js" as CanvasLayout
import "InstanceData.js" as InstanceData
import "DownloadLogic.js" as DownloadLogic

ApplicationWindow {
    id: appRoot
    width: 1220
    height: 780
    minimumWidth: 850
    minimumHeight: 560
    visible: true
    // Empty: Qt then shows the application display name alone ("Vitra Launcher
    // 1.0.0"); any title gets " - <display name>" appended on Windows.
    title: ""
    // Settings › Liquid Glass › Ultra Performance: as little memory as possible. No Liquid Glass and
    // nothing drawn through a texture of the window, one page at a time, nothing made ahead.
    // `ultra` is what this start was made for (Frontend.cpp); the setting counts from the next one.
    property bool ultraPerformance: false
    readonly property bool ultra: typeof ultraMode !== "undefined" && ultraMode
    // Cold start animation (Frontend.cpp, Splash.qml, StartupScene.qml).
    // Settings › Appearance; Frontend.cpp reads the setting before this file
    // loads, so a change applies from the next start. startupMode is what it
    // decided for this start: "splash" (the logo animation is playing in its
    // own window and this window opens underneath it), "fade" (switched off,
    // or Reduce motion: the window fades in) or "" (other platforms).
    property bool startupAnimation: true
    readonly property string startupKind: typeof startupMode === "string" ? startupMode : ""
    // False until the animation has swept the interface out: until then the
    // window's content is drawn through startupEffect (below), which shows
    // nothing of it at first.
    property bool startupDone: startupKind !== "splash"
    // The StartupScene drawing the content while !startupDone.
    property Item startupScene: null
    function startupFinished() { startupDone = true }
    // Interface text: the "ProjectGlass" context of the translation built from
    // translation/Vitra 界面翻译.xlsx. Reading languageRevision makes
    // every binding that calls this re-evaluate when Core language changes.
    // Values the code compares (categories, options, page names) stay English
    // and are translated only where shown.
    function tr(text) {
        var revision = prismBridge.languageRevision
        return qsTranslate("ProjectGlass", text)
    }
    // Windows: macOS-style chrome (Frontend.cpp WindowsChrome). The window is
    // frameless with native resize/Snap kept; QML rounds it to the macOS 27
    // window radius and draws the window buttons.
    readonly property bool customWindowChrome: Qt.platform.os === "windows"
    // Windows: macOS traffic lights at the top left (on), or Windows 11
    // caption buttons at the top right (off). Settings › Appearance.
    property bool macWindowControls: true
    // Settings › Appearance: traffic lights turn grey while the window is inactive.
    property bool greyInactiveWindowButtons: true
    readonly property bool trafficLights: customWindowChrome && macWindowControls
    // Height of the Windows caption buttons, which top-right controls clear.
    readonly property real captionInset: customWindowChrome && !macWindowControls ? 32 : 0
    // Three 46 pt caption buttons. Toolbar items stay beside them, on their row.
    readonly property real captionWidth: customWindowChrome && !macWindowControls ? 138 : 0
    flags: customWindowChrome ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    // macOS 27's outer window radius for third-party windows (~16 pt, down
    // from Tahoe's 22).
    // Ultra Performance: Windows rounds it.
    readonly property real windowRadius: customWindowChrome && !ultra && visibility !== Window.Maximized
                                         && visibility !== Window.FullScreen ? 16 : 0
    // Settings › Appearance: the window greys a little while another window is active.
    property bool greyInactiveWindow: true
    property real inactiveGrey: customWindowChrome && !ultra && greyInactiveWindow && !active && startupDone ? 1 : 0
    Behavior on inactiveGrey { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    contentItem.layer.enabled: windowRadius > 0 || inactiveGrey > 0 || !startupDone
    contentItem.layer.smooth: true
    contentItem.layer.format: bufferFormat
    // The textures the window is put together from follow the output (HdrOutput.h): 16-bit
    // with Windows HDR on, so that gradients and blurs reach a 10- or 12-bit display whole
    // (8-bit ones on the way left 256 levels, 2026-12-12); 8-bit otherwise, as Windows shows it.
    readonly property int bufferFormat: hdrState && hdrState.active ? ShaderEffectSource.RGBA16F : ShaderEffectSource.RGBA8
    contentItem.layer.effect: startupDone ? windowClip : startupEffect
    // Cold start: the animation's last part draws the content (StartupScene.qml).
    // It ends on exactly what windowClip draws, which then takes over.
    Component {
        id: startupEffect
        StartupScene {
            showing: false
            underSplash: true
            interfaceOn: 1
            time: phaseOne
            darkMode: appRoot.darkMode
            backdropSource: "image://startup/backdrop"
            radius: appRoot.windowRadius
            rimWidth: 1
            rimColor: appRoot.darkMode ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.1)
            // The wave's colours: the window's background, or the accent where
            // that is grey, white or black.
            tints: startupTints
            accent: appRoot.accent
            // Later: startupDone swaps the layer effect, which destroys this item.
            onRevealed: Qt.callLater(appRoot.startupFinished)
            Component.onCompleted: appRoot.startupScene = this
            Component.onDestruction: appRoot.startupScene = null
        }
    }
    // The 1 pt line AppKit draws just inside every window edge.
    Component {
        id: windowClip
        ContinuousClip {
            radius: appRoot.windowRadius
            inactive: appRoot.inactiveGrey
            rimWidth: 1
            rimColor: appRoot.darkMode ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.1)
        }
    }
    // The core's instances as of the last sync, for the cards. Not bound to prismBridge.instances:
    // the settings (groups, sizes, order) come first, or cards were built for another layout.
    property var coreInstances: []
    property bool coreSynced: false
    function syncPrismInstances() {
        var core=Array.prototype.slice.call(prismBridge.instances), records=quickCardRecords.concat(core), wanted={}
        records.forEach(function(r){wanted[r.key]=true})
        for(var i=instances.count-1;i>=0;i--)if(!wanted[instances.get(i).key])instances.remove(i)
        // Matched by key: one instance renamed, added or gone leaves the rows of the others alone.
        for(var n=0;n<records.length;n++) {
            if(n===instances.count) { instances.append(records.slice(n)); break }
            var record=records[n],at=n
            while(at<instances.count && instances.get(at).key!==record.key)at++
            if(at===instances.count) { instances.insert(n,record); continue }
            if(at!==n)instances.move(at,n,1)
            var row=instances.get(n)
            if(Object.keys(record).some(function(k){return row[k]!==record[k]}))instances.set(n,record)
        }
        coreInstances=core
        forgetTrashedCards()
        if(core.length && (!wanted[selectedId] || (!coreSynced && selectedId.indexOf("prism:")!==0)))chooseCard(core[0])
        if(!coreSynced && launchPinList.length)Qt.callLater(watchPins)
        coreSynced=true
        syncDockArtwork()
        syncCanvasCards()
    }
    Connections {
        target: prismBridge
        function onLocalPackImportFinished(success,message) {
            appRoot.noticeTitle=""; appRoot.packImportMessage=message; appRoot.packImportOverride=true; appRoot.packImportNotice=true
            if(success) packImportDismiss.restart(); else packImportDismiss.stop()
        }
        function onInstancesChanged() { appRoot.syncPrismInstances(); appRoot.watchMinimizedLaunch() }
        function onLaunchStopped(key) { appRoot.launchStopped(key) }
        function onNotice(title,message,success) {
            // The panel is a running import's: the message shows there for a moment, under its title.
            var importing=prismBridge.importingLocalPack
            if(title && !importing)appRoot.noticeTitle=title
            appRoot.noticeFile=""
            appRoot.packImportMessage=importing && title ? title+" · "+message : message
            appRoot.packImportOverride=true; appRoot.packImportNotice=true
            if(success || importing) packImportDismiss.restart(); else packImportDismiss.stop()
        }
        function onModListReady(mods) {
            appRoot.exportPayload=mods.map(function(m){return (m.enabled?appRoot.tr("[enabled] "):appRoot.tr("[disabled] "))+m.name+"  "+m.source}).join("\n")
            exportConfigDialog.nameFilters=[appRoot.tr("Mod list (*.txt)")]
            exportConfigDialog.open()
        }
        // From the command line: a shortcut, a modpack file.
        function onLaunchRequested(key, target) { appRoot.startGame(key, target.place ? target : null) }
        function onPackRequested(file) { appRoot.handleModpackDrop([file]) }
        function onInterfaceFontInstalled() { appRoot.useSystemFont = true }
        function onInstanceCopied(source, copy) { appRoot.placeCopy(source, copy) }
        function onInstanceReady(key) {
            var record=appRoot.instanceRecord(key)
            // Not while an instance is being edited: the editor follows the selection.
            if(record && appRoot.activePage!=="Instance")appRoot.chooseCard(record)
            appRoot.syncDockArtwork();appRoot.syncCanvasCards()
        }
    }
    Connections {
        target: cardStore
        function onFailed(reason) { appRoot.notify(appRoot.tr("Background"), appRoot.tr("Not saved yet. Trying again…") + "\n" + reason) }
    }
    // Sheets the core opens.
    Connections {
        target: prismBridge
        function onChanged() { if (prismBridge.signingIn && !loginPopup.shown) loginPopup.open() }
        function onLaunchDiagnosed(sheet) { crashSheet.get().show(sheet) }
        function onUpdateOffered(version, current, notes) { updateSheet.get().show(version, current, notes) }
        function onUpdateTold(title, text) { appRoot.notify(title, text) }
        function onPreLaunchIssues(key, issues) { launchCheckSheet.get().show(key, issues) }
    }
    // A shared instance brought its card background along.
    Connections {
        target: instanceSync
        ignoreUnknownSignals: true
        function onBackgroundReceived(key, url, placement) {
            appRoot.setInstanceMetadata(key, {background: url})
            try { appRoot.setArtworkPlacement(key, JSON.parse(placement || "{}")) } catch (e) {}
        }
    }
    property bool packImportNotice: false
    property bool packImportOverride: false
    property string packImportMessage: ""
    // Title of the drop notice when it is not a modpack import.
    property string noticeTitle: ""
    // A file the notice is about, which it offers to show.
    property url noticeFile: ""
    onPackImportNoticeChanged: if (!packImportNotice) noticeFile = ""
    // What went wrong where the page has no place for it, in the notice under the top bar.
    function notify(title,text,file) {
        if (prismBridge.importingLocalPack) return // It shows that import's progress.
        noticeTitle=title; noticeFile=file || ""
        packImportMessage=text; packImportOverride=true; packImportNotice=true
        if (file) packImportDismiss.stop(); else packImportDismiss.restart()
    }
    // What the instance list has a use for: a list, or the files an open one misses.
    function takeListDrop(urls) {
        if (urls && urls.length === 1 && instanceSync.isList(urls[0])) {
            // Not over one that is being made: that would end without a word.
            if (instanceSyncPopup.shown && ["creating", "downloading"].indexOf(instanceSyncPopup.item.phase) >= 0) return true
            openInstanceList(urls[0], "")
            return true
        }
        if (!instanceSyncPopup.shown || !instanceSyncPopup.item.takesFiles) return false
        instanceSync.giveFiles(urls)
        return true
    }
    function openInstanceList(url, key) { packImportNotice = false; bringWindowForward(); instanceSyncPopup.get().beginFile(url, key) }
    function handleModpackDrop(urls) {
        if (takeListDrop(urls)) return
        packImportDismiss.stop()
        noticeTitle=""; noticeFile=""
        packImportNotice=true
        if (prismBridge.importingLocalPack) {
            packImportMessage=appRoot.tr("Finish the current installation before importing a modpack.")
            packImportOverride=true
            packImportDismiss.restart()
            return
        }
        if (!urls || urls.length !== 1) {
            packImportMessage=appRoot.tr("Drop one modpack file at a time.")
            packImportOverride=true
            return
        }
        packImportMessage=appRoot.tr("Preparing modpack import…")
        packImportOverride=false
        if (!prismBridge.importLocalModpack(urls[0])) {
            packImportMessage=prismBridge.status
            packImportOverride=true
        }
    }
    Timer { id: packImportDismiss; interval: 6000; onTriggered: if (prismBridge.importingLocalPack) appRoot.packImportOverride=false; else appRoot.packImportNotice=false }
    // A link from a project's description: web pages only, never a file or a program.
    function openLink(url) { if (/^https?:\/\//i.test(url)) Qt.openUrlExternally(url) }
    // Card menu › Sync from a list…
    FileDialog {
        id: instanceListDialog
        property string key: ""
        title: appRoot.tr("Sync from a list")
        nameFilters: [appRoot.tr("Instance lists (*.vitra-instance.json)"), "*.json"]
        onAccepted: appRoot.openInstanceList(selectedFile, key)
    }
    // Canvas menu › Import from file…
    FileDialog {
        id: modpackFileDialog
        title: appRoot.tr("Import from file")
        nameFilters: [appRoot.tr("Modpacks and instance lists (*.mrpack *.zip *.json)")]
        onAccepted: appRoot.handleModpackDrop([selectedFile])
    }
    // Colour panel in the window (replaces Qt's QColorDialog), laid out as the
    // iOS colour picker: eyedropper, title and close; Grid / Spectrum / Sliders;
    // opacity; the current colour beside saved colours (+ adds the current one).
    // Close (×) keeps the colour; Esc or a click outside cancels.
    property string savedPickerColorsJson: ""
    property string colorPickerMode: "Grid"
    function pickColor(current, callback, title) {
        var picker = colorPicker.get()
        picker.pickCallback = callback
        picker.title = title || appRoot.tr("Colors")
        picker.setColor(Qt.color(String(current)))
        picker.open()
    }
    OnDemand { id: colorPicker; sourceComponent: ColorPicker { } }
    Timer {
        interval:80;repeat:true;running:prismConnection.shown && macWindowMetrics.nativeGlassDock
        onTriggered:macWindowMetrics.setAccountGlass(prismConnection.item.contentItem,true)
    }
    OnDemand { id: prismConnection; sourceComponent: CoreSheet { } }
    property string backgroundMode: "Gray"
    property string backgroundImage: ""
    property string backgroundPlacement: "Fill"
    // The picture behind everything: the chosen one, or the slideshow's (Wallpapers.h).
    readonly property bool pictured: backgroundMode === "Custom" || backgroundMode === "Slideshow"
    readonly property string wallpaper: backgroundMode === "Custom" ? backgroundImage : backgroundMode === "Slideshow" ? wallpapers.current : ""
    // Slideshow was chosen but has no pictures yet: the background stays until it has one.
    property bool choosingSlides: false
    function chooseBackground(mode) {
        choosingSlides = mode === "Slideshow" && !wallpapers.current.length
        if (!choosingSlides) backgroundMode = mode
    }
    readonly property bool gameRunning: coreInstances.some(function(record) { return record.running })
    Binding { target: wallpapers; property: "active"; value: appRoot.backgroundMode === "Slideshow" || appRoot.choosingSlides }
    Binding { target: wallpapers; property: "held"; value: !appRoot.startupDone || appRoot.unseen || appRoot.gameRunning }
    // A chosen picture is shown from a copy of its own, so that it cannot get lost.
    property string chosenWallpaper: ""
    function chooseWallpaper(address) { chosenWallpaper = address; wallpapers.keep(address) }
    function keepWallpaper() { if (backgroundImage.length && !wallpapers.isKept(backgroundImage)) wallpapers.keep(backgroundImage) }
    Timer { interval: 3000; running: appRoot.startupDone; onTriggered: appRoot.keepWallpaper() }
    // On a disk that was not there at the start.
    Timer { interval: 600000; repeat: true; running: appRoot.backgroundMode === "Custom" && !appRoot.unseen; onTriggered: appRoot.keepWallpaper() }
    Connections {
        target: wallpapers
        function onCurrentChanged() { if (appRoot.choosingSlides && wallpapers.current.length) appRoot.chooseBackground("Slideshow") }
        function onKept(source, copy) {
            if (source === appRoot.chosenWallpaper) {
                appRoot.chosenWallpaper = ""
                if (copy.length) { appRoot.backgroundImage = copy; appRoot.chooseBackground("Custom") }
                else appRoot.notify(appRoot.tr("Background"), appRoot.tr("This picture can’t be read or copied. The background stays as it is."))
            } else if (copy.length && source === appRoot.backgroundImage) appRoot.backgroundImage = copy
        }
        function onMeasured(address, colour) {
            if (address !== appRoot.wallpaper) return
            appRoot.pictureTintOf = address
            // Without a colour of its own (black and white): the system's.
            if (!colour.length) colour = String(appRoot.systemAccent)
            if (Qt.colorEqual(colour, appRoot.pictureTint)) return
            tintChange.stop()
            appRoot.pictureTintBefore = appRoot.pictureTintShown
            appRoot.pictureTint = colour
            if (appRoot.startupDone && !appRoot.ultra) tintChange.start()
        }
    }
    // The automatic accent's colour, taken from the picture away from the interface and kept, so
    // that a start has it at once. It moves with the picture's fade, in steps: symbols are drawn
    // anew for each colour.
    property color pictureTint: "#80466E41"
    property string pictureTintOf: ""
    property color pictureTintBefore: pictureTint
    property real tintProgress: 1
    readonly property real tintStep: Math.round(tintProgress * 5) / 5
    readonly property color pictureTintShown: {
        var a = pictureTintBefore, b = pictureTint, t = tintStep
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
    }
    NumberAnimation { id: tintChange; target: appRoot; property: "tintProgress"; from: 0; to: 1; duration: glassTuning.reducedMotion ? 200 : 800; onStopped: appRoot.tintProgress = 1 }
    function measureWallpaper() { if (themeChoice === "Auto" && wallpaper.length && wallpaper !== pictureTintOf) wallpapers.measure(wallpaper) }
    onWallpaperChanged: { syncBackground(); measureWallpaper() }
    onThemeChoiceChanged: measureWallpaper()
    readonly property color backgroundColor: backgroundMode === "White" ? "#FFFFFF" : backgroundMode === "Black" ? "#000000" : "#1E1E1E"
    property string appearanceMode: "Auto"
    property bool darkMode: appearanceMode === "Dark" ? true : appearanceMode === "Light" ? false : appearanceMode === "System" ? Qt.styleHints.colorScheme === Qt.Dark : backgroundMode === "White" ? false : pictured ? Qt.styleHints.colorScheme === Qt.Dark : true
    property color customColorStart:"#152238"
    property color customColorEnd:"#7356a6"
    property string gradientStopsJson:'[{"color":"#152238","position":0},{"color":"#7356a6","position":1}]'
    readonly property var gradientStops: {
        var stops=readJson(gradientStopsJson,[]).filter(function(s){return s && s.color && s.position>=0 && s.position<=1})
        return stops.length>=2 ? stops : [{color:"#152238",position:0},{color:"#7356a6",position:1}]
    }
    // A setting kept as JSON. A damaged one counts as empty, and is whole again at its next change.
    function readJson(text,fallback) {
        try { var value=JSON.parse(text); if(value!==null && typeof value==="object" && Array.isArray(value)===Array.isArray(fallback))return value } catch(e) {}
        return fallback
    }
    function updateGradientStop(index,color,position) {var stops=InstanceData.clone(gradientStops);if(color)stops[index].color=color;if(position!==undefined)stops[index].position=Math.max(0,Math.min(1,position));gradientStopsJson=JSON.stringify(stops)}
    function snapGradientAngle(value){var snap=Math.round(value/45)*45;return Math.abs(value-snap)<=3?snap:value}
    function addGradientStop(){var stops=InstanceData.clone(gradientStops);stops.push({color:"#ffffff",position:0.5});gradientStopsJson=JSON.stringify(stops)}
    function removeGradientStop(index){var stops=InstanceData.clone(gradientStops);if(stops.length<=2)return;stops.splice(index,1);gradientStopsJson=JSON.stringify(stops)}
    onGradientStopsJsonChanged:syncBackground()
    property bool customGradient:false
    property real customGradientAngle:45
    function syncBackground() { macWindowMetrics.setBackground(pictured?"Custom":backgroundMode, backgroundMode==="Custom color"?JSON.stringify({start:customColorStart.toString(),end:customColorEnd.toString(),gradient:customGradient,stops:gradientStops,angle:customGradientAngle}):wallpaper, backgroundPlacement) }
    onCustomColorStartChanged:syncBackground()
    onCustomColorEndChanged:syncBackground()
    onCustomGradientChanged:syncBackground()
    onCustomGradientAngleChanged:syncBackground()
    onBackgroundModeChanged: syncBackground()
    onBackgroundPlacementChanged: syncBackground()
    FileDialog {
        id: backgroundFileDialog
        title: appRoot.tr("Choose background image")
        nameFilters: [appRoot.tr("Images (*.png *.jpg *.jpeg *.webp *.bmp)")]
        onAccepted: appRoot.chooseWallpaper(selectedFile.toString())
    }
    FileDialog {
        id: slideFilesDialog
        title: appRoot.tr("Choose pictures"); fileMode: FileDialog.OpenFiles
        nameFilters: backgroundFileDialog.nameFilters
        onAccepted: wallpapers.chooseFiles(selectedFiles)
    }
    FolderDialog { id: slideFolderDialog; title: appRoot.tr("Choose a folder with pictures"); onAccepted: wallpapers.chooseFolder(selectedFolder) }
    // Settings › Updates › Export diagnostic report. Here: Settings may be gone when it is finished.
    FileDialog {
        id: reportDialog
        title: appRoot.tr("Export diagnostic report"); fileMode: FileDialog.SaveFile
        defaultSuffix: "zip"; nameFilters: [appRoot.tr("Zip files (*.zip)")]
        onAccepted: diagnostics.exportReport(selectedFile)
    }
    Connections {
        target: diagnostics
        function onFinished(file, error) {
            if (error.length) appRoot.notify(appRoot.tr("Diagnostic report"), appRoot.tr("The report could not be saved:") + " " + error)
            else appRoot.notify(appRoot.tr("Diagnostic report"), appRoot.tr("Saved. Nothing has been sent: pass the file on yourself."), file)
        }
    }
    property string appliedThemeId: ""
    property string themeCat: ""
    // Why the last theme action failed; "" after one that worked.
    property string themeMessage: ""
    property bool applyingTheme: false
    property bool themeReady: false
    readonly property string themeAppearanceJson: JSON.stringify(currentThemeAppearance())
    onThemeAppearanceJsonChanged: if (themeReady && !applyingTheme) appliedThemeId = ""
    function currentThemeAppearance() {
        var background
        if (pictured) {
            background = {kind:"image",image:wallpaper,placement:backgroundPlacement}
        } else {
            var stops = backgroundMode === "Custom color" && customGradient ? gradientStops.slice().sort(function(a,b){return a.position-b.position})
                : [{color:backgroundMode === "Custom color" ? customColorStart.toString() : backgroundColor.toString(),position:0},
                   {color:backgroundMode === "Custom color" ? customColorStart.toString() : backgroundColor.toString(),position:1}]
            background = {kind:"gradient",stops:stops,angle:customGradientAngle}
        }
        var material = glassTuning.parameters()
        delete material.reducedMotion; delete material.reducedTransparency
        delete material.increaseContrast; delete material.reduceBrightEffects
        return {mode:appearanceMode === "Auto" ? (darkMode ? "Dark" : "Light") : appearanceMode,
            accent:Qt.rgba(chosenAccent.r,chosenAccent.g,chosenAccent.b,1).toString(),background:background,glass:material,cat:themeCat}
    }
    // The theme sheet shows it itself: it would cover the notice.
    function themeFailed(reason) { themeMessage = reason; if (!themeLibraryPopup.shown) notify(tr("Themes"), reason) }
    function applyTheme(document) {
        if (!document || !document.appearance) return
        applyingTheme = true
        try {
            var look = document.appearance, background = look.background
            var wallpaper = background.kind === "image" ? themeStore.wallpaperForTheme(document.id) : ""
            if (background.kind === "image" && !wallpaper.length) { themeFailed(themeStore.error); return }
            var parameters = Object.assign({}, look.glass)
            // Theme authors cannot override the recipient's accessibility choices.
            parameters.reducedMotion = glassTuning.reducedMotion
            parameters.reducedTransparency = glassTuning.reducedTransparency
            parameters.increaseContrast = glassTuning.increaseContrast
            parameters.reduceBrightEffects = glassTuning.reduceBrightEffects
            // A chosen Liquid Glass preset (Settings › Liquid Glass) stays put.
            // A theme saved without Liquid Glass (an empty object) leaves it as it is too.
            if (!glassPresetLocked && look.glass && Object.keys(look.glass).length > 0) glassTuning.apply(parameters)
            appearanceMode = look.mode
            themeCat = look.cat || ""
            customAccent = look.accent; themeChoice = "Custom"
            if (background.kind === "image") {
                backgroundImage = wallpaper; backgroundPlacement = background.placement; backgroundMode = "Custom"
            } else {
                gradientStopsJson = JSON.stringify(background.stops)
                customColorStart = background.stops[0].color
                customColorEnd = background.stops[background.stops.length-1].color
                customGradientAngle = background.angle; customGradient = true; backgroundMode = "Custom color"
            }
            appliedThemeId = document.id
            themeMessage = ""
        } catch (e) { themeFailed(e.message) }
        finally { applyingTheme = false }
    }
    FileDialog {
        id: themeImportDialog; title: appRoot.tr("Import theme")
        nameFilters: [appRoot.tr("Vitra themes (*.vitra-theme.json *.json)")]
        onAccepted: {
            var imported = themeStore.importTheme(selectedFile)
            if (imported.id) { themeLibraryPopup.get().selectedId = imported.id; appRoot.themeMessage = "" }
            else appRoot.themeFailed(themeStore.error)
        }
    }
    FileDialog {
        id: themeExportDialog; title: appRoot.tr("Export theme"); fileMode: FileDialog.SaveFile
        defaultSuffix: "vitra-theme.json"
        nameFilters: [appRoot.tr("Vitra themes (*.vitra-theme.json *.json)")]
        property string themeId: ""
        onAccepted: if (themeStore.exportTheme(themeId,selectedFile)) appRoot.themeMessage = ""; else appRoot.themeFailed(themeStore.error)
    }
    property color ink: darkMode ? "#F7FAFF" : "#172333"
    property color muted: darkMode ? "#AAB8CC" : "#58697D"
    // Secondary text on glass the pages scroll under: stronger than on a plain page.
    readonly property color glassMuted: darkMode ? "#CBD5E4" : "#435367"
    // On the bars' glass (Download toolbar) in light: black, as the iPad's labels. That
    // glass goes down to a mid grey over dark cards, where the slate inks were lost.
    readonly property color barInk: darkMode ? ink : "#000000"
    readonly property color barMuted: darkMode ? glassMuted : "#1C1C1E"
    property color glass: ultra ? popupSurface : darkMode ? "#A82A394D" : "#D9F6FAFF"
    property color glassStrong: ultra ? popupSurface : darkMode ? "#CC30465E" : "#ECF8FBFF"
    property color glassSoft: ultra ? popupSurface : darkMode ? "#84334660" : "#DCEEF7FF"
    property color outline: ultra ? (darkMode ? "#24FFFFFF" : "#1F000000") : darkMode ? "#65E5F5FF" : "#8095B5CD"
    // AppKit's hairline around panes and controls (Windows; AppKit draws its own).
    // Glass samples the page, which lies under any popup: inside one it would
    // show the page straight through the popup. Popups are solid instead.
    readonly property color popupSurface: darkMode ? "#2B2B2B" : "#F6F6F6"
    function insidePopup(item) {
        for (; item; item = item.parent)
            if (String(item).indexOf("QQuickPopupItem") === 0) return true
        return false
    }
    // A popup whose see-through MenuPanel is its surface, not the solid one.
    function insideMenuPanel(item) {
        for (; item; item = item.parent)
            if (item.objectName === "menuPanelContent") return true
        return false
    }
    readonly property color hairline: !customWindowChrome ? "transparent" : darkMode ? "#22FFFFFF" : "#14000000"
    property string themeChoice: "System"
    property color customAccent: "#8B5CF6"
    property color systemAccent: "#0A84FF"
    readonly property var themePalette: ({Blue:"#0A84FF",Purple:"#BF5AF2",Pink:"#FF375F",Red:"#FF453A",Orange:"#FF9F0A",Yellow:"#FFD60A",Green:"#30D158"})
    readonly property color autoAccent: themeChoice!=="Auto"?systemAccent:pictured?pictureTintShown:backgroundMode==="Custom color"?(customGradient?gradientStops[Math.floor(gradientStops.length/2)].color:customColorStart):systemAccent
    readonly property color chosenAccent: themeChoice === "Auto" ? autoAccent : themeChoice === "System" ? systemAccent : themeChoice === "Custom" ? customAccent : (themePalette[themeChoice] || systemAccent)
    function readableAccent(value) {
        function luminance(r,g,b) {
            function linear(v) {return v<=0.04045?v/12.92:Math.pow((v+0.055)/1.055,2.4)}
            return 0.2126*linear(r)+0.7152*linear(g)+0.0722*linear(b)
        }
        var background=darkMode?luminance(30/255,30/255,30/255):1
        var r=value.r,g=value.g,b=value.b
        for(var i=0;i<=32;i++) {
            var l=luminance(r,g,b)
            if((Math.max(l,background)+0.05)/(Math.min(l,background)+0.05)>=3)break
            var t=(i+1)/32, target=darkMode?1:0
            r=value.r+(target-value.r)*t;g=value.g+(target-value.g)*t;b=value.b+(target-value.b)*t
        }
        return Qt.rgba(r,g,b,1)
    }
    readonly property color accent: readableAccent(chosenAccent)
    readonly property color accentButtonText: {
        function linear(v) { return v <= 0.04045 ? v/12.92 : Math.pow((v+0.055)/1.055,2.4) }
        var luminance=0.2126*linear(accent.r)+0.7152*linear(accent.g)+0.0722*linear(accent.b)
        // White, as on macOS and in Glisse; dark only on accents too light for it.
        return luminance > 0.5 ? "#101820" : "white"
    }
    // Accent for text and symbols on dark glass: deep accents (purple, navy)
    // read as dim there, so dark mode mixes in white.
    readonly property color accentLabel: darkMode ? Qt.tint(accent, "#8CFFFFFF") : accent
    // Flat Windows button fill (buttons, pop-up buttons, round glyph buttons).
    readonly property color fieldFill: darkMode ? "#14FFFFFF" : "#66FFFFFF"
    // macOS pop-up button: the same plate as a button's.
    function selectFill(down, hovered) {
        return buttonFill(down, hovered)
    }
    // Fills of Glisse's buttons in a dialog.
    function buttonFill(down, hovered) {
        return darkMode ? (down ? "#4DFFFFFF" : hovered ? "#3DFFFFFF" : "#26FFFFFF")
                        : (down ? "#3D000000" : hovered ? "#2B000000" : "#1A000000")
    }
    function primaryFill(down, hovered) {
        return down ? Qt.tint(accent, "#26000000") : hovered ? Qt.tint(accent, "#1FFFFFFF") : accent
    }
    readonly property color buttonText: ink
    // Settings › Appearance: switches turn on in the accent colour (macOS)
    // instead of green (iOS).
    property bool accentSwitches: true
    // Settings › Canvas: strength of the instance cards' ambient glow
    // (0 turns it off and skips its blur).
    property real cardGlow: 0.85
    // Settings › Layout: default strength of a card's Liquid Glass tint, and
    // of the dark shade under card captions (1 = the original).
    property real cardGlassTintOpacity: 0.6
    property real cardCaptionShade: 1
    // Settings › Layout: an accent glow under selected cards.
    property bool selectionGlow: true
    // Settings › Layout: shadow behind text standing on the wallpaper.
    property real textShadow: 0.85
    // Settings › Layout: how far a selected card lifts (0.03 = 103%).
    property real selectionLift: 0.03
    // Settings › Layout › Card glass (LiquidGlass.cardStyle).
    property real cardGlassFrost: 0.75
    property real cardGlassDimming: 0.4
    property real cardGlassCaption: 0.3
    // Radius in px of the wider blur (the card glass's softness).
    property real cardGlassBlur: 22
    // Settings panes and the sidebar share the cards' frost, dimming and
    // blur (no caption contrast: that is for a card's name).
    // Glass with labels on it that the pages scroll under (navigation bar, launch bar,
    // Download toolbar): the iPad's playback bar, clear but with its brightness squeezed
    // so that the labels can be read over anything (liquidglass.frag, playbackGlass).
    // Light: the iPad's top bar is the playback bar's glass unchanged (recording of
    // 2026-12-12, 1..6 of 255 apart), so it takes the launch bar's style.
    readonly property vector4d textGlassStyle: Qt.vector4d(1, 0, darkMode ? -1 : -2, cardGlassBlur > 0.5 ? 1 : 0)
    // With the playback bar's edge light too (launch bar).
    readonly property vector4d launchBarStyle: Qt.vector4d(1, 0, -2, cardGlassBlur > 0.5 ? 1 : 0)
    readonly property vector4d panelGlassStyle: Qt.vector4d(cardGlassFrost, cardGlassDimming, 0, cardGlassBlur)
    // Settings › Appearance: macOS 27 system font (SF Pro) when installed; on Windows
    // the Apple-style font shipped with the launcher (InterfaceFont.h).
    // Read by Frontend.cpp at startup; the change applies after a restart.
    property bool useSystemFont: false
    // Settings › Appearance › Bold text (Apple's accessibility setting): every label at
    // least bold, at once. GlassText reads it from its window; controls take the font.
    property bool boldText: false
    // Sidebar and sidebar-toggle icons, as the iPad's: a lighter stroke, and a heavier one with
    // Bold text (Windows stand-ins assets/symbols/<name>.sb.svg and .sb.bold.svg; SF Symbols on macOS).
    function sidebarSymbol(name) {
        if (Qt.platform.os === "osx") return name === "sidebar.collapse" ? "menubar.rectangle" : name
        return name + (boldText ? ".sb.bold" : ".sb")
    }
    readonly property var downloadCategorySymbols: ({ "Versions": "cube", "Mods": "puzzlepiece", "Shaders": "sun.max", "Resource packs": "paintpalette", "Modpacks": "shippingbox" })
    // The Download page's pictures stay for a while after it is left, so it is whole at once on
    // the way back.
    property bool downloadPicturesKept: false
    Timer { interval: 60000; running: appRoot.activePage !== "Download"; onTriggered: appRoot.downloadPicturesKept = false }
    font.weight: boldText ? Font.Bold : Qt.application.font.weight
    // Windows HDR output (HdrOutput.h): the swap chain is chosen at startup;
    // the SDR curve applies immediately. Absent in tests and on other systems.
    readonly property var hdrState: typeof hdrOutput !== "undefined" ? hdrOutput : null
    property bool hdrOutputEnabled: true
    property bool hdrGamma22: true
    onHdrGamma22Changed: if (hdrState) hdrState.gamma22 = hdrGamma22
    readonly property string systemFontFamily: {
        var revision = prismBridge.interfaceFontInstalling // the files arrive while it runs
        return prismBridge.systemFontFamily()
    }
    onAccentChanged: { if (tintStep < 1) return; macWindowMetrics.setThemeAccent(accent.toString()); prismBridge.setWidgetStyle(accent.toString(), darkMode); sidebarMaterialSignature=""; if(appRoot)appRoot.queueSidebarMaterials() }
    property bool sidebarGuideSeen: false
    property int sidebarGuideStep: 0
    function showSidebarGuide() { sidebarGuideStep=0; sidebarGuideSeen=false; sidebarMode=true; launchShowsEditor=false; activePage="Launch" }

    property bool smartLayout: true
    property bool quickCards: true
    // Settings › Appearance (Windows): the Spotlight-style download search field,
    // whose buttons take the place of the category row, so the toolbar is one
    // row; off, or with the sidebar open (categories under Download), as before.
    property bool spotlightSearch: true
    // Settings › Appearance: the categories (Versions, Mods, ...) as one drop-down menu
    // in the toolbar row instead of buttons. Off by default.
    property bool downloadCategoryMenu: false
    // Settings › Appearance: the download list as cards (icon full height on the left,
    // the rest tinted from it; on by default) or as rows; the Download page's top-right
    // button flips it too. Either way Comfortable or Compact (downloadListStyle).
    property bool downloadCards: true
    property string downloadListStyle: "Comfortable"
    // Settings › Download page: the cards' corners (0 square … 32), size and gap (times the
    // style's own), rows of cards per section (0: Popular and the like two, the rest one)
    // and whether they show the project's summary.
    property real downloadCardRadius: 26
    property real downloadCardScale: 1
    property real downloadCardGap: 16
    property int downloadShelfRows: 0
    property bool downloadCardSummary: true
    // Earlier builds kept Cards in downloadListStyle and the row density it came from
    // in downloadRowStyle: a saved "Cards" turns into the switch and that density.
    property string downloadRowStyle: "Comfortable"
    onDownloadListStyleChanged: if (downloadListStyle !== "Comfortable" && downloadListStyle !== "Compact") {
        if (downloadListStyle === "Cards") downloadCards = true
        downloadListStyle = downloadRowStyle === "Compact" ? "Compact" : "Comfortable"
    }
    function toggleDownloadCards() { downloadCards = !downloadCards }
    readonly property bool downloadCardOptions: downloadCards && !macWindowMetrics.nativeGlassDock
    readonly property bool downloadCategoryMenuShown: downloadCategoryMenu && !sidebarDownloadCategories
    readonly property bool spotlightDownloadSearch: customWindowChrome && spotlightSearch && !sidebarDownloadCategories && !downloadCategoryMenu
    // With the setting on, Refresh is a round glass button either way.
    readonly property bool roundDownloadRefresh: customWindowChrome && spotlightSearch
    property int globalMemoryMiB: 4096
    property var systemMemory: ({})
    readonly property int memoryLimitMiB: systemMemory.totalMiB > 0 ? Math.max(0, Math.floor(systemMemory.totalMiB - systemMemory.usedMiB)) : 0
    function clampMemory(value) { return Math.max(Math.min(512, memoryLimitMiB), Math.min(memoryLimitMiB, Math.round(Number(value) || 4096))) }
    function effectiveMemoryMiB(key) {
        if(key===editingInstanceKey && coreEditing && editingMetadata.memoryMiB)return Number(editingMetadata.memoryMiB)
        var meta = cardMetadata[key] || ({})
        return clampMemory(meta.useDefaultMemory !== false ? globalMemoryMiB : (meta.memoryMiB || globalMemoryMiB))
    }
    readonly property string memoryStatus: systemMemory.totalMiB > 0 ?
        appRoot.tr("System: ") + (systemMemory.totalMiB / 1024).toFixed(1) + appRoot.tr(" GiB total · ") + (systemMemory.usedMiB / 1024).toFixed(1) + appRoot.tr(" GiB used · ") + (memoryLimitMiB / 1024).toFixed(1) + appRoot.tr(" GiB available") : appRoot.tr("System memory unavailable")
    // Shown in Settings and the instance editor only: read once at the start, then while one of
    // them is on the screen. A new value redraws the page, so not for every few megabytes.
    function readSystemMemory() {
        var now = macWindowMetrics.systemMemory()
        if (now.totalMiB !== systemMemory.totalMiB || Math.abs(now.usedMiB - systemMemory.usedMiB) >= 64) systemMemory = now
        if (macNativeGlue) systemAccent = macWindowMetrics.systemAccentColor()
    }
    Timer { interval: 2000; repeat: true; triggeredOnStart: true
        running: appRoot.macNativeGlue || ((appRoot.activePage === "Settings" || appRoot.activePage === "Instance")
                                           && appRoot.visibility !== Window.Minimized && appRoot.visibility !== Window.Hidden)
        onTriggered: appRoot.readSystemMemory()
    }
    property real glassOpacity: 0.72
    // Instance picker fan: blur and shadow behind it (Settings › Layout).
    property real pickerBlurAmount: 0.8
    property real pickerShadowAmount: 0.5
    // Settings: a straight column instead of the Dock's arc.
    property bool pickerVertical: false
    // Windows renders the surfaces that macOS draws with NSGlassEffectView
    // through Glass Lab's LiquidGlass.qml; parameters use the lab's JSON format.
    GlassTuning { id: glassTuning }
    readonly property bool liquidGlass: Qt.platform.os === "windows" && !ultra && glassTuning.glassEnabled
    property string glassTuningStatus: ""
    // Liquid Glass presets (Settings › Liquid Glass): named parameter sets kept
    // apart from themes. While a preset or "Keep current" is chosen, applying a
    // theme leaves the Liquid Glass parameters as they are.
    property string glassPresetsJson: "[]"
    readonly property var glassPresets: { try { var v = JSON.parse(glassPresetsJson); return Array.isArray(v) ? v : [] } catch (e) { return [] } }
    // "" follows the theme, "custom" keeps the current values, anything else
    // is the name of a saved preset (its edits are saved into it).
    property string glassPresetChoice: ""
    readonly property bool glassPresetLocked: glassPresetChoice.length > 0
    property bool applyingGlassPreset: false
    readonly property var glassAccessibilityKeys: ["reducedMotion", "reducedTransparency", "increaseContrast", "reduceBrightEffects"]
    function glassPresetIndex(name) {
        if (name === "custom") return -1 // "Keep current", never a preset.
        for (var i = 0; i < glassPresets.length; ++i) if (glassPresets[i].name === name) return i
        return -1
    }
    function currentGlassPresetParameters() {
        var p = glassTuning.parameters()
        glassAccessibilityKeys.forEach(function(k) { delete p[k] })
        return p
    }
    function chooseGlassPreset(choice) {
        if (choice !== "" && choice !== "custom") {
            var i = glassPresetIndex(choice)
            if (i < 0) return
            var p = Object.assign({}, glassPresets[i].parameters)
            // Accessibility switches belong to this computer, not the preset.
            glassAccessibilityKeys.forEach(function(k) { p[k] = glassTuning[k] })
            applyingGlassPreset = true
            try { glassTuning.apply(p) } catch (e) { glassTuningStatus = e.message; applyingGlassPreset = false; return }
            applyingGlassPreset = false
        }
        glassPresetChoice = choice
    }
    function saveGlassPreset(name) {
        name = name.trim()
        if (!name.length) return
        var list = glassPresets.slice(), entry = {name: name, parameters: currentGlassPresetParameters()}
        var i = glassPresetIndex(name)
        if (i >= 0) list[i] = entry; else list.push(entry)
        glassPresetsJson = JSON.stringify(list)
        glassPresetChoice = name
    }
    function deleteGlassPreset(name) {
        glassPresetsJson = JSON.stringify(glassPresets.filter(function(p) { return p.name !== name }))
        if (glassPresetChoice === name) glassPresetChoice = "custom"
    }
    // Edits made while a saved preset is chosen go into that preset.
    Connections {
        target: glassTuning
        function onSerializedChanged() {
            if (appRoot.applyingGlassPreset || !glassTuning.loaded) return
            var i = appRoot.glassPresetIndex(appRoot.glassPresetChoice)
            if (i < 0) return
            var list = appRoot.glassPresets.slice()
            list[i] = {name: list[i].name, parameters: appRoot.currentGlassPresetParameters()}
            var json = JSON.stringify(list)
            if (json !== appRoot.glassPresetsJson) appRoot.glassPresetsJson = json
        }
    }
    // Settings › Liquid Glass: hides the tuning only, the values stay applied.
    property bool glassSettingsVisible: false
    // Settings › Home cards › Advanced settings: the same for the cards.
    property bool cardTuningVisible: false
    // Settings › Liquid Glass › Performance mode (Windows), for weaker GPUs:
    // the navigation bar and the launch bar keep Liquid Glass; every other
    // glass surface becomes plain frosted glass (LiquidGlass.lite), and the
    // backdrop captures are taken at 1x with their blur run at half size.
    property bool performanceMode: false
    readonly property bool showGlassSettings: Qt.platform.os === "windows" && !ultra && (glassSettingsVisible || !glassTuning.glassEnabled)
    // The Glass Lab's sliders, in its order. Ranges come from GlassTuning.
    readonly property var glassParameterGroups: [
        { caption: "Glass material", tile: "#BF5AF2", symbol: "sparkles", parameters: [
            { key: "refraction", title: "Lens depth", step: 0.01 },
            { key: "glare", title: "Reflection strength", step: 0.01 },
            { key: "density", title: "Material density", step: 0.01 },
            { key: "strokeWidth", title: "Stroke width", step: 0.1, unit: " pt" },
            { key: "strokeOpacity", title: "Stroke darkness", step: 0.01 } ] },
        // Only with "Reflection does not follow the pointer"; 1 = the macOS look.
        { caption: "Fixed reflection", tile: "#FFD60A", symbol: "sparkles", parameters: [
            { key: "staticTopLight", title: "Top highlight", step: 0.01 },
            { key: "staticBottomLight", title: "Bottom highlight", step: 0.01 },
            { key: "staticBottomGlow", title: "Bottom glow", step: 0.01 } ] },
        { caption: "Optics and blur", tile: "#0A84FF", symbol: "circle.lefthalf.filled", parameters: [
            { key: "refractiveIndex", title: "Refractive index", step: 0.01 },
            { key: "bevelWidth", title: "Lens edge width", step: 1, unit: " pt" },
            { key: "dispersion", title: "Dispersion", step: 0.005 },
            { key: "magnification", title: "Backdrop magnification", step: 0.01 },
            { key: "blurSpread", title: "Pre-blur range", step: 0.01 } ] },
        { caption: "Lighting and color", tile: "#FF9F0A", symbol: "paintpalette", parameters: [
            { key: "saturation", title: "Backdrop saturation", step: 0.01 },
            { key: "glassLift", title: "Dark glass lift", step: 0.01 },
            { key: "fresnelAmount", title: "Fresnel edge reflection", step: 0.01 },
            { key: "specularAmount", title: "Specular highlight", step: 0.01 },
            { key: "edgeAmount", title: "Outline highlight", step: 0.01 },
            { key: "shadowAmount", title: "Shadow strength", step: 0.01 },
            { key: "lightAngle", title: "Light direction", step: 1, unit: "°" } ] },
        { caption: "Interaction", tile: "#30D158", symbol: "sparkles", parameters: [
            { key: "interactionStrength", title: "Pointer and press strength", step: 0.01 },
            { key: "interactionRadius", title: "Interaction radius", step: 1, unit: " pt" },
            { key: "responseTime", title: "Pointer follow delay", step: 5, unit: " ms" } ] }
    ]
    readonly property var glassAccessibilityFlags: [
        { key: "reducedMotion", title: "Reduce motion" },
        { key: "reducedTransparency", title: "Reduce transparency" },
        { key: "reduceBrightEffects", title: "Reduce bright effects" },
        { key: "increaseContrast", title: "Increase contrast" }
    ]
    function importGlassTuning() {
        var choice = glassPresetChoice
        try {
            var parameters = JSON.parse(macWindowMetrics.clipboardText())
            // The accessibility switches belong to this computer, and a chosen preset keeps its own values.
            if (parameters && typeof parameters === "object") glassAccessibilityKeys.forEach(function(k) { parameters[k] = glassTuning[k] })
            if (glassPresetIndex(choice) >= 0) glassPresetChoice = "custom"
            glassTuning.apply(parameters)
            glassTuningStatus = appRoot.tr("Applied Glass Lab parameters from the clipboard")
        } catch (e) {
            glassPresetChoice = choice
            glassTuningStatus = appRoot.tr("Clipboard does not contain Glass Lab parameters: ") + e.message
        }
    }
    onGlassOpacityChanged: macWindowMetrics.setGlassStrength(glassOpacity)
    onDarkModeChanged: { macWindowMetrics.setGlassStrength(glassOpacity); prismBridge.setWidgetStyle(accent.toString(), darkMode); sidebarMaterialSignature = ""; appRoot.queueSidebarMaterials() }
    Connections { target: Qt.styleHints
        function onColorSchemeChanged() {
            Qt.callLater(function() { macWindowMetrics.setGlassStrength(appRoot.glassOpacity); appRoot.sidebarMaterialSignature=""; appRoot.queueSidebarMaterials() })
        }
    }
    readonly property color materialTint: ultra ? popupSurface : darkMode ? Qt.rgba(0.11, 0.23, 0.31, glassOpacity) : Qt.rgba(0.94, 0.98, 1.0, glassOpacity)
    property bool autoSelect: true
    property string sortMode: "Smart"
    property string selectedId: ""
    // The instance search on Launch. Nothing shows a search whose pane is closed, so it ends with it.
    property string searchText: ""
    property bool searchExpanded: false
    onSearchExpandedChanged: if (!searchExpanded) { searchText = ""; searchDock.searchInput.focus = false }
    // Where the canvas was before a search, which moves it to what it finds (settleCanvas).
    property var panBeforeSearch: null
    onSearchTextChanged: if (searchText.length && !panBeforeSearch) panBeforeSearch = Qt.point(panX, panY)
    property bool sidebarMode: false
    property bool instancePickerOpen: false
    readonly property color navigationText: darkMode ? "#FAFBFF" : "#000000"
    readonly property color navigationSelectedText: darkMode ? "#FFFFFF" : "#050505"
    property var selectedCardKeys: []
    property string selectionAnchor: ""
    // Quick Download cards the user has deleted, by key. Showing the cards again brings them back.
    property var deletedQuickCards: []
    // The instances' own records come from their folders (CardStore.h).
    readonly property var cardMetadata: cardStore.records
    // The instance editor's state (pages/EditorState.qml), under the names the rest of the interface uses.
    EditorState { id: editor }
    property alias editingInstanceKey: editor.instanceKey
    property alias coreEditing: editor.core
    property alias editingMetadata: editor.details
    property alias editorTab: editor.tab
    property alias logKeepUpdating: editor.logKeepUpdating
    property alias logWrapLines: editor.logWrapLines
    function editInstance(key,tab) { editor.open(key,tab) }
    // Instances that receive the picture chosen in cardBackgroundDialog.
    property var pendingBackgroundKeys: []
    function chooseBackgroundFor(keys) { pendingBackgroundKeys=keys.slice(); cardBackgroundDialog.open() }
    // The look of one or more cards: every record is written once, and the cards are told once.
    // Quick Download cards have none.
    function updateCards(keys,values) { cardStore.updateMany(keys.filter(function(k){return k.indexOf("prism:")===0}),values) }
    function setArtworkPlacementFor(keys,patch) { updateCards(keys,placementValues(patch)) }
    function artworkPlacementMatches(keys,patch) {
        return keys.length>0 && keys.every(function(k){ var p=artworkPlacement(k); return Object.keys(patch).every(function(f){ return p[f]===patch[f] }) })
    }
    function artworkPlacementIs(keys,field,value) {
        return keys.length>0 && keys.every(function(k){ return artworkPlacement(k)[field]===value })
    }
    function removeBackgrounds(keys) {
        updateCards(keys,Object.assign({background:""},placementValues({fit:"fill",scale:1,x:0,y:0,color:""})))
    }
    // The card back to its loader's own icon (Fabric's for Fabric, NeoForge's for
    // NeoForge, the grass block for vanilla): no picture, the automatic colour behind
    // the icon, no glass tint, default placement.
    function isDefaultCardArt(key) {
        var meta=cardMetadata[key]||{}, p=artworkPlacement(key)
        return !meta.background && p.iconFill==="" && p.glassTint==="" && p.tintOpacity<0 && p.color===""
               && p.fit==="fill" && p.scale===1 && p.x===0 && p.y===0
    }
    function restoreDefaultCardArt(keys) {
        updateCards(keys,Object.assign({background:""},placementValues({fit:"fill",scale:1,x:0,y:0,color:"",iconFill:"",glassTint:"",tintOpacity:-1})))
    }
    function instanceRecord(key) {
        for(var i=0;i<instances.count;i++)if(instances.get(i).key===key)return instances.get(i)
        return null
    }
    function instanceRecords() { var records=[];for(var i=0;i<instances.count;i++)records.push(JSON.parse(JSON.stringify(instances.get(i))));return records }
    function selectCanvasCard(card,modifiers,rangeCards) {
        var keys=(rangeCards || sortedCards).map(function(c){return c.key})
        if((modifiers & Qt.ShiftModifier) && keys.indexOf(selectionAnchor)>=0 && keys.indexOf(card.key)>=0) {
            var a=keys.indexOf(selectionAnchor),b=keys.indexOf(card.key)
            selectedCardKeys=keys.slice(Math.min(a,b),Math.max(a,b)+1)
        } else {
            selectedCardKeys=InstanceData.select(selectedCardKeys,card.key,!!(modifiers & (Qt.ControlModifier|Qt.MetaModifier)))
            selectionAnchor=card.key
        }
        chooseCard(card,true)
    }
    function openCardMenu(card,x,y) {
        if(card.pin){openPinMenu(card,x,y);return}
        if(selectedCardKeys.indexOf(card.key)<0)selectedCardKeys=[card.key]
        var menu=cardContextMenu.get()
        menu.contextKeys=selectedCardKeys.filter(function(key){return key.indexOf("pin:")!==0})
        accountMenuOpen=false
        menu.show(x,y)
    }
    // Real copies of the instances, one after the other; each reports back through
    // onInstanceCopied. Quick Download cards have nothing to copy.
    // Where the menu of an item goes that was not asked for with the mouse: beside it, where there is room.
    function besideItem(item) {
        var at=item.mapToItem(contentItem,0,0),end=item.mapToItem(contentItem,item.width,item.height),room=262
        return Qt.point(end.x+10+room<width ? end.x+10 : at.x-10-room>0 ? at.x-10-250 : Math.max(8,(at.x+end.x-250)/2), Math.max(12,at.y))
    }
    function duplicateCards(keys) { prismBridge.duplicateInstances(keys.filter(function(key){return key.indexOf("prism:")===0})) }
    // A copy goes where its original is: the same groups, right behind it in the own order.
    function placeCopy(source,copy) {
        instanceGroupsJson=JSON.stringify(instanceGroups.map(function(g){
            return g.keys.indexOf(source)<0 || g.keys.indexOf(copy)>=0 ? g : Object.assign({},g,{keys:g.keys.concat([copy])})
        }))
        var at=customInstanceOrder.indexOf(source)
        if(at>=0 && customInstanceOrder.indexOf(copy)<0) {
            var order=customInstanceOrder.slice();order.splice(at+1,0,copy);customInstanceOrder=order
        }
    }
    function setInstanceMetadata(key,patch) {
        if(key.indexOf("prism:")!==0)return
        var settings={},visual={}
        Object.keys(patch).forEach(function(name){if(["notes","javaPath","javaArgs","memoryMiB","useDefaultMemory","useDefaultOptions"].indexOf(name)>=0)settings[name]=patch[name];else visual[name]=patch[name]})
        if(Object.keys(settings).length)editor.write(key,settings)
        if(Object.keys(visual).length)cardStore.update(key,visual)
    }
    // How an instance's card picture is placed (CardArtwork): fill mode,
    // scale, offset from the centre and the colour behind it.
    function artworkPlacement(key) {
        var meta=cardMetadata[key]||{}
        // Earlier builds kept the glass tint in iconFill ("glass-accent", "glass-icon").
        var fill=meta.iconFill||"", legacyTint=fill==="glass-accent"?"accent":fill==="glass-icon"?"artwork":""
        return {fit:meta.backgroundFit||"fill",scale:meta.backgroundScale===undefined?1:meta.backgroundScale,
                x:meta.backgroundX||0,y:meta.backgroundY||0,color:meta.backgroundColor||"",
                // Behind a built-in loader icon (no picture): "" automatic tint,
                // "transparent", "glass" or a colour.
                iconFill:fill.indexOf("glass")===0?"glass":fill,
                // A Liquid Glass base (icon or picture): "" clear, "accent" the
                // theme colour, "artwork" the icon's or picture's colour; and
                // its strength, -1 = Settings › Layout › Card glass tint.
                glassTint:meta.glassTint!==undefined?meta.glassTint:legacyTint,
                tintOpacity:meta.glassTintOpacity===undefined?-1:meta.glassTintOpacity}
    }
    function setArtworkPlacement(key,patch) { setArtworkPlacementFor([key],patch) }
    // A placement as the record keeps it.
    function placementValues(patch) {
        var next={}
        if(patch.fit!==undefined)next.backgroundFit=patch.fit
        if(patch.scale!==undefined)next.backgroundScale=Math.max(0.1,Math.min(4,patch.scale))
        if(patch.x!==undefined)next.backgroundX=Math.max(-1,Math.min(1,patch.x))
        if(patch.y!==undefined)next.backgroundY=Math.max(-1,Math.min(1,patch.y))
        if(patch.color!==undefined)next.backgroundColor=patch.color
        if(patch.iconFill!==undefined)next.iconFill=patch.iconFill
        if(patch.glassTint!==undefined)next.glassTint=patch.glassTint
        if(patch.tintOpacity!==undefined)next.glassTintOpacity=patch.tintOpacity<0?-1:Math.max(0.05,Math.min(1,patch.tintOpacity))
        return next
    }
    function moveCardsToGroup(keys,id) {
        var groups=instanceGroups
        keys.forEach(function(key){groups=CanvasLayout.assignGroup(groups,key,id)})
        instanceGroupsJson=JSON.stringify(groups);groupedLayoutEnabled=true;groupingMethod="Custom"
    }
    FileDialog {
        id: defaultOptionsDialog
        title: appRoot.tr("Choose options.txt")
        nameFilters: [appRoot.tr("Minecraft options (options*.txt)"), appRoot.tr("Text files (*.txt)")]
        onAccepted: appRoot.setCore("DefaultOptionsFile", prismBridge.localFilePath(selectedFile))
    }
    FileDialog {
        id: cardBackgroundDialog
        title: appRoot.tr("Choose instance background")
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.bmp)"]
        // The instance keeps a copy in its folder (it survives moving the original and
        // goes along when shared).
        onAccepted: {
            var keys=appRoot.pendingBackgroundKeys.filter(function(key){return key.indexOf("prism:")===0})
            appRoot.pendingBackgroundKeys=[]
            if(keys.length && !cardStore.setPictures(keys,selectedFile))appRoot.notify(appRoot.tr("Background"),appRoot.tr("Choose a PNG, JPG, WebP or BMP picture up to 16 MB."))
        }
        onRejected: appRoot.pendingBackgroundKeys=[]
    }
    property string collapsedInstanceGroupsJson: "[]"
    readonly property var collapsedInstanceGroups: readJson(collapsedInstanceGroupsJson,[])
    // The sidebar's rows: group headers and instances, by key.
    readonly property var sidebarRows: InstanceData.sidebarRows(sortedCards.map(function(c){return {key:c.key,installed:c.installed}}),effectiveInstanceGroups,collapsedInstanceGroups,hasInstanceGroups)
    readonly property var sidebarHeaders: { var map={}; sidebarRows.forEach(function(r){if(r.type==="header")map[r.key]=r}); return map }
    // Only automatic groups have names of the launcher's own.
    function groupTitle(id,name) { return groupingMethod!=="Custom" || id==="ungrouped" || id==="pins" ? tr(name) : name }
    function toggleSidebarGroup(id) {
        var ids=collapsedInstanceGroups.slice(),i=ids.indexOf(id)
        if(i<0)ids.push(id);else ids.splice(i,1)
        collapsedInstanceGroupsJson=JSON.stringify(ids)
    }
    // Order matches the editor's StackLayout pages.
    readonly property var editorTabs: ["Overview","Minecraft Log","Version","Background","Mods","Resource Packs","Shader Packs","Notes","Worlds","Servers","Screenshots","Settings","Other Logs"]
    // Where the files chosen in editorAssetsDialog go, whatever is shown by then.
    property string editorAssetBucket: "mods"
    property string editorAssetKey: ""
    property string exportPayload: ""
    property var deletionKeys: []
    function exportSelection(keys) {
        var records=instanceRecords().filter(function(r){return keys.indexOf(r.key)>=0}), metadata={}
        keys.forEach(function(key){metadata[key]=cardMetadata[key]||{}})
        return JSON.stringify({format:"ProjectGlass-instance-config",version:1,instances:records,metadata:metadata},null,2)
    }
    function showInstanceFolder(key) { if(key.indexOf("prism:")===0)prismBridge.openInstance(key) }
    function requestExport(keys,modsOnly) {
        if(modsOnly){prismBridge.requestModList(keys);return} // The dialog opens in onModListReady.
        exportPayload=exportSelection(keys)
        exportConfigDialog.nameFilters=["Instance configuration (*.json)"]
        exportConfigDialog.open()
    }
    // Installed instances go to the recycle bin with everything in them; a Quick Download
    // card is only put away.
    function deleteInstances(keys) {
        editor.flush()
        var gone=keys.filter(function(key){return key.indexOf("prism:")!==0 || prismBridge.trashInstance(key)})
        if(gone.length<keys.length)notify(tr("Delete"),prismBridge.status)
        if(!gone.length)return
        deletedQuickCards=deletedQuickCards.concat(gone.filter(function(key){return key.indexOf("prism:")!==0 && deletedQuickCards.indexOf(key)<0}))
        trashedKeys=trashedKeys.concat(gone)
        forgetTrashedCards()
        if(gone.indexOf(editingInstanceKey)>=0){editingInstanceKey="";if(activePage==="Instance")activePage="Launch"}
        selectedCardKeys=[]
        if(gone.indexOf(selectedId)>=0) {
            var next=sortedCards.filter(function(c){return c.installed && gone.indexOf(c.key)<0})[0]
            if(next)chooseCard(next)
        }
    }
    // Deleted cards that may still be shown: the core lists an instance until its folder's watcher
    // reports it gone. Their group, place and size go with them, not before, or the card jumped.
    property var trashedKeys: []
    function forgetTrashedCards() {
        var gone=trashedKeys.filter(function(key){var r=instanceRecord(key);return !r || !r.installed})
        if(!gone.length)return
        trashedKeys=trashedKeys.filter(function(key){return gone.indexOf(key)<0})
        var pins=launchPinList.filter(function(p){return gone.indexOf(p.key)>=0})
        if(pins.length)savePins(launchPinList.filter(function(p){return gone.indexOf(p.key)<0}))
        forgetCards(gone.concat(pins.map(function(p){return p.id})))
    }
    // Their group, place and size.
    function forgetCards(gone) {
        function kept(key) { return gone.indexOf(key)<0 }
        instanceGroupsJson=JSON.stringify(instanceGroups.map(function(g){return Object.assign({},g,{keys:g.keys.filter(kept)})}))
        customInstanceOrder=customInstanceOrder.filter(kept)
        // A new instance can get the folder name of a deleted one, and with it its key.
        freeHiddenJson=JSON.stringify(freeHidden.filter(kept))
        var rects=InstanceData.clone(freeRects),sizes=InstanceData.clone(customCardSizes)
        gone.forEach(function(key){delete rects[key];delete sizes[key]})
        freeRectsJson=JSON.stringify(rects);customCardSizesJson=JSON.stringify(sizes)
    }
    onQuickCardsChanged: if(quickCards)deletedQuickCards=[]
    // Width shared by the editor list's header actions and row buttons.
    FontMetrics { id: editorButtonMetrics }
    readonly property real editorButtonWidth: Math.ceil(Math.max(88, 32 + Math.max(
        editorButtonMetrics.advanceWidth(tr("Open")), editorButtonMetrics.advanceWidth(tr("Remove")),
        editorButtonMetrics.advanceWidth(tr("Download")), editorButtonMetrics.advanceWidth(tr("Update")),
        editorButtonMetrics.advanceWidth(tr("Add from File…")), editorButtonMetrics.advanceWidth(tr("Open folder…")),
        editorButtonMetrics.advanceWidth(tr("Add…")))))
    // Buckets with a catalogue to download from.
    readonly property var editorDownloadCategories: ({ mods: "Mods", resourcePacks: "Resource packs", shaderPacks: "Shaders" })
    // Set while the instance editor is open under Launch (also while another
    // page is shown): Launch returns to the editor (onActivePageChanged).
    property bool launchShowsEditor: false
    property string shownPage: "Launch"
    function downloadForEditor(bucket) {
        var record=instanceRecord(editingInstanceKey)
        if(record)chooseCard(record)
        openDownloadCategory(editorDownloadCategories[bucket])
    }
    function openEditorAssets(bucket) {
        editorAssetBucket=bucket;editorAssetKey=editingInstanceKey
        if(bucket==="worlds" || bucket==="screenshots"){if(coreEditing)prismBridge.openEditorFolder(editingInstanceKey,bucket);return}
        editorAssetsDialog.nameFilters=bucket==="mods" ? [appRoot.tr("Mods (*.jar)")] : [appRoot.tr("Packs (*.zip)")]
        editorAssetsDialog.open()
    }
    function checkEditorUpdates(bucket) {
        var sheet=resourceUpdatePopup.get()
        sheet.bucket=bucket
        if(prismBridge.checkingResourceUpdates || prismBridge.checkEditorUpdates(editingInstanceKey,bucket)){sheet.chosen=[];sheet.open()}
    }
    // Editor tabs that take dropped files, and the folder each one fills.
    readonly property var editorTabBuckets: ({ "Mods": "mods", "Resource Packs": "resourcePacks", "Shader Packs": "shaderPacks", "Worlds": "worlds", "Screenshots": "screenshots" })
    readonly property var editorDropBuckets: ({ mods: ".jar", resourcePacks: ".zip", shaderPacks: ".zip", worlds: "level.dat", screenshots: ".png  ·  .jpg  ·  .webp" })
    readonly property string editorDropBucket: activePage==="Instance" && !!editingInstanceKey ? (editorTabBuckets[editorTab] || "") : ""
    // Files dropped on the editor or chosen for it: copied on a worker, onNotice says what became of them.
    function addEditorFiles(key,bucket,urls) {
        if(key.indexOf("prism:")!==0)return
        var list=[];for(var i=0;i<urls.length;i++)list.push(urls[i].toString())
        var tab=Object.keys(editorTabBuckets).find(function(t){return editorTabBuckets[t]===bucket})
        notify(tr("Add to %1").replace("%1",tr(tab)),prismBridge.importEditorAssets(key,bucket,list)||prismBridge.status)
    }
    function handleEditorDrop(bucket,urls) { addEditorFiles(editingInstanceKey,bucket,urls) }
    FileDialog {
        id: exportConfigDialog; title: appRoot.tr("Export instance"); fileMode: FileDialog.SaveFile
        onAccepted: if(!macWindowMetrics.writeTextFile(selectedFile,appRoot.exportPayload))appRoot.notify(appRoot.tr("Export"),appRoot.tr("Could not save export"))
    }
    FileDialog {
        id: editorAssetsDialog; fileMode: FileDialog.OpenFiles
        onAccepted: appRoot.addEditorFiles(appRoot.editorAssetKey,appRoot.editorAssetBucket,selectedFiles)
    }
    OnDemand { id: resourceUpdatePopup; sourceComponent: ResourceUpdateSheet { } }
    OnDemand { id: crashSheet; sourceComponent: CrashSheet { } }
    OnDemand { id: launchCheckSheet; sourceComponent: LaunchCheckSheet { } }
    // ---- Import from another launcher (ForeignInstances.h) ----
    FolderDialog { id: foreignFolderDialog; title: appRoot.tr("Choose a launcher or instance folder"); onAccepted: importSheet.get().addFolder(selectedFolder) }
    OnDemand { id: importSheet; sourceComponent: ImportSheet { } }
    OnDemand { id: pinSheet; sourceComponent: PinSheet { } }
    OnDemand { id: friendSheet; sourceComponent: FriendSheet { } }
    OnDemand { id: worldBackupSheet; sourceComponent: WorldBackupSheet { } }
    // ---- Instance editor › Mods › Undo update (ModRollback, WorldBackups.h) ----
    OnDemand {
        id: undoUpdateSheet
        sourceComponent: GlassSheet {
            width: Math.min(440, appRoot.width - 48)
            contentItem: ColumnLayout {
                spacing: 14
                GlassText { Layout.fillWidth: true; text: appRoot.tr("Undo the last update?"); wrapMode: Text.Wrap; color: appRoot.ink; font.pixelSize: 20; font.bold: true }
                GlassText {
                    Layout.fillWidth: true; wrapMode: Text.Wrap; color: appRoot.muted; font.pixelSize: 13
                    text: appRoot.tr("%1 files updated on %2 go back to their previous version. The new files are moved to the Trash.").replace("%1", appRoot.editorRollback.count || 0).replace("%2", appRoot.editorRollback.time || "")
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Item { Layout.fillWidth: true }
                    ConnectionButton { glass: false; text: appRoot.tr("Cancel"); onClicked: undoUpdateSheet.item.close() }
                    ConnectionButton { glass: false; primary: true; text: appRoot.tr("Undo Update"); onClicked: { prismBridge.undoModUpdate(appRoot.editingInstanceKey); undoUpdateSheet.item.close() } }
                }
            }
        }
    }
    FolderDialog { id: instanceFolderDialog; title: appRoot.tr("Choose instance folder"); onAccepted: { appRoot.storageError = prismBridge.setInstanceFolder(selectedFolder); appRoot.coreRevision++ } }
    FolderDialog { id: javaFolderDialog; title: appRoot.tr("Choose Java download folder"); onAccepted: { appRoot.storageError = prismBridge.setJavaFolder(selectedFolder); appRoot.coreRevision++ } }
    OnDemand { id: instanceSyncPopup; sourceComponent: InstanceSyncSheet { } }
    OnDemand { id: instanceListSheet; sourceComponent: InstanceListSheet { } }
    OnDemand { id: deleteInstanceDialog; sourceComponent: DeleteInstanceSheet { } }
    function launchInstanceKey(key) { var record=instanceRecord(key);if(record){launchShowsEditor=false;activePage="Launch";activateCard(record)} }

    // ---- Settings › Launch / Java / Updates ----
    // Core (Prism) settings. coreRevision makes bindings re-read after a write.
    property int coreRevision: 0
    function core(key) { coreRevision; return prismBridge.coreSetting(key) }
    function setCore(key, value) { prismBridge.setCoreSetting(key, value); coreRevision++ }
    function storagePath(key) { coreRevision; return prismBridge.storageFolder(key) }
    property string storageError: ""
    // Instances without an override launch with the core's value. Not clamped:
    // the clamp follows the RAM free right now, this is the saved default.
    function syncCoreMemory() {
        var memory = Math.round(Number(globalMemoryMiB) || 4096)
        if (Number(prismBridge.coreSetting("MaxMemAlloc")) !== memory) setCore("MaxMemAlloc", memory)
        if (Number(prismBridge.coreSetting("MinMemAlloc")) > memory) setCore("MinMemAlloc", memory)
    }
    onGlobalMemoryMiBChanged: syncCoreMemory()
    // After the game starts: "Stay open", "Minimize", or "Minimize until it exits".
    property string afterLaunch: "Stay open"
    // The instance this window was minimized for, and whether its game has been seen running.
    property string minimizedFor: ""
    property bool minimizedGameSeen: false
    // Game process priority (Windows): Below normal, Normal, Above normal, High.
    property int processPriority: 1
    onProcessPriorityChanged: prismBridge.setProcessPriority(processPriority)
    // Badge count on Settings: 1 while a newer release waits (Settings › Updates).
    readonly property int updatesPending: prismBridge.availableUpdate ? 1 : 0
    // Settings › Memory (Windows): the quick memory optimization before each launch.
    property bool optimizeMemoryBeforeLaunch: false
    onOptimizeMemoryBeforeLaunchChanged: prismBridge.setOptimizeBeforeLaunch(optimizeMemoryBeforeLaunch)
    // ---- Before and after a launch (PrismBridge: launch check, crash sheet, world backups) ----
    // Settings › Before launching.
    property bool checkModsBeforeLaunch: true
    property bool backupWorldsBeforeLaunch: true
    property int worldBackupsKept: 5
    onCheckModsBeforeLaunchChanged: prismBridge.setLaunchCheck(checkModsBeforeLaunch)
    onBackupWorldsBeforeLaunchChanged: prismBridge.setWorldBackups(backupWorldsBeforeLaunch, worldBackupsKept)
    onWorldBackupsKeptChanged: prismBridge.setWorldBackups(backupWorldsBeforeLaunch, worldBackupsKept)
    // A sheet about a launch comes up over a window minimized by "After launch".
    function bringWindowForward() {
        minimizedFor = ""
        if (visibility === Window.Minimized) { if (windowMaximized) showMaximized(); else showNormal() }
        raise(); requestActivate()
    }
    function instanceTarget(key) {
        var record = instanceRecord(key), parts = record ? String(record.version || "").split(" ") : []
        return { loader: parts[0] === "Minecraft" || !parts.length ? "Vanilla" : parts[0], game: parts.slice(1).join(" ") }
    }
    // Required mods by id from Modrinth, one after another (launch check, crash
    // sheet). The id is tried as a project slug, then searched for; a search
    // result counts only when its name contains the id.
    property var missingModQueue: []
    property string missingModKey: ""
    property string missingModStatus: ""
    property bool missingModBusy: false
    property string missingModInstalling: "" // The id being installed.
    property bool missingModWaiting: false   // Another installation goes first.
    property var missingModFailed: []        // Not found.
    property var missingModRefused: []       // Found, not installed.
    function installMissingMods(key, ids) {
        if (missingModBusy) return
        missingModKey = key; missingModQueue = ids.slice(); missingModFailed = []; missingModRefused = []; missingModBusy = true
        nextMissingMod()
    }
    function missingModsDone(status) {
        missingModBusy = false
        Qt.callLater(runQuickJobs) // A one-tap download waits while mods are looked up.
        missingModStatus = status
        prismBridge.recheckLaunch(missingModKey)
    }
    // An installation has ended: one of these, or the one they waited for.
    function missingModInstalled() {
        var id = missingModInstalling
        missingModInstalling = ""; missingModWaiting = false
        if (id && prismBridge.status === tr("Installation cancelled")) { missingModQueue = []; missingModsDone(prismBridge.status); return }
        if (id && prismBridge.status !== tr("Installation complete")) missingModRefused = missingModRefused.concat([id])
        nextMissingMod()
    }
    function nextMissingMod() {
        if (prismBridge.installing) { missingModWaiting = true; return }
        if (!missingModQueue.length) {
            var problems = []
            if (missingModFailed.length) problems.push(tr("Not found on Modrinth: %1").replace("%1", missingModFailed.join(", ")))
            if (missingModRefused.length) problems.push(tr("Installation failed · ") + missingModRefused.join(", "))
            missingModsDone(problems.length ? problems.join("\n") : tr("Missing mods installed"))
            return
        }
        var id = missingModQueue[0]
        missingModQueue = missingModQueue.slice(1)
        var target = instanceTarget(missingModKey)
        var loaders = target.loader === "NeoForge" ? ["neoforge", "forge"] : target.loader === "Quilt" ? ["quilt", "fabric"] : [target.loader.toLowerCase()]
        missingModStatus = tr("Looking up %1…").replace("%1", id)
        function fail() { missingModFailed = missingModFailed.concat([id]); nextMissingMod() }
        function install(project) {
            var url = downloadData.modrinthBase + "/project/" + encodeURIComponent(project.id) + "/version?include_changelog=false&loaders=" + encodeURIComponent(JSON.stringify(loaders))
                      + "&game_versions=" + encodeURIComponent(JSON.stringify([target.game]))
            downloadData.request("missingMod", url, function(error, versions) {
                if (error || !Array.isArray(versions) || !versions.length) { fail(); return }
                // The newest for this loader, a release before a beta.
                var own = versions.filter(function(v) { return (v.loaders || []).indexOf(loaders[0]) >= 0 })
                if (!own.length) own = versions
                var best = own.find(function(v) { return v.version_type === "release" }) || own[0]
                appRoot.missingModStatus = appRoot.tr("Installing %1…").replace("%1", project.title)
                if (!prismBridge.installModrinth(appRoot.missingModKey, "Mods", project.id, project.title, best, project.slug || "", project.icon_url || "")) {
                    appRoot.missingModRefused = appRoot.missingModRefused.concat([id])
                    appRoot.nextMissingMod()
                    return
                }
                appRoot.missingModInstalling = id
                // It can also have ended by now, when onChanged found no id yet.
                if (!prismBridge.installing) appRoot.missingModInstalled()
            })
        }
        downloadData.request("missingMod", downloadData.modrinthBase + "/project/" + encodeURIComponent(id), function(error, project) {
            if (!error && project && project.id && project.project_type === "mod") { install(project); return }
            var facets = [["project_type:mod"], loaders.map(function(l) { return "categories:" + l })]
            downloadData.request("missingMod", downloadData.modrinthBase + "/search?limit=5&query=" + encodeURIComponent(id) + "&facets=" + encodeURIComponent(JSON.stringify(facets)), function(err, data) {
                var plain = id.toLowerCase().replace(/[^a-z0-9]/g, "")
                var hits = !err && data && Array.isArray(data.hits) ? data.hits : []
                for (var i = 0; i < hits.length; i++) {
                    var name = (hits[i].slug + hits[i].title).toLowerCase().replace(/[^a-z0-9]/g, "")
                    if (plain.length && name.indexOf(plain) >= 0) { install({ id: hits[i].project_id, title: hits[i].title, slug: hits[i].slug, icon_url: hits[i].icon_url }); return }
                }
                fail()
            })
        })
    }
    Connections {
        target: prismBridge
        function onChanged() {
            if ((appRoot.missingModInstalling.length || appRoot.missingModWaiting) && !prismBridge.installing) appRoot.missingModInstalled()
            if (appRoot.installedWatch && !prismBridge.installing) { appRoot.installedWatch = false; installedRefresh.restart() }
            else if (prismBridge.installing) appRoot.installedWatch = true
        }
        function onInstalledContentReady(key, category, content) {
            if (key === appRoot.selectedId && category === appRoot.downloadCategory) {
                appRoot.installedContent = content
                appRoot.quickJobs = appRoot.quickJobs.filter(function(j) { return j.state !== "done" })
            }
        }
        function onModRollbackChanged(key) { appRoot.refreshEditorRollback() }
    }
    // ---- Download page: installed marks and favorites ----
    // What the target instance already has (PrismBridge.requestInstalledContent).
    property var installedContent: ({})
    property bool installedWatch: false
    Timer {
        id: installedRefresh; interval: 150
        // Opened straight on the Download page, the instances are not loaded yet: ask again
        // (up to 30 s), or no card showed its mark until the category changed.
        property int misses: 0
        onTriggered: {
            if (appRoot.activePage === "Download" && appRoot.selectedId.indexOf("prism:") === 0 && ["Mods", "Resource packs", "Shaders"].indexOf(appRoot.downloadCategory) >= 0) {
                if (prismBridge.requestInstalledContent(appRoot.selectedId, appRoot.downloadCategory)) misses = 0
                else if (++misses < 200) restart()
            } else { misses = 0; appRoot.installedContent = ({}) }
        }
        Component.onCompleted: start()
    }
    Connections {
        target: appRoot
        function onSelectedIdChanged() { appRoot.installedContent = ({}); installedRefresh.misses = 0; installedRefresh.restart() }
        function onDownloadCategoryChanged() { appRoot.installedContent = ({}); installedRefresh.restart(); appRoot.syncFavoriteRows() }
        function onActivePageChanged() { if (appRoot.activePage === "Download") installedRefresh.restart() }
        function onEditingInstanceKeyChanged() { appRoot.refreshEditorRollback() }
    }
    // Key sets of installedContent: every card asks, so no scan of the lists per card.
    readonly property var installedLookup: {
        var c = installedContent, projects = {}, ids = {}, names = {}
        ;(c.projects || []).forEach(function(p) { projects[String(p)] = true })
        ;(c.modIds || []).forEach(function(m) { ids[String(m)] = true })
        ;(c.names || []).forEach(function(n) { var k = plainName(n); if (k.length > 2) names[k] = true })
        return { ready: !!c.projects, projects: projects, modIds: ids, names: names }
    }
    // Letters and digits only: "Xaero's Minimap" is the same name however it is written.
    function plainName(name) { return String(name).toLowerCase().replace(/[^a-z0-9\u0080-\uffff]/g, "") }
    function isInstalled(entry) {
        var c = installedLookup
        if (!entry || !c.ready || entry.category === "Versions" || entry.category === "Modpacks") return false
        if (c.projects[String(entry.projectId)]) return true
        if (entry.category === "Mods" && entry.slug) {
            var slug = String(entry.slug).toLowerCase()
            if (c.modIds[slug] || c.modIds[slug.replace(/-/g, "_")]) return true
        }
        // A jar put there by hand, whose mod id is not the project's slug: its own name.
        return entry.category === "Mods" && !!c.names[plainName(entry.name)]
    }
    // Favorites: projects kept to install later (Settings keeps the JSON).
    property string downloadFavoritesJson: "[]"
    readonly property var downloadFavorites: { try { var list = JSON.parse(downloadFavoritesJson); return Array.isArray(list) ? list : [] } catch (e) { return [] } }
    property bool downloadFavoritesOnly: false
    onDownloadFavoritesOnlyChanged: syncFavoriteRows()
    onDownloadFavoritesChanged: syncFavoriteRows()
    function favoriteKey(entry) { return (entry.provider || "") + ":" + (entry.projectId || "") }
    readonly property var favoriteLookup: { var keys = {}; downloadFavorites.forEach(function(f) { keys[favoriteKey(f)] = true }); return keys }
    function isFavorite(entry) {
        if (!entry || !entry.projectId) return false
        return !!favoriteLookup[favoriteKey(entry)]
    }
    function toggleFavorite(entry) {
        if (!entry || !entry.projectId) return
        var key = favoriteKey(entry), list = downloadFavorites.filter(function(f) { return favoriteKey(f) !== key })
        if (list.length === downloadFavorites.length) {
            var kept = {}
            ;["category", "provider", "projectId", "slug", "name", "detail", "badge", "icon", "preview", "gallery"].forEach(function(field) { if (entry[field] !== undefined) kept[field] = entry[field] })
            list.unshift(kept)
        }
        downloadFavoritesJson = JSON.stringify(list)
    }
    // One-tap downloads (App Store's Get): a card's Download takes the best release for the
    // selected instance, with what it requires, and shows its progress on the button. Several
    // taps wait their turn. The version page opens when nothing fits or the instance refuses.
    // Each: { id, key, entry, target, state, message }; state: waiting, installing, done (until
    // the installed marks are read again), failed. What is downloaded together is in `basket`.
    property var quickJobs: []
    property int quickRun: 0
    property bool quickStarting: false
    readonly property bool quickReady: selectedId.indexOf("prism:") === 0 && targetMinecraftVersion !== ""
    function canQuickDownload(entry) {
        return quickReady && !!entry && !!entry.projectId && (entry.category === "Resource packs" || entry.category === "Shaders"
            || (entry.category === "Mods" && targetLoader !== "Vanilla"))
    }
    function quickJob(entry) {
        if (!entry || (!quickJobs.length && !basket.target)) return null
        var key = favoriteKey(entry)
        for (var i = 0; i < quickJobs.length; i++) if (quickJobs[i].key === key && quickJobs[i].target === selectedId)
            return quickJobs[i].state === "installing" ? Object.assign({ progress: prismBridge.installProgress }, quickJobs[i]) : quickJobs[i]
        var row = basket.target === selectedId ? basket.states[key] : null
        if (!row) return null
        return { id: 0, key: key, message: row.note, progress: row.progress, state: row.phase === "kept" ? "done" : row.phase === "done" || row.phase === "failed" ? row.phase : basket.running ? "installing" : "failed" }
    }
    function setQuickJob(id, change) {
        quickJobs = change ? quickJobs.map(function(j) { return j.id === id ? Object.assign({}, j, change) : j })
                           : quickJobs.filter(function(j) { return j.id !== id })
    }
    function quickState(state) { for (var i = 0; i < quickJobs.length; i++) if (quickJobs[i].state === state) return quickJobs[i]; return null }
    // What a card's button does.
    // Selecting: the card under the finger as it slides over them.
    function sweepCards(view, at) {
        var card = view.itemAt(at.x + view.contentX, at.y + view.contentY)
        if (card && card.modelData && !basket.has(card.modelData)) basket.toggle(card.modelData)
    }
    function downloadPressed(entry, installed) {
        var job = quickJob(entry)
        // One that waits for something only the user can do is shown again, not broken off.
        if (job && job.state === "installing" && (!job.id || prismBridge.batchWaits)) { batchSheet.open(); return }
        if (job && job.id && job.state === "failed") { setQuickJob(job.id, { state: "waiting", message: "" }); runQuickJobs(); return }
        if (job && job.id && job.state !== "done") { cancelQuickJob(job); return }
        if (entry.category === "Versions") sidebarQuickVersion = entry.version
        if (installed || !canQuickDownload(entry)) { beginDownload(entry); return }
        quickJobs = quickJobs.concat([{ id: ++quickRun, key: favoriteKey(entry), entry: JSON.parse(JSON.stringify(entry)), target: selectedId, state: "waiting", message: "" }])
        runQuickJobs()
    }
    function cancelQuickJob(job) {
        if (job.state === "installing") { prismBridge.cancelInstall(); return }
        setQuickJob(job.id, null)
        runQuickJobs()
    }
    function runQuickJobs() {
        var job = quickState("waiting")
        // The sheet of several stays as it is until it was read.
        if (!job || prismBridge.installing || missingModBusy || quickState("installing") || (basket.target && batchSheet.shown)) return
        setQuickJob(job.id, { state: "installing" })
        quickStarting = true
        var started = prismBridge.installBatch(job.target, [job.entry], fitDownloads, addRequiredMods)
        quickStarting = false
        if (!started) quickFailed(job, prismBridge.status, true, true)
        else if (!prismBridge.installing) quickFinished()
    }
    // open: the reason is something to choose or put right, so the versions are shown (only
    // straight after the tap: nothing else waits and the list is still what's on screen).
    function quickFailed(job, message, open, refused) {
        var shown = !!downloadSelection && favoriteKey(downloadSelection) === job.key
        if (open && !basket.open && quickJobs.length === 1 && activePage === "Download" && (!downloadSelection || shown) && selectedId === job.target) {
            setQuickJob(job.id, null)
            if (shown) projectIntroduction = false; else beginDownload(job.entry)
            installRequested = refused
        } else setQuickJob(job.id, { state: "failed", message: message })
        Qt.callLater(runQuickJobs)
    }
    function quickFinished() {
        var job = quickState("installing")
        if (job) {
            if (prismBridge.status === tr("Installation complete")) setQuickJob(job.id, { state: "done" })
            else if (prismBridge.status === tr("Installation cancelled")) setQuickJob(job.id, null)
            else {
                // Nothing fits: its versions are shown.
                var row = prismBridge.batchRows[0]
                if (row && !row.version && !row.offline) { quickFailed(job, row.note, true, false); return }
                setQuickJob(job.id, { state: "failed", message: prismBridge.status })
            }
        }
        Qt.callLater(runQuickJobs)
    }
    Connections {
        target: prismBridge
        function onChanged() { if (!appRoot.quickStarting && !prismBridge.installing && appRoot.quickJobs.length) appRoot.quickFinished() }
    }
    ListModel { id: favoriteRows; dynamicRoles: true }
    function syncFavoriteRows() {
        favoriteRows.clear()
        if (!downloadFavoritesOnly) return
        downloadFavorites.forEach(function(f) { if (f.category === downloadCategory) favoriteRows.append({ entry: f }) })
    }
    DownloadBasket { id: basket }
    OnDemand { id: batchSheet; sourceComponent: BatchSheet { } }
    OnDemand { id: blockedPackSheet; sourceComponent: BlockedPackSheet { } }
    Connections { target: prismBridge; function onPackBlocked(name, page) { blockedPackSheet.get().show(name, page) } }
    OnDemand { id: upgradeSheet; sourceComponent: UpgradeSheet { } }
    Connections {
        target: prismBridge
        function onUpgradeEnded(key, good, text) {
            if (!key) return
            // The copy is the one to go on with.
            chooseCard({ key: key })
            if (activePage === "Instance") activePage = "Launch"
            if (!batchSheet.shown) notify(good ? tr("Upgraded") : tr("Upgrade Minecraft"), good ? (text ? tr("Switched off, without a version for it: %1").replace("%1", text) : selectedLabel()) : text)
        }
    }
    OnDemand { id: loaderSheet; sourceComponent: LoaderSheet { } }
    // Instance editor › Version: another version of the mod loader.
    property string loaderBusy: ""
    function changeLoader(key, loader, version) {
        loaderBusy = key // Before: the answer can come at once.
        var problem = prismBridge.setLoaderVersion(key, loader, version)
        if (problem.length) { loaderBusy = ""; notify(tr("Mod loader"), problem) }
    }
    function loaderProblem(kept, reason) { return (/ $/.test(kept) ? tr("The mod loader could not be added.") : tr("The version could not be changed, so %1 stays.").replace("%1", kept)) + (reason ? "\n" + reason : "") }
    Connections {
        target: prismBridge
        function onLoaderChanged(key, loader, version, good, reason) {
            if (appRoot.loaderBusy === key) appRoot.loaderBusy = ""
            if (good) downloadToast.show(loader + " " + version, appRoot.tr("Mod loader updated"))
            else if (!loaderSheet.shown) appRoot.notify(appRoot.tr("Mod loader"), appRoot.loaderProblem(loader + " " + version, reason))
        }
    }
    // Instance editor › Mods › Undo update: the newest update that can be undone.
    property var editorRollback: ({})
    function refreshEditorRollback() { editorRollback = editingInstanceKey ? prismBridge.lastModUpdate(editingInstanceKey) : ({}) }
    // Tests (InputMode::dry): the game that would have been started.
    property string dryStart: ""
    property var dryTarget: null
    // The world or server a start leads into, by instance: also of one that is asked about first,
    // and of one that is started again after a crash.
    property var startTargets: ({})
    function startGame(key, target) {
        startTargets[key] = target || null
        // Started with a controller: is there a mod that reads it (ControllerModSheet.qml)?
        if (controllerModAsked === key) return
        if (inputMode.pad && checkControllerMod && startsWithoutControllerMod.indexOf(key) < 0 && prismBridge.askControllerMod(key)) { controllerModAsked = key; return }
        startNow(key)
    }
    property string controllerModAsked: ""
    property bool checkControllerMod: true
    onCheckControllerModChanged: if (!checkControllerMod) startsWithoutControllerModJson = "[]"
    property string startsWithoutControllerModJson: "[]"
    readonly property var startsWithoutControllerMod: { try { var list = JSON.parse(startsWithoutControllerModJson); return Array.isArray(list) ? list : [] } catch (e) { return [] } }
    function rememberNoControllerMod(key) { if (startsWithoutControllerMod.indexOf(key) < 0) startsWithoutControllerModJson = JSON.stringify(startsWithoutControllerMod.concat([key])) }
    OnDemand { id: controllerModSheet; sourceComponent: ControllerModSheet { } }
    Connections {
        target: prismBridge
        function onControllerModKnown(key, there) {
            if (key !== appRoot.controllerModAsked) return
            appRoot.controllerModAsked = ""
            if (there) appRoot.startNow(key); else controllerModSheet.get().show(key)
        }
    }
    function startNow(key) {
        if (inputMode.dry) { dryStart = key; dryTarget = startTargets[key] || null; return }
        editor.flush() // What was typed a moment ago is for this start too.
        if (prismBridge.launch(key, startTargets[key] || {})) afterLaunchStarted(key)
        else notify(tr("Launch"), prismBridge.status)
    }
    // Out of the way of the game that is starting, as set in Settings › Launch. The launch check
    // calls it again: its sheet had brought the window back.
    function afterLaunchStarted(key) {
        if (afterLaunch === "Stay open") return
        storeGeometry()
        minimizedFor = key; minimizedGameSeen = false
        showMinimized()
    }
    // The game never ran. A window put away for it comes back: with a sign-in to do, or the reason.
    function launchStopped(key) {
        if (key === minimizedFor) { if (visibility === Window.Minimized) bringWindowForward(); else minimizedFor = "" }
        // Also a refusal that comes after the checks before the launch. Cancelled is no failure.
        var reason = prismBridge.status
        if (reason.indexOf(tr("Launch failed · ")) === 0 || reason === tr("Core rejected the launch request.") || reason === tr("Instance is running or busy."))
            notify(tr("Launch"), reason)
    }
    function watchMinimizedLaunch() {
        if (!minimizedFor.length) return
        var record = instanceRecord(minimizedFor)
        if (record && record.running) minimizedGameSeen = true
        else if (!minimizedGameSeen) return
        else if (afterLaunch === "Minimize until it exits") bringWindowForward()
        else minimizedFor = ""
    }
    // Detected Java runtimes from the core.
    property var javaList: []
    property bool javaScanning: false
    function readJavaInstalls() {
        javaScanning = prismBridge.javaScanning()
        if (!javaScanning) javaList = prismBridge.javaInstalls()
    }
    Connections { target: prismBridge; function onJavaInstallsChanged() { appRoot.readJavaInstalls() } }
    // Garbage-collector presets: rewrite the GC flags inside the JVM arguments.
    readonly property var gcPresets: ({
        "Default": "",
        "G1GC (tuned)": "-XX:+UseG1GC -XX:+UnlockExperimentalVMOptions -XX:G1NewSizePercent=20 -XX:G1ReservePercent=20 -XX:MaxGCPauseMillis=50 -XX:G1HeapRegionSize=32M",
        "ZGC": "-XX:+UseZGC",
        "Shenandoah": "-XX:+UseShenandoahGC"
    })
    function gcPresetOf(args) {
        args = args || ""
        if (args.indexOf("-XX:+UseZGC") >= 0) return "ZGC"
        if (args.indexOf("-XX:+UseShenandoahGC") >= 0) return "Shenandoah"
        if (args.indexOf("-XX:G1NewSizePercent") >= 0) return "G1GC (tuned)"
        return "Default"
    }
    function applyGcPreset(name) {
        var args = String(core("JvmArgs") || "")
            .replace(/\s*-XX:[+-]Use\w+GC\b/g, "").replace(/\s*-XX:G1\w+=\S+/g, "")
            .replace(/\s*-XX:MaxGCPauseMillis=\S+/g, "").replace(/\s*-XX:[+-]UnlockExperimentalVMOptions\b/g, "").trim()
        var flags = gcPresets[name] || ""
        setCore("JvmArgs", (args + " " + flags).trim())
    }
    // Window size: Default (854 × 480), Maximized, or Custom.
    readonly property string windowSizeMode: core("LaunchMaximized") ? "Maximized"
        : (Number(core("MinecraftWinWidth")) === 854 && Number(core("MinecraftWinHeight")) === 480) ? "Default" : "Custom"
    property bool customWindowSize: false
    function setWindowSizeMode(mode) {
        customWindowSize = mode === "Custom"
        setCore("LaunchMaximized", mode === "Maximized")
        if (mode === "Default") { setCore("MinecraftWinWidth", 854); setCore("MinecraftWinHeight", 480) }
    }
    property bool accountMenuOpen: false
    property bool sidebarInstancesExpanded: false
    property bool sidebarQuickDownloadExpanded: false
    readonly property var quickVersionOptions: {
        var versions = downloadData.quickVersions.slice()
        if (sidebarQuickVersion && versions.indexOf(sidebarQuickVersion) < 0) versions.unshift(sidebarQuickVersion)
        return versions
    }
    property string sidebarQuickVersion: "1.21.8"
    property string sidebarQuickLoader: "Fabric"
    function toggleAccountMenu() {
        accountMenuOpen = !accountMenuOpen
        if (accountMenuOpen) {
            instancePickerOpen = false
            if (sidebarMode) {
                sidebarInstancesExpanded = false
                sidebarQuickDownloadExpanded = false
            }
        }
    }
    property string activePage: "Launch"
    property string downloadCategory: "Versions"
    property string downloadSearch: ""
    property string downloadSort: "Featured"
    property string downloadProvider: "Modrinth"
    property string downloadLoaderFilter: "All loaders"
    readonly property var downloadCategories: ["Versions", "Mods", "Shaders", "Resource packs", "Modpacks"]
    ListModel { id: downloadRows; objectName: "downloadRows"; dynamicRoles: true }
    property var downloadRowKeys: []
    Connections {
        target: downloadData
        function onCatalogueChanged() {
            var rows = downloadData.catalogue
            function key(row) { return row.projectId || row.version || row.name }
            var append = rows.length >= downloadRows.count
            for (var i = 0; append && i < downloadRows.count; i++)
                if (appRoot.downloadRowKeys[i] !== key(rows[i])) append = false
            if (!append) { downloadRows.clear(); appRoot.downloadRowKeys = [] }
            var keys = appRoot.downloadRowKeys.slice()
            for (var j = downloadRows.count; j < rows.length; j++) {
                downloadRows.append({ entry: rows[j] })
                keys.push(key(rows[j]))
            }
            appRoot.downloadRowKeys = keys
        }
    }
    DownloadData {
        id: downloadData; objectName: "downloadData"
        curseForgeKey: typeof prismBridge.curseForgeKey === "function" ? prismBridge.curseForgeKey() : ""
    }
    readonly property var downloadProviders: downloadData.curseForgeKey ? ["Modrinth", "CurseForge"] : ["Modrinth"]
    property bool downloadReady: false
    // The pages other than Launch are built on first use (controls/PageLoader.qml). Settings and
    // the menus opened often are built in the background, a slice per frame, shortly after the
    // window shows. macOS keeps them all eager: its native glass reads their items.
    readonly property bool macNativeGlue: Qt.platform.os === "osx"
    readonly property bool eagerPages: macNativeGlue
    property bool pagesWarm: false
    // Not during the cold start animation, nor while something is moved or scrolled: building
    // pages would make it stutter.
    Timer { interval: 700; repeat: true; running: appRoot.startupDone && !appRoot.ultra && !appRoot.resting && !appRoot.pagesWarm; onTriggered: if (!wallpapers.moving()) appRoot.pagesWarm = true }
    // Nobody is at the window: it is minimized, or something else has been in front for two minutes
    // (a game, say). What was made ahead goes, and comes back a moment after the window is used again.
    readonly property bool unseen: visibility === Window.Minimized || visibility === Window.Hidden
    property bool resting: false
    Timer {
        // Put away for a moment only, the pages would be built again for nothing.
        interval: appRoot.unseen ? 30000 : 120000
        running: !appRoot.macNativeGlue && appRoot.startupDone && !appRoot.active && !appRoot.resting
        onTriggered: { appRoot.resting = true; appRoot.pagesWarm = false; prismBridge.trimInterface() }
    }
    onActiveChanged: if (active) resting = false
    // Where the pages were scrolled to when they went.
    property var pagePlaces: ({})
    Component.onCompleted: {
        // Prism's QWidget dialogs (core settings, prompts) follow the launcher style.
        prismBridge.setWidgetStyle(accent.toString(), darkMode)
        prismBridge.setProcessPriority(processPriority)
        prismBridge.setOptimizeBeforeLaunch(optimizeMemoryBeforeLaunch)
        prismBridge.setLaunchCheck(checkModsBeforeLaunch)
        prismBridge.setWorldBackups(backupWorldsBeforeLaunch, worldBackupsKept)
        syncFavoriteRows()
        readSystemMemory()
        readJavaInstalls()
        if(activePage==="Instance" || (activePage==="Album" && !albumShown))activePage="Launch"
        syncPrismInstances()
        var undone = instanceSync.takeNotice()
        if (undone) notify(tr("Sync"), undone)
        if (downloadProviders.indexOf(downloadProvider) < 0) downloadProvider = "Modrinth"
        downloadReady = true
        settleFreeCards()
        canvasBoundsSettle.restart()
        Qt.callLater(function() {
            var savedTheme=themeStore.theme(appRoot.appliedThemeId)
            if (savedTheme.id) appRoot.applyTheme(savedTheme)
            appRoot.themeReady = true
        })
        if (groupingMethod === "Off") groupedLayoutEnabled=false
        else if (!groupedLayoutEnabled) { lastActiveGroupingMethod=groupingMethod; groupingMethod="Off" }
        if (canvasLayoutRevision < 2) { sortMode = "Smart"; resetCanvas(); canvasLayoutRevision = 2 }
        macWindowMetrics.setDockInfo(selectedLabel(), selectedVersion())
        macWindowMetrics.setDockGeometry(bottomDock.x, bottomDock.y, bottomDock.width,
                                         bottomDock.height, bottomDock.radius)
        if (activePage === "Download") refreshCatalogue()
        Qt.callLater(function() { prismBridge.frontendReady() })
    }
    // Only what works with the selected instance (the Download page's header switches it off).
    property bool downloadFitsOnly: true
    // Settings › Downloads: what is downloaded has to work together, and with what is there; an
    // earlier version is taken where the newest does not (ModSolver.h).
    property bool fitDownloads: true
    property bool addRequiredMods: true // With the mods that a download requires.
    readonly property bool downloadFitsKnown: quickReady && ["Mods", "Resource packs", "Shaders"].indexOf(downloadCategory) >= 0
        && (downloadCategory !== "Mods" || targetLoader !== "Vanilla" || downloadLoaderFilter !== "All loaders")
    readonly property bool downloadFitting: downloadFitsOnly && downloadFitsKnown
    // A loader chosen in the toolbar goes before the instance's.
    readonly property string queryLoader: downloadLoaderFilter === "All loaders" && downloadFitting && downloadCategory === "Mods" ? targetLoader : downloadLoaderFilter
    readonly property string queryGame: downloadFitting ? targetMinecraftVersion : ""
    readonly property string fittingText: (downloadCategory === "Mods" ? queryLoader : "Minecraft") + " " + queryGame
    readonly property string queryFit: queryLoader + "@" + queryGame
    onQueryFitChanged: refreshCatalogue(true)
    function catalogueQuery(append) {
        downloadData.loadCatalogue(downloadCategory, downloadSearch, downloadSort, append, queryLoader, downloadProvider, downloadShelf, queryGame)
    }
    function catalogueCurrent() {
        return downloadData.shownKey === downloadData.queryKey(downloadCategory, downloadSearch, downloadSort, queryLoader, downloadProvider, downloadShelf, queryGame)
    }
    Timer {
        id: catalogueRefresh
        onTriggered: if (appRoot.downloadReady && appRoot.activePage === "Download" && !appRoot.downloadSelection && !appRoot.downloadShelvesShown) appRoot.catalogueQuery(false)
    }
    // keep: the results on screen stay until the new ones arrive (typing, another order); they
    // go at once when the new ones are something else (category, section). typing: waits for a
    // pause between keys.
    function refreshCatalogue(keep, typing) {
        if (!downloadReady || activePage !== "Download" || downloadSelection || downloadShelvesShown) return
        if (keep) downloadData.keepCatalogue(); else downloadData.invalidateCatalogue()
        catalogueRefresh.interval = typing ? 350 : 1
        catalogueRefresh.restart()
    }
    // Back on the list (from a project or another page): as it was left, with its place and
    // pages, unless it is another list now or ten minutes old.
    function returnToCatalogue() {
        if (downloadShelvesShown) return
        if (catalogueCurrent() && !downloadData.stale && Date.now() - downloadData.catalogueTime < 600000) return
        refreshCatalogue()
    }
    function submitDownloadSearch(query) {
        if (!downloadReady || activePage !== "Download" || downloadSelection) return
        downloadSearch = String(query).trim()
        catalogueRefresh.stop()
        if (downloadShelvesShown || (catalogueCurrent() && !downloadData.stale)) return
        downloadData.keepCatalogue()
        catalogueQuery(false)
    }
    // Browse rows (Apple Music's browse page; user, 2026-12-12): a category opens on one
    // sideways row per subcategory. A search, a loader, Favorites or See All shows the grid.
    property var downloadShelf: null   // the row opened with See All
    readonly property bool downloadShelvesShown: downloadCards && !macWindowMetrics.nativeGlassDock && downloadCategory !== "Versions"
        && downloadSearch.trim() === "" && downloadLoaderFilter === "All loaders" && !downloadFavoritesOnly && !downloadShelf
    onDownloadShelvesShownChanged: if (!downloadShelvesShown) refreshCatalogue()
    // Each row's own order, kept: "<category>|<row>" → sort.
    property string shelfSortsJson: "{}"
    readonly property var shelfSorts: { try { return JSON.parse(shelfSortsJson) || {} } catch (e) { return {} } }
    function shelfSort(shelf) { return shelfSorts[shelf.category + "|" + shelf.key] || shelf.sort || "Featured" }
    function setShelfSort(shelf, sort) {
        var all = Object.assign({}, shelfSorts)
        all[shelf.category + "|" + shelf.key] = sort; shelfSortsJson = JSON.stringify(all)
    }
    function openShelf(shelf) { downloadSort = shelfSort(shelf); downloadShelf = shelf }
    onDownloadSearchChanged: refreshCatalogue(true, true)
    onDownloadCategoryChanged: { downloadShelf = null; refreshCatalogue() }
    onDownloadSortChanged: refreshCatalogue(true)
    onDownloadProviderChanged: { downloadShelf = null; if (downloadProviders.indexOf(downloadProvider) < 0) downloadProvider = "Modrinth"; else refreshCatalogue() }
    onActivePageChanged: {
        // A field keeps the focus while its page is hidden: later keys went on editing it, unseen.
        var field = activeFocusItem
        if (field && (field instanceof TextInput || field instanceof TextEdit) && !Overlay.overlay.visible) field.focus = false
        if (activePage === "Download") downloadPicturesKept = true
        if (activePage !== "Settings" && settingsSearchOpen) closeSettingsSearch()
        // The editor belongs to Launch: back from it, the search is as it was.
        if (activePage !== "Launch" && activePage !== "Instance") searchExpanded = false
        // The instance editor belongs to Launch: left for Download or Settings,
        // Launch returns to it. Back (or Launch while it shows) leaves it.
        var from=shownPage
        if(activePage==="Launch" && launchShowsEditor && from!=="Instance" && from!=="Launch" && instanceRecord(editingInstanceKey)) {
            activePage="Instance"
            if(coreEditing)prismBridge.watchInstance(editingInstanceKey)
            return
        }
        if(activePage==="Instance")launchShowsEditor=true
        else if(activePage==="Launch") { launchShowsEditor=false; launchResting=false }
        shownPage=activePage
        if(activePage!=="Launch")cardSizeEditing=false
        if(activePage!=="Instance" && editingInstanceKey.indexOf("prism:")===0)prismBridge.watchInstance("")
        if (!downloadReady) return
        if (activePage === "Download") {
            if (downloadSelection) releaseRefresh.restart()
            else returnToCatalogue()
        } else {
            catalogueRefresh.stop()
            releaseRefresh.stop()
            downloadData.cancel("catalogue"); downloadData.catalogueBusy = false
            downloadData.closeReleases()
            selectedRelease = ""
        }
    }
    function openDownloadCategory(category) {
        downloadCategory = category
        downloadShelf = null
        // First, or the page of a project left open would be built just to go again.
        downloadSelection = null
        activePage = "Download"
        accountMenuOpen = false
        instancePickerOpen = false
    }
    property var downloadSelection: null
    property bool projectIntroduction: false
    property string projectBody: ""
    // The description as text and picture blocks (DownloadLogic.descriptionSegments).
    property var projectSegments: []
    // Translate (project page): the language shown ("" = original), the
    // translated blocks and summary, and the request in flight.
    property string projectTranslation: ""
    property var projectTranslatedSegments: []
    property string projectTranslatedDetail: ""
    property bool projectTranslating: false
    property string projectTranslateError: ""
    property int projectTranslateRun: 0
    readonly property var translationLanguages: [
        {code: "zh-CN", name: "简体中文"}, {code: "zh-TW", name: "繁體中文"}, {code: "en", name: "English"},
        {code: "ja", name: "日本語"}, {code: "ko", name: "한국어"}, {code: "ru", name: "Русский"},
        {code: "es", name: "Español"}, {code: "fr", name: "Français"}, {code: "de", name: "Deutsch"},
        {code: "pt", name: "Português"}]
    function resetProjectTranslation() {
        projectTranslateRun++
        projectTranslation = ""; projectTranslatedSegments = []; projectTranslatedDetail = ""
        projectTranslating = false; projectTranslateError = ""
    }
    // Translation of downloaded text (Settings › Downloads): the service,
    // whether descriptions follow the launcher language, and that language.
    TranslationService { id: translationService }
    property bool autoTranslateDescriptions: true
    readonly property string contentLanguage: (prismBridge.languageRevision, translationService.targetFor(prismBridge.currentLanguage()))
    readonly property bool autoTranslating: autoTranslateDescriptions && translationService.ready
    // A catalogue summary in the launcher language once translated.
    function shownSummary(text) {
        if (!autoTranslating || !text) return text || ""
        return translationService.cached(text, contentLanguage) || text
    }
    function prefetchSummaries(rows) {
        if (!autoTranslating || !rows) return
        translationService.prefetch(rows.map(function(r) { return r.detail || "" }), contentLanguage)
    }
    Connections {
        target: downloadData
        function onCatalogueChanged() { appRoot.prefetchSummaries(downloadData.catalogue) }
        function onDependenciesChanged() { appRoot.prefetchSummaries(downloadData.dependencies) }
    }
    onContentLanguageChanged: { prefetchSummaries(downloadData.catalogue); prefetchSummaries(downloadData.dependencies) }
    onAutoTranslatingChanged: { prefetchSummaries(downloadData.catalogue); prefetchSummaries(downloadData.dependencies) }
    // Translates the summary and every text block, a few paragraphs per
    // request; pictures stay in place. `automatic`: opened in the launcher
    // language, and left as it is when it already is in that language.
    function translateProject(language, automatic) {
        resetProjectTranslation()
        var run = projectTranslateRun, html = projectBodyHtml
        var detail = downloadSelection ? (downloadSelection.detail || "") : ""
        var blocks = projectSegments.length ? projectSegments : (projectBody ? [{kind: "text", text: projectBody, url: ""}] : [])
        var jobs = [], texts = []
        var sources = blocks.map(function(block, i) {
            if (block.kind !== "text") return null
            var source = DownloadLogic.translationSource(block.text, html)
            DownloadLogic.translationChunks(source.text, 1800).forEach(function(chunk, j) { jobs.push({block: i, part: j}); texts.push(chunk) })
            return source
        })
        if (detail) { jobs.push({block: -1, part: 0}); texts.push(detail) }
        if (!jobs.length) return
        if (automatic && !texts.some(function(t) { return translationService.worthSending(t, language) })) return
        projectTranslating = true
        translationService.translate(texts, language, function(error, translated) {
            if (run !== projectTranslateRun) return
            projectTranslating = false
            if (error) { projectTranslateError = automatic ? "" : error; return }
            // Already in this language: nothing to show for an automatic pass.
            if (automatic && translated.every(function(t, i) { return t === texts[i] })) return
            var results = {}
            jobs.forEach(function(job, i) { results[job.block + ":" + job.part] = translated[i] })
            projectTranslatedSegments = blocks.map(function(block, i) {
                if (block.kind !== "text") return block
                var parts = [], k = 0
                while (results[i + ":" + k] !== undefined) { parts.push(results[i + ":" + k]); k++ }
                return {kind: "text", text: DownloadLogic.restoreTranslation(parts.join(""), sources[i].links), url: "", markdown: true}
            })
            projectTranslatedDetail = results["-1:0"] || ""
            projectTranslation = language
        })
    }
    property string projectBodyError: ""
    property var projectGallery: []
    property bool projectBodyBusy: false
    property bool projectBodyHtml: false
    // Projects left for one of their dependencies, and where in them; Back returns to them.
    property var downloadHistory: []
    function openDependency(entry) {
        var history = downloadHistory.concat([{ entry: downloadSelection, seen: projectIntroductionSeen, loading: projectBodyBusy }])
        beginDownload(entry)
        downloadHistory = history
    }
    // Back retraces the way in: a catalogue row's Download skips the introduction.
    property bool projectIntroductionSeen: false
    function downloadBack() {
        if (downloadHistory.length) {
            var previous = downloadHistory[downloadHistory.length - 1], rest = downloadHistory.slice(0, -1)
            beginDownload(previous.entry)
            projectIntroductionSeen = previous.seen
            if (previous.loading) loadIntroduction() // It was cancelled on the way out.
            downloadHistory = rest
        } else if (!projectIntroduction && projectIntroductionSeen) projectIntroduction = true
        else downloadSelection = null
    }
    property var collapsedReleaseGroups: ({})
    function toggleReleaseGroup(group) {
        var next=Object.assign({},collapsedReleaseGroups)
        next[group]=!next[group]; collapsedReleaseGroups=next
    }
    function releaseRows() {
        var result=[], previous=""
        for(var i=0;i<releaseChoices.length;i++) {
            var release=releaseChoices[i]
            if(release.group!==previous) { result.push({heading:true,group:release.group,issue:release.issue||""});previous=release.group }
            if(!collapsedReleaseGroups[release.group]) result.push(release)
        }
        // Grouped list geometry: which rows open and close their group block.
        for(var j=0;j<result.length;j++) {
            if(result[j].heading) continue
            result[j]=Object.assign({},result[j],{groupFirst:j===0||!!result[j-1].heading,groupLast:j===result.length-1||!!result[j+1].heading})
        }
        return result
    }
    function openProject(entry) {
        beginDownload(entry)
        if(entry.category === "Versions") return
        projectIntroduction=true; projectIntroductionSeen=true; projectBody=""; projectSegments=[]; projectBodyError=""; projectBodyHtml=false
        projectGallery = entry.gallery || []
        resetProjectTranslation()
        if (releasePageLoader.item) releasePageLoader.item.introduction.contentY = -releasePageLoader.item.introduction.topMargin
        if(!entry.projectId) { projectBody=entry.detail || "";return }
        loadIntroduction()
    }
    function loadIntroduction() {
        projectBodyBusy=true
        var identity=downloadSelection, entry=identity
        var curse=entry.provider==="CurseForge"
        projectBodyHtml=curse
        var url=curse ? downloadData.curseForgeBase+"/mods/"+encodeURIComponent(entry.projectId)+"/description"
                      : downloadData.modrinthBase+"/project/"+encodeURIComponent(entry.projectId)
        downloadData.request("introduction",url,function(error,data) {
            if(appRoot.downloadSelection!==identity)return
            appRoot.projectBodyBusy=false
            appRoot.projectBodyError=error || ""
            if(!curse && data && Array.isArray(data.gallery)) appRoot.projectGallery=data.gallery.slice().sort(function(a,b){return (b.featured?1:0)-(a.featured?1:0)}).map(function(g){return g.url}).filter(function(u){return !!u})
            appRoot.projectSegments=!data ? [] : DownloadLogic.descriptionSegments(curse ? data.data : (data.body || data.description), curse)
            appRoot.projectBody=appRoot.projectSegments.length ? "" : (entry.detail || "")
            if(!error && appRoot.autoTranslating) appRoot.translateProject(appRoot.contentLanguage, true)
        })
    }
    property string selectedLoader: sidebarQuickLoader
    readonly property string targetMinecraftVersion: {
        var source = selectedVersion()
        var match = source.match(/\d+(?:\.\d+)+/)
        return match ? match[0] : ""
    }
    readonly property string targetLoader: {
        var source = selectedVersion()
        return source.indexOf("Fabric") === 0 ? "Fabric" : source.indexOf("NeoForge") === 0 ? "NeoForge" : source.indexOf("Forge") === 0 ? "Forge" : source.indexOf("Quilt") === 0 ? "Quilt" : "Vanilla"
    }
    property string selectedRelease: ""
    onSelectedIdChanged: {
        // The instance editor follows the selection, keeping its current tab.
        if (activePage === "Instance" && selectedId !== editingInstanceKey) {
            var record = instanceRecord(selectedId)
            if (record && record.installed) {
                editInstance(selectedId, editorTab)
            }
        }
        macWindowMetrics.setDockInfo(selectedLabel(), selectedVersion())
        selectedRelease = ""
        if (downloadReady && downloadSelection && downloadSelection.category !== "Versions") {
            downloadData.closeReleases()
            releaseRefresh.restart()
        }
    }
    Connections {
        target: macWindowMetrics
        function onDeletionConfirmed() { appRoot.deleteInstances(appRoot.deletionKeys) }
        function onSearchCloseRequested() { appRoot.searchExpanded = false }
        function onSearchStateRequested(text, sort, scale) {
            appRoot.searchText = text
            appRoot.groupingMethod = sort
            appRoot.zoom = scale
        }
        function onNativeGlassDockChanged() {
            appRoot.syncNativeNavigation()
            appRoot.syncBackground()
            macWindowMetrics.setGlassStrength(appRoot.glassOpacity)
            macWindowMetrics.setThemeAccent(appRoot.accent.toString())
        }
        function onNativeSidebarChanged() { appRoot.syncNativeNavigation(); appRoot.syncBackground() }
        function onNavigationRequested(action) {
            appRoot.instancePickerOpen = false
            if (action === 5) appRoot.sidebarMode = false
            else if (action === 0) appRoot.sidebarMode = true
            else if (action === 4) appRoot.toggleSearch()
            else if (action === 6) appRoot.toggleAccountMenu()
            else appRoot.activePage = ["Launch", "Download", "Settings"][action - 1]
        }
        function onInstanceSelected(index) {
            if (index >= 0 && index < instances.count) appRoot.chooseCard(instances.get(index))
            appRoot.instancePickerOpen = false
        }
        function onInstancePickerRequested() { appRoot.instancePickerOpen = !appRoot.instancePickerOpen }
        function onLaunchRequested() { appRoot.launchInstanceKey(appRoot.selectedId) }
    }
    function beginDownload(entry) {
        releaseProject()
        projectIntroduction=false; projectIntroductionSeen=false; projectBodyBusy=false; collapsedReleaseGroups=({})
        downloadData.cancel("introduction")
        pagePlaces.introduction = null
        downloadSelection = JSON.parse(JSON.stringify(entry))
        selectedLoader = sidebarQuickLoader
        selectedRelease = ""
        activePage = "Download"
    }
    readonly property var releaseChoices: downloadData.releases
    readonly property var selectedReleaseDetails: {
        for (var i = 0; i < releaseChoices.length; i++) if (releaseChoices[i].id === selectedRelease) return releaseChoices[i]
        return null
    }
    // Left by a swipe that can still be taken back: the project keeps its texts and its versions
    // until it is decided (TouchSupport).
    property bool projectHeld: false
    function releaseProject() {
        if (!projectHeld) return
        projectHeld = false
        if (!downloadSelection) letProjectGo()
    }
    function letProjectGo() {
        downloadData.cancel("introduction"); projectBodyBusy=false
        // Lets the texts and pictures go, and a translation still on its way.
        projectSegments=[]; projectGallery=[]; projectBody=""; projectBodyError=""; resetProjectTranslation()
        selectedRelease = ""
        downloadData.closeReleases()
        releaseRefresh.stop()
    }
    onDownloadSelectionChanged: {
        installRequested = false
        if (!downloadSelection) {
            navigationCollapsed = false
            projectIntroduction=false; downloadHistory=[]
        }
        if (!downloadReady) return
        if (!projectHeld) {
            if (downloadSelection) { selectedRelease = ""; downloadData.closeReleases(); releaseRefresh.stop() }
            else letProjectGo()
        }
        if (downloadSelection) {
            catalogueRefresh.stop()
            downloadData.cancel("catalogue")
            downloadData.catalogueBusy = false
            if (!projectHeld) releaseRefresh.restart()
        } else if (activePage === "Download") returnToCatalogue()
    }
    onSelectedLoaderChanged: {
        if (!downloadReady || !downloadSelection || downloadSelection.category !== "Versions") return
        selectedRelease = ""
        downloadData.closeReleases()
        releaseRefresh.restart()
    }
    Timer {
        id: releaseRefresh
        interval: 1
        onTriggered: {
            if (appRoot.activePage === "Download" && appRoot.downloadSelection)
                downloadData.loadReleases(appRoot.downloadSelection, appRoot.selectedLoader, appRoot.targetMinecraftVersion, appRoot.targetLoader)
        }
    }
    readonly property color warningColor: darkMode ? "#FF9F0A" : "#C93400"
    // Compatible versions sort first, so an incompatible first row means none is.
    readonly property bool releasesAllIncompatible: !projectIntroduction && !downloadData.releaseBusy && releaseChoices.length > 0 && !!releaseChoices[0].issue
    function canInstallRelease(release) {
        return !!downloadSelection && !!release && !release.heading && !!release.eligible && !prismBridge.installing &&
            !downloadData.releaseBusy && !downloadData.releaseError &&
            (downloadSelection.category === "Versions" || downloadSelection.category === "Modpacks" || selectedId.indexOf("prism:")===0)
    }
    function downloadRelease(release) {
        if(!canInstallRelease(release))return
        selectedRelease=release.id
        installSelectedRelease()
    }
    // Set once an install is requested on the release page, so the bridge's
    // answer (including a rejection such as "Select a stopped, installed
    // instance first.") is shown there; cleared when the page changes.
    property bool installRequested: false
    readonly property bool releaseNotice: !projectIntroduction && (downloadData.releaseBusy || downloadData.releaseError.length > 0 || (releaseChoices.length === 0 && !downloadData.vanillaValid))
    // The bridge's status is translated: match the translated install outcomes.
    readonly property bool releaseOutcomeVisible: !projectIntroduction && !prismBridge.installing && (installRequested
        || prismBridge.status === tr("Installation complete") || prismBridge.status === tr("Installation cancelled")
        || prismBridge.status.indexOf(tr("Installation failed · ")) === 0)
    function installSelectedRelease() {
        if (!downloadSelection || prismBridge.installing) return
        installRequested = true
        if (downloadSelection.category === "Versions") {
            prismBridge.installGame(downloadSelection.version, selectedLoader,
                                   selectedReleaseDetails ? selectedReleaseDetails.loaderVersion : "")
        } else if (selectedReleaseDetails && selectedReleaseDetails.eligible) {
            if (downloadSelection.category !== "Modpacks")
                prismBridge.installBatch(selectedId, [Object.assign({}, downloadSelection, { release: selectedReleaseDetails.raw })], fitDownloads, addRequiredMods)
            else if (downloadSelection.provider === "CurseForge")
                prismBridge.installCurseForge(selectedId, downloadSelection.category, downloadSelection.projectId,
                                              downloadSelection.name, selectedReleaseDetails.raw, downloadSelection.slug || "", downloadSelection.icon || "")
            else
                prismBridge.installModrinth(selectedId, downloadSelection.category, downloadSelection.projectId,
                                            downloadSelection.name, selectedReleaseDetails.raw, downloadSelection.slug || "", downloadSelection.icon || "")
        }
    }

    // One animation drives sidebar, navigation and the content-region geometry.
    property real sidebarProgress: macWindowMetrics.nativeSidebar
        ? macWindowMetrics.sidebarAnimationProgress : sidebarSlide
    // Sidebar toggle copied from iPad Music (user's recording, 2026-12-09, 60 fps): the
    // tab bar's glass itself becomes the sidebar. Opening, it slides left onto the rail
    // at once while its labels fade (half way in ~55 ms), and 50 ms later grows down to
    // the full height, slower (half in ~90 ms, there in ~300 ms), the rail's contents
    // fading in as it grows; the page slides right by the rail's width (half in ~75 ms).
    // Closing goes the other way round: the rail first shrinks back to the bar's height
    // (contents fading out), and only ~140 ms in does the bar slide home and the page
    // back left. Critically damped springs (no overshoot), rates fitted to the frames.
    property real sidebarMorphX: 0   // bar → rail, across (0 bar, 1 rail)
    property real sidebarMorphY: 0   // bar height → full height
    property real sidebarSlide: 0    // the page's shift
    property real sidebarMorphXV: 0
    property real sidebarMorphYV: 0
    property real sidebarSlideV: 0
    property real sidebarMorphTime: 0
    property bool sidebarMorphOpening: false
    property bool sidebarMorphRunning: false
    // The bar's labels and glass are gone a quarter of the way across, before the glass,
    // narrowing to the rail's width, uncovers the bar's far end; the rail's glass is in by then too.
    readonly property real sidebarBarFade: macWindowMetrics.nativeSidebar ? sidebarProgress : Math.min(1, sidebarMorphX * 4)
    function springStep(x, v, target, w, dt) {
        var d = x - target, a = v + w * d, e = Math.exp(-w * dt)
        return [target + (d + a * dt) * e, (v - w * a * dt) * e]
    }
    function snapSidebarMorph() {
        var t = sidebarMode ? 1 : 0
        sidebarMorphX = t; sidebarMorphY = t; sidebarSlide = t
        sidebarMorphXV = 0; sidebarMorphYV = 0; sidebarSlideV = 0
        sidebarMorphRunning = false
    }
    function stepSidebarMorph(dt) {
        dt = Math.min(dt, 0.05)
        sidebarMorphTime += dt
        var target = sidebarMode ? 1 : 0, open = sidebarMorphOpening, r
        if (open || sidebarMorphTime >= 0.14 || sidebarMorphY < 0.02) {
            r = springStep(sidebarMorphX, sidebarMorphXV, target, open ? 30 : 20, dt)
            sidebarMorphX = r[0]; sidebarMorphXV = r[1]
            r = springStep(sidebarSlide, sidebarSlideV, target, open ? 22 : 20, dt)
            sidebarSlide = r[0]; sidebarSlideV = r[1]
        }
        if (!open || sidebarMorphTime >= 0.05) {
            r = springStep(sidebarMorphY, sidebarMorphYV, target, open ? 18 : 25, dt)
            sidebarMorphY = r[0]; sidebarMorphYV = r[1]
        }
        if (Math.abs(sidebarMorphX - target) + Math.abs(sidebarMorphY - target) + Math.abs(sidebarSlide - target) < 0.001
                && Math.abs(sidebarMorphXV) + Math.abs(sidebarMorphYV) + Math.abs(sidebarSlideV) < 0.01)
            snapSidebarMorph()
    }
    FrameAnimation {
        running: appRoot.sidebarMorphRunning && !macWindowMetrics.nativeSidebar
        onTriggered: appRoot.stepSidebarMorph(frameTime)
        Component.onCompleted: if (!appRoot.sidebarMorphRunning) appRoot.snapSidebarMorph()
    }
    property real sidebarPreferredWidth: 282
    readonly property real sidebarMaximumWidth: Math.max(240, Math.min(420, width - 520))
    readonly property real contentLeft: sidebarProgress * sidebar.width
    property bool groupedLayoutEnabled: true
    property string groupingMethod: "Smart"
    property string lastActiveGroupingMethod: "Smart"
    onGroupedLayoutEnabledChanged: {
        if (!downloadReady) return
        if (!groupedLayoutEnabled && groupingMethod !== "Off") {
            lastActiveGroupingMethod=groupingMethod; groupingMethod="Off"
        } else if (groupedLayoutEnabled && groupingMethod === "Off") groupingMethod=lastActiveGroupingMethod
        resetCanvas()
    }
    onGroupingMethodChanged: {
        if (!downloadReady) return
        if (groupingMethod === "Off") groupedLayoutEnabled=false
        else { lastActiveGroupingMethod=groupingMethod; groupedLayoutEnabled=true }
        resetCanvas()
    }
    readonly property var effectiveInstanceGroups: groupingMethod === "Custom" ? instanceGroups : CanvasLayout.automaticGroups(sortedCards,groupingMethod)
    property string instanceGroupsJson: "[]"
    readonly property var instanceGroups: readJson(instanceGroupsJson,[]).filter(function(g){return g && g.id && Array.isArray(g.keys)})
    readonly property bool hasInstanceGroups: groupedLayoutEnabled && groupingMethod !== "Off"
    function moveInstanceGroup(from, to) {
        var groups=instanceGroups.slice()
        groups.splice(to,0,groups.splice(from,1)[0])
        instanceGroupsJson=JSON.stringify(groups)
    }
    function createInstanceGroup(name, keys) {
        name = name.trim()
        if (!name.length) return
        var groups=instanceGroups.slice(), id="group-"+Date.now(), suffix=0
        while(groups.some(function(g){return g.id===id})) id="group-"+Date.now()+"-"+(++suffix)
        groups.push({id:id,name:name,keys:[]})
        keys.forEach(function(k){groups=CanvasLayout.assignGroup(groups,k,id)})
        instanceGroupsJson=JSON.stringify(groups)
        groupedLayoutEnabled=true; groupingMethod="Custom"
        resetCanvas()
    }
    function renameInstanceGroup(id,name) {
        name=name.trim(); if(!name.length)return
        var current=instanceGroups.filter(function(g){return g.id===id})
        if(!current.length || current[0].name===name)return
        instanceGroupsJson=JSON.stringify(instanceGroups.map(function(g){return {id:g.id,name:g.id===id?name:g.name,keys:g.keys.slice()}}))
    }
    function deleteInstanceGroup(id) {
        instanceGroupsJson=JSON.stringify(instanceGroups.filter(function(g){return g.id!==id}))
        resetCanvas()
    }
    property var customInstanceOrder: []
    property string draggedInstanceKey: ""
    property int instanceDropSlot: -1
    property real instanceDragSceneY: 0
    property int canvasLayoutRevision: 0
    property real panX: 0
    property real panY: 0
    property real zoom: 1
    // Shared geometry tokens for consistent cross-platform corners.
    readonly property real panelRadius: 30
    readonly property real cardRadius: 26
    // Download toolbar: one 40 pt control height, matching the category capsules.
    readonly property real downloadControlHeight: 40
    readonly property real downloadControlRadius: 20
    readonly property real macOSWindowCornerRadius: macWindowMetrics.windowCornerRadius
    readonly property int motionMs: 280
    onSidebarModeChanged: {
        if (macWindowMetrics.nativeSidebar) macWindowMetrics.animateSidebar(sidebarMode)
        else {
            sidebarMorphOpening = sidebarMode
            sidebarMorphTime = 0
            if (glassTuning.reducedMotion) snapSidebarMorph()
            else sidebarMorphRunning = true
        }
        accountMenuOpen = false
        instancePickerOpen = false
        // Keep the canvas offsets and zoom untouched.
    }
    // The window's place and size as a normal window: what Restore goes back to and the next start
    // opens with. Frontend.cpp reads the same settings for the splash. The unset place is one that
    // no window has, so that a stored 0 counts as a change too.
    property int normalX: -100000
    property int normalY: -100000
    property int normalWidth: 1220
    property int normalHeight: 780
    property bool windowMaximized: false
    // From the settings, which are read before the window opens.
    onNormalXChanged: if (!downloadReady) x = normalX
    onNormalYChanged: if (!downloadReady) y = normalY
    onNormalWidthChanged: if (!downloadReady) width = normalWidth
    onNormalHeightChanged: if (!downloadReady) height = normalHeight
    // Maximized again after the start-up animation, whose two windows have to be in the same place.
    property bool windowPlaced: false
    onStartupDoneChanged: if (startupDone) Qt.callLater(placeWindow)
    function placeWindow() {
        if (windowPlaced) return
        windowPlaced = true
        if (windowMaximized) showMaximized()
    }
    // Late, because a window being maximized has its new size before its new state.
    Timer { id: geometryStore; interval: 250; onTriggered: appRoot.storeGeometry() }
    onXChanged: geometryStore.restart()
    onYChanged: geometryStore.restart()
    onWidthChanged: geometryStore.restart()
    onHeightChanged: geometryStore.restart()
    onVisibilityChanged: geometryStore.restart()
    onClosing: storeGeometry()
    function storeGeometry() {
        if (!windowPlaced) return
        if (visibility === Window.Maximized) windowMaximized = true
        else if (visibility === Window.Windowed) {
            windowMaximized = false
            normalX = x; normalY = y; normalWidth = width; normalHeight = height
        }
    }
    // Windows chrome: backgroundBackdrop paints inside the rounded clip; a window
    // colour would fill the square corners outside it.
    color: macWindowMetrics.nativeSidebar || customWindowChrome ? "transparent" : appRoot.backgroundColor
    // Persistent user preferences and window geometry (Qt application settings).
    Settings {
        category: "ProjectGlassPrototype091"
        property alias gradientStopsJson:appRoot.gradientStopsJson
        property alias customColorStart:appRoot.customColorStart
        property alias customColorEnd:appRoot.customColorEnd
        property alias customGradient:appRoot.customGradient
        property alias customGradientAngle:appRoot.customGradientAngle
        property alias backgroundMode: appRoot.backgroundMode
        property alias backgroundImage: appRoot.backgroundImage
        property alias backgroundPlacement: appRoot.backgroundPlacement
        property alias pictureTint: appRoot.pictureTint
        property alias pictureAccentOf: appRoot.pictureTintOf // 1.6.0 had another name, and greys
        property alias sidebarMode: appRoot.sidebarMode
        property alias sidebarWidth: appRoot.sidebarPreferredWidth
        property alias smartLayout: appRoot.smartLayout
        property alias quickCards: appRoot.quickCards
        property alias gamepadEnabled: appRoot.gamepadEnabled
        property alias gamepadSwapped: appRoot.gamepadSwapped
        property alias gamepadHints: appRoot.gamepadHints
        property alias checkControllerMod: appRoot.checkControllerMod
        property alias startsWithoutControllerMod: appRoot.startsWithoutControllerModJson
        property alias spotlightSearch: appRoot.spotlightSearch
        property alias macWindowControls: appRoot.macWindowControls
        property alias greyInactiveWindowButtons: appRoot.greyInactiveWindowButtons
        property alias greyInactiveWindow: appRoot.greyInactiveWindow
        property alias accentSwitches: appRoot.accentSwitches
        property alias cardGlow: appRoot.cardGlow
        property alias cardGlassTintOpacity: appRoot.cardGlassTintOpacity
        property alias cardCaptionShade: appRoot.cardCaptionShade
        property alias selectionGlow: appRoot.selectionGlow
        property alias textShadow: appRoot.textShadow
        property alias selectionLift: appRoot.selectionLift
        property alias cardGlassFrost: appRoot.cardGlassFrost
        property alias cardGlassDimming: appRoot.cardGlassDimming
        property alias cardGlassCaption: appRoot.cardGlassCaption
        property alias cardGlassBlur: appRoot.cardGlassBlur
        property alias useSystemFont: appRoot.useSystemFont
        property alias boldText: appRoot.boldText
        property alias downloadCategoryMenu: appRoot.downloadCategoryMenu
        property alias downloadListStyle: appRoot.downloadListStyle
        property alias downloadRowStyle: appRoot.downloadRowStyle
        property alias fitDownloads: appRoot.fitDownloads
        property alias addRequiredMods: appRoot.addRequiredMods
        property alias downloadCards: appRoot.downloadCards
        property alias downloadCardRadius: appRoot.downloadCardRadius
        property alias downloadCardScale: appRoot.downloadCardScale
        property alias downloadCardGap: appRoot.downloadCardGap
        property alias downloadShelfRows: appRoot.downloadShelfRows
        property alias downloadCardSummary: appRoot.downloadCardSummary
        property alias shelfSortsJson: appRoot.shelfSortsJson
        property alias startupAnimation: appRoot.startupAnimation
        property alias hdrOutput: appRoot.hdrOutputEnabled
        property alias hdrGamma22: appRoot.hdrGamma22
        property alias afterLaunch: appRoot.afterLaunch
        property alias processPriority: appRoot.processPriority
        property alias optimizeMemoryBeforeLaunch: appRoot.optimizeMemoryBeforeLaunch
        property alias checkModsBeforeLaunch: appRoot.checkModsBeforeLaunch
        property alias backupWorldsBeforeLaunch: appRoot.backupWorldsBeforeLaunch
        property alias worldBackupsKept: appRoot.worldBackupsKept
        property alias downloadFavoritesJson: appRoot.downloadFavoritesJson
        property alias themeChoice: appRoot.themeChoice
        property alias appearanceMode: appRoot.appearanceMode
        property alias appliedThemeId: appRoot.appliedThemeId
        property alias glassPresetsJson: appRoot.glassPresetsJson
        property alias autoTranslateDescriptions: appRoot.autoTranslateDescriptions
        property alias glassPresetChoice: appRoot.glassPresetChoice
        property alias themeCat: appRoot.themeCat
        property alias customAccent: appRoot.customAccent
        property alias savedPickerColorsJson: appRoot.savedPickerColorsJson
        property alias pickerMode: appRoot.colorPickerMode
        property alias sidebarGuideSeen: appRoot.sidebarGuideSeen
        property alias globalMemoryMiB: appRoot.globalMemoryMiB
        Component.onCompleted: appRoot.syncCoreMemory()
        property alias glassOpacity: appRoot.glassOpacity
        property alias glassSettingsVisible: appRoot.glassSettingsVisible
        property alias cardTuningVisible: appRoot.cardTuningVisible
        property alias performanceMode: appRoot.performanceMode
        property alias ultraPerformance: appRoot.ultraPerformance
        property alias pickerBlurAmount: appRoot.pickerBlurAmount
        property alias pickerShadowAmount: appRoot.pickerShadowAmount
        property alias pickerVertical: appRoot.pickerVertical
        property alias autoSelect: appRoot.autoSelect
        property alias sortMode: appRoot.sortMode
        property alias selectedId: appRoot.selectedId
        property alias sidebarInstancesExpanded: appRoot.sidebarInstancesExpanded
        property alias sidebarQuickVersion: appRoot.sidebarQuickVersion
        property alias sidebarQuickLoader: appRoot.sidebarQuickLoader
        property alias downloadCategory: appRoot.downloadCategory
        property alias downloadProvider: appRoot.downloadProvider
        property alias downloadFitsOnly: appRoot.downloadFitsOnly
        property alias activePage: appRoot.activePage
        property alias groupedLayoutEnabled: appRoot.groupedLayoutEnabled
        property alias lastActiveGroupingMethod: appRoot.lastActiveGroupingMethod
        property alias groupingMethod: appRoot.groupingMethod
        property alias collapsedInstanceGroupsJson: appRoot.collapsedInstanceGroupsJson
        property alias deletedQuickCards: appRoot.deletedQuickCards
        property alias instanceGroupsJson: appRoot.instanceGroupsJson
        property alias customInstanceOrder: appRoot.customInstanceOrder
        property alias canvasLayoutRevision: appRoot.canvasLayoutRevision
        property alias freeAvoidOverlap:appRoot.freeAvoidOverlap
        property alias freeMinimumGap:appRoot.freeMinimumGap
        property alias freeCanvasEnabled:appRoot.freeCanvasEnabled
        property alias groupCardSizesJson:appRoot.groupCardSizesJson
        property alias customCardSizesJson:appRoot.customCardSizesJson
        property alias freeRectsJson:appRoot.freeRectsJson
        property alias freeHiddenJson:appRoot.freeHiddenJson
        property alias launchPinsJson:appRoot.launchPinsJson
        property alias taskbarMenu:appRoot.taskbarMenu
        property alias albumShown:appRoot.albumShown
        property alias panX: appRoot.panX
        property alias panY: appRoot.panY
        property alias zoom: appRoot.zoom
        property alias windowWidth: appRoot.normalWidth
        property alias windowHeight: appRoot.normalHeight
        property alias windowX: appRoot.normalX
        property alias windowY: appRoot.normalY
        property alias windowMaximized: appRoot.windowMaximized
    }

    // Window-space navigation: top 14pt + height 56pt + equal bottom gap 14pt.
    // The bar's distance from the window top, and the same again from the bar down to the
    // page's first row (user 2026-12-10: both a little higher, was 14). Sideways it stays 14.
    readonly property real navigationTopInset: 10
    readonly property real navigationSideInset: 14
    // Compact navigation hidden while a project page is scrolled down
    // (releasePage.trackScroll); 0..1 with an Apple-style ease.
    property bool navigationCollapsed: false
    property real navigationCollapse: navigationCollapsed && activePage === "Download" && !sidebarMode ? 1 : 0
    Behavior on navigationCollapse { enabled: !glassTuning.reducedMotion; NumberAnimation { duration: 420; easing.type: Easing.OutQuint } }
    // iPad's top tab bar (user's recording, 2026-12-09): 44 pt, text only.
    readonly property real navigationBarHeight: 44
    readonly property real compactPageTop: navigationTopInset * 2 + navigationBarHeight
    readonly property real sidebarPageTop: sidebar.y + sidebar.contentTop
    readonly property real sidebarPageWindowTop: sidebarPageTop + contentItem.y
    function pageTop() {
        return (compactPageTop - contentItem.y) * (1 - sidebarProgress) + sidebarPageTop * sidebarProgress
    }
    function panelHeight(top) {
        // Full-window dock: bottom inset 20, then its height, then a 16pt clear gap.
        return Math.max(0,height-contentItem.y-20-bottomDock.barHeight-16-top)
    }
    readonly property real compactContentRise: 12 * (1 - sidebarProgress)
    property bool sidebarDownloadExpanded: true
    property var sidebarDownloadAnchor: null
    readonly property bool sidebarDownloadTools: macWindowMetrics.nativeGlassDock && sidebarProgress > 0.5 && sidebarDownloadAnchor !== null
    // Windows (Apple Music style): with the sidebar open, download categories
    // are sub-items under Download and the toolbar collapses to one row.
    readonly property bool sidebarDownloadCategories: customWindowChrome && sidebarProgress > 0.5
    function syncNativePageUI() {
        if (!downloadReady || !macWindowMetrics.nativeGlassDock) return
        var editor = instanceEditorLoader.item, settingsPage = settingsPageLoader.item
        var page = activePage === "Instance" ? (editor ? (editorTab === "Minecraft Log" ? editor.logControlsArea : editor.memoryArea) : null) : (activePage === "Settings" ? settingsPage : downloadPageLoader.item)
        if (!page || !settingsPage) return
        var point = page.mapToItem(null, 0, 0)
        macWindowMetrics.setPageUI({editorTab: editorTab, logKeepUpdating: logKeepUpdating, logWrapLines: logWrapLines,
            gradientStops:gradientStops,customGradient:customGradient,customColorStart:customColorStart.toString(),customGradientAngle:customGradientAngle,themeChoice: themeChoice, customAccent: customAccent.toString(), accent: accent.toString(),
            edgeX: contentLeft, settingsTop: settingsPage.mapToItem(null,0,0).y, page: activePage, sidebarDownloads: sidebarDownloadTools, categoriesExpanded: sidebarDownloadExpanded,
            categoryX: sidebarDownloadAnchor ? sidebarDownloadAnchor.mapToItem(null,0,0).x : 0,
            categoryY: sidebarDownloadAnchor ? sidebarDownloadAnchor.mapToItem(null,0,0).y : 0,
            categoryWidth: sidebarDownloadAnchor ? sidebarDownloadAnchor.width : 0,
            categoryHeight: sidebarDownloadAnchor ? sidebarDownloadAnchor.height : 0,
            sidebarClipTop: sidebar.sidebarScroll.mapToItem(null,0,0).y - (sidebarDownloadAnchor ? sidebarDownloadAnchor.mapToItem(null,0,0).y : 0),
            sidebarClipBottom: sidebarAccountFooter.mapToItem(null,0,0).y - 14 - (sidebarDownloadAnchor ? sidebarDownloadAnchor.mapToItem(null,0,0).y : 0), x: point.x, y: point.y,
            width: page.width, height: page.height,
            visible: (activePage === "Instance" && editorTab === "Settings") || activePage === "Settings" || (activePage === "Download" && !downloadSelection),
            dark: darkMode,
            interactive: !prismConnection.shown && !accountMenuOpen && !instancePickerOpen && !(searchExpanded && activePage === "Launch"),
            smart: smartLayout, grouped: groupedLayoutEnabled, groupingMethod: groupingMethod, quick: quickCards, background: backgroundMode,
            instanceDefault: editingMetadata.useDefaultMemory !== false,
            memoryTotal: systemMemory.totalMiB || 0, memoryUsed: systemMemory.usedMiB || 0,
            memory: activePage === "Instance" ? effectiveMemoryMiB(editingInstanceKey) : clampMemory(globalMemoryMiB), memoryLimit: memoryLimitMiB, memoryStatus: memoryStatus,
            image: backgroundImage, placement: backgroundPlacement, glass: glassOpacity,
            provider: downloadProvider, providers: downloadProviders, query: downloadSearch, category: downloadCategory,
            sort: downloadSort, loader: downloadLoaderFilter, busy: downloadData.catalogueBusy})
    }
    Connections {
        target: macWindowMetrics
        function onPageControlChanged(key, value) {
            if(key === "prismConnection")prismConnection.open()
            else if(key === "logKeepUpdating") appRoot.logKeepUpdating=value
            else if(key === "logWrapLines") appRoot.logWrapLines=value
            else if (key === "themeChoice") appRoot.themeChoice=value
            else if(key === "customAccent") { appRoot.customAccent=value; appRoot.themeChoice="Custom" }
            else if(key === "sidebarGuide") appRoot.showSidebarGuide()
            else if (key === "grouped") appRoot.groupedLayoutEnabled = value
            else if (key === "groupingMethod") appRoot.groupingMethod = value
            else if (key === "smart") appRoot.smartLayout = value
            else if (key === "quick") appRoot.quickCards = value
            else if (key === "background") {
                appRoot.chooseBackground(value)
                if (appRoot.choosingSlides && !wallpapers.chosen) slideFolderDialog.open()
            }
            else if (key === "placement") appRoot.backgroundPlacement = value
            else if (key === "instanceDefault") appRoot.setInstanceMetadata(appRoot.editingInstanceKey, {useDefaultMemory: value})
            else if (key === "instanceMemory") appRoot.setInstanceMetadata(appRoot.editingInstanceKey, {memoryMiB: appRoot.clampMemory(value)})
            else if (key === "memory") appRoot.globalMemoryMiB = appRoot.clampMemory(value)
            else if (key === "glass") appRoot.glassOpacity = value
            else if (key === "chooseImage") {if(appRoot.backgroundMode!=="Custom color")backgroundFileDialog.open()}
            else if(key==="gradientStops")appRoot.gradientStopsJson=JSON.stringify(value)
            else if(key==="customGradient")appRoot.customGradient=value
            else if(key==="customColorStart")appRoot.customColorStart=value
            else if(key==="customGradientAngle")appRoot.customGradientAngle=appRoot.snapGradientAngle(value)
            else if (key === "provider") appRoot.downloadProvider = value
            else if (key === "query") appRoot.downloadSearch = value
            else if (key === "searchSubmit") appRoot.submitDownloadSearch(value)
            else if (key === "accountClose") appRoot.accountMenuOpen = false
            else if (key === "accountSettings") { appRoot.accountMenuOpen = false; appRoot.activePage = "Settings" }
            else if (key === "accountMicrosoft") {
                appRoot.accountMenuOpen = false
                prismBridge.useMicrosoft()
            }
            else if (key === "category") appRoot.openDownloadCategory(value)
            else if (key === "sort") appRoot.downloadSort = value
            else if (key === "loader") appRoot.downloadLoaderFilter = value
            else if (key === "refresh") appRoot.refreshCatalogue()
        }
    }

    function queueSidebarMaterials() {
        if (macNativeGlue && downloadReady && sidebarMaterialSync) sidebarMaterialSync.restart()
    }
    function syncNativeSearchButton() {
        if (!downloadReady || !searchDock || !searchDock.searchToggle) return
        var target = appRoot.searchExpanded ? searchDock.searchToggle : searchDock
        var point = target.mapToItem(null, 0, 0)
        macWindowMetrics.setSearchButton(point.x, point.y, target.height, searchDock.opacity,
            searchDock.visible && searchDock.enabled && !appRoot.searchExpanded && !appRoot.accountMenuOpen && !appRoot.instancePickerOpen,
            appRoot.searchExpanded)
        var panelPoint = searchDock.mapToItem(null, 0, 0)
        macWindowMetrics.setSearchPanel(panelPoint.x, panelPoint.y, searchDock.width, searchDock.height,
            searchDock.opacity, searchDock.visible && appRoot.searchExpanded && !appRoot.accountMenuOpen && !appRoot.instancePickerOpen,
            appRoot.searchText, appRoot.groupingMethod, appRoot.zoom)
    }

    Timer {
        id: sidebarMaterialSync
        interval: 0
        onTriggered: appRoot.syncSidebarMaterials()
    }
    property string sidebarMaterialSignature: ""
    function syncSidebarMaterials() {
        var rows = []
        if (sidebarProgress > 0.001 && macWindowMetrics.nativeSidebar) {
            var clipTop = sidebar.sidebarScroll.mapToItem(null, 0, 0).y
            var clipBottom = sidebarAccountFooter.mapToItem(null, 0, 0).y - 14
            function visit(item, clipped) {
                if (!item || !item.visible) return
                if (item.objectName === "sidebarGlassControl") {
                    var point = item.mapToItem(null, 0, 0)
                    var top = clipped ? Math.max(point.y, clipTop) : point.y
                    var bottom = clipped ? Math.min(point.y + item.height, clipBottom) : point.y + item.height
                    if (bottom > top && item.width > 0)
                        rows.push({x: point.x, y: top, width: item.width, height: bottom - top,
                                   radius: item.radius, active: !!item.nativeSelected, role: item.nativeRole || "row",
                                   opacity: Math.min(1, sidebarProgress * 1.7)})
                }
                for (var i = 0; i < item.children.length; ++i) visit(item.children[i], clipped)
            }
            visit(sidebar, true)
            visit(sidebarAccountFooter, false)
        }
        var signature = JSON.stringify(rows)
        if (signature === sidebarMaterialSignature) return
        sidebarMaterialSignature = signature
        macWindowMetrics.setSidebarControls(rows)
    }
    // macOS: hands the native AppKit materials their geometry every frame.
    // Nothing reads it elsewhere, so other platforms skip the per-frame work.
    Connections {
        target: appRoot
        enabled: appRoot.macNativeGlue
        function onAfterAnimating() {
            macWindowMetrics.setEditorGlass(appRoot.activePage === "Launch" ? appRoot.contentItem : appRoot.activePage === "Download" ? (appRoot.downloadSelection ? releasePageLoader.item : downloadPageLoader.item) : instanceEditorLoader.item,
                appRoot.activePage === "Instance" || appRoot.activePage === "Download" || appRoot.activePage === "Launch")
            appRoot.syncNativePageUI()
            appRoot.syncCanvasCards()
            if(canvasQuickDownload.shown)macWindowMetrics.setAccountGlass(canvasQuickDownload.item.contentItem,true)
            if(accountSettingsPopup.shown)macWindowMetrics.setAccountGlass(accountSettingsPopup.item.contentItem,true)

            appRoot.syncSidebarMaterials()
            appRoot.syncNativeSearchButton()
            macWindowMetrics.setAccountButton(appRoot.width - 62, 18,
                Math.max(0, 1 - appRoot.sidebarProgress * 4),
                appRoot.sidebarProgress < 0.999, !appRoot.accountMenuOpen)
            if (sidebar.sidebarCloseButton) {
                var point = sidebar.sidebarCloseButton.mapToItem(null, 0, 0)
                macWindowMetrics.setSidebarButton(point.x, point.y, appRoot.sidebarProgress, topBar.parent.height)
            }
        }
    }
    Connections {
        target: appRoot
        function onSelectedIdChanged() { appRoot.queueSidebarMaterials() }
        function onSidebarInstancesExpandedChanged() { appRoot.queueSidebarMaterials() }
        function onSidebarQuickDownloadExpandedChanged() {
            appRoot.queueSidebarMaterials()
            if (appRoot.sidebarQuickDownloadExpanded) downloadData.loadQuickVersions(false)
        }
    }
    Connections {
        target: macWindowMetrics
        function onNativeSidebarChanged() {
            if (macWindowMetrics.nativeSidebar)
                macWindowMetrics.animateSidebar(appRoot.sidebarMode, true)
        }
    }
    // Glass-styled ComboBox keeps Qt's native selection, keyboard and popup
    // handling while placing the popup in the unclipped application overlay.
    // iPadOS / macOS Settings layout: inset grouped sections of rows, each row
    // with a coloured symbol tile, a title, trailing controls and a separator
    // that starts at the title.
    function settingsContentFollows(item) {
        var siblings = item.parent ? item.parent.children : []
        var found = false
        for (var i = 0; i < siblings.length; ++i) {
            if (siblings[i] === item) found = true
            else if (found && siblings[i].visible && siblings[i].height > 0) return true
        }
        // Repeater delegates wrap each setting in its own Column; the next
        // setting is then outside it. Such a wrapper says so itself.
        return !!(item.parent && item.parent.settingsGroupContinues === true)
    }
    FontMetrics { id: cardTitleMetrics; font.pixelSize: 18; font.bold: true }
    // A card title's size: down to 4/5 when its longest word does not fit the column.
    function cardTitleSize(text, width, base) {
        var widest = 0
        if (width > 0) text.split(/[\s\u200B]+/).forEach(function(word) { widest = Math.max(widest, cardTitleMetrics.advanceWidth(word) * base / 18) })
        return widest > width ? Math.max(Math.round(base * 0.8), Math.floor(base * width / widest)) : base
    }

    // Quick Download cards. A fresh install shows just these three.
    readonly property var quickCardRecords: [["fabric","Fabric"],["neoforge","NeoForge"],["quilt","Quilt"]].map(function(q) {
        return {key:q[0],coverKey:q[0],label:q[1],version:"Quick download",hours:0,launches:0,installed:false,lastPlayed:false,running:false}
    })
    // They and the core's instances, by syncPrismInstances.
    ListModel { id: instances }
    // Every card, in the order chosen. Its record is made anew only when something in it changes:
    // what holds on to an unchanged one is not told, so a game's play time redraws one card.
    readonly property var madeCards: ({}) // Key → {text, card}; filled here.
    readonly property var allCards: {
        var cards=quickCardRecords.filter(function(q){return quickCards && deletedQuickCards.indexOf(q.key)<0}).concat(coreInstances).map(function(v) {
            var card={key:v.key,label:v.label,version:v.version,hours:v.hours,launches:v.launches,installed:v.installed,coverKey:v.coverKey||v.key,
                      background:(cardMetadata[v.key]||{}).background||"",backgroundPlacement:artworkPlacement(v.key)}
            var text=JSON.stringify(card),made=madeCards[v.key]
            if(!made || made.text!==text)made=madeCards[v.key]={text:text,card:card}
            return made.card
        })
        // The engine's sort does not keep the order of equals: cards nobody has played changed
        // places whenever another one came or went.
        var before = {}
        cards.forEach(function(c, i) { before[c.key] = i })
        if (sortMode === "Name") cards.sort(function(x,y) { return x.label.localeCompare(y.label) || before[x.key] - before[y.key] })
        else if (sortMode === "Smart") cards.sort(function(x,y) { return y.hours - x.hours || y.launches - x.launches || before[x.key] - before[y.key] })
        else if (sortMode === "Custom") {
            var place={}
            customInstanceOrder.forEach(function(key,i){place[key]=i})
            function placeOf(card) { return place[card.key]===undefined ? 100000 : place[card.key] }
            cards.sort(function(x,y) { return placeOf(x) - placeOf(y) || before[x.key] - before[y.key] })
        }
        return cards
    }
    // For the items of the canvas and the sidebar. Cards that are gone stay in it: their items
    // look once more before they go.
    readonly property var cardOf: { var map={}; if(allCards)for(var key in madeCards)map[key]=madeCards[key].card; if(pinCards)for(var id in madePins)map[id]=madePins[id].card; return map }
    // What the search leaves of them.
    readonly property var sortedCards: {
        var wanted=searchText.toLowerCase()
        return wanted.length ? allCards.filter(function(c){return (c.label+" "+c.version).toLowerCase().indexOf(wanted)>=0}) : allCards
    }
    // ---- Worlds, servers and friends on the Launch page (LaunchPins.h) ----
    // Kept as [{key: instance, kind: "world", "server" or "friend", place: its folder, its address
    // or the friend's id, name}]; of a friend also face (a picture) and played (ms since 1970, the
    // last start from here). Each is a card on the canvas among the instances', which leads straight into it.
    property string launchPinsJson: "[]"
    readonly property var launchPinList: readJson(launchPinsJson,[]).filter(function(p){return p && p.key && p.place && (p.kind==="world" || p.kind==="server" || (p.kind==="friend" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(p.place)))})
                                         .map(function(p){return {id:pinId(p.key,p.kind,p.place),key:p.key,kind:p.kind,place:p.place,name:p.name || p.place,face:p.face || "",played:p.played || 0}})
    function savePins(list) { launchPinsJson=JSON.stringify(list.map(function(p){var kept={key:p.key,kind:p.kind,place:p.place,name:p.name};if(p.face)kept.face=p.face;if(p.played)kept.played=p.played;return kept})) }
    function pinId(key,kind,place) { return "pin:"+kind+":"+key+":"+place }
    function isPinned(key,kind,place) { var id=pinId(key,kind,place);return launchPinList.some(function(p){return p.id===id}) }
    function setPinned(key,kind,place,name,on) {
        var id=pinId(key,kind,place),list=launchPinList.filter(function(p){return p.id!==id})
        if(on)list.push({key:key,kind:kind,place:place,name:name || place})
        else forgetCards([id])
        savePins(list)
        if(!on && selectedCardKeys.indexOf(id)>=0)selectedCardKeys=[selectedId]
    }
    // Once for each instance: again, it is the same card with another name or a new face.
    function pinFriend(key,id,name,face) {
        var list=launchPinList.slice(),at=list.findIndex(function(p){return p.id===pinId(key,"friend",id)})
        if(at<0)list.push({key:key,kind:"friend",place:id,name:name,face:face})
        else list[at]=Object.assign({},list[at],{name:name,face:face || list[at].face})
        savePins(list)
    }
    // Essential's address of a player, whatever world they host.
    function playFriend(card,known,there) {
        if(!known) {
            friendAsked=card
            if(prismBridge.askEssential(card.owner))return
        }
        friendAsked=null
        if(known && !there)notify(card.label,tr("Essential was not found in “%1”. Without it the game cannot reach your friend's world.").replace("%1",card.version))
        savePins(launchPinList.map(function(p){return p.id===card.key ? Object.assign({},p,{played:Date.now()}) : p}))
        startGame(card.owner,{kind:"friend",place:card.place+".essential-sps"})
    }
    property var friendAsked: null
    Connections { target:prismBridge;function onEssentialKnown(key,there) { if(appRoot.friendAsked && appRoot.friendAsked.owner===key)appRoot.playFriend(appRoot.friendAsked,true,there) } }
    onLaunchPinListChanged: Qt.callLater(watchPins)
    onCoreInstancesChanged: if(launchPinList.length)pinsRefresh.restart() // A game that ended has played a world.
    function watchPins() { if(coreSynced)launchPins.watch(launchPinList.filter(function(p){return p.kind!=="friend"})) }
    Timer { id:pinsRefresh;interval:700;onTriggered:launchPins.refresh() }
    readonly property bool pinsSeen: activePage==="Launch" && active && launchPinList.length>0
    onPinsSeenChanged: if(pinsSeen)pinsRefresh.restart()
    Timer { interval:60000;repeat:true;triggeredOnStart:true;running:appRoot.pinsSeen && appRoot.launchPinList.some(function(p){return p.kind==="server"});onTriggered:launchPins.ask() }
    readonly property var madePins: ({})
    readonly property var pinCards: {
        if(macNativeGlue)return []
        var owners={},wanted=searchText.toLowerCase()
        coreInstances.forEach(function(r){owners[r.key]=r})
        var known=launchPins.facts // Once: each read makes a copy, pictures included.
        return launchPinList.filter(function(p){return !!owners[p.key]}).map(function(p) {
            var facts=known[p.id] || {},owner=owners[p.key]
            var card={key:p.id,pin:true,kind:p.kind,place:p.place,owner:p.key,label:facts.name || p.name,version:owner.label,installed:true,coverKey:owner.coverKey || "vanilla",
                      hours:0,launches:0,background:facts.icon || p.face,backgroundPlacement:{},gone:facts.there===false,played:facts.played || p.played,mode:facts.mode || "",
                      state:facts.state || "",online:facts.online || 0,most:facts.most || 0,ping:facts.ping || 0}
            var text=JSON.stringify(card),made=madePins[p.id]
            if(!made || made.text!==text)made=madePins[p.id]={text:text,card:card}
            return made.card
        }).filter(function(c){return !wanted.length || (c.label+" "+c.version).toLowerCase().indexOf(wanted)>=0})
    }
    // The one card that is chosen, if it is one of these.
    readonly property var selectedPin: selectedCardKeys.length===1 && pinCards.find(function(c){return c.key===selectedCardKeys[0]}) || null
    readonly property string focusedCard: selectedPin ? selectedPin.key : selectedId
    function playPin(card) {
        if(card.gone) { notify(card.label,tr("This world is no longer in “%1”.").replace("%1",card.version));launchPins.refresh();return }
        if(card.kind==="friend") { playFriend(card);return }
        // Minecraft goes into a world by itself since 1.20 (23w14a); any version joins a server.
        var game=instanceTarget(card.owner).game,old=/^1\.(\d+)/.exec(game),snapshot=/^(\d\d)w(\d\d)/.exec(game)
        if(card.kind==="world" && (old ? Number(old[1])<20 : snapshot ? Number(snapshot[1]+snapshot[2])<2314 : false)) {
            notify(card.label,tr("Minecraft %1 cannot open a world by itself. Choose it under Singleplayer.").replace("%1",game))
            startGame(card.owner)
        } else startGame(card.owner,{kind:card.kind,place:card.place})
    }
    function openPinMenu(card,x,y) {
        selectedCardKeys=[card.key];selectedId=card.owner
        var menu=pinContextMenu.get()
        menu.card=card;accountMenuOpen=false
        menu.show(x,y)
    }
    // ---- The album (Album.h) ----
    // Shown among the pages where it is wanted (Settings › General); from an instance's
    // screenshots it can be opened all the same, and is among them while it is open.
    property bool albumShown: false
    // On its own: the list must not be made anew with every page, or the bars start over
    // instead of gliding there.
    readonly property bool albumListed: (albumShown || activePage==="Album") && !macNativeGlue
    readonly property var pages: albumListed ? ["Launch","Download","Album","Settings"] : ["Launch","Download","Settings"]
    function dayText(ms) {
        if(prismBridge.languageRevision<0)return ""
        var day=new Date(ms),today=new Date(),days=Math.round((new Date(today.getFullYear(),today.getMonth(),today.getDate())-new Date(day.getFullYear(),day.getMonth(),day.getDate()))/86400000)
        return days===0 ? tr("Today") : days===1 ? tr("Yesterday") : day.toLocaleDateString(Qt.locale(prismBridge.currentLanguage()),Locale.LongFormat)
    }
    function copyShot(shot) { if(shot)album.copy(shot.file) }
    // The picture that is open in front covers the notice: it says so itself.
    signal shotDone(string what,bool ok)
    property bool shotOpen: false
    function useShot(shot) {
        if(!shot || !instanceRecord(shot.key))return
        var ok=cardStore.setPictures([shot.key],shot.file)
        shotDone("card",ok)
        if(!shotOpen)notify(tr("Background"),ok ? tr("“%1” has this picture on its card now.").replace("%1",shot.from) : tr("Choose a PNG, JPG, WebP or BMP picture up to 16 MB."))
    }
    Connections {
        target:album
        function onCopied(ok) {
            appRoot.shotDone("copy",ok)
            if(!appRoot.shotOpen)appRoot.notify(appRoot.tr("Album"),ok ? appRoot.tr("Copied. Paste it into a chat or a document.") : appRoot.tr("The picture could not be read."))
        }
    }
    // ---- The launcher's button on the taskbar (Taskbar.h) ----
    property bool taskbarMenu: true
    Binding { target:taskbar;property:"pins";value:{ var known=launchPins.facts;return appRoot.launchPinList.map(function(p){var facts=known[p.id] || {};return {key:p.key,kind:p.kind,place:p.place,label:facts.name || p.name}}) } }
    Binding { target:taskbar;property:"listed";value:appRoot.taskbarMenu && !appRoot.macNativeGlue;when:appRoot.coreSynced }
    Connections { target:appRoot;function onCoreInstancesChanged() { taskbar.refresh() } }
    readonly property real workDone: prismBridge.installing ? prismBridge.installProgress : instanceSync.state==="downloading" && instanceSync.total>0 ? instanceSync.completed/instanceSync.total : -1
    onWorkDoneChanged: taskbar.setProgress(appRoot,workDone)
    // How long ago, in as few words as fit on a card.
    property int minutes: 0 // Counted while they are seen, or the times would stand still.
    Timer { interval:60000;repeat:true;triggeredOnStart:true;running:appRoot.pinsSeen;onTriggered:appRoot.minutes++ }
    function agoText(ms) {
        if(!ms || minutes<0 || prismBridge.languageRevision<0)return "" // Read, so that both are followed.
        var past=Math.floor((Date.now()-ms)/60000),day=new Date(ms),today=new Date()
        if(past<1)return tr("Just now")
        if(past<60)return tr("%1 min ago").replace("%1",past)
        var days=Math.round((new Date(today.getFullYear(),today.getMonth(),today.getDate())-new Date(day.getFullYear(),day.getMonth(),day.getDate()))/86400000)
        return days<=0 ? tr("%1 h ago").replace("%1",Math.floor(past/60)) : days===1 ? tr("Yesterday") : days<7 ? tr("%1 days ago").replace("%1",days) : day.toLocaleDateString(Qt.locale(prismBridge.currentLanguage()),Locale.ShortFormat)
    }
    function modeText(mode) { return mode ? tr(mode) : "" }
    readonly property var sidebarInstances: sortedCards.filter(function(c){return c.installed})
    // Key → its place among them, for the line that shows where a dragged row goes.
    readonly property var sidebarOrder: { var map={}; sidebarInstances.forEach(function(c,i){map[c.key]=i}); return map }
    function updateInstanceDrop(sceneY) {
        instanceDragSceneY=sceneY
        var y=sidebar.instanceRows.mapFromItem(null,0,sceneY).y, top=0, slot=0
        for(var i=0;i<sidebarRows.length;i++) {
            var row=sidebarRows[i], height=row.type==="header"?28:35
            if(row.type==="instance") {
                slot=sidebarOrder[row.key]
                if(y<top+height/2)break
                slot++
            }
            top+=height+3
        }
        instanceDropSlot=slot // Once: every row's lines follow it.
    }
    function endInstanceDrag() { draggedInstanceKey=""; instanceDropSlot=-1 }
    function commitInstanceDrop(key, slot) {
        if (!key || slot < 0 || !sidebarInstances.length) return
        // The whole order, also of what a search or a setting leaves out now.
        var keys=allCards.map(function(c){return c.key}), all=[]
        for(var i=0;i<instances.count;i++)all.push(instances.get(i).key)
        customInstanceOrder.filter(function(k){return all.indexOf(k)>=0}).concat(all).forEach(function(k){if(keys.indexOf(k)<0)keys.push(k)})
        var after = slot >= sidebarInstances.length
        var target = sidebarInstances[after ? sidebarInstances.length-1 : slot].key
        customInstanceOrder = CanvasLayout.reorder(keys, key, target, after)
        sortMode="Custom"
    }
    // The bar also shows a Quick Download card that has been put away.
    readonly property var selectedDockCard: allCards.concat(quickCardRecords).find(function(c){return c.key===selectedId}) || null
    readonly property string selectedDockArtwork: selectedDockCard ? (selectedDockCard.background || defaultCardArt(selectedDockCard)) : ""
    readonly property bool selectedDockDefaultArtwork: !selectedDockCard || !selectedDockCard.background
    function syncDockArtwork() {
        macWindowMetrics.setDockArtwork(selectedDockArtwork,selectedDockDefaultArtwork)
        macWindowMetrics.setDockInfo(selectedLabel(),selectedVersion())
    }
    onSelectedDockArtworkChanged: syncDockArtwork()
    onSelectedDockDefaultArtworkChanged: syncDockArtwork()
    function selectedLabel() {
        var record=instanceRecord(selectedId)
        return record ? record.label : appRoot.tr("Select a version")
    }
    // An instance named after its version ("Fabric 26.3") is named once.
    readonly property string targetText: {
        var name = selectedLabel(), version = selectedVersion()
        return !version || name.indexOf(version) >= 0 ? name : name + " · " + version
    }
    function selectedVersion() {
        var record=instanceRecord(selectedId)
        return record ? record.version : ""
    }
    function chooseCard(c,keepSelection) {
        if (!c || !c.key) return
        if(!keepSelection) selectedCardKeys=[c.key]
        selectedId = c.owner || c.key // Of a pinned world, the instance it is in.
    }
    function defaultCardArt(c) {
        var key=c.coverKey||"vanilla"
        if(["fabric","forge","neoforge","quilt"].indexOf(key)<0)key="vanilla"
        return Qt.resolvedUrl("assets/default-"+key+((key==="vanilla"||key==="forge")?".png":".svg")).toString()
    }
    function activateCard(c) {
        chooseCard(c)
        if (c.pin) playPin(c)
        else if (!c.installed) {
            var loaders = {fabric:"Fabric",forge:"Forge",neoforge:"NeoForge",quilt:"Quilt"}
            sidebarQuickLoader = loaders[c.coverKey] || "Vanilla"
            canvasQuickDownload.open()
        } else startGame(c.key)
    }
    function toggleSearch() {
        searchExpanded = !searchExpanded
        if (searchExpanded && !macWindowMetrics.nativeGlassDock) searchDock.searchInput.forceActiveFocus()
        else searchDock.searchInput.focus = false
    }
    // The bar's search button, on every page (user, 2026-12-09): Launch searches the
    // instances (the search pane, closed until asked for); Download focuses its search
    // field, which is always out; Settings opens the settings search, closed until asked for.
    property bool settingsSearchOpen: false
    readonly property bool pageSearchOpen: activePage === "Launch" ? searchExpanded
                                          : activePage === "Settings" ? settingsSearchOpen : false
    function barSearch() {
        if (activePage === "Launch") toggleSearch()
        else if (activePage === "Download") focusDownloadSearch()
        else if (activePage === "Settings") { if (settingsSearchOpen) closeSettingsSearch(); else openSettingsSearch() }
    }
    // The pages live in other scopes: they focus their own fields on these.
    signal downloadSearchRequested()
    function focusDownloadSearch() {
        // A details view hides the toolbar: back to the list first.
        if (downloadSelection) downloadSelection = null
        Qt.callLater(downloadSearchRequested)
    }
    function openSettingsSearch() { settingsSearchOpen = true }
    function closeSettingsSearch() { settingsSearchOpen = false }
    // Glyph boxes sized so the drawn symbols match iPad (sidebar 20.5 pt wide, search 17 pt).
    readonly property real barSidebarGlyph: 24
    readonly property real barSearchGlyph: 23
    // What the keyboard on the screen covers of the window (Windows shows it for a field that was touched).
    property real keyboardHeight: 0
    Binding { target: appRoot; property: "keyboardHeight"; value: inputMode.keyboardTop >= 0 ? Math.max(0, appRoot.height - inputMode.keyboardTop) : 0 }
    // Settings › Touch and controllers.
    property bool gamepadEnabled: true
    property bool gamepadSwapped: false
    property bool gamepadHints: true
    // A list pulled past its end gives and springs back under a finger; the wheel stops there.
    readonly property int listEdge: inputMode.touch ? Flickable.DragAndOvershootBounds : Flickable.StopAtBounds
    property bool cardSizeEditing:false
    // Mouse wheel distance per angleDelta unit, as Flickable scrolls: the
    // system's lines per notch (Frontend.cpp) × 24 px over 120 units.
    readonly property real wheelPixelsPerDegree: Math.max(1, Qt.styleHints.wheelScrollLines) * 24 / 120
    // {key: {width, height}}; an entry that is none is left out.
    function cardSizesOf(text) {
        var all=readJson(text,{}),sizes={}
        for(var key in all)if(all[key] && all[key].width>0 && all[key].height>0)sizes[key]=all[key]
        return sizes
    }
    property string customCardSizesJson:"{}"
    readonly property var customCardSizes:cardSizesOf(customCardSizesJson)
    readonly property var cardSizeBounds:({minWidth:180,minHeight:126,maxWidth:640,maxHeight:480})
    property string groupCardSizesJson:"{}"
    readonly property var groupCardSizes:cardSizesOf(groupCardSizesJson)
    readonly property var pinGroup: ({id:"pins",name:"Pinned",keys:[]})
    function groupOf(key) { return key.indexOf("pin:")===0 ? pinGroup : effectiveInstanceGroups.find(function(g){return g.keys.indexOf(key)>=0}) || {id:"ungrouped",name:"Ungrouped"} }
    function cardSizeGroupKey(key) { return groupingMethod+":"+groupOf(key).id }
    function cardSize(key,width,height) {
        return (hasInstanceGroups?groupCardSizes[cardSizeGroupKey(key)]:customCardSizes[key]) || {width:width,height:height}
    }
    // New sizes for one or more cards: next(size as drawn now) → size.
    function resizeCards(keys,next) {
        var sizes=InstanceData.clone(hasInstanceGroups ? groupCardSizes : customCardSizes)
        keys.forEach(function(key) {
            var size=next(currentCardSize(key)),bounded=CanvasLayout.resizeRect({x:0,y:0,width:size.width,height:size.height},"bottomright",0,0,cardSizeBounds)
            sizes[hasInstanceGroups ? cardSizeGroupKey(key) : key]={width:bounded.width,height:bounded.height}
        })
        if(hasInstanceGroups)groupCardSizesJson=JSON.stringify(sizes)
        else customCardSizesJson=JSON.stringify(sizes)
        if(!cardSizeEditing)settleFreeCards()
    }
    function setCardSize(key,width,height) { resizeCards([key],function(){return {width:width,height:height}}) }
    function currentCardSize(key) {
        if(!hasInstanceGroups)return cardPlaces[key] || cardSize(key,240,168)
        var shelf=CanvasLayout.shelfMetrics(groupOf(key).name,groupingMethod)
        return cardSize(key,shelf.width,shelf.height)
    }
    // A card of about `area` with these proportions, within cardSizeBounds.
    function cardSizeFor(area,ratio) {
        var b=cardSizeBounds,w=Math.sqrt(area*ratio),h=w/ratio
        var shrink=Math.min(1,b.maxWidth/w,b.maxHeight/h);w*=shrink;h*=shrink
        var grow=Math.max(1,b.minWidth/w,b.minHeight/h);w*=grow;h*=grow
        return {width:Math.round(Math.min(b.maxWidth,w)),height:Math.round(Math.min(b.maxHeight,h))}
    }
    // Aspect presets (card menu): the card keeps about the same area, takes the new proportions
    // and stays within cardSizeBounds.
    function setCardAspect(keys,ratio) { resizeCards(keys,function(size){return cardSizeFor(size.width*size.height,ratio)}) }
    // Size presets (areas of 180x126, 240x168 and 440x308) keep each card's
    // current proportions, so a chosen aspect ratio survives them.
    readonly property var cardSizePresets: ({Small:180*126,Medium:240*168,Large:440*308})
    function setCardPresetSize(keys,preset) { resizeCards(keys,function(size){return cardSizeFor(cardSizePresets[preset],size.width/size.height)}) }
    function cardAspectIs(keys,ratio) {
        return keys.length>0 && keys.every(function(key){var s=currentCardSize(key);return Math.abs(s.width/s.height-ratio)<0.02})
    }
    // Leaving it (Esc, Done, another page) also ends a drag whose handle goes with it.
    onCardSizeEditingChanged: if(!cardSizeEditing)endCardDrag()
    function endCardDrag() { freeCardDragging=false;settleFreeCards();canvasBoundsSettle.restart() }
    function resizeCardFromEdge(key,start,edge,dx,dy) {
        var rect=CanvasLayout.resizeRect(start,edge,dx,dy,cardSizeBounds)
        setCardSize(key,rect.width,rect.height)
        if(freeCanvasActive)setFreeRect(key,rect)
    }
    Shortcut {sequence:"Escape";enabled:appRoot.cardSizeEditing;onActivated:appRoot.cardSizeEditing=false}
    property bool freeCanvasEnabled:false
    readonly property bool freeCanvasActive:freeCanvasEnabled && !hasInstanceGroups
    property string freeRectsJson:"{}"
    property string freeHiddenJson:"[]"
    property bool freeCardDragging:false
    property bool freeAvoidOverlap:false
    property int freeMinimumGap:24
    function freeLayer(key) {var r=freeRects[key];return r && r.layer!==undefined ? r.layer : 0}
    function reorderFreeLayers(keys,action) {
        var cards=canvasCards.slice().sort(function(a,b){return freeLayer(a.key)-freeLayer(b.key)})
        var selected=cards.filter(function(c){return keys.indexOf(c.key)>=0}),others=cards.filter(function(c){return keys.indexOf(c.key)<0})
        if(action==="front")cards=others.concat(selected)
        else if(action==="back")cards=selected.concat(others)
        else if(action==="up") {for(var i=cards.length-2;i>=0;i--)if(keys.indexOf(cards[i].key)>=0 && keys.indexOf(cards[i+1].key)<0){var c=cards[i];cards[i]=cards[i+1];cards[i+1]=c}}
        else {for(var i=1;i<cards.length;i++)if(keys.indexOf(cards[i].key)>=0 && keys.indexOf(cards[i-1].key)<0){var c=cards[i];cards[i]=cards[i-1];cards[i-1]=c}}
        var rects=InstanceData.clone(freeRects);cards.forEach(function(c,i){rects[c.key]=Object.assign({},rects[c.key]||cardPlaces[c.key],{layer:i})});freeRectsJson=JSON.stringify(rects)
    }
    // Gives new cards a place of their own, where the automatic layout has them but clear of the
    // others; with Prevent overlap all of them keep their distance. Not during a search, whose
    // layout is not one to keep.
    function settleFreeCards() {
        if(!downloadReady || !freeCanvasActive || freeCardDragging || searchText.length)return
        // Not cardPlaces: that can still be the one before the change this is called for.
        var rects=InstanceData.clone(freeRects),places=placeCards(),placed=[]
        var known=canvasCards.filter(function(c){return !!rects[c.key]}),fresh=canvasCards.filter(function(c){return !rects[c.key]})
        known.concat(fresh).forEach(function(c,i) {
            var rect=Object.assign({},rects[c.key],places[c.key])
            if(freeAvoidOverlap || i>=known.length) {
                var safe=CanvasLayout.avoidOverlap(rect,placed,freeAvoidOverlap ? freeMinimumGap : 24)
                rect.x=safe.x;rect.y=safe.y
            }
            placed.push(rect);rects[c.key]=rect
        })
        var encoded=JSON.stringify(rects);if(encoded!==freeRectsJson)freeRectsJson=encoded
    }
    onFreeCanvasActiveChanged:settleFreeCards()
    onFreeAvoidOverlapChanged:settleFreeCards()
    onFreeMinimumGapChanged:settleFreeCards()
    readonly property var freeRects: {
        var all=readJson(freeRectsJson,{}),rects={}
        for(var key in all) {
            var r=all[key]
            if(r && typeof r.x==="number" && typeof r.y==="number" && r.width>0 && r.height>0)rects[key]=r
        }
        return rects
    }
    readonly property var freeHidden:readJson(freeHiddenJson,[])
    // What was pinned lies around the first card, so close at hand.
    readonly property var canvasCards: { var cards=sortedCards.filter(function(c){return freeHidden.indexOf(c.key)<0}); return pinCards.length ? cards.slice(0,1).concat(pinCards,cards.slice(1)) : cards }
    // Which cards those are, in whatever order: a new or shown one needs a place.
    readonly property string canvasCardKeys:canvasCards.map(function(c){return c.key}).sort().join("\n")
    // Where the ungrouped cards are drawn, by key: each one's own place in free mode, otherwise
    // the automatic layout, which is worked out only when a card needs it. A card's own size
    // goes before any other.
    readonly property var cardPlaces: placeCards()
    function placeCards() {
        if(hasInstanceGroups)return ({})
        var places={},planned=null
        canvasCards.forEach(function(c,i) {
            var rect=freeCanvasActive ? freeRects[c.key] : null,size=customCardSizes[c.key]
            if(!rect) {
                if(!planned)planned=CanvasLayout.spread(canvasCards.length,24,canvasCards.map(function(card){return customCardSizes[card.key] || null}))
                rect=planned[i]
            }
            if(!size)size=rect
            places[c.key]={x:rect.x,y:rect.y,width:size.width,height:size.height}
        })
        return places
    }
    function setFreeRect(key,patch) {
        var rects=InstanceData.clone(freeRects),rect=Object.assign({x:0,y:0,width:240,height:168},rects[key],cardPlaces[key],patch)
        if(freeAvoidOverlap && !cardSizeEditing) {
            var safe=CanvasLayout.avoidOverlap(rect,canvasCards.filter(function(c){return c.key!==key}).map(function(c){return cardPlaces[c.key]}),freeMinimumGap)
            rect.x=safe.x;rect.y=safe.y
        }
        rects[key]=rect;freeRectsJson=JSON.stringify(rects)
    }
    function setCardsVisible(keys,show) {
        var hidden=freeHidden.filter(function(k){return keys.indexOf(k)<0})
        freeHiddenJson=JSON.stringify(show ? hidden : hidden.concat(keys))
    }
    Timer { id:canvasBoundsSettle;interval:0;onTriggered:appRoot.settleCanvas() }
    function settleCanvas() {
        // The search is over and every card is back: so is the view.
        if(panBeforeSearch && !searchText.length) {
            var pan=panBeforeSearch
            panBeforeSearch=null;panX=pan.x;panY=pan.y
        }
        clampCanvas()
    }
    function clampCanvas() {
        // Not before the instances are there: the saved view would be cut to a few cards.
        if(!downloadReady || hasInstanceGroups || freeCardDragging || !canvas || !canvas.world)return
        var bounds=canvas.world.currentPanLimits
        var x=Math.max(bounds.minX,Math.min(bounds.maxX,panX))
        var y=Math.max(bounds.minY,Math.min(bounds.maxY,panY))
        if(Math.abs(x-panX)>0.01)panX=x
        if(Math.abs(y-panY)>0.01)panY=y
    }
    Connections {
        target:appRoot
        function onPanXChanged(){appRoot.clampCanvas()}
        function onPanYChanged(){appRoot.clampCanvas()}
        function onZoomChanged(){canvasBoundsSettle.restart()}
        function onWidthChanged(){canvasBoundsSettle.restart()}
        function onHeightChanged(){canvasBoundsSettle.restart()}
        function onCanvasCardKeysChanged(){appRoot.settleFreeCards()}
        function onCanvasCardsChanged(){canvasBoundsSettle.restart()}
        function onSidebarProgressChanged(){canvasBoundsSettle.restart()}
        function onHasInstanceGroupsChanged(){canvasBoundsSettle.restart()}
    }
    function resetCanvas() { canvas.stopGlide(); panBeforeSearch=null; panX=0; panY=0; zoom=1;canvasBoundsSettle.restart() }
    // About a place in the window, which stays where it is.
    function zoomAt(factor, at) {
        // The origin can move with the zoom (beside the sidebar).
        var before = zoom, x = at.x - canvas.world.originX - panX, y = at.y - canvas.world.originY - panY
        changeZoom(factor)
        var k = zoom / before
        panX = at.x - canvas.world.originX - x * k; panY = at.y - canvas.world.originY - y * k
    }
    function changeZoom(factor) {
        zoom = Math.max(0.55, Math.min(1.65, zoom * factor))
    }
    // Keyboard navigation: zoom in/out and return to the original view.
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; enabled: appRoot.activePage === "Launch"; onActivated: appRoot.changeZoom(1.12) }
    Shortcut { sequence: "Ctrl+-"; enabled: appRoot.activePage === "Launch"; onActivated: appRoot.changeZoom(1 / 1.12) }
    Shortcut { sequence: "Ctrl+0"; enabled: appRoot.activePage === "Launch"; onActivated: appRoot.resetCanvas() }
    // The zoom the cards' textures are made for (above 100 % they need more pixels): in steps
    // while it changes, or every step of the wheel made all of them anew; exact once it rests.
    readonly property real cardTextureZoom: zoomSettle.running ? Math.min(1.65, Math.ceil(Math.max(1, zoom) * 4) / 4) : Math.max(1, zoom)
    onZoomChanged: if (downloadReady) zoomSettle.restart()
    Timer { id: zoomSettle; interval: 150 }

    property var cardsToBuild: []
    function dropCardToBuild(slot) { if (cardsToBuild.indexOf(slot) >= 0) cardsToBuild = cardsToBuild.filter(s => s !== slot) }
    function buildCardLater(slot) { if (cardsToBuild.indexOf(slot) < 0) cardsToBuild = cardsToBuild.concat([slot]) }
    Timer {
        interval: 30; repeat: true; running: appRoot.cardsToBuild.length > 0
        onTriggered: {
            var waiting = appRoot.cardsToBuild.filter(s => !s.built && s.near)
            if (waiting.length) waiting[0].built = true
            appRoot.cardsToBuild = waiting.slice(1)
        }
    }

    // Background, canvas and pages. Floating chrome (navigation, sidebar,
    // dock, search, popups) stays outside, so Windows Liquid Glass chrome can
    // sample this whole item without capturing itself. Stacking is unchanged:
    // pages use z 12 here, all chrome uses z 40 and above.
    Item {
        id: contentScene
        anchors.fill: parent
    }
    // The scene is drawn once a frame: into sceneSharpTexture (the glass
    // capture), shown here in its place (right after contentScene, so the
    // stacking is unchanged) instead of being drawn to the window as well.
    // Only where that capture is full size (not performance mode). Windows.
    readonly property bool sceneDrawnOnce: liquidGlass && glassCaptureScale === 1 && Qt.platform.os === "windows"
    ShaderEffect {
        id: sceneDisplay
        x: contentScene.x; y: contentScene.y; width: contentScene.width; height: contentScene.height
        visible: appRoot.sceneDrawnOnce
        property var source: sceneSharpTexture
    }

    // Composite background and cards into one offscreen scene for sidebar blur.
    // The sidebar itself is outside this scene to avoid recursive capture.
    Item {
        id: sceneViewport
        parent: contentScene
        y: -appRoot.contentItem.y
        x: macWindowMetrics.nativeSidebar ? appRoot.contentLeft : 0
        width: appRoot.width - x
        height: parent.height + appRoot.contentItem.y
        clip: true
        Item {
        id: sceneLayer
        objectName: "sidebarSceneSource"
        x: -sceneViewport.x
        width: appRoot.width
        height: sceneViewport.height
    WindowBackground { id: backgroundLayer } // backgroundLayer

    LaunchCanvas { id: canvas }

    } // sceneLayer
    } // sceneViewport

    function syncCanvasCards() {
        if(!macWindowMetrics.nativeGlassDock)return
        var rows=[]
        function collect(item) {
            if(!item.visible)return
            if(item.objectName==="canvasNativeCard") {
                var p=item.mapToItem(null,0,0),q=item.mapToItem(null,item.width,item.height)
                var x=Math.min(p.x,q.x),y=Math.min(p.y,q.y),w=Math.abs(q.x-p.x),h=Math.abs(q.y-p.y)
                var left=Math.max(x,0),top=Math.max(0,y),right=Math.min(appRoot.width,x+w),bottom=Math.min(appRoot.height,y+h)
                for(var a=item.parent;a;a=a.parent)if(a.clip && a!==sceneViewport){var ap=a.mapToItem(null,0,0),aq=a.mapToItem(null,a.width,a.height);left=Math.max(left,Math.min(ap.x,aq.x));top=Math.max(top,Math.min(ap.y,aq.y));right=Math.min(right,Math.max(ap.x,aq.x));bottom=Math.min(bottom,Math.max(ap.y,aq.y))}
                var c=item.modelData,scale=w/Math.max(1,item.width)
                rows.push({key:c.key,x:x,y:y,width:w,height:h,scale:scale,radius:item.radius*scale,clipX:left,clipY:top,clipW:Math.max(0,right-left),clipH:Math.max(0,bottom-top),installed:c.installed,label:c.label,version:c.version,stats:Number(Number(c.hours||0).toFixed(2))+appRoot.tr(" h · ")+c.launches+appRoot.tr(" runs"),image:c.background || appRoot.defaultCardArt(c),defaultArtwork:!c.background,featured:item.featured,selected:item.selectedGlass,dark:appRoot.darkMode,resize:appRoot.cardSizeEditing && item.resizeHovered,editingSize:appRoot.cardSizeEditing,layer:item.z,order:rows.length})
                return
            }
            for(var i=0;i<item.children.length;i++)collect(item.children[i])
        }
        if(activePage==="Launch")collect(canvas)
        rows.sort(function(a,b){return a.layer-b.layer || a.order-b.order})
        macWindowMetrics.setCanvasCards(rows)
    }
    function syncNativeNavigation() {
        if (!macNativeGlue || !downloadReady || !sidebar || !topBar) return
        macWindowMetrics.setNavigation(sidebarProgress, activePage, topBar.parent.height, sidebar.width)
        appRoot.queueSidebarMaterials()
        if (sidebar.sidebarCloseButton) {
            var point = sidebar.sidebarCloseButton.mapToItem(null, 0, 0)
            macWindowMetrics.setSidebarButton(point.x, point.y, sidebarProgress, topBar.parent.height)
        }
    }
    Connections {
        target: appRoot
        function onSidebarProgressChanged() { appRoot.syncNativeNavigation() }
        function onActivePageChanged() { appRoot.syncNativeNavigation() }
        function onHeightChanged() { appRoot.syncNativeNavigation() }
        function onWidthChanged() { appRoot.syncNativeNavigation() }
        function onSidebarPreferredWidthChanged() { appRoot.syncNativeNavigation() }
    }
    // The bar's glass and its lens textures are kept up while the sidebar toggles, not
    // only once the bar shows: made as it reappeared they had no backdrop yet and the
    // bar came in flat dark grey for a few frames (user, 2026-12-10).
    readonly property bool navigationGlassWarm: topBar.visible
        || (sidebarMorphRunning && !macWindowMetrics.nativeGlassDock && navigationCollapse < 0.999)
    readonly property bool captureCompactNavigation: navigationGlassWarm && appRoot.liquidGlass && glassTuning.materialVisible && !glassTuning.reducedTransparency
    Item {
        id: navigationComposite
        visible: false; width: topBar.width+64; height: topBar.height+64
        ShaderEffectSource {
            anchors.fill: parent; sourceItem: appRoot.captureCompactNavigation ? sceneSharpTexture : null
            // The lens draws in the bar's scaled frame (navigationOverlay): the scene
            // region that ends up under this texture is the padded bar, scaled as well.
            sourceRect: Qt.rect(topBar.x + topBar.width / 2 - (topBar.width / 2 + 32) * topBar.scaleX,
                                topBar.y + topBar.height / 2 - (topBar.height / 2 + 32) * topBar.scaleY,
                                width * topBar.scaleX, height * topBar.scaleY)
            live: appRoot.captureCompactNavigation; smooth: true
        }
    }
    // Glass Lab tab lens (2026-12-09): the lens looks through two textures of a
    // padded region around the bar, the scene without the bar (above) and the bar
    // alone (its glass, the pressed glow and the sidebar button), and puts them
    // together itself with a crisp bar edge. Neither contains the lens.
    Item {
        id: navigationBarLayer
        visible: false; width: navigationComposite.width; height: navigationComposite.height
        ShaderEffectSource {
            x: 32 - navGlassGroup.margin; y: 32 - navGlassGroup.margin
            width: navGlassGroup.width; height: navGlassGroup.height
            // The glass is drawn scaled already; the lens's frame scales it again.
            transform: Scale { origin.x: navGlassGroup.margin + topBar.width / 2; origin.y: navGlassGroup.margin + topBar.height / 2
                               xScale: 1 / topBar.scaleX; yScale: 1 / topBar.scaleY }
            sourceItem: appRoot.captureCompactNavigation ? navGlassGroup : null
            // Performance mode: at 1x. The bar's glass is the dearest shader there is, and a soft picture.
            readonly property real drawn: appRoot.performanceMode ? Math.max(1, Screen.devicePixelRatio) : Math.max(2, appRoot.glassPixelRatio)
            textureSize: Qt.size(Math.ceil(width*drawn),Math.ceil(height*drawn))
            live: appRoot.captureCompactNavigation; smooth: true
        }
        ShaderEffectSource {
            x:32; y:32; width:topBar.width; height:topBar.height
            sourceItem: appRoot.captureCompactNavigation ? topBar : null
            textureSize: Qt.size(Math.ceil(width*Math.max(2, appRoot.glassPixelRatio)),Math.ceil(height*Math.max(2, appRoot.glassPixelRatio)))
            live: appRoot.captureCompactNavigation; smooth: true
        }
    }
    ShaderEffectSource {
        id: navigationBarTexture
        format: appRoot.bufferFormat
        sourceItem: appRoot.captureCompactNavigation ? navigationBarLayer : null
        textureSize: navigationTexture.textureSize
        live: appRoot.captureCompactNavigation; smooth:true; visible:false
    }
    // The selected look of the tabs (bold, accent, enlarged with the lens), in the
    // composite's frame: only the lens shows it, so its outline masks it exactly.
    Item {
        id: navigationForeground
        visible: false; width: navigationComposite.width; height: navigationComposite.height
        ShaderEffectSource {
            x:32+topBar.compactTabs.labelsItem.x; y:32+topBar.compactTabs.labelsItem.y
            width:topBar.compactTabs.width; height:topBar.compactTabs.height
            sourceItem: appRoot.captureCompactNavigation ? topBar.compactTabs.selectedLabelsItem : null
            textureSize: Qt.size(Math.ceil(width*Math.max(2, appRoot.glassPixelRatio)),Math.ceil(height*Math.max(2, appRoot.glassPixelRatio)))
            live: appRoot.captureCompactNavigation; smooth: true
        }
    }
    ShaderEffectSource {
        id: navigationForegroundTexture
        format: appRoot.bufferFormat
        sourceItem: appRoot.captureCompactNavigation ? navigationForeground : null
        textureSize: navigationTexture.textureSize
        live: appRoot.captureCompactNavigation; smooth:true; visible:false
    }
    ShaderEffectSource {
        id: navigationTexture
        format: appRoot.bufferFormat
        sourceItem: appRoot.captureCompactNavigation ? navigationComposite : null
        // At the display's resolution, at least 2x: the lens enlarges what it shows.
        textureSize: Qt.size(Math.ceil(navigationComposite.width*Math.max(2, appRoot.glassPixelRatio)),Math.ceil(navigationComposite.height*Math.max(2, appRoot.glassPixelRatio)))
        live: appRoot.captureCompactNavigation; smooth:true; visible:false
    }
    Item {
        id: navigationOverlay
        x:topBar.x; y:topBar.y; width:topBar.width; height:topBar.height
        z:51; visible:topBar.visible; opacity:topBar.opacity
        // Pressed and pulled with the bar: the lens and labels drawn here scale with it.
        transform: Scale { origin.x: topBar.width / 2; origin.y: topBar.height / 2; xScale: topBar.scaleX; yScale: topBar.scaleY }
        Item { id:navigationViewport; x:-32; y:-32; width:parent.width+64; height:parent.height+64; visible:false }
    }
    TopBar { id: topBar }
    // The bar's Liquid Glass (capsule-row mode, one capsule: the Glass Lab's tab bar edge).
    Item {
        id: navGlassGroup
        readonly property bool active: appRoot.liquidGlass && glassTuning.materialVisible && appRoot.navigationGlassWarm
        z: 49
        visible: active && topBar.visible
        opacity: topBar.opacity
        // Room for the pressed and pulled bar to grow (4.5 % x 7.2 %: ~25 pt a side).
        readonly property real margin: 32
        x: topBar.x - margin; y: topBar.y - margin
        width: topBar.width + 2 * margin; height: topBar.height + 2 * margin
        readonly property vector4d barShape: {
            var w = topBar.width, h = topBar.height
            var sx = topBar.scaleX, sy = topBar.scaleY
            return Qt.vector4d(margin + w / 2 * (1 - sx), margin + h / 2 * (1 - sy), w * sx, h * sy)
        }
        Loader {
            anchors.fill: parent
            active: navGlassGroup.active
            sourceComponent: TunedLiquidGlass {
                surface: navGlassGroup
                viewport: contentScene
                sharpTexture: sceneSharpTexture
                blurredTexture: glassTuning.needsBlur ? sceneFrostTexture : sceneSharpTexture
                radius: topBar.radius
                cardStyle: appRoot.textGlassStyle
                softTexture: cardStyle.w > 0.5 ? sceneSoftTexture : null
                // The Glass Lab's tab bar edge (liquidglass.frag, tabBar): crisp, a dark
                // hairline just outside the ends, a light line on the top edge. The
                // generic soft edge, inner stroke and outline read as two shells.
                strokeWidth: 0
                capsuleCount: 2
                capsuleOne: navGlassGroup.barShape
                capsuleTwo: Qt.vector4d(0, 0, 0, 0)
                // Light: the playback bar's own edge instead of the Glass Lab's.
                capsuleFour: Qt.vector4d(-1, 0, 1, appRoot.darkMode ? 1 : 0)
                pressedCapsule: 1
                // Search sits inside the bar now (iPad): no second capsule to fuse.
                capsuleFusionProgress: 0
            }
        }
    }
    AccountButton { id: compactAccountButton }

    // Windows: the rail casts a shadow onto the content (only its right edge
    // is on screen). Outside the sidebar because it clips.
    RectangularShadow {
        // Not with the iPad's material: its rail has a hard edge and no shadow.
        visible: sidebar.visible && appRoot.customWindowChrome && !sidebar.padMaterial
        z: 59
        x: sidebar.x + sidebar.sidebarFrame.x; y: sidebar.y + sidebar.sidebarFrame.y
        width: sidebar.sidebarFrame.width; height: sidebar.sidebarFrame.height
        radius: sidebar.sidebarFrame.radius
        opacity: sidebar.opacity * sidebar.glassOpacity
        blur: 18; spread: 0
        color: appRoot.darkMode ? "#73000000" : "#2E000000"
    }
    SideBar { id: sidebar }

    Timer {
        interval: 32; repeat: true
        running: appRoot.draggedInstanceKey.length > 0
        onTriggered: {
            var top = sidebar.sidebarScroll.mapToItem(null, 0, 0).y
            var y = appRoot.instanceDragSceneY
            if (y < top+28) sidebar.sidebarScroll.contentY = Math.max(0, sidebar.sidebarScroll.contentY-10)
            else if (y > top+sidebar.sidebarScroll.height-28)
                sidebar.sidebarScroll.contentY = Math.min(Math.max(0, sidebar.sidebarScroll.contentHeight-sidebar.sidebarScroll.height), sidebar.sidebarScroll.contentY+10)
            appRoot.updateInstanceDrop(y)
        }
    }
    // A narrow handle captures only edge drags, leaving sidebar rows usable.
    MouseArea {
        id: sidebarResizeHandle
        z: 100
        visible: appRoot.sidebarProgress >= 0.999
        enabled: visible
        x: sidebar.x + sidebar.width - width / 2
        y: 0
        width: 10
        height: appRoot.height
        cursorShape: Qt.SplitHCursor
        preventStealing: true
        property real pressSceneX: 0
        property real pressWidth: 0
        onPressed: function(mouse) {
            pressSceneX = mapToItem(null, mouse.x, mouse.y).x
            pressWidth = sidebar.width
        }
        onPositionChanged: function(mouse) {
            if (!pressed) return
            var sceneX = mapToItem(null, mouse.x, mouse.y).x
            appRoot.sidebarPreferredWidth = Math.max(240, Math.min(appRoot.sidebarMaximumWidth,
                pressWidth + sceneX - pressSceneX))
        }
        onDoubleClicked: appRoot.sidebarPreferredWidth = 282
    }

    SideBarAccount { id: sidebarAccountFooter }

    // Liquid Glass captures (Windows), each a full-window texture with the
    // same origin as its viewport. Blur runs at half resolution, as in the
    // Glass Lab, and only while the tuned frost actually mixes it in.
    // textureSize must be explicit: LiquidGlass reads it for its edge clamp,
    // and an automatic size reports 0x0, which pins sampling to the centre.
    // Performance mode: 1x captures, a quarter of the pixels at 200 %.
    // Counts up each time the window has made its graphics anew: what was kept as a picture is gone (Still.qml).
    property int graphicsMade: 0
    readonly property real glassPixelRatio: performanceMode ? 1 : (Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1)
    // A background of one colour looks the same from a small texture, and blurred: a window full
    // of each came to 23 MB at 2560 x 1440, 42 MB with HDR.
    readonly property bool plainBackground: !themeCat.length && (["White", "Gray", "Black"].indexOf(backgroundMode) >= 0
                                                                 || (backgroundMode === "Custom color" && !customGradient))
    function wallpaperSize(scale) {
        return plainBackground ? Qt.size(128, 128) : Qt.size(Math.max(1, Math.ceil(backgroundLayer.width * scale)), Math.max(1, Math.ceil(backgroundLayer.height * scale)))
    }
    ShaderEffectSource {
        id: wallpaperSharpTexture
        // A photograph has 8 bits to begin with.
        format: appRoot.pictured ? ShaderEffectSource.RGBA8 : appRoot.bufferFormat
        width: backgroundLayer.width; height: backgroundLayer.height
        textureSize: appRoot.wallpaperSize(appRoot.glassPixelRatio)
        sourceItem: appRoot.liquidGlass ? backgroundLayer : null
        live: appRoot.liquidGlass
        hideSource: false; visible: false; smooth: true
    }
    // Performance mode: the page capture (sceneSharpTexture) is half size,
    // and both blurs run at half size (the frost textures are half size
    // anyway) with half the radius in their pixels, so they look the same.
    readonly property real glassCaptureScale: performanceMode ? 0.5 : 1
    MultiEffect {
        id: wallpaperBlur
        width: Math.max(1, Math.ceil(backgroundLayer.width * appRoot.glassCaptureScale)); height: Math.max(1, Math.ceil(backgroundLayer.height * appRoot.glassCaptureScale))
        source: wallpaperSharpTexture
        blurEnabled: !appRoot.plainBackground; blur: glassTuning.effectiveBlur; blurMax: appRoot.performanceMode ? 32 : 40
        autoPaddingEnabled: false; visible: false
    }
    ShaderEffectSource {
        id: wallpaperFrostTexture
        format: appRoot.bufferFormat
        // Also without frost: the plain-blur controls on glass panes use it.
        readonly property bool active: appRoot.liquidGlass && !glassTuning.reducedTransparency
        sourceItem: active ? wallpaperBlur : null
        textureSize: appRoot.wallpaperSize(0.5)
        live: active
        hideSource: false; visible: false; smooth: true
    }
    ShaderEffectSource {
        id: sceneSharpTexture
        format: appRoot.bufferFormat
        width: contentScene.width; height: contentScene.height
        // Performance mode: half size. Redrawing the pages into it is most of
        // what Liquid Glass costs on a weak GPU (the pages change as they scroll).
        textureSize: Qt.size(Math.max(1, Math.ceil(width * appRoot.glassPixelRatio * appRoot.glassCaptureScale)), Math.max(1, Math.ceil(height * appRoot.glassPixelRatio * appRoot.glassCaptureScale)))
        sourceItem: appRoot.liquidGlass ? contentScene : null
        live: appRoot.liquidGlass
        // Shown by sceneDisplay instead of the scene itself (see there).
        hideSource: appRoot.sceneDrawnOnce; visible: false; smooth: true
    }
    MultiEffect {
        id: sceneBlur
        // Always at half size, as in performance mode (half the radius in its pixels:
        // it looks the same): its result is kept at half size anyway (sceneFrostTexture),
        // and it is redone every frame the scene moves (~0.2 ms of a sidebar slide).
        width: Math.max(1, Math.ceil(contentScene.width / 2)); height: Math.max(1, Math.ceil(contentScene.height / 2))
        source: sceneSharpTexture
        blurEnabled: true; blur: glassTuning.effectiveBlur; blurMax: 32
        autoPaddingEnabled: false; visible: false
    }
    ShaderEffectSource {
        id: sceneFrostTexture
        format: appRoot.bufferFormat
        // Always with Liquid Glass: the plain-blur controls (dock button) use it.
        readonly property bool active: appRoot.liquidGlass && !glassTuning.reducedTransparency
        sourceItem: active ? sceneBlur : null
        textureSize: Qt.size(Math.max(1, Math.ceil(contentScene.width / 2)), Math.max(1, Math.ceil(contentScene.height / 2)))
        live: active
        hideSource: false; visible: false; smooth: true
    }
    // Large glass (cards, Settings panes, sidebar): a much softer blur of the
    // frost textures, blurred again at a quarter of the window's size (cheap,
    // and smooth at any strength). Settings › Layout › Card glass blur.
    readonly property real softGlassBlur: Math.min(1, cardGlassBlur / 48)
    MultiEffect {
        id: wallpaperSoftBlur
        width: Math.max(1, Math.ceil(backgroundLayer.width / 4)); height: Math.max(1, Math.ceil(backgroundLayer.height / 4))
        source: wallpaperFrostTexture
        blurEnabled: !appRoot.plainBackground; blur: appRoot.softGlassBlur; blurMax: 32
        autoPaddingEnabled: false; visible: false
    }
    ShaderEffectSource {
        id: wallpaperSoftTexture
        format: appRoot.bufferFormat
        readonly property bool active: wallpaperFrostTexture.active && appRoot.cardGlassBlur > 0.5
        sourceItem: active ? wallpaperSoftBlur : null
        textureSize: appRoot.wallpaperSize(0.25)
        live: active
        hideSource: false; visible: false; smooth: true
    }
    MultiEffect {
        id: sceneSoftBlur
        width: Math.max(1, Math.ceil(contentScene.width / 4)); height: Math.max(1, Math.ceil(contentScene.height / 4))
        source: sceneFrostTexture
        blurEnabled: true; blur: appRoot.softGlassBlur; blurMax: 32
        autoPaddingEnabled: false; visible: false
    }
    ShaderEffectSource {
        id: sceneSoftTexture
        format: appRoot.bufferFormat
        readonly property bool active: sceneFrostTexture.active && appRoot.cardGlassBlur > 0.5
        sourceItem: active ? sceneSoftBlur : null
        textureSize: Qt.size(sceneSoftBlur.width, sceneSoftBlur.height)
        live: active
        hideSource: false; visible: false; smooth: true
    }

    // Menus blur the page much further than glass does, and only while open.
    property int openGlassMenus: 0
    property int openContextMenus: 0
    // A picker is pressed: the pane it stands on keeps still (TunedLiquidGlass.qml).
    property bool pickerPressed: false
    WideBlur {
        id: sceneWide
        source: sceneSharpTexture
        area: Qt.size(contentScene.width, contentScene.height)
        active: appRoot.liquidGlass && !glassTuning.reducedTransparency && appRoot.openGlassMenus > 0
        bleeds: appRoot.openContextMenus > 0
    }

    LaunchBar { id: bottomDock }
    Connections {
        target: bottomDock
        function syncDockGeometry() { macWindowMetrics.setDockGeometry(bottomDock.x, bottomDock.y, bottomDock.width, bottomDock.height, bottomDock.radius) }
        function onXChanged() { syncDockGeometry() }
        function onYChanged() { syncDockGeometry() }
        function onWidthChanged() { syncDockGeometry() }
        function onHeightChanged() { syncDockGeometry() }
        function onRadiusChanged() { syncDockGeometry() }
    }

    // Dock-style upward instance picker. Native ListView scrolling works
    // with mouse wheel and macOS trackpad two-finger gestures.
    MouseArea {
        z: 75
        anchors.fill: parent
        visible: appRoot.instancePickerOpen
        onClicked: appRoot.instancePickerOpen = false
        // The picker list passes the wheel on at its ends; stop it here so
        // the page underneath does not scroll while the picker is open.
        onWheel: function(wheel) { wheel.accepted = true }
    }
    // macOS Dock stack "Fan": the instances rise from the dock artwork in a
    // gentle arc, each icon with its name in a dark capsule, springing out one
    // after another (lowest first). The wheel browses a longer list.
    property var pickerRows: [] // Empty while it is closed.
    // Scroll position in items (fractional while gliding); pickerScroll eases to it.
    property real pickerOffset: 0
    property real pickerScroll: pickerOffset
    Behavior on pickerScroll { enabled: appRoot.pickerFan >= 1 && !glassTuning.reducedMotion; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    readonly property real pickerMaxOffset: Math.max(0, pickerRows.length - pickerSlots)
    readonly property real pickerStep: 62
    // First icon centre above the dock artwork's: clear of it and its ring.
    readonly property real pickerLift: 66
    readonly property real pickerCurve: pickerVertical ? 0 : 0.8 // sideways drift per slot², as the Dock's fan
    // At most 7 at once, fewer in a short window: the fan keeps clear of the
    // top fifth of the window (at least 110 pt, room for the "Scroll for more"
    // capsule); the wheel scrolls the rest.
    readonly property real pickerTopClearance: Math.max(110, height * 0.2)
    readonly property int pickerSlots: Math.max(1, Math.min(pickerRows.length, 7, Math.floor((instancePicker.originY - pickerLift - 24 - pickerTopClearance) / pickerStep) + 1))
    property real pickerFan: instancePickerOpen ? 1 : 0
    Behavior on pickerFan { NumberAnimation { duration: glassTuning.reducedMotion ? 0 : 360 } }
    onPickerFanChanged: if (pickerFan === 0 && !instancePickerOpen) pickerRows = []
    // Behind the fan only: the pages blurred and dimmed around the popped-out
    // icons and capsules themselves, fading out from their outline; the dock
    // stays sharp above (z 85).
    Item {
        id: pickerBackdrop
        z: 80
        anchors.fill: parent
        visible: appRoot.pickerFan > 0 && !macWindowMetrics.nativeGlassDock && !appRoot.ultra
        opacity: appRoot.pickerFan
        // Mask shape: the fan as drawn (same window coordinates), blurred so it
        // spreads past each item and fades out; it follows the fan's animation.
        ShaderEffectSource {
            id: pickerMaskShape
            anchors.fill: parent; visible: false
            sourceItem: pickerBackdrop.visible ? instancePicker : null
            live: true; hideSource: false
        }
        MultiEffect {
            id: pickerMask
            anchors.fill: parent; visible: false; layer.enabled: pickerBackdrop.visible
            source: pickerMaskShape
            blurEnabled: pickerBackdrop.visible; blur: 1.0; blurMax: 48; blurMultiplier: 0.6
            autoPaddingEnabled: false
        }
        Item {
            anchors.fill: parent
            layer.enabled: pickerBackdrop.visible
            // The blurred thin capsules leave a faint mask; this ramp reaches
            // full strength at about half its alpha (0.5 / 1 would be linear).
            layer.effect: MultiEffect { maskEnabled: true; maskSource: pickerMask; maskThresholdMin: 0.35; maskSpreadAtMin: 0.5 }
            // Only where the scene is not drawn into a texture of its full size anyway.
            ShaderEffectSource {
                id: pickerSceneSource
                width: contentScene.width; height: contentScene.height
                sourceItem: pickerBackdrop.visible && !glassTuning.reducedTransparency && !appRoot.sceneDrawnOnce ? contentScene : null
                live: true; hideSource: false; visible: false
            }
            // The sidebar sits outside the captured scene: blur only the content area.
            Item {
                x: appRoot.contentLeft; width: parent.width - x; height: parent.height; clip: true
                MultiEffect {
                    x: -parent.x; width: contentScene.width; height: contentScene.height
                    visible: !glassTuning.reducedTransparency && appRoot.pickerBlurAmount > 0.001
                    source: appRoot.sceneDrawnOnce ? sceneSharpTexture : pickerSceneSource
                    blurEnabled: pickerBackdrop.visible; blur: appRoot.pickerBlurAmount; blurMax: 32
                    autoPaddingEnabled: false
                }
            }
            Rectangle { anchors.fill: parent; color: "black"; opacity: appRoot.pickerShadowAmount * (appRoot.darkMode ? 0.7 : 0.4) }
        }
    }
    // Ultra Performance: the page behind the fan is only dimmed.
    Rectangle {
        z: 80; anchors.fill: parent; color: "black"
        visible: appRoot.ultra && opacity > 0
        opacity: appRoot.pickerFan * appRoot.pickerShadowAmount * (appRoot.darkMode ? 0.7 : 0.4)
    }
    InstanceFan { id: instancePicker }
    onInstancePickerOpenChanged: {
        if (macNativeGlue) {
            var records = instanceRecords()
            macWindowMetrics.setInstanceMenu(instancePickerOpen, records, records.findIndex(function(r) { return r.key === selectedId }))
        }
        if (instancePickerOpen) {
            // Installed instances only, all of them, in launch-page order; the selected one in view.
            pickerRows = allCards.filter(function(c) { return c.installed })
            var at = pickerRows.findIndex(function(c) { return c.key === selectedId })
            pickerOffset = Math.max(0, Math.min(pickerRows.length - pickerSlots, at - pickerSlots + 1))
        }
    }

    // Ultra Performance: the Launch page's cards go as well, a moment after it was left.
    property bool launchResting: false
    onLaunchRestingChanged: if (launchResting) prismBridge.trimInterface()
    Timer { interval: 2000; running: appRoot.ultra && appRoot.activePage !== "Launch"; onTriggered: appRoot.launchResting = true }
    PageLoader {
        id: instanceEditorLoader
        wanted: appRoot.activePage === "Instance"
        soon: !appRoot.ultra && cardContextMenu.shown // "Edit…" is in it
        sourceComponent: InstanceEditorPage { }
    }
    // Dedicated content pages replace the canvas, never float above it.
    PageLoader {
        id: settingsPageLoader
        wanted: appRoot.activePage === "Settings"
        kept: true
        sourceComponent: SettingsPage { }
    }

    // Download uses an independent query so instance search remains untouched.
    PageLoader {
        id: downloadPageLoader
        wanted: appRoot.activePage === "Download"
        sourceComponent: DownloadPage { }
    }

    PageLoader {
        id: albumPageLoader
        wanted: appRoot.activePage === "Album"
        sourceComponent: AlbumPage { }
    }

    PageLoader {
        id: releasePageLoader
        wanted: appRoot.activePage === "Download" && appRoot.downloadSelection !== null
        sourceComponent: ProjectPage { }
    }

    // Back on the Download page: Esc, Alt+Left, and the mouse's Back button.
    readonly property bool downloadBackPossible: activePage === "Download" && (basket.shown || !!downloadSelection || !!downloadShelf || downloadFavoritesOnly)
        && !accountMenuOpen && !instancePickerOpen && !searchExpanded && !Overlay.overlay.visible
    function downloadGoBack() {
        if (!downloadBackPossible) return
        if (basket.unfolded) basket.listed = false
        else if (basket.shown) basket.close()
        else if (downloadSelection) downloadBack()
        else if (downloadFavoritesOnly) downloadFavoritesOnly = false
        else downloadShelf = null
    }
    Shortcut {
        sequences: ["Escape", StandardKey.Back]
        // A field with the cursor in it takes Esc for itself.
        enabled: appRoot.downloadBackPossible && !(appRoot.activeFocusItem instanceof TextInput)
        onActivated: appRoot.downloadGoBack()
    }
    MouseArea {
        anchors.fill: parent; z: 73
        enabled: appRoot.downloadBackPossible; visible: enabled
        acceptedButtons: Qt.BackButton
        onClicked: appRoot.downloadGoBack()
    }
    // One step back, wherever that is: a controller's button and the swipe from the window's edge.
    readonly property bool canGoBack: accountMenuOpen || instancePickerOpen || cardSizeEditing || downloadBackPossible || activePage === "Instance" || (activePage === "Album" && launchShowsEditor)
                                      || (activePage === "Launch" && (searchExpanded || selectedCardKeys.length > 1)) || (activePage === "Settings" && settingsSearchOpen)
    function goBack() {
        if (accountMenuOpen) accountMenuOpen = false
        else if (instancePickerOpen) instancePickerOpen = false
        else if (cardSizeEditing) cardSizeEditing = false
        else if (downloadBackPossible) downloadGoBack()
        else if (activePage === "Instance" || activePage === "Album") activePage = "Launch"
        else if (activePage === "Settings" && settingsSearchOpen) closeSettingsSearch()
        else if (activePage === "Launch" && searchExpanded) searchExpanded = false
        else if (activePage === "Launch" && selectedCardKeys.length > 1) selectedCardKeys = [selectedId]
    }
    // The page goes back to its beginning (a tap on the window's top edge).
    signal topRequested()
    // Settings goes to the next or the previous section.
    signal sectionRequested(int by)
    // Search and zoom share a single expandable liquid-glass control.
    // A click beside an empty search closes it; one with a text stays open, and its cards can be used.
    MouseArea {
        anchors.fill: parent
        z: 74
        visible: appRoot.activePage === "Launch" && appRoot.searchExpanded && !appRoot.searchText.length && !macWindowMetrics.nativeGlassDock
        Pad.skip: true
        onClicked: appRoot.searchExpanded = false
    }
    // There the field gives up the cursor, so that the keys (Ctrl+A, Esc) are the cards'.
    MouseArea {
        anchors.fill: parent
        z: 74
        visible: appRoot.activePage === "Launch" && appRoot.searchExpanded && appRoot.searchText.length > 0 && !macWindowMetrics.nativeGlassDock
        Pad.skip: true
        acceptedButtons: Qt.AllButtons
        onPressed: function(mouse) { searchDock.searchInput.focus = false; mouse.accepted = false }
    }
    ResizeDoneButton { id: resizeDoneButton }
    SearchDock { id: searchDock }
    SettingsSearchButton { }
    Timer {
        interval: 32
        repeat: true
        running: appRoot.accountMenuOpen && macWindowMetrics.nativeGlassDock
        onTriggered: macWindowMetrics.setAccountGlass(accountPopup.item.accountMenu, true)
    }
    Timer {
        interval: 32; repeat: true
        running: macWindowMetrics.nativeGlassDock && groupManagerPopup.shown
        onTriggered: macWindowMetrics.setAccountGlass(groupManagerPopup.item.contentItem,true)
    }
    GlassPane {
        id: groupManagerButton
        // The open search field takes over this end of the toolbar.
        visible: appRoot.activePage === "Launch" && appRoot.groupedLayoutEnabled && appRoot.groupingMethod === "Custom"
                 && !(appRoot.searchExpanded && appRoot.sidebarProgress > 0.5)
        z: 73
        // Compact: a toolbar item, centred on the toolbar's row beside the account
        // button. Under right-hand window buttons it keeps below them instead:
        // its right edge on the page's, its bottom edge on the toolbar's.
        readonly property real compactTop: topBar.y + appRoot.contentItem.y + (appRoot.captionWidth > 0 ? topBar.height - height : (topBar.height - height) / 2)
        readonly property real compactInset: appRoot.captionWidth > 0 ? 28 : compactAccountButton.width + 26
        // Sidebar: the search button holds the corner; this sits beside it,
        // on its centre line.
        readonly property real sidebarInset: 22 + 44 + 10
        readonly property real sidebarTop: sidebar.contentTop + (42 - height) / 2 + appRoot.captionInset * 0.5
        x: appRoot.width-width-(compactInset*(1-appRoot.sidebarProgress)+sidebarInset*appRoot.sidebarProgress)
        y: (compactTop-appRoot.contentItem.y)*(1-appRoot.sidebarProgress)+sidebarTop*appRoot.sidebarProgress
        width: 108; height: 34; radius: 17
        GlassText { anchors.centerIn: parent; text: appRoot.tr("Groups"); color: appRoot.ink; font.pixelSize: 13 }
        TapHandler { onTapped: { appRoot.accountMenuOpen=false; groupManagerPopup.get().pendingKeys=[]; groupManagerPopup.open() } }
    }
    OnDemand { id: groupManagerPopup; sourceComponent: GroupManagerSheet { } }
    OnDemand { id: canvasAppearanceMenu; ahead: true; sourceComponent: CanvasMenu { } }
    OnDemand { id: cardContextMenu; ahead: true; sourceComponent: CardMenu { } }
    OnDemand { id: pinContextMenu; sourceComponent: PinMenu { } }
    Shortcut {
        sequences: ["Ctrl+A","Meta+A"]
        enabled: appRoot.activePage==="Launch" && !(appRoot.activeFocusItem instanceof TextInput) && !appRoot.accountMenuOpen && !groupManagerPopup.shown
        onActivated: appRoot.selectedCardKeys=appRoot.sortedCards.map(function(c){return c.key})
    }
    Shortcut {
        sequence: "Escape"
        // One key, one shortcut: two that are on at once cancel each other. A field with the
        // cursor in it (the search, the zoom) takes Esc for itself.
        enabled: appRoot.activePage==="Launch" && !appRoot.cardSizeEditing && !(appRoot.activeFocusItem instanceof TextInput)
                 && (appRoot.searchExpanded || appRoot.selectedCardKeys.length>1) && !appRoot.Overlay.overlay.visible
        onActivated: if(appRoot.searchExpanded)appRoot.searchExpanded=false;else appRoot.selectedCardKeys=[]
    }
    // How long was played (PlayLog.h, PlayStats.h).
    // Launches are counted from 1.8.0 on: before the first of those there is nothing to say about them.
    function playedText(hours, launches) {
        var time = Number(Number(hours || 0).toFixed(2))
        return launches > 0 ? time + tr(" h · ") + launches + tr(launches === 1 ? " run" : " runs") : time + tr(" h")
    }
    readonly property bool recordPlayTime: core("RecordGameTime") !== false
    OnDemand { id: playTimeSheet; sourceComponent: PlayTimeSheet { } }
    OnDemand { id: skinSheet; sourceComponent: SkinSheet { } }
    OnDemand { id: updateSheet; sourceComponent: UpdateSheet { } }
    OnDemand {
        id: clearPlayTimeSheet
        sourceComponent: AlertSheet {
            title: appRoot.tr("Clear the play history?")
            message: appRoot.tr("The days, the sessions and the ranking go and cannot be brought back. The total time on each card stays.")
            answer: appRoot.tr("Clear"); destructive: true
            onAccepted: { playStats.clear(); close() }
        }
    }
    OnDemand { id: accountsPopup; sourceComponent: AccountsSheet { } }
    OnDemand { id: removeAccountPopup; sourceComponent: RemoveAccountSheet { } }
    OnDemand { id: loginPopup; sourceComponent: LoginSheet { } }
    OnDemand { id: accountSettingsPopup; sourceComponent: AccountSettingsSheet { } }
    OnDemand { id: themeLibraryPopup; sourceComponent: ThemeLibrarySheet { } }
    OnDemand { id: saveThemePopup; sourceComponent: SaveThemeSheet { } }
    OnDemand { id: saveGlassPresetPopup; sourceComponent: SaveGlassPresetSheet { } }
    OnDemand { id: removeThemePopup; sourceComponent: RemoveThemeSheet { } }
    OnDemand { id: canvasQuickDownload; ahead: true; sourceComponent: QuickDownloadSheet { } }
    OnDemand { id: accountPopup; ahead: true; wanted: appRoot.accountMenuOpen; sourceComponent: AccountMenu { } }
    // macOS-style close / minimize / zoom buttons for the frameless Windows
    // window: coloured while the window is active, glyphs on hover.
    function windowButton(kind) {
        if (kind === "close") close()
        else if (kind === "minimize") showMinimized()
        else if (visibility === Window.Maximized) showNormal()
        else showMaximized()
    }
    WindowButtons { id: windowButtons }
    CaptionButtons { id: captionButtons }
    WindowDragStrip { id: windowDragStrip }
    ModpackDropArea { id: modpackDropArea }
    // Where a notice hangs: under the top bar, or, with the sidebar, at the top
    // of the window over the middle of the page beside it.
    readonly property real noticeCenter: contentLeft + (width - contentLeft) / 2
    readonly property real noticeTop: {
        var bar = (1 - sidebarProgress) * (1 - navigationCollapse)
        return 10 - contentItem.y + bar * (navigationTopInset + navigationBarHeight)
    }
    DownloadToast { id: downloadToast }
    // Under a QWidget dialog (ui/LauncherSkin.h), as under the window's own sheets.
    SheetDim {
        parent: appRoot.contentItem; z: 3000
        anchors.fill: parent
        opacity: prismBridge.dialogOpen ? 1 : 0; visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    NoticePanel { id: packImportPanel }
    PadSupport { }
    TouchSupport { }

    // Cold start animation, part three (startupEffect above draws it). While
    // Splash.qml plays the first two parts above this window, the window draws
    // nothing. Frontend.cpp calls startupSync once the interface is ready and
    // the icon is complete: the window then shows the same icon as the splash,
    // on the same clock. It closes the splash and calls startupReveal(): the
    // wave sweeps the interface out from under the icon, which then goes.
    // Nothing of the animation is left at the end.
    function startupSync(seconds) {
        if (startupDone || !startupScene) return
        startupScene.showing = true
        startupScene.play(seconds)
    }
    function startupReveal() {
        startupInput = true
        if (startupDone) return
        if (!startupScene) { startupDone = true; return }
        startupScene.showing = true
        startupScene.underSplash = false
        startupScene.open()
        startupSafety.start()
    }
    // Ultra Performance: the inactive window's grey, over it instead of through a texture.
    Rectangle {
        parent: appRoot.contentItem; z: 4900; anchors.fill: parent
        visible: appRoot.ultra && appRoot.greyInactiveWindow && !appRoot.active
        color: "#14808080"
    }
    // Nothing can be pressed before it can be seen; from the sweep on everything can.
    property bool startupInput: startupDone
    MouseArea {
        parent: appRoot.contentItem; z: 5000; anchors.fill: parent
        visible: !appRoot.startupInput; acceptedButtons: Qt.AllButtons; hoverEnabled: true
        onWheel: function(wheel) { wheel.accepted = true }
    }
    // The window's background, 4 x 4, while the animation runs: the wave reads
    // its colours from it (startup.frag).
    ShaderEffectSource {
        id: startupTints
        visible: false; width: 4; height: 4; textureSize: Qt.size(4, 4)
        sourceItem: appRoot.startupDone ? null : backgroundLayer
        live: true; smooth: true
    }
    // Should the animator's finished signal never arrive.
    Timer { id: startupSafety; interval: 1500; onTriggered: { appRoot.startupDone = true; appRoot.startupInput = true } }
    // Animation switched off, or Reduce motion: the window fades in.
    OpacityAnimator { target: appRoot.contentItem; from: 0; to: 1; duration: 200; running: appRoot.startupKind === "fade" }

}
