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
#include "Diagnostics.h"
#include "GraphicsPreference.h"
#include "PersistentSettings.h"
#include "Wallpapers.h"
#include "InputMode.h"
#include "InputScript.h"
#include "PadNavigator.h"
#include "SkinLibrary.h"
#include "SkinView.h"
#include "SettingsStore.h"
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
#include "PlayerLookup.h"
#include "Album.h"
#include "PictureStore.h"
#include "PrismBridge.h"
#include "ThemeStore.h"
#include "MacWindowMetrics.h"
#ifdef Q_OS_MACOS
void configureMacWindow(QQuickWindow *,MacWindowMetrics *);
#else
#include "SymbolImages.h"
#endif
#ifdef Q_OS_WIN
#include <QAbstractNativeEventFilter>
#include <QCoreApplication>
#include <d3d11.h>
#include <dwmapi.h>
#include <dxgi1_3.h>
#include <windowsx.h>
#include <QRunnable>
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
        if(shown && !changed && opacity==drawnOpacity){
            SetWindowPos(hwnd,owner,pos.x,pos.y,0,0,SWP_NOSIZE|SWP_NOACTIVATE|SWP_NOOWNERZORDER);
            return;
        }
        changed=false;drawnOpacity=opacity;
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
        cachedW=w;cachedH=h;cachedScale=scale;cachedActive=active;changed=true;
        if(bitmap){DeleteObject(bitmap);bitmap=nullptr;}
        const int bw=w+2*margin,bh=h+2*margin;
        BITMAPINFO info{};info.bmiHeader.biSize=sizeof(BITMAPINFOHEADER);info.bmiHeader.biWidth=bw;info.bmiHeader.biHeight=-bh;
        info.bmiHeader.biPlanes=1;info.bmiHeader.biBitCount=32;info.bmiHeader.biCompression=BI_RGB;
        void *bits=nullptr;bitmap=CreateDIBSection(nullptr,&info,DIB_RGB_COLORS,&bits,nullptr,0);
        if(!bitmap || !bits){if(bitmap)DeleteObject(bitmap);bitmap=nullptr;return;}
        auto *pixels=static_cast<quint32 *>(bits);
        // Two layers, as on macOS: a wide ambient shadow and a tight contact one.
        const double ambientAlpha=active?0.34:0.16,ambientSigma=(active?17:9)*scale,ambientDrop=(active?16:7)*scale;
        const double contactAlpha=active?0.22:0.16,contactSigma=1.6*scale,contactDrop=1*scale;
        // Along the straight edges the shadow only depends on the distance to the edge: it is
        // worked out for a window just large enough for its corners, and the rows and columns
        // in the middle are repeated. (Every pixel of a large window took up to 60 ms at each
        // step of a resize.)
        const double extent=24*scale;
        const int smallest=2*int(std::ceil(extent))+3,rw=std::min(w,smallest),rh=std::min(h,smallest);
        const double left=margin,top=margin,right=margin+rw,bottom=margin+rh;
        const double k=1.0/std::sqrt(2.0);
        const int sw=rw+2*margin,sh=rh+2*margin,midX=sw/2,midY=sh/2;
        std::vector<quint32> part(size_t(sw)*sh);
        for(int y=0;y<sh;++y)for(int x=0;x<sw;++x){
            const double px=x+0.5,py=y+0.5;
            const double hole=contour(px,py,left,top,right,bottom,extent);
            if(hole<=-0.5)continue;
            const double ambient=contour(px,py,left,top+ambientDrop,right,bottom+ambientDrop,extent);
            const double contact=contour(px,py,left,top+contactDrop,right,bottom+contactDrop,extent);
            double a=ambientAlpha*0.5*std::erfc(ambient*k/ambientSigma)+contactAlpha*0.5*std::erfc(contact*k/contactSigma);
            a=std::min(a,1.0)*std::clamp(hole+0.5,0.0,1.0);
            part[size_t(y)*sw+x]=quint32(std::lround(a*255))<<24; // Premultiplied black.
        }
        for(int y=0;y<bh;++y){
            const quint32 *from=part.data()+size_t(y<=midY?y:y>=bh-(sh-midY)?y-(bh-sh):midY)*sw;
            quint32 *to=pixels+size_t(y)*bw;
            std::copy(from,from+midX,to);
            std::fill(to+midX,to+bw-(sw-midX),from[midX]);
            std::copy(from+midX,from+sw,to+bw-(sw-midX));
        }
    }
    HWND owner,hwnd=nullptr;
    HBITMAP bitmap=nullptr;
    bool active=true,cachedActive=false,shown=false,changed=true;
    int cachedW=-1,cachedH=-1,opacity=255,drawnOpacity=-1;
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
    // plain: Windows' own corners and shadow (Ultra Performance), which cost the launcher nothing.
    explicit WindowsChrome(QWindow *window,bool shadowHeld=false,bool plain=false):hwnd(reinterpret_cast<HWND>(window->winId())){
        if(!plain)shadow=std::make_unique<WindowShadow>(hwnd);
        if(shadow && shadowHeld)shadow->setOpacity(0);
        SetWindowLongPtrW(hwnd,GWL_STYLE,GetWindowLongPtrW(hwnd,GWL_STYLE)|WS_THICKFRAME|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX|WS_MAXIMIZEBOX);
        const DWM_WINDOW_CORNER_PREFERENCE corners=plain?DWMWCP_ROUND:DWMWCP_DONOTROUND;
        DwmSetWindowAttribute(hwnd,DWMWA_WINDOW_CORNER_PREFERENCE,&corners,sizeof(corners));
        // The 1 px DWM border would trace the square outline around the round corners.
        const COLORREF noBorder=DWMWA_COLOR_NONE;
        DwmSetWindowAttribute(hwnd,DWMWA_BORDER_COLOR,&noBorder,sizeof(noBorder));
        // No frame extension: DWM would paint its frame material behind the
        // transparent corner pixels and lighten whatever is under the window.
        const MARGINS margins{0,0,0,plain?1:0};
        DwmExtendFrameIntoClientArea(hwnd,&margins);
        SetWindowPos(hwnd,nullptr,0,0,0,0,SWP_FRAMECHANGED|SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE);
        if(shadow){shadow->setActive(GetForegroundWindow()==hwnd);shadow->update();}
    }
    HWND handle()const{return hwnd;}
    void setShadowOpacity(int value){if(shadow)shadow->setOpacity(value);}
    // Qt writes the place to restore to in screen coordinates, Windows reads it from the work area's
    // corner: with a bar at the top or left the window came back lower each time. Put right once Qt is done.
    void keepRestorePlace(){
        WINDOWPLACEMENT before{};before.length=sizeof(before);
        if(!GetWindowPlacement(hwnd,&before))return;
        QMetaObject::invokeMethod(qApp,[window=hwnd,place=before.rcNormalPosition]{
            WINDOWPLACEMENT now{};now.length=sizeof(now);
            if(!IsZoomed(window) || !GetWindowPlacement(window,&now) || EqualRect(&now.rcNormalPosition,&place))return;
            now.rcNormalPosition=place;SetWindowPlacement(window,&now);
        },Qt::QueuedConnection);
    }
    bool nativeEventFilter(const QByteArray &,void *message,qintptr *result)override{
        auto *msg=static_cast<MSG *>(message);
        if(msg->hwnd!=hwnd)return false;
        if(msg->message==WM_SETTINGCHANGE && msg->wParam==SPI_SETWHEELSCROLLLINES)applySystemWheelScrollLines();
        if(shadow)switch(msg->message){
        case WM_ACTIVATE:shadow->setActive(LOWORD(msg->wParam)!=WA_INACTIVE);break;
        case WM_SHOWWINDOW:if(msg->wParam)shadow->update();else shadow->hide();break;
        case WM_WINDOWPOSCHANGED:case WM_SIZE:case WM_DPICHANGED:shadow->update();break;
        case WM_DESTROY:shadow->hide();break;
        default:break;
        }
        if(msg->message==WM_SIZE && msg->wParam==SIZE_MAXIMIZED)keepRestorePlace();
        // Windows asks for one more picture right after minimizing. Qt then took the window for one
        // on the screen again, and its animations went on unseen.
        // It comes from the message queue, where there is no result to give.
        if(msg->message==WM_PAINT && IsIconic(hwnd)){ValidateRect(hwnd,nullptr);if(result)*result=0;return true;}
        if(msg->message==WM_NCCALCSIZE && msg->wParam){
            // A maximized window overhangs the monitor by its frame; keep content on screen.
            if(IsZoomed(hwnd)){
                const UINT dpi=GetDpiForWindow(hwnd);
                const int frame=GetSystemMetricsForDpi(SM_CXSIZEFRAME,dpi)+GetSystemMetricsForDpi(SM_CXPADDEDBORDER,dpi);
                RECT &client=reinterpret_cast<NCCALCSIZE_PARAMS *>(msg->lParam)->rgrc[0];
                client.left+=frame;client.right-=frame;client.top+=frame;client.bottom-=frame;
                // A hidden taskbar only comes back at an edge the window leaves a pixel of.
                MONITORINFO monitor{};monitor.cbSize=sizeof(monitor);
                if(GetMonitorInfoW(MonitorFromWindow(hwnd,MONITOR_DEFAULTTONEAREST),&monitor))for(const UINT side:{ABE_LEFT,ABE_TOP,ABE_RIGHT,ABE_BOTTOM}){
                    APPBARDATA bar{};bar.cbSize=sizeof(bar);bar.uEdge=side;bar.rc=monitor.rcMonitor;
                    if(!SHAppBarMessage(ABM_GETAUTOHIDEBAREX,&bar))continue;
                    if(side==ABE_LEFT)++client.left;else if(side==ABE_TOP)++client.top;else if(side==ABE_RIGHT)--client.right;else --client.bottom;
                }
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
    std::unique_ptr<WindowShadow> shadow;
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
        Diagnostics::begin();
        ultra=SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/ultraPerformance"),false).toBool();
        GraphicsPreference::begin(app->settings()->get("UseDiscreteGpu").toBool());
        bridge=new PrismBridge(app);bridge->setParent(this);
        metrics=new MacWindowMetrics(this);
        LauncherSkin::setModalChanged([bridge=QPointer<PrismBridge>(bridge)](bool open){if(bridge)bridge->setDialogOpen(open);});
#ifndef Q_OS_MACOS
        metrics->setSymbolIconReader(SymbolImages::url);
#endif
#ifdef Q_OS_WIN
        // Transparent pixels outside the rounded window corners (WindowsChrome).
        QQuickWindow::setDefaultAlphaBuffer(!ultra);
        applySystemWheelScrollLines();
        // Proportional wheel scrolling (no wheel acceleration) in every Flickable.
        // What a flat interface has no use for, in every window-sized texture and window: 4 bytes
        // a pixel of depth. And one 2048 x 2048 sheet for a few icons (Qt goes by the screen's size).
        // On a computer without a graphics card of its own this is the launcher's memory (2026-12-25).
        if(qEnvironmentVariableIsEmpty("QSG_NO_DEPTH_BUFFER"))qputenv("QSG_NO_DEPTH_BUFFER","1");
        if(qEnvironmentVariableIsEmpty("QSG_ATLAS_WIDTH")){qputenv("QSG_ATLAS_WIDTH","1024");qputenv("QSG_ATLAS_HEIGHT","1024");}
        if(qEnvironmentVariableIsEmpty("QT_QUICK_FLICKABLE_WHEEL_DECELERATION"))qputenv("QT_QUICK_FLICKABLE_WHEEL_DECELERATION","15000");
#endif
        qmlRegisterType<PgSceneRect>("ProjectGlass.Native",1,0,"SceneRect");
        qmlRegisterType<PersistentSettings>("ProjectGlass.Native",1,0,"Settings");
        qmlRegisterType<PictureColours>("ProjectGlass.Native",1,0,"PictureColours");
        qmlRegisterType<SkinView>("ProjectGlass.Native",1,0,"SkinView");
        qmlRegisterUncreatableType<Pad>("ProjectGlass.Native",1,0,"Pad",QStringLiteral("Pad is only attached"));
        engine=new QQmlApplicationEngine(this);
        engine->addImageProvider(QStringLiteral("picture"),new PictureProvider);
#ifndef Q_OS_MACOS
        engine->addImageProvider(QStringLiteral("symbol"),new SymbolImages::Provider);
#endif
        engine->rootContext()->setContextProperty("pictures",&PictureStore::instance());
        // Also when the window never draws (started hidden for a launch).
        QTimer::singleShot(20000,this,[]{StartupWarmup::releaseGpu();});
        engine->rootContext()->setContextProperty("prismBridge",bridge);
        engine->rootContext()->setContextProperty("cardStore",bridge->cards());
        engine->rootContext()->setContextProperty("skins",new SkinLibrary(app,this));
        engine->rootContext()->setContextProperty("album",new Album([this]{return bridge->screenshotFolders();},this));
        engine->rootContext()->setContextProperty("taskbar",new Taskbar([this]{return bridge->playedInstances();},QCoreApplication::arguments(),this));
        engine->rootContext()->setContextProperty("players",new PlayerLookup([this]{return this->app->network();},this));
        engine->rootContext()->setContextProperty("launchPins",new LaunchPins([this](const QString &key){return bridge->pinPlace(key);},this));
        engine->rootContext()->setContextProperty("playStats",new PlayStats(PlayLog::instance(),[this]{return bridge->knownInstances();},[this]{return bridge->currentLanguage();},this));
        engine->rootContext()->setContextProperty("themeStore",new ThemeStore(app->dataRoot(),this));
        sync=new InstanceSync(this->app,[this](const QString &key){return bridge->instanceForKey(key);},
            [this](const QString &game,const QString &loader,const QString &loaderVersion,const QString &name){return bridge->installSharedInstance(game,loader,loaderVersion,name);},this);
        sync->busy=[this](const QString &key){return bridge->instanceBusy(key);};
        QObject::connect(bridge,&PrismBridge::trimRequested,this,[this]{if(!stopping)trim();},Qt::QueuedConnection);
        QObject::connect(bridge,&PrismBridge::sharedInstanceCreated,sync,&InstanceSync::instanceCreated);
        QObject::connect(bridge,&PrismBridge::sharedInstanceFailed,sync,&InstanceSync::creationFailed);
        engine->rootContext()->setContextProperty("instanceSync",sync);
        engine->rootContext()->setContextProperty("macWindowMetrics",metrics);
        engine->rootContext()->setContextProperty("ultraMode",ultra);
        // Touch and game controllers.
        inputMode=new InputMode(this);
        padInput=new PadInput(this);
        pad=new PadNavigator(padInput,inputMode,this);
        if(InputMode::dry())new InputScript(padInput,pad,this);
        engine->rootContext()->setContextProperty("inputMode",inputMode);
        engine->rootContext()->setContextProperty("pad",pad);
        wallpapers=new Wallpapers(this);
        engine->rootContext()->setContextProperty("wallpapers",wallpapers);
        auto *diagnostics=new Diagnostics([this]{
            QStringList names{bridge->offlineName()};
            const auto *accounts=this->app->accounts();
            for(int i=0;accounts && i<accounts->count();++i)names<<accounts->at(i)->profileName()<<accounts->at(i)->profileId();
            return names;
        },[this]{
            return QHash<QString,QStringList>{{QStringLiteral("Card pictures"),bridge->cards()->report()},{QStringLiteral("Web pictures"),PictureStore::instance().report()},
                {QStringLiteral("Settings"),{QStringLiteral("read from: ")+SettingsStore::instance().origin(),QStringLiteral("last write error: ")+SettingsStore::instance().lastError()}}};
        },this);
        engine->rootContext()->setContextProperty("diagnostics",diagnostics);
        // Windows HDR: FP16 scRGB swap chain for the main window (HdrOutput.h).
        // Not in Ultra Performance: every texture would be twice as large.
        if(!ultra)hdr=new HdrOutput(this);
        engine->rootContext()->setContextProperty("hdrOutput",hdr);
        startupClock.start();
        ensureOnScreen();
        readStartupAppearance();
        AppIcon::apply(darkMode); // Before the first window: the taskbar button never shows the other one.
        backdrop=new StartupBackdrop;
        backdrop->image=QImage(1,1,QImage::Format_RGB32);backdrop->image.fill(QColor(0x1E,0x1E,0x1E));
        engine->addImageProvider(QStringLiteral("startup"),backdrop); // The engine owns it.
        this->app->installEventFilter(this);
        unseen.setSingleShot(true);
        QObject::connect(&unseen,&QTimer::timeout,this,[this]{rest();});
        // Nobody has touched it for a while. What is used again comes back within a frame (measured
        // 2026-12-27: a page change took 49 ms instead of 34), and much of it never is.
        idle.setSingleShot(true);idle.setInterval(ultra?10000:60000);
        // The driver takes some 50 ms for it, which must not fall into a movement.
        pause.setSingleShot(true);pause.setInterval(3000);
        QObject::connect(&pause,&QTimer::timeout,this,[this]{if(wallpapers->moving())pause.start();else trimGraphics();});
        QObject::connect(&idle,&QTimer::timeout,this,[this]{if(wallpapers->moving())idle.start();else giveBack();});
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
            mainWindow=window;
            inputMode->attach(window);
            pad->attach(window);
            // From the drawing thread.
            QObject::connect(window,&QQuickWindow::sceneGraphInitialized,this,[this]{if(mainWindow)mainWindow->setProperty("graphicsMade",mainWindow->property("graphicsMade").toInt()+1);},Qt::QueuedConnection);
            // Transparent pixels outside the rounded corners; plain windows have none.
            if(!ultra)window->setColor(Qt::transparent);
            QObject::connect(window,&QWindow::visibilityChanged,this,[this]{if(isUnseen())unseen.start(2000);else unseen.stop();});
            LauncherSkin::setHost(window);
            QObject::connect(window,&QQuickWindow::frameSwapped,this,[this]{
                qInfo("Startup: first frame %lld ms after the process started",pgSinceProcessStart());
                // The driver is up: drop the warm-up device (StartupWarmup.h).
                QMetaObject::invokeMethod(qApp,[]{StartupWarmup::releaseGpu();},Qt::QueuedConnection);
                // Much of what the start needed is not needed again.
                QMetaObject::invokeMethod(this,[this]{if(ultra)QTimer::singleShot(3000,this,[this]{if(!stopping)trim();});},Qt::QueuedConnection);
            },Qt::ConnectionType(Qt::DirectConnection|Qt::SingleShotConnection));
#ifdef Q_OS_WIN
            // With the animation the window draws nothing at first: its shadow waits too.
            if(!chrome)dress(window,splash!=nullptr);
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
        if(SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/useSystemFont"),false).toBool()) {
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
#ifdef Q_OS_WIN
    void dress(QWindow *window,bool shadowHeld){
        if(chrome){this->app->removeNativeEventFilter(chrome);delete chrome;}
        chrome=new WindowsChrome(window,shadowHeld,ultra);this->app->installNativeEventFilter(chrome);
    }
#endif
    bool isUnseen()const{return mainWindow && (mainWindow->visibility()==QWindow::Minimized || mainWindow->visibility()==QWindow::Hidden);}
    // Windows may take the memory for others; what is used again comes back page by page.
    void giveBack(){
        idle.stop();
        trimGraphics();
#ifdef Q_OS_WIN
        SetProcessWorkingSetSize(GetCurrentProcess(),SIZE_T(-1),SIZE_T(-1));
#endif
    }
    // The driver keeps what pages that are gone had drawn with, for the next ones. Without a graphics
    // card of its own that is the computer's memory. From the drawing thread, which has the device.
    void trimGraphics(){
#ifdef Q_OS_WIN
        if(!mainWindow || !mainWindow->isSceneGraphInitialized())return;
        mainWindow->scheduleRenderJob(QRunnable::create([window=mainWindow.data()]{
            auto *device=static_cast<ID3D11Device *>(window->rendererInterface()->getResource(window,QSGRendererInterface::DeviceResource));
            IDXGIDevice3 *dxgi=nullptr;
            if(!device || FAILED(device->QueryInterface(__uuidof(IDXGIDevice3),reinterpret_cast<void **>(&dxgi))))return;
            dxgi->Trim();
            dxgi->Release();
        }),QQuickWindow::NoStage);
#endif
    }
    // A page has gone: what only it used goes too. The memory itself is given back once the user
    // pauses: what is in use has to come back at once, and scrolling would stutter meanwhile.
    void trim(){
        engine->collectGarbage();engine->trimComponentCache();
        // Also behind another window, which is most often a game.
        if(!ultra && mainWindow && mainWindow->isActive()){pause.start();return;}
        if(isUnseen() || !mainWindow || !mainWindow->isActive())giveBack();else idle.start();
    }
    // Minimized, or closed behind a game: what the scripts no longer need goes, and Windows may take
    // the rest of the memory for others (it comes back page by page). The graphics stay: rebuilding
    // them took 0.2 s at each restore and gave back only some 12 MB.
    void rest(){
        if(stopping || !isUnseen())return;
        engine->collectGarbage();
        giveBack();
    }
    // The saved place may be on a screen that is gone, or larger than the one that is left: then
    // only a taskbar button would show. Both windows read the corrected values.
    void ensureOnScreen(){
        auto &settings=SettingsStore::instance();
        const QString group=QStringLiteral("ProjectGlassPrototype091/");
        // A damaged size would leave a window nobody can see or close.
        const auto side=[&settings,&group](const char *name,int least,int usual){
            const QString path=group+QLatin1String(name);const int saved=settings.read(path,usual).toInt();
            if(saved<least)settings.write(path,usual);
            return saved<least?usual:saved;
        };
        const QSize size(side("windowWidth",850,1220),side("windowHeight",560,780));
        if(qEnvironmentVariableIsSet("VITRA_ANY_POSITION"))return; // tests keep the window out of the way
        const QVariant x=settings.read(group+QStringLiteral("windowX")),y=settings.read(group+QStringLiteral("windowY"));
        if(!x.isValid() || !y.isValid())return; // first start: openSplash centres it
        QRect place(QPoint(x.toInt(),y.toInt()),size);
        const QRect strip(place.x(),place.y(),place.width(),40);
        for(const auto *screen:QGuiApplication::screens()){
            const QRect seen=screen->availableGeometry().intersected(strip);
            if(seen.width()>=120 && seen.height()>=24)return;
        }
        const QRect area=QGuiApplication::primaryScreen()->availableGeometry();
        place.setSize(place.size().boundedTo(area.size()).expandedTo(QSize(850,560)));
        place.moveCenter(area.center());
        if(place.y()<area.y())place.moveTop(area.y());
        settings.write(group+QStringLiteral("windowX"),place.x());settings.write(group+QStringLiteral("windowY"),place.y());
        settings.write(group+QStringLiteral("windowWidth"),place.width());settings.write(group+QStringLiteral("windowHeight"),place.height());
        qInfo("Startup: the window was off every screen and has been moved back");
    }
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
    static constexpr qint64 phaseOneMs=720;  // StartupScene.qml phaseOne
    static constexpr int phaseTwoMs=900;     // StartupScene.qml phaseTwo
    QString chooseStartupMode()const{
#ifdef Q_OS_WIN
        const bool wanted=SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/startupAnimation"),true).toBool()
                          && qEnvironmentVariable("VITRA_STARTUP_ANIMATION")!=QLatin1String("0");
        // Settings › Accessibility › Reduce motion (GlassTuning.qml).
        const bool reducedMotion=QJsonDocument::fromJson(SettingsStore::value(QStringLiteral("ProjectGlassLiquidGlass/parametersJson")).toString().toUtf8())
                                     .object().value(QLatin1String("reducedMotion")).toBool(false);
        // Animators only keep moving during the load on the threaded render loop (the default).
        const QByteArray loop=qgetenv("QSG_RENDER_LOOP");
        const bool threaded=loop.isEmpty() || loop=="threaded";
        return wanted && !ultra && !reducedMotion && threaded ? QStringLiteral("splash") : QStringLiteral("fade");
#else
        return QString();
#endif
    }
    // As appRoot.darkMode in Main.qml: the logo and icon the animation uses.
    void readStartupAppearance(){
        const QString group=QStringLiteral("ProjectGlassPrototype091/");
        // New here: black or white, as the system is. Whoever updates keeps the background they know.
        if(auto &settings=SettingsStore::instance();settings.untouched(QStringLiteral("ProjectGlassPrototype091")))
            settings.write(group+QStringLiteral("backgroundMode"),QStringLiteral("Auto"));
        const QString background=SettingsStore::value(group+QStringLiteral("backgroundMode"),QStringLiteral("Gray")).toString();
        const QString appearance=SettingsStore::value(group+QStringLiteral("appearanceMode"),QStringLiteral("Auto")).toString();
        const bool systemDark=QGuiApplication::styleHints()->colorScheme()==Qt::ColorScheme::Dark;
        darkMode=appearance==QLatin1String("Dark") ? true : appearance==QLatin1String("Light") ? false
                 : appearance==QLatin1String("System") ? systemDark : background==QLatin1String("White") ? false
                 : background==QLatin1String("Auto") || background==QLatin1String("Custom") || background==QLatin1String("Slideshow") ? systemDark : true;
    }
    bool openSplash(){
#ifdef Q_OS_WIN
        // Where Main.qml will open its window (its Settings: windowX/Y/Width/Height).
        auto &settings=SettingsStore::instance();
        const QString group=QStringLiteral("ProjectGlassPrototype091/");
        const int width=qMax(850,settings.read(group+QStringLiteral("windowWidth"),1220).toInt());
        const int height=qMax(560,settings.read(group+QStringLiteral("windowHeight"),780).toInt());
        const QVariant savedX=settings.read(group+QStringLiteral("windowX")),savedY=settings.read(group+QStringLiteral("windowY"));
        int x=savedX.toInt(),y=savedY.toInt();
        if(!savedX.isValid() || !savedY.isValid()){
            // First start: centred, and stored so Main.qml opens at the same place.
            const QRect area=QGuiApplication::primaryScreen()->availableGeometry();
            x=area.x()+(area.width()-width)/2;y=area.y()+(area.height()-height)/2;
            settings.write(group+QStringLiteral("windowX"),x);settings.write(group+QStringLiteral("windowY"),y);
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
        if(object==mainWindow)switch(event->type()){
        case QEvent::Wheel:case QEvent::MouseButtonRelease:case QEvent::TouchUpdate:case QEvent::NativeGesture:wallpapers->moved();[[fallthrough]];
        case QEvent::MouseButtonPress:case QEvent::MouseMove:case QEvent::KeyPress:if(!ultra || idle.isActive())idle.start();if(pause.isActive())pause.start();break;
        default:break;
        }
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
#ifdef Q_OS_WIN
        // Closed behind a game and opened again: Qt has made a new native window.
        if(!stopping && chrome && object==mainWindow && event->type()==QEvent::PlatformSurface
           && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType()==QPlatformSurfaceEvent::SurfaceCreated
           && reinterpret_cast<HWND>(mainWindow->winId())!=chrome->handle())dress(mainWindow,false);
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
        stopping=true;idle.stop();pause.stop();this->app->removeEventFilter(this);
        delete padInput;padInput=nullptr; // Its thread, and before those that listen to it.
        AppIcon::finish();
        SettingsStore::instance().flush(); // While the interface that holds the values is still there.
        if(bridge)for(auto *timer:bridge->findChildren<QTimer *>())timer->stop();
#ifdef Q_OS_WIN
        if(chrome){this->app->removeNativeEventFilter(chrome);delete chrome;chrome=nullptr;}
#endif
        if(engine){
            for(auto *timer:engine->findChildren<QTimer *>())timer->stop();
            // Destroy QML windows while both context objects remain valid.
            closeSplash();
            // The window's captures show the scene, and pages in that scene draw with the captures: a
            // ring Qt does not undo, so parts of the scene outlived the window's event handling and
            // every close ended in a crash. Without their source they let the scene go.
            if(mainWindow)for(auto *capture:mainWindow->findChildren<QQuickItem *>(Qt::FindDirectChildrenOnly))
                if(capture->inherits("QQuickShaderEffectSource"))capture->setProperty("sourceItem",QVariant::fromValue<QQuickItem *>(nullptr));
            delete engine;engine=nullptr;mainWindow=nullptr;
        }
        if(metrics){metrics->clearNativeCallbacks();delete metrics;metrics=nullptr;}
        // A sync under way has ended by now (InstanceSync, aboutToQuit). Before the bridge, which it was given.
        delete sync;
        this->app->setProperty("projectGlassAuthBridge", QVariant());
        delete bridge;bridge=nullptr;
        Diagnostics::end();
    }
private:
    Application *app;
    PrismBridge *bridge=nullptr;
    QPointer<InstanceSync> sync;
    Wallpapers *wallpapers=nullptr;
    InputMode *inputMode=nullptr;
    PadInput *padInput=nullptr;
    PadNavigator *pad=nullptr;
    bool ultra=false;
    QTimer unseen,idle,pause;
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
