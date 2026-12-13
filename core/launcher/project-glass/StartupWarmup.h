// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// Startup: two slow first-time costs that the window would otherwise wait for
// on the main thread, started on worker threads while the core loads its
// settings, instances and accounts (Application.cpp).
//
//  * Fonts. The first text in the interface font (Segoe UI with the Chinese
//    faces after it, Frontend.cpp) makes Qt populate every installed family
//    while it builds the fallback list: about 0.3 s with 360 families, much
//    more on a slow disk. Qt guards its font database with a mutex, and font
//    use outside the GUI thread is supported.
//  * Graphics driver (Windows). The window's render thread creates a
//    Direct3D 11 device when the window first shows, and the first device in
//    a process loads and opens the driver (0.2 s and more). A throwaway device
//    created here does that part early; it is released once the window has
//    drawn its first frame (releaseGpu, Frontend.cpp).
#include <QCoreApplication>
#include <QFont>
#include <QFontInfo>
#include <QGuiApplication>
#include <QMutex>
#include <QPointer>
#include <QStringList>
#include <QThread>
#include <functional>
#ifdef Q_OS_WIN
#include "InterfaceFont.h"
#endif
#include <QLibrary>

namespace StartupWarmup {
#ifdef Q_OS_WIN
// IUnknown's layout, so this header needs no windows.h (its macros clash
// with the core's headers).
struct ComObject {
    virtual long __stdcall QueryInterface(const void*, void**) = 0;
    virtual unsigned long __stdcall AddRef() = 0;
    virtual unsigned long __stdcall Release() = 0;
};
inline QMutex gpuMutex;
inline ComObject* gpuDevice = nullptr;
inline ComObject* gpuContext = nullptr;
inline bool gpuReleased = false;
#endif

inline void releaseGpu()
{
#ifdef Q_OS_WIN
    QMutexLocker lock(&gpuMutex);
    gpuReleased = true;
    if (gpuContext)
        gpuContext->Release();
    if (gpuDevice)
        gpuDevice->Release();
    gpuContext = gpuDevice = nullptr;
#endif
}

inline void runInThread(const char* name, std::function<void()> work)
{
    auto* thread = QThread::create(std::move(work));
    thread->setObjectName(QString::fromLatin1(name));
    QPointer<QThread> guard(thread);
    QObject::connect(thread, &QThread::finished, thread, &QObject::deleteLater);
    // Never leave it running into teardown.
    QObject::connect(qApp, &QCoreApplication::aboutToQuit, qApp, [guard] {
        if (guard)
            guard->wait();
    });
    thread->start();
}

inline void start()
{
    QStringList families{ QGuiApplication::font().family() };
#ifdef Q_OS_WIN
    families = InterfaceFont::families(families.first());
#endif
    runInThread("FontWarmup", [families] {
        QFont font = QGuiApplication::font();
        font.setFamilies(families);
        font.setPixelSize(13);
        (void)QFontInfo(font).pixelSize();
    });
#ifdef Q_OS_WIN
    // Only for Qt Quick's default Direct3D 11 backend.
    const QByteArray backend = qgetenv("QSG_RHI_BACKEND").toLower();
    if (!backend.isEmpty() && backend != "d3d11")
        return;
    runInThread("GpuWarmup", [] {
        // D3D11CreateDevice, declared here so this header needs no d3d11.h.
        using CreateDevice = long(__stdcall*)(void*, int, void*, unsigned, const void*, unsigned, unsigned, ComObject**, int*, ComObject**);
        auto create = reinterpret_cast<CreateDevice>(QLibrary::resolve(QStringLiteral("d3d11"), "D3D11CreateDevice"));
        ComObject* device = nullptr;
        ComObject* context = nullptr;
        // Default adapter, hardware driver, BGRA support (as Qt asks), SDK 7.
        if (create && create(nullptr, 1, nullptr, 0x20, nullptr, 0, 7, &device, nullptr, &context) >= 0 && device && context) {
            QMutexLocker lock(&gpuMutex);
            if (gpuReleased) {
                context->Release();
                device->Release();
            } else {
                gpuDevice = device;
                gpuContext = context;
            }
        }
        // d3d11.dll stays loaded: the window uses it.
    });
#endif
}
}  // namespace StartupWarmup
