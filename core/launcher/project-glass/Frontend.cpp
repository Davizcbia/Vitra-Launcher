// SPDX-License-Identifier: GPL-3.0-only
#include <QQmlApplicationEngine>
#include "HdrOutput.h"
#include "StartupWarmup.h"
#include "InterfaceFont.h"
#include "SceneRect.h"
#include <QQmlContext>
#include <QQuickWindow>
#include <QQuickStyle>
#include <QTimer>
#include <QPointer>
#include <QEvent>
#include <QApplication>
#include <QStyleFactory>
#include <QWindow>
#include <QWidget>
#include <QMenu>
#include <QSettings>
#include <QFont>
#include <QElapsedTimer>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlComponent>
#include <QQuickImageProvider>
#include <QVariantAnimation>
#include <QScreen>
#include <QStyleHints>
#include <atomic>
#ifdef Q_OS_MACOS
void clearMacPopupBackground(QWindow *window);
#endif
class PopupTransparency final:public QObject {
public:using QObject::QObject;
 bool eventFilter(QObject *object,QEvent *event)override {
  if(event->type()==QEvent::Polish){
   if(auto *widget=qobject_cast<QWidget *>(object)) {
    if(widget->isWindow() && (widget->windowType()==Qt::Popup || widget->windowType()==Qt::ToolTip)) {
     widget->setAttribute(Qt::WA_TranslucentBackground,true);
     widget->setAutoFillBackground(false);
    }
   }
  }
  if(event->type()==QEvent::Show || event->type()==QEvent::Expose){
#ifdef Q_OS_MACOS
   if(auto *widget=qobject_cast<QWidget *>(object)) {
    if(widget->isWindow() && (widget->windowType()==Qt::Popup || widget->windowType()==Qt::ToolTip))
     if(auto *handle=widget->windowHandle())clearMacPopupBackground(handle);
   }
   if(auto *handle=qobject_cast<QWindow *>(object)) {
    if(handle->type()==Qt::Popup || handle->type()==Qt::ToolTip)clearMacPopupBackground(handle);
   }
#endif
   if(auto *window=qobject_cast<QQuickWindow *>(object)) {
    window->setColor(Qt::transparent);
#ifdef Q_OS_MACOS
    if(window->transientParent() && (window->type()==Qt::Popup || window->type()==Qt::ToolTip || window->type()==Qt::Tool)) {
     clearMacPopupBackground(window);
     QTimer::singleShot(0,window,[window]{clearMacPopupBackground(window);});
    }
#endif
   }

  }return false;
 }
};
#include "Application.h"
#include "InstanceSync.h"
#include "PictureCache.h"
#include "PrismBridge.h"
#include "ThemeStore.h"
#include "MacWindowMetrics.h"
#ifdef Q_OS_MACOS
void configureMacWindow(QQuickWindow *,MacWindowMetrics *);
#else
#include <QBuffer>
#include <QHash>
#include <QImageReader>
#include <QPainter>
// SF Symbols exist only on macOS. Elsewhere the same names resolve to the
// bundled stand-ins in assets/symbols, tinted and returned as PNG data URLs,
// matching what the AppKit reader hands to QML.
static QString bundledSymbolIcon(const QString &name,const QString &hex){
    static QHash<QString,QString> cache;
    const QString key=name+QLatin1Char('|')+hex;
    if(const auto it=cache.constFind(key);it!=cache.cend())return *it;
    static const QHash<QString,QString> aliases{
        {QStringLiteral("appkit.disclosure.open"),QStringLiteral("chevron.up")},
        {QStringLiteral("appkit.disclosure.closed"),QStringLiteral("chevron.right")},
        {QStringLiteral("appkit.selector"),QStringLiteral("chevron.up.chevron.down")}};
    const QColor tint(hex);
    QImageReader reader(QStringLiteral(":/qt/qml/ProjectGlass/assets/symbols/%1.svg").arg(aliases.value(name,name)));
    reader.setScaledSize(QSize(64,64)); // Sharp at 16-28 pt up to 2x scaling.
    QImage image=reader.read();
    if(image.isNull() || !tint.isValid())return cache[key]=QString();
    image=image.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    QPainter painter(&image);
    painter.setCompositionMode(QPainter::CompositionMode_SourceIn);
    painter.fillRect(image.rect(),tint);
    painter.end();
    QByteArray png;QBuffer buffer(&png);buffer.open(QIODevice::WriteOnly);image.save(&buffer,"PNG");
    return cache[key]=QStringLiteral("data:image/png;base64,")+QString::fromLatin1(png.toBase64());
}
#endif
#ifdef Q_OS_WIN
#include <QAbstractNativeEventFilter>
#include <QCoreApplication>
#include <dwmapi.h>
#include <windowsx.h>
#include <algorithm>
#include <cmath>
#include <QGuiApplication>
#include <QStyleHints>
// Mouse wheel speed follows Windows (Settings › Mouse › lines to scroll).
// Qt Quick's Flickable moves wheelScrollLines × 24 px per notch, much less
// than the ~40 px a Windows line covers in Explorer or Edge, so each system
// line becomes 40 px. "One screen at a time" scrolls about a page.
static void applySystemWheelScrollLines(){
    UINT lines=3;
    if(!SystemParametersInfoW(SPI_GETWHEELSCROLLLINES,0,&lines,0))lines=3;
    const double perNotch=lines==WHEEL_PAGESCROLL ? 720.0 : lines*40.0;
    // 0 lines turns wheel scrolling off, as the system asks.
    QGuiApplication::styleHints()->setWheelScrollLines(lines==0 ? 0 : std::max(1,int(std::lround(perNotch/24.0))));
}
// macOS-style window shadow. The frameless window has no DWM shadow, so a
// click-through layered window sits directly behind it and draws one: large
// and soft while the window is active, smaller and lighter while inactive.
// The area under the window itself stays clear, so the transparent corner
// pixels show the shadow and the window content is never darkened.
class WindowShadow final {
public:
    explicit WindowShadow(HWND owner):owner(owner){
        static const wchar_t *className=L"VitraWindowShadow";
        static bool registered=false;
        if(!registered){
            WNDCLASSW wc{};wc.lpfnWndProc=DefWindowProcW;wc.hInstance=GetModuleHandleW(nullptr);wc.lpszClassName=className;
            RegisterClassW(&wc);registered=true;
        }
        hwnd=CreateWindowExW(WS_EX_LAYERED|WS_EX_TRANSPARENT|WS_EX_NOACTIVATE|WS_EX_TOOLWINDOW,className,L"",WS_POPUP,
                             0,0,1,1,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
        if(hwnd){const BOOL off=TRUE;DwmSetWindowAttribute(hwnd,DWMWA_TRANSITIONS_FORCEDISABLED,&off,sizeof(off));}
    }
    ~WindowShadow(){if(bitmap)DeleteObject(bitmap);if(hwnd)DestroyWindow(hwnd);}
    WindowShadow(const WindowShadow &)=delete;
    WindowShadow &operator=(const WindowShadow &)=delete;
    void setActive(bool on){if(on!=active){active=on;update();}}
    // 0 hides the shadow (cold start: the window draws nothing yet), 255 is the full shadow.
    void setOpacity(int value){value=std::clamp(value,0,255);if(value!=opacity){opacity=value;update();}}
    void hide(){if(hwnd && shown){ShowWindow(hwnd,SW_HIDE);shown=false;}}
    void update(){
        if(!hwnd)return;
        if(opacity==0 || !IsWindowVisible(owner) || IsIconic(owner) || IsZoomed(owner) || fullScreen()){hide();return;}
        RECT r;GetWindowRect(owner,&r);
        const int w=r.right-r.left,h=r.bottom-r.top;
        if(w<=0 || h<=0){hide();return;}
        const double scale=GetDpiForWindow(owner)/96.0;
        const int margin=int(std::ceil(64*scale));
        if(w!=cachedW || h!=cachedH || scale!=cachedScale || active!=cachedActive)render(w,h,scale,margin);
        if(!bitmap){hide();return;}
        POINT pos{r.left-margin,r.top-margin};SIZE size{w+2*margin,h+2*margin};POINT zero{0,0};
        BLENDFUNCTION blend{AC_SRC_OVER,0,BYTE(opacity),AC_SRC_ALPHA};
        HDC screen=GetDC(nullptr);HDC dc=CreateCompatibleDC(screen);HGDIOBJ old=SelectObject(dc,bitmap);
        UpdateLayeredWindow(hwnd,screen,&pos,&size,dc,&zero,0,&blend,ULW_ALPHA);
        SelectObject(dc,old);DeleteDC(dc);ReleaseDC(nullptr,screen);
        // Directly below the main window in the z-order.
        SetWindowPos(hwnd,owner,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE|SWP_NOOWNERZORDER|(shown?0:SWP_SHOWWINDOW));
        shown=true;
    }
private:
    bool fullScreen()const{
        MONITORINFO info{};info.cbSize=sizeof(info);RECT r;GetWindowRect(owner,&r);
        if(!GetMonitorInfoW(MonitorFromWindow(owner,MONITOR_DEFAULTTONEAREST),&info))return false;
        return r.left<=info.rcMonitor.left && r.top<=info.rcMonitor.top && r.right>=info.rcMonitor.right && r.bottom>=info.rcMonitor.bottom;
    }
    // Same contour as ContinuousClip: cubic superellipse corners spanning 1.5 × the 16 pt radius.
    static double contour(double x,double y,double left,double top,double right,double bottom,double extent){
        const double cx=(left+right)*0.5,cy=(top+bottom)*0.5,hx=(right-left)*0.5,hy=(bottom-top)*0.5;
        const double dx=std::abs(x-cx)-hx,dy=std::abs(y-cy)-hy;
        const double qx=std::max(dx+extent,0.0)/extent,qy=std::max(dy+extent,0.0)/extent;
        if(qx<=0 || qy<=0)return std::max(dx,dy);
        return (std::cbrt(qx*qx*qx+qy*qy*qy)-1.0)*extent;
    }
    void render(int w,int h,double scale,int margin){
        cachedW=w;cachedH=h;cachedScale=scale;cachedActive=active;
        if(bitmap){DeleteObject(bitmap);bitmap=nullptr;}
        const int bw=w+2*margin,bh=h+2*margin;
        BITMAPINFO info{};info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);info.bmiHeader.biWidth=bw;info.bmiHeader.biHeight=-bh;
        info.bmiHeader.biPlanes=1;info.bmiHeader.biBitCount=32;info.bmiHeader.biCompression=BI_RGB;
        void *bits=nullptr;bitmap=CreateDIBSection(nullptr,&info,DIB_RGB_COLORS,&bits,nullptr,0);
        if(!bitmap || !bits){if(bitmap)DeleteObject(bitmap);bitmap=nullptr;return;}
        auto *pixels=static_cast<quint32 *>(bits);
        std::fill(pixels,pixels+size_t(bw)*bh,0u);
        // Two layers, as on macOS: a wide ambient shadow and a tight contact one.
        const double ambientAlpha=active?0.34:0.16,ambientSigma=(active?17:9)*scale,ambientDrop=(active?16:7)*scale;
        const double contactAlpha=active?0.22:0.16,contactSigma=1.6*scale,contactDrop=1*scale;
        const double extent=24*scale,left=margin,top=margin,right=margin+w,bottom=margin+h;
        const double k=1.0/std::sqrt(2.0);
        for(int y=0;y<bh;++y){
            const double py=y+0.5;
            // Pixels well inside the window stay clear; skip them.
            int skipFrom=bw,skipTo=-1;
            if(py>top+extent && py<bottom-extent){skipFrom=margin+1;skipTo=margin+w-1;}
            else if(py>top+1 && py<bottom-1){skipFrom=int(margin+extent)+1;skipTo=int(margin+w-extent)-1;}
            for(int x=0;x<bw;++x){
                if(x==skipFrom && skipTo>skipFrom){x=skipTo-1;continue;}
                const double px=x+0.5;
                const double hole=contour(px,py,left,top,right,bottom,extent);
                if(hole<=-0.5)continue;
                const double ambient=contour(px,py,left,top+ambientDrop,right,bottom+ambientDrop,extent);
                const double contact=contour(px,py,left,top+contactDrop,right,bottom+contactDrop,extent);
                double a=ambientAlpha*0.5*std::erfc(ambient*k/ambientSigma)+contactAlpha*0.5*std::erfc(contact*k/contactSigma);
                a=std::min(a,1.0)*std::clamp(hole+0.5,0.0,1.0);
                pixels[size_t(y)*bw+x]=quint32(std::lround(a*255))<<24; // Premultiplied black.
            }
        }
    }
    HWND owner,hwnd=nullptr;
    HBITMAP bitmap=nullptr;
    bool active=true,cachedActive=false,shown=false;
    int cachedW=-1,cachedH=-1,opacity=255;
    double cachedScale=0;
};
// macOS-style window chrome on Windows 11. DWM only offers 8 px, 4 px or
// square corners, so the main window is created frameless (Qt then composes
// it with per-pixel alpha) and QML draws 16 pt corners and the window
// buttons. The resizable frame styles are restored, while WM_NCCALCSIZE keeps
// the whole window as client area: resize edges, Snap and maximize stay native.
class WindowsChrome final:public QAbstractNativeEventFilter {
public:
    // shadowHeld: no shadow until setShadowOpacity (cold start animation).
    explicit WindowsChrome(QWindow *window,bool shadowHeld=false):hwnd(reinterpret_cast<HWND>(window->winId())){
        if(shadowHeld)shadow.setOpacity(0);
        SetWindowLongPtrW(hwnd,GWL_STYLE,GetWindowLongPtrW(hwnd,GWL_STYLE)|WS_THICKFRAME|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX|WS_MAXIMIZEBOX);
        const DWM_WINDOW_CORNER_PREFERENCE corners=DWMWCP_DONOTROUND;
        DwmSetWindowAttribute(hwnd,DWMWA_WINDOW_CORNER_PREFERENCE,&corners,sizeof(corners));
        // The 1 px DWM border would trace the square outline around the round corners.
        const COLORREF noBorder=DWMWA_COLOR_NONE;
        DwmSetWindowAttribute(hwnd,DWMWA_BORDER_COLOR,&noBorder,sizeof(noBorder));
        // No frame extension: DWM would paint its frame material behind the
        // transparent corner pixels and lighten whatever is under the window.
        const MARGINS margins{0,0,0,0};
        DwmExtendFrameIntoClientArea(hwnd,&margins);
        SetWindowPos(hwnd,nullptr,0,0,0,0,SWP_FRAMECHANGED|SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE);
        shadow.setActive(GetForegroundWindow()==hwnd);
        shadow.update();
    }
    void setShadowOpacity(int value){shadow.setOpacity(value);}
    bool nativeEventFilter(const QByteArray &,void *message,qintptr *result)override{
        auto *msg=static_cast<MSG *>(message);
        if(msg->hwnd!=hwnd)return false;
        if(msg->message==WM_SETTINGCHANGE && msg->wParam==SPI_SETWHEELSCROLLLINES)applySystemWheelScrollLines();
        switch(msg->message){
        case WM_ACTIVATE:shadow.setActive(LOWORD(msg->wParam)!=WA_INACTIVE);break;
        case WM_SHOWWINDOW:if(msg->wParam)shadow.update();else shadow.hide();break;
        case WM_WINDOWPOSCHANGED:case WM_SIZE:case WM_DPICHANGED:shadow.update();break;
        case WM_DESTROY:shadow.hide();break;
        default:break;
        }
        if(msg->message==WM_NCCALCSIZE && msg->wParam){
            // A maximized window overhangs the monitor by its frame; keep content on screen.
            if(IsZoomed(hwnd)){
                const UINT dpi=GetDpiForWindow(hwnd);
                const int frame=GetSystemMetricsForDpi(SM_CXSIZEFRAME,dpi)+GetSystemMetricsForDpi(SM_CXPADDEDBORDER,dpi);
                RECT &client=reinterpret_cast<NCCALCSIZE_PARAMS *>(msg->lParam)->rgrc[0];
                client.left+=frame;client.right-=frame;client.top+=frame;client.bottom-=frame;
            }
            *result=0;return true;
        }
        if(msg->message==WM_NCHITTEST && !IsZoomed(hwnd)){
            const POINT pt{GET_X_LPARAM(msg->lParam),GET_Y_LPARAM(msg->lParam)};
            RECT r;GetWindowRect(hwnd,&r);
            const int edge=MulDiv(6,GetDpiForWindow(hwnd),96);
            const bool left=pt.x<r.left+edge,right=pt.x>=r.right-edge,top=pt.y<r.top+edge,bottom=pt.y>=r.bottom-edge;
            LRESULT hit=0;
            if(top && left)hit=HTTOPLEFT;else if(top && right)hit=HTTOPRIGHT;
            else if(bottom && left)hit=HTBOTTOMLEFT;else if(bottom && right)hit=HTBOTTOMRIGHT;
            else if(left)hit=HTLEFT;else if(right)hit=HTRIGHT;else if(top)hit=HTTOP;else if(bottom)hit=HTBOTTOM;
            if(hit){*result=hit;return true;}
        }
        return false;
    }
private:
    HWND hwnd;
    WindowShadow shadow{hwnd};
};
#endif
// Cold start animation: the piece of desktop behind the glass block
// ("image://startup/backdrop"), taken once before the splash opens.
class StartupBackdrop final:public QQuickImageProvider {
public:
    StartupBackdrop():QQuickImageProvider(QQuickImageProvider::Image){}
    QImage requestImage(const QString &,QSize *size,const QSize &)override{
        if(size)*size=image.size();
        return image;
    }
    QImage image;
};
// Startup timing for the log: milliseconds since the process was created.
#ifdef Q_OS_WIN
static qint64 pgSinceProcessStart(){
    FILETIME created,exited,kernel,user,now;
    if(!GetProcessTimes(GetCurrentProcess(),&created,&exited,&kernel,&user))return -1;
    GetSystemTimeAsFileTime(&now);
    auto v=[](const FILETIME &f){return (qint64(f.dwHighDateTime)<<32)|f.dwLowDateTime;};
    return (v(now)-v(created))/10000;
}
#else
static qint64 pgSinceProcessStart(){return -1;}
#endif
// Own the frontend explicitly: QObject child creation order is not teardown order.
class FrontendSession final:public QObject {
public:
    explicit FrontendSession(Application *app):QObject(app),app(app){
        bridge=new PrismBridge(app);bridge->setParent(this);
        metrics=new MacWindowMetrics(this);
        LauncherSkin::setModalChanged([bridge=QPointer<PrismBridge>(bridge)](bool open){if(bridge)bridge->setDialogOpen(open);});
#ifndef Q_OS_MACOS
        metrics->setSymbolIconReader(bundledSymbolIcon);
#endif
#ifdef Q_OS_WIN
        // Transparent pixels outside the rounded window corners (WindowsChrome).
        QQuickWindow::setDefaultAlphaBuffer(true);
        applySystemWheelScrollLines();
        // Proportional wheel scrolling (no wheel acceleration) in every Flickable.
        if(qEnvironmentVariableIsEmpty("QT_QUICK_FLICKABLE_WHEEL_DECELERATION"))qputenv("QT_QUICK_FLICKABLE_WHEEL_DECELERATION","15000");
#endif
        qmlRegisterType<PgSceneRect>("ProjectGlass.Native",1,0,"SceneRect");
        engine=new QQmlApplicationEngine(this);
        static PictureCache pictures; // Outlives the engine, which is a child of this.
        engine->setNetworkAccessManagerFactory(&pictures);
        // Also when the window never draws (started hidden for a launch).
        QTimer::singleShot(20000,this,[]{StartupWarmup::releaseGpu();});
        engine->rootContext()->setContextProperty("prismBridge",bridge);
        engine->rootContext()->setContextProperty("themeStore",new ThemeStore(app->dataRoot(),this));
        auto *sync=new InstanceSync(this->app,[this](const QString &key){return bridge->instanceForKey(key);},
            [this](const QString &game,const QString &loader,const QString &loaderVersion,const QString &name){return bridge->installSharedInstance(game,loader,loaderVersion,name);},this);
        QObject::connect(bridge,&PrismBridge::sharedInstanceCreated,sync,&InstanceSync::instanceCreated);
        QObject::connect(bridge,&PrismBridge::sharedInstanceFailed,sync,&InstanceSync::creationFailed);
        engine->rootContext()->setContextProperty("instanceSync",sync);
        engine->rootContext()->setContextProperty("macWindowMetrics",metrics);
        // Windows HDR: FP16 scRGB swap chain for the main window (HdrOutput.h).
        hdr=new HdrOutput(this);
        engine->rootContext()->setContextProperty("hdrOutput",hdr);
        startupClock.start();
        readStartupAppearance();
        AppIcon::apply(darkMode); // Before the first window: the taskbar button never shows the other one.
        backdrop=new StartupBackdrop;
        backdrop->image=QImage(1,1,QImage::Format_RGB32);backdrop->image.fill(QColor(0x1E,0x1E,0x1E));
        engine->addImageProvider(QStringLiteral("startup"),backdrop); // The engine owns it.
        this->app->installEventFilter(this);
        QObject::connect(app,&QCoreApplication::aboutToQuit,this,[this]{shutdown();});
        QObject::connect(app,&Application::updateAllowedChanged,this,[this](bool allowed){
            if(allowed && closeRequested)this->app->quit();
        });
        // The launcher started again: bring this window back, also when it was
        // closed (hidden) while a game kept the process running, or minimized
        // after a launch. It then stays open when the game exits.
        QObject::connect(app,&Application::projectGlassActivateRequested,this,[this]{
            if(stopping || !mainWindow)return;
            closeRequested=false;
            mainWindow->setWindowStates(mainWindow->windowStates() & ~Qt::WindowMinimized);
            mainWindow->show();
            mainWindow->raise();
            mainWindow->requestActivate();
#ifdef Q_OS_WIN
            if(auto hwnd=reinterpret_cast<HWND>(mainWindow->winId())){
                if(IsIconic(hwnd))ShowWindow(hwnd,SW_RESTORE);
                SetForegroundWindow(hwnd);
            }
#endif
        });
        QObject::connect(engine,&QQmlApplicationEngine::objectCreated,this,[this](QObject *object,const QUrl &){
            auto *window=qobject_cast<QQuickWindow *>(object);if(!window)return;
            mainWindow=window;window->setColor(Qt::transparent);
            LauncherSkin::setHost(window);
            auto *firstFrame=new QMetaObject::Connection;
            *firstFrame=QObject::connect(window,&QQuickWindow::frameSwapped,this,[firstFrame]{
                QObject::disconnect(*firstFrame);delete firstFrame;
                qInfo("Startup: first frame %lld ms after the process started",pgSinceProcessStart());
                // The driver is up: drop the warm-up device (StartupWarmup.h).
                QMetaObject::invokeMethod(qApp,[]{StartupWarmup::releaseGpu();},Qt::QueuedConnection);
            },Qt::DirectConnection);
#ifdef Q_OS_WIN
            // With the animation the window draws nothing at first: its shadow waits too.
            if(!chrome){chrome=new WindowsChrome(window,splash!=nullptr);this->app->installNativeEventFilter(chrome);}
            if(hdr)hdr->attach(window,engine);
            // Same place and size, or the hand-over would jump.
            if(splash && window->geometry()!=splash->geometry())splash->setGeometry(window->geometry());
#endif
            if(splash){
                // Hand over once the interface has really been drawn (unseen:
                // the window shows nothing yet): its first frames compile the
                // glass pipelines.
                mainFrames=QObject::connect(window,&QQuickWindow::frameSwapped,this,[this]{
                    if(mainFrameCount.fetch_add(1)+1==2)QMetaObject::invokeMethod(this,[this]{interfaceDrawn();},Qt::QueuedConnection);
                },Qt::DirectConnection);
                // A window that does not draw (minimized at once): do not wait for ever.
                QTimer::singleShot(4000,this,[this]{interfaceDrawn();});
            }
            if (this->app->property("projectGlassPendingSignIn").toBool()) {
                this->app->setProperty("projectGlassPendingSignIn", false);
                QMetaObject::invokeMethod(bridge, "signIn", Qt::QueuedConnection);
            }
#ifdef Q_OS_MACOS
            QPointer<MacWindowMetrics> safeMetrics=metrics;
            QTimer::singleShot(0,window,[window,safeMetrics]{if(safeMetrics)configureMacWindow(window,safeMetrics);});
#endif
        });
        QObject::connect(engine,&QQmlApplicationEngine::objectCreationFailed,this,[this]{this->app->exit(1);},Qt::QueuedConnection);
        // Settings › Appearance › "macOS system font": applied before the QML
        // loads, since plain Text items take the application font at creation.
#ifndef Q_OS_WIN
        if(QSettings().value(QStringLiteral("ProjectGlassPrototype091/useSystemFont"),false).toBool()) {
            const auto family=PrismBridge::macSystemFontFamily();
            if(!family.isEmpty()){QFont font=QGuiApplication::font();font.setFamily(family);QGuiApplication::setFont(font);}
        }
#else
        // Chinese interface text: with no CJK family listed, Qt falls back per
        // character and mixes a Japanese face (common Han characters) with
        // Microsoft YaHei (simplified-only ones) at different weights. Listing
        // one Chinese face after the Latin family keeps every Han character in
        // it: Microsoft YaHei UI, or MiSans after Inter when the Apple-style
        // font is on (InterfaceFont.h).
        {
            QFont font=QGuiApplication::font();
            font.setFamilies(InterfaceFont::families(font.family()));
            QGuiApplication::setFont(font);
        }
        // DirectWrite text: Qt's distance-field glyphs drew small, dense Chinese
        // characters thin and grey. Scaled text (press and fan animations) is
        // rasterized at its final size instead of staying smooth mid-animation.
        QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
#endif
        startupMode=chooseStartupMode();
        if(startupMode==QLatin1String("splash") && !openSplash())startupMode=QStringLiteral("fade");
        engine->rootContext()->setContextProperty("startupMode",startupMode);
        // With the splash open, Main.qml loads as soon as the splash's first
        // frame is on screen (splashDrawn); the timer is for a splash that never draws.
        if(splash)QTimer::singleShot(1500,this,[this]{loadMain();});
        else loadMain();
    }
    ~FrontendSession()override{shutdown();}
    // ---- Cold start animation -------------------------------------------
    // Main.qml is built in one synchronous call (about 0.7 s here, far more on
    // a slow or cold machine) and nothing of its window can draw before that.
    // So the first thing on screen is a second, very light window, Splash.qml:
    // see-through, with the main window's geometry, and in it the animation
    // (StartupScene.qml, startup.frag): a block of liquid glass opens on the
    // desktop and becomes the application icon. Animators move it on its
    // render thread while this thread builds the interface.
    //
    //   1. openSplash(), first frame          -> loadMain()
    //   2. Main.qml creates its window. The splash is made an owned window of
    //      it just before it shows (eventFilter), so the main window opens
    //      underneath. It draws nothing (its content goes through the same
    //      StartupScene, not showing yet) and has no shadow.
    //   3. The interface has been drawn and the icon is complete (joinClock):
    //      the main window starts drawing the same icon on the splash's clock.
    //      A few frames later (handOver) the splash is closed and Main.qml
    //      sweeps the interface out (startupReveal); the shadow fades in as
    //      the wave reaches the window's edges. If the interface takes longer
    //      than the first two parts, the icon simply keeps breathing.
    //
    // "fade" (the setting is off, or Reduce motion): no splash; the main
    // window fades in. Other platforms: unchanged.
    static constexpr qint64 phaseOneMs=1080; // StartupScene.qml phaseOne
    static constexpr int phaseTwoMs=900;     // StartupScene.qml phaseTwo
    QString chooseStartupMode()const{
#ifdef Q_OS_WIN
        QSettings settings;
        const bool wanted=settings.value(QStringLiteral("ProjectGlassPrototype091/startupAnimation"),true).toBool()
                          && qEnvironmentVariable("VITRA_STARTUP_ANIMATION")!=QLatin1String("0");
        // Settings › Accessibility › Reduce motion (GlassTuning.qml).
        const bool reducedMotion=QJsonDocument::fromJson(settings.value(QStringLiteral("ProjectGlassLiquidGlass/parametersJson")).toString().toUtf8())
                                     .object().value(QLatin1String("reducedMotion")).toBool(false);
        // Animators only keep moving during the load on the threaded render loop (the default).
        const QByteArray loop=qgetenv("QSG_RENDER_LOOP");
        const bool threaded=loop.isEmpty() || loop=="threaded";
        return wanted && !reducedMotion && threaded ? QStringLiteral("splash") : QStringLiteral("fade");
#else
        return QString();
#endif
    }
    // As appRoot.darkMode in Main.qml: the logo and icon the animation uses.
    void readStartupAppearance(){
        QSettings settings;
        const QString group=QStringLiteral("ProjectGlassPrototype091/");
        const QString background=settings.value(group+QStringLiteral("backgroundMode"),QStringLiteral("Gray")).toString();
        const QString appearance=settings.value(group+QStringLiteral("appearanceMode"),QStringLiteral("Auto")).toString();
        const bool systemDark=QGuiApplication::styleHints()->colorScheme()==Qt::ColorScheme::Dark;
        darkMode=appearance==QLatin1String("Dark") ? true : appearance==QLatin1String("Light") ? false
                 : appearance==QLatin1String("System") ? systemDark : background==QLatin1String("White") ? false
                 : background==QLatin1String("Custom") ? systemDark : true;
    }
    bool openSplash(){
#ifdef Q_OS_WIN
        // Where Main.qml will open its window (its Settings: windowX/Y/Width/Height).
        QSettings settings;
        const QString group=QStringLiteral("ProjectGlassPrototype091/");
        const int width=qMax(850,settings.value(group+QStringLiteral("windowWidth"),1220).toInt());
        const int height=qMax(560,settings.value(group+QStringLiteral("windowHeight"),780).toInt());
        const QVariant savedX=settings.value(group+QStringLiteral("windowX")),savedY=settings.value(group+QStringLiteral("windowY"));
        int x=savedX.toInt(),y=savedY.toInt();
        if(!savedX.isValid() || !savedY.isValid()){
            // First start: centred, and stored so Main.qml opens at the same place.
            const QRect area=QGuiApplication::primaryScreen()->availableGeometry();
            x=area.x()+(area.width()-width)/2;y=area.y()+(area.height()-height)/2;
            settings.setValue(group+QStringLiteral("windowX"),x);settings.setValue(group+QStringLiteral("windowY"),y);
        }
        // What the glass block refracts: the desktop behind it, taken once, now,
        // while nothing of the launcher is on screen. A square of
        // StartupScene.backdropSize around the window's centre (StartupScene.center).
        // Taken before Splash.qml is created: its Image asks the provider for
        // image://startup/backdrop as soon as it exists (cache off, no later
        // request), so a grab after creation left the glass refracting the 1 px
        // grey placeholder, an opaque grey block.
        {
            QElapsedTimer grabbed;grabbed.start();
            const int side=240;
            const QPoint centre(x+qRound(width/2.0),y+qRound(height/2.0));
            QScreen *screen=QGuiApplication::screenAt(centre);
            if(!screen)screen=QGuiApplication::primaryScreen();
            const QPoint local=centre-QPoint(side/2,side/2)-screen->geometry().topLeft();
            const QImage image=screen->grabWindow(0,local.x(),local.y(),side,side).toImage();
            if(!image.isNull())backdrop->image=image.convertToFormat(QImage::Format_RGB32);
            qInfo("Startup: desktop behind the glass taken in %lld ms",static_cast<long long>(grabbed.elapsed()));
        }
        QQmlComponent component(engine);
        component.loadFromModule("ProjectGlass","Splash");
        QObject *object=component.createWithInitialProperties({{QStringLiteral("darkMode"),darkMode}},engine->rootContext());
        auto *window=qobject_cast<QQuickWindow *>(object);
        if(!window){qWarning()<<"Startup animation:"<<component.errorString();delete object;return false;}
        QQmlEngine::setObjectOwnership(window,QQmlEngine::CppOwnership);
        window->setGeometry(x,y,width,height);
        window->setColor(Qt::transparent);
        // The same output path as the main window, or the icon's tone would differ on an HDR display.
        if(hdr && hdr->requested()){splashHdr=new HdrOutput(this);splashHdr->attach(window,engine);}
        splash=window;
        QObject::connect(window,&QQuickWindow::frameSwapped,this,[this]{
            // Render thread.
            const qint64 now=startupClock.nsecsElapsed();
            const qint64 last=splashLastFrame.exchange(now);
            if(last<0){
                splashFirstFrame=now;splashFirstFrameMs=pgSinceProcessStart();
                QMetaObject::invokeMethod(this,[this]{splashDrawn();},Qt::QueuedConnection);
            }else if(now-last>splashLongestGap.load())splashLongestGap=now-last;
            ++splashFrameCount;
        },Qt::DirectConnection);
        QMetaObject::invokeMethod(window,"play");
        window->show();
        return true;
#else
        return false;
#endif
    }
    void splashDrawn(){
        qInfo("Startup: animation first frame %lld ms after the process started",static_cast<long long>(splashFirstFrameMs.load()));
        loadMain();
    }
    void loadMain(){
        if(mainLoadStarted || stopping)return;
        mainLoadStarted=true;
        const qint64 before=pgSinceProcessStart();
        // For testing the wait on a slow machine: the interface takes this many ms longer to build.
        if(const int extra=qEnvironmentVariableIntValue("VITRA_STARTUP_TEST_DELAY");extra>0)QThread::msleep(extra);
        engine->loadFromModule("ProjectGlass","Main");
        qInfo("Startup: interface created %lld to %lld ms after the process started",static_cast<long long>(before),static_cast<long long>(pgSinceProcessStart()));
    }
    void interfaceDrawn(){
        if(interfaceDrawnOnce || !splash)return;
        interfaceDrawnOnce=true;
        qInfo("Startup: interface drawn %lld ms after the process started",static_cast<long long>(pgSinceProcessStart()));
        QObject::disconnect(mainFrames);
        joinClock();
    }
    // Seconds the splash's animation has played.
    double startupPlayed()const{
        const qint64 first=splashFirstFrame.load();
        return first<0 ? phaseOneMs/1000.0 : (startupClock.nsecsElapsed()-first)/1e9;
    }
    // The main window starts drawing the icon, on the splash's clock. Not before
    // the icon is complete: until then the splash's picture is see-through glass
    // with the desktop dimmed around it, and a second copy underneath would show.
    void joinClock(){
        if(!splash || clockJoinedOnce || stopping)return;
        const qint64 played=qint64(startupPlayed()*1000);
        if(played<phaseOneMs+20){QTimer::singleShot(int(phaseOneMs+20-played),this,[this]{joinClock();});return;}
        clockJoinedOnce=true;
        if(mainWindow)QMetaObject::invokeMethod(mainWindow,"startupSync",Q_ARG(QVariant,startupPlayed()));
        // The splash goes once the main window has drawn the icon: a few frames,
        // or the timer if it stops drawing.
        if(mainWindow){
            const int from=mainFrameCount.load();
            mainFrames=QObject::connect(mainWindow,&QQuickWindow::frameSwapped,this,[this,from]{
                if(mainFrameCount.fetch_add(1)+1==from+4)QMetaObject::invokeMethod(this,[this]{handOver();},Qt::QueuedConnection);
            },Qt::DirectConnection);
        }
        QTimer::singleShot(300,this,[this]{handOver();});
    }
    void handOver(){
        if(!splash || handedOver || stopping)return;
        handedOver=true;
        QObject::disconnect(mainFrames);
        qInfo("Startup: hand-over %lld ms after the process started; the animation drew %d frames in %lld ms, longest gap %lld ms",
              static_cast<long long>(pgSinceProcessStart()),splashFrameCount.load(),static_cast<long long>(startupPlayed()*1000),
              static_cast<long long>(splashLongestGap.load()/1000000));
        closeSplash(false);
        if(mainWindow)QMetaObject::invokeMethod(mainWindow,"startupReveal");
        // The window's shadow comes in as the wave reaches the window's edges.
        QTimer::singleShot(phaseTwoMs*18/100,this,[this]{showShadow(phaseTwoMs*30/100);});
    }
    void showShadow(int fadeMs){
#ifdef Q_OS_WIN
        if(!chrome || shadowShown)return;
        shadowShown=true;
        if(fadeMs<=0){chrome->setShadowOpacity(255);return;}
        auto *fade=new QVariantAnimation(this);
        fade->setStartValue(0);fade->setEndValue(255);fade->setDuration(fadeMs);
        QObject::connect(fade,&QVariantAnimation::valueChanged,this,[this](const QVariant &value){if(chrome)chrome->setShadowOpacity(value.toInt());});
        fade->start(QAbstractAnimation::DeleteWhenStopped);
#else
        Q_UNUSED(fadeMs);
#endif
    }
    // shadowNow: the animation ends here without the sweep.
    void closeSplash(bool shadowNow=true){
        if(splash){splash->hide();delete splash.data();}
        delete splashHdr;splashHdr=nullptr;
        if(shadowNow)showShadow(0);
    }
    bool eventFilter(QObject *object,QEvent *event)override{
        if(hdr)hdr->prepareWindow(object,event);
#ifdef Q_OS_WIN
        // The main window's native window exists and is about to show: the
        // splash becomes its owned window, which keeps it above the main
        // window (also once that is the active one) without being topmost.
        if(splash && !mainWindow && event->type()==QEvent::PlatformSurface
           && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType()==QPlatformSurfaceEvent::SurfaceCreated
           && object->inherits("QQuickApplicationWindow")){
            if(auto *main=qobject_cast<QWindow *>(object))
                SetWindowLongPtrW(reinterpret_cast<HWND>(splash->winId()),GWLP_HWNDPARENT,static_cast<LONG_PTR>(main->winId()));
        }
#endif
        if(!stopping && object==mainWindow && event->type()==QEvent::Close){
            QPointer<FrontendSession> self=this;
            // Check after QML has accepted/rejected closing the window.
            QTimer::singleShot(0,this,[self]{
                if(!self || self->stopping || (self->mainWindow && self->mainWindow->isVisible()))return;
                self->closeRequested=true;
                if(self->app->updatesAreAllowed())self->app->quit();
            });
        }
        return false;
    }
    void shutdown(){
        if(stopping)return;
        stopping=true;this->app->removeEventFilter(this);
        if(bridge)for(auto *timer:bridge->findChildren<QTimer *>())timer->stop();
#ifdef Q_OS_WIN
        if(chrome){this->app->removeNativeEventFilter(chrome);delete chrome;chrome=nullptr;}
#endif
        if(engine){
            for(auto *timer:engine->findChildren<QTimer *>())timer->stop();
            // Destroy QML windows while both context objects remain valid.
            closeSplash();
            delete engine;engine=nullptr;mainWindow=nullptr;
        }
        if(metrics){metrics->clearNativeCallbacks();delete metrics;metrics=nullptr;}
        this->app->setProperty("projectGlassAuthBridge", QVariant());
        delete bridge;bridge=nullptr;
    }
private:
    Application *app;
    PrismBridge *bridge=nullptr;
    MacWindowMetrics *metrics=nullptr;
    QQmlApplicationEngine *engine=nullptr;
    QPointer<QQuickWindow> mainWindow;
    HdrOutput *hdr=nullptr;
#ifdef Q_OS_WIN
    WindowsChrome *chrome=nullptr;
#endif
    // Cold start animation.
    QString startupMode;
    bool darkMode=true;
    StartupBackdrop *backdrop=nullptr;
    QPointer<QQuickWindow> splash;
    HdrOutput *splashHdr=nullptr;
    QElapsedTimer startupClock;
    QMetaObject::Connection mainFrames;
    bool mainLoadStarted=false,interfaceDrawnOnce=false,clockJoinedOnce=false,handedOver=false,shadowShown=false;
    // Written on the render threads.
    std::atomic<qint64> splashFirstFrame{-1},splashLastFrame{-1},splashLongestGap{0},splashFirstFrameMs{-1};
    std::atomic_int splashFrameCount{0},mainFrameCount{0};
    bool stopping=false,closeRequested=false;
};

void startProjectGlass(Application *app){
    // Usually the core is ready as soon as the event loop runs; otherwise
    // (setup wizard) poll for it. The first check does not wait 30 ms.
    auto *wait=new QTimer(app);wait->setInterval(30);
    auto check=[app,wait]{
        if(!wait->isActive())return;
        if(app->status()==Application::Failed){app->exit(1);return;}
        if(app->status()!=Application::Initialized)return;
        wait->stop();wait->deleteLater();
        LauncherSkin::restore();
#ifdef Q_OS_MACOS
        if(auto *style=QStyleFactory::create("macos"))app->setStyle(style);
#endif
        app->installEventFilter(new PopupTransparency(app));
        new FrontendSession(app);
    };
    QObject::connect(wait,&QTimer::timeout,app,check);
    wait->start();
    QTimer::singleShot(0,app,check);
}
