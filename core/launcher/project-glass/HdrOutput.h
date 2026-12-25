// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// HDR and high bit depth output for the main window (Windows).
//
// With Windows HDR on, the main window gets a 16-bit float scRGB swap chain
// instead of 8-bit RGBA, so 10- and 12-bit panels receive the interface
// without 8-bit quantisation. Qt Quick itself does no colour management (an
// scRGB swap chain receives the sRGB-encoded values unchanged, which shows the
// interface far too dark and washed out), so every item of the window is moved
// into one 16-bit float layer whose final pass (shaders/hdroutput.frag)
// converts to linear scRGB at Windows' SDR white level, but never above what the
// display can show (whiteNits): past that, every light grey was the same white.
// The layer exists only
// while the swap chain really is scRGB; with HDR off, or on an SDR display,
// the window renders exactly as before.
//
// Settings (category ProjectGlassPrototype091):
//   hdrOutput   (bool, default true)  read at startup. Windows HDR switched on later is
//                                     followed (rebuildGraphics), as is HDR switched off.
//   hdrGamma22  (bool, default true)  pure 2.2 power curve for SDR content
//                                     (as on an SDR monitor, deeper shadows) or
//                                     Windows' piecewise sRGB mapping; live.
#include <QObject>
#include <QPlatformSurfaceEvent>
#include <QPointer>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include "SettingsStore.h"
#include <QTimer>
#include <QHash>
#include <atomic>
#include <rhi/qrhi.h>

class HdrOutput final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool supported READ supported CONSTANT)
    Q_PROPERTY(bool requested READ requested CONSTANT)
    Q_PROPERTY(bool active READ active NOTIFY stateChanged)
    Q_PROPERTY(bool displayHdr READ displayHdr NOTIFY stateChanged)
    Q_PROPERTY(qreal sdrWhiteNits READ sdrWhiteNits NOTIFY stateChanged)
    Q_PROPERTY(qreal whiteNits READ whiteNits NOTIFY stateChanged)
    Q_PROPERTY(qreal peakNits READ peakNits NOTIFY stateChanged)
    Q_PROPERTY(bool gamma22 READ gamma22 WRITE setGamma22 NOTIFY gamma22Changed)
public:
    explicit HdrOutput(QObject *parent = nullptr) : QObject(parent)
    {
#ifdef Q_OS_WIN
        m_requested = SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/hdrOutput"), true).toBool()
                      && qEnvironmentVariableIsEmpty("QSG_RHI_HDR")
                      && qEnvironmentVariable("VITRA_HDR") != QLatin1String("0");
#endif
        m_gamma22 = SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/hdrGamma22"), true).toBool();
        m_poll.setInterval(1000);
        m_poll.setTimerType(Qt::VeryCoarseTimer);
        connect(&m_poll, &QTimer::timeout, this, [this] {
            if (m_window && m_window->isExposed())
                poll();
            else
                m_poll.stop();
        });
    }

    bool supported() const
    {
#ifdef Q_OS_WIN
        return true;
#else
        return false;
#endif
    }
    bool requested() const { return m_requested; }
    bool active() const { return m_active; }
    bool displayHdr() const { return m_displayHdr; }
    qreal sdrWhiteNits() const { return m_sdrWhite; }
    qreal peakNits() const { return m_peak; }
    // The white this window is drawn with. Windows' slider goes to 480 nits; on a 420 nit
    // display everything above 240 of 255 was lost in light mode (user, 2026-12-12).
    // Below 200 nits the display's figure is taken for a wrong one, not a limit.
    qreal whiteNits() const { return m_peak >= 200 ? qMin(m_sdrWhite, m_peak) : m_sdrWhite; }
    bool gamma22() const { return m_gamma22; }
    void setGamma22(bool on)
    {
        if (on == m_gamma22)
            return;
        m_gamma22 = on;
        if (m_layer)
            m_layer->setProperty("gamma22", on);
        emit gamma22Changed();
    }

    // From an application event filter: the main window is shown while QML
    // creates it, so its swap chain exists before objectCreated. The format is
    // chosen here, when the native window appears and before its first frame.
    void prepareWindow(QObject *object, QEvent *event)
    {
        if (!m_requested || m_prepared || event->type() != QEvent::PlatformSurface
            || static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() != QPlatformSurfaceEvent::SurfaceCreated
            || !object->inherits("QQuickApplicationWindow"))
            return;
        m_prepared = true;
        // Per window: menus and other popup windows keep their SDR swap chain.
        object->setProperty("_qt_sg_hdr_format", QByteArray("scrgb"));
    }

    // Call once QML has created the window (the layer and the HDR state).
    void attach(QQuickWindow *window, QQmlEngine *engine)
    {
#ifdef Q_OS_WIN
        if (!m_requested || !window || m_window)
            return;
        m_window = window;
        if (!m_prepared) {
            m_prepared = true;
            window->setProperty("_qt_sg_hdr_format", QByteArray("scrgb"));
        }

        QQmlComponent component(engine);
        component.setData(R"(import QtQuick
Item {
    id: hdrRoot
    objectName: "hdrOutputLayer"
    anchors.fill: parent
    property bool hdr: false
    property real whiteScale: 1
    property bool gamma22: true
    layer.enabled: hdr
    layer.format: ShaderEffectSource.RGBA16F
    layer.smooth: false
    layer.effect: ShaderEffect {
        objectName: "hdrOutputEffect"
        property real whiteScale: hdrRoot.whiteScale
        property real gamma22: hdrRoot.gamma22 ? 1 : 0
        fragmentShader: "qrc:/pgshaders/hdroutput.frag.qsb"
    }
}
)", QUrl(QStringLiteral("qrc:/pg/HdrOutputLayer.qml")));
        auto *root = window->contentItem();
        QObject *object = component.beginCreate(engine->rootContext());
        m_layer = qobject_cast<QQuickItem *>(object);
        if (!m_layer) {
            qWarning() << "HDR output layer:" << component.errorString();
            delete object;
            return;
        }
        m_layer->setParentItem(root);
        m_layer->setProperty("gamma22", m_gamma22);
        component.completeCreate();
        adoptChildren();
        // The popup overlay and other items Qt adds to the window later.
        // Queued: the layer parents its capture item before naming its source.
        connect(root, &QQuickItem::childrenChanged, this, &HdrOutput::adoptChildren, Qt::QueuedConnection);

        // Predict the swap chain Qt is about to create (it falls back to SDR
        // when the window's display has HDR off), so the first frame is right.
        poll();
        setActive(m_displayHdr);
        m_poll.start();
        window->installEventFilter(this);
        connect(window, &QWindow::screenChanged, this, &HdrOutput::poll);

        // The swap chain's actual format, read on the render thread.
        connect(window, &QQuickWindow::afterFrameEnd, this, [this, window] {
            if (m_formatKnown.exchange(true))
                return;
            QRhiSwapChain *swapChain = window->swapChain();
            const bool scRgb = swapChain && swapChain->format() == QRhiSwapChain::HDRExtendedSrgbLinear;
            QMetaObject::invokeMethod(this, [this, scRgb] { m_swapChainScRgb = scRgb; setActive(scRgb); },
                                      Qt::QueuedConnection);
        }, Qt::DirectConnection);
        connect(window, &QQuickWindow::sceneGraphInvalidated, this, [this] { m_formatKnown = false; },
                Qt::DirectConnection);
#else
        Q_UNUSED(window);
        Q_UNUSED(engine);
#endif
    }

signals:
    void stateChanged();
    void gamma22Changed();

protected:
    bool eventFilter(QObject *object, QEvent *event) override;

private:
    void adoptChildren()
    {
        auto *root = m_window ? m_window->contentItem() : nullptr;
        if (!root || !m_layer)
            return;
        for (QQuickItem *child : root->childItems()) {
            // The layer's own capture and effect items sit beside it.
            if (child == m_layer || child->objectName() == QLatin1String("hdrOutputEffect")
                || child->property("sourceItem").value<QQuickItem *>() == m_layer)
                continue;
            // Never fight Qt if it insists on its own parent.
            if (++m_adopted[child] > 4)
                continue;
            child->setParentItem(m_layer);
        }
    }

    // Windows HDR switched on after the launcher started: the 8-bit swap chain's format is
    // fixed, so the window gives its graphics up and makes new ones when shown again.
    void rebuildGraphics()
    {
        m_rebuilt = true;
        const QWindow::Visibility state = m_window->visibility();
        if (state == QWindow::Hidden || state == QWindow::Minimized) {
            m_rebuilt = false; // once it is back on screen
            return;
        }
        const bool keepScene = m_window->isPersistentSceneGraph(), keepGraphics = m_window->isPersistentGraphics();
        m_window->setPersistentSceneGraph(false);
        m_window->setPersistentGraphics(false);
        m_window->hide();
        m_window->setPersistentSceneGraph(keepScene);
        m_window->setPersistentGraphics(keepGraphics);
        m_window->setVisibility(state);
        m_window->requestActivate();
    }

    // HDR state and SDR white level of the window's display (HdrOutput.cpp:
    // DXGI headers stay out of this header, their macros clash with the launcher's enums).
    void poll();

    void setActive(bool on)
    {
        if (m_layer)
            m_layer->setProperty("hdr", on);
        if (on == m_active)
            return;
        m_active = on;
        emit stateChanged();
    }

    bool m_requested = false;
    bool m_prepared = false;
    bool m_gamma22 = true;
    bool m_active = false;
    bool m_displayHdr = false;
    bool m_swapChainScRgb = false;
    bool m_rebuilt = false;
    qreal m_sdrWhite = 80;
    qreal m_peak = 0;
    std::atomic_bool m_formatKnown{false};
    QPointer<QQuickWindow> m_window;
    QPointer<QQuickItem> m_layer;
    QHash<QQuickItem *, int> m_adopted;
    QTimer m_poll;
};
