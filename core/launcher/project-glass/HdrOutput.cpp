// SPDX-License-Identifier: GPL-3.0-only
#include "HdrOutput.h"
#ifdef Q_OS_WIN
#include <QElapsedTimer>
#include <QtGui/private/qdxgihdrinfo_p.h>
#include <vector>

namespace {
struct Display {
    bool hdr = false;
    qreal white = 80;
    qreal peak = 0;
};

// Windows' "SDR content brightness" setting of one display; 0 when it cannot be read.
struct Brightness {
    DISPLAYCONFIG_SDR_WHITE_LEVEL request{};

    explicit Brightness(HMONITOR monitor)
    {
        MONITORINFOEXW info{};
        info.cbSize = sizeof(info);
        UINT32 pathCount = 0, modeCount = 0;
        if (!GetMonitorInfoW(monitor, &info) || GetDisplayConfigBufferSizes(QDC_ONLY_ACTIVE_PATHS, &pathCount, &modeCount) != ERROR_SUCCESS)
            return;
        std::vector<DISPLAYCONFIG_PATH_INFO> paths(pathCount);
        std::vector<DISPLAYCONFIG_MODE_INFO> modes(modeCount);
        if (QueryDisplayConfig(QDC_ONLY_ACTIVE_PATHS, &pathCount, paths.data(), &modeCount, modes.data(), nullptr) != ERROR_SUCCESS)
            return;
        for (UINT32 i = 0; i < pathCount; ++i) {
            DISPLAYCONFIG_SOURCE_DEVICE_NAME name{};
            name.header = { DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME, sizeof(name), paths[i].sourceInfo.adapterId, paths[i].sourceInfo.id };
            if (DisplayConfigGetDeviceInfo(&name.header) != ERROR_SUCCESS || wcscmp(name.viewGdiDeviceName, info.szDevice) != 0)
                continue;
            request.header = { DISPLAYCONFIG_DEVICE_INFO_GET_SDR_WHITE_LEVEL, sizeof(request), paths[i].targetInfo.adapterId, paths[i].targetInfo.id };
            return;
        }
    }
    ULONG read() { return request.header.size && DisplayConfigGetDeviceInfo(&request.header) == ERROR_SUCCESS ? request.SDRWhiteLevel : 0; }
};

// QDxgiHdrInfo makes a DXGI factory and goes through all graphics cards and
// their outputs, so it is asked only when something can be different: another
// display, a factory that Windows calls outdated (a display changed, HDR was
// switched), or the brightness slider. And now and then, in case none of these
// told. The splash and the main window share the answer.
const Display &displayOf(QWindow *window)
{
    static Display known;
    static IDXGIFactory1 *factory = nullptr;
    static HMONITOR asked = nullptr;
    static Brightness brightness(nullptr);
    static ULONG level = 0;
    static QElapsedTimer age;

    const HMONITOR monitor = MonitorFromWindow(reinterpret_cast<HWND>(window->winId()), MONITOR_DEFAULTTONEAREST);
    if (factory && factory->IsCurrent() && monitor == asked && !age.hasExpired(known.hdr && !level ? 900 : 10000)
        && (!known.hdr || brightness.read() == level))
        return known;

    if (factory && !factory->IsCurrent()) {
        factory->Release();
        factory = nullptr;
    }
    if (!factory && FAILED(CreateDXGIFactory1(IID_PPV_ARGS(&factory))))
        factory = nullptr;
    QDxgiHdrInfo info;
    known = {};
    known.hdr = info.isHdrCapable(window);
    level = 0;
    if (known.hdr) {
        // Before the figures: a slider that moves in between is noticed next time.
        brightness = Brightness(monitor);
        level = brightness.read();
        const QRhiSwapChainHdrInfo limits = info.queryHdrInfo(window);
        known.white = qMax<qreal>(80, limits.sdrWhiteLevel);
        if (limits.limitsType == QRhiSwapChainHdrInfo::LuminanceInNits)
            known.peak = limits.limits.luminanceInNits.maxLuminance;
    }
    asked = monitor;
    age.start();
    return known;
}
}  // namespace
#endif

void HdrOutput::poll()
{
#ifdef Q_OS_WIN
    if (!m_window)
        return;
    const auto [hdr, white, peak] = displayOf(m_window);
    // Once for each time HDR comes on: a swap chain that stays 8-bit is left alone.
    if (!hdr)
        m_rebuilt = false;
    else if (m_formatKnown && !m_active && !m_rebuilt)
        rebuildGraphics();
    if (hdr == m_displayHdr && qFuzzyCompare(white, m_sdrWhite) && qFuzzyCompare(peak + 1, m_peak + 1))
        return;
    m_displayHdr = hdr;
    m_sdrWhite = white;
    m_peak = peak;
    // An scRGB swap chain on an SDR display: 1.0 is the display's white.
    if (m_layer)
        m_layer->setProperty("whiteScale", whiteNits() / 80.0);
    emit stateChanged();
#endif
}

// Nobody sees a hidden or minimized window: its state is asked for again when it shows.
bool HdrOutput::eventFilter(QObject *object, QEvent *event)
{
    if (object == m_window && event->type() == QEvent::Expose && m_window->isExposed() && !m_poll.isActive()) {
        m_poll.start();
        QTimer::singleShot(0, this, &HdrOutput::poll); // may rebuild the window's graphics: not within its event
    }
    return QObject::eventFilter(object, event);
}
