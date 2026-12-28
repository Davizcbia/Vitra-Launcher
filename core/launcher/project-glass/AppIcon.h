// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QGuiApplication>
#include <QIcon>
#include <QSize>
#include <QTimer>
#include <QWindow>
#ifdef Q_OS_WIN
#include <QDir>
#include <QDirIterator>
#include <QMutex>
#include <QPointer>
#include <QStandardPaths>
#include <QThread>
#include <atomic>
#include <shlobj.h>
#endif

// The application icon follows the launcher's appearance: a black plate with the
// white logo in dark mode, a white plate with the black logo in light mode.
namespace AppIcon {

#ifdef Q_OS_WIN
// Shortcuts to this exe (desktop, Start menu, taskbar pin) are drawn by Windows
// from the .lnk: they name one of the exe's two icons (VitraLauncher.rc.in:
// 0 light, 1 dark). Only shortcuts that start this exe, and only those still
// showing one of its own icons: a picture the user chose stays.
inline std::atomic_bool leaving = false;
inline QList<QPointer<QThread>> readers;

inline void updateShortcuts(bool dark)
{
    // Runs follow one another, and each one uses the newest appearance. (Never destroyed: one
    // that is slow may still hold it as the process ends.)
    static QMutex& running = *new QMutex;
    static std::atomic_bool newest;
    newest = dark;
    const QString exe = QDir::toNativeSeparators(QCoreApplication::applicationFilePath());
    auto* worker = QThread::create([exe] {
        const QMutexLocker turn(&running);
        const int wanted = newest ? 1 : 0;
        if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) return;
        const QString menu = QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation);
        const QString roaming = qEnvironmentVariable("APPDATA");
        const QStringList folders{ QStandardPaths::writableLocation(QStandardPaths::DesktopLocation), menu,
                                   roaming + QStringLiteral("/Microsoft/Internet Explorer/Quick Launch/User Pinned/TaskBar") };
        for (const QString& folder : folders) {
            if (folder.isEmpty()) continue;
            QDirIterator it(folder, { QStringLiteral("*.lnk") }, QDir::Files, folder == menu ? QDirIterator::Subdirectories : QDirIterator::NoIteratorFlags);
            while (!leaving && it.hasNext()) {
                const QString path = QDir::toNativeSeparators(it.next());
                IShellLinkW* link = nullptr;
                if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link)))) continue;
                IPersistFile* file = nullptr;
                if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&file)))) {
                    wchar_t target[MAX_PATH] = {}, icon[MAX_PATH] = {};
                    int index = 0;
                    if (SUCCEEDED(file->Load(reinterpret_cast<LPCWSTR>(path.utf16()), STGM_READ)) && SUCCEEDED(link->GetPath(target, MAX_PATH, nullptr, 0)) &&
                        exe.compare(QString::fromWCharArray(target), Qt::CaseInsensitive) == 0 && SUCCEEDED(link->GetIconLocation(icon, MAX_PATH, &index))) {
                        const QString shown = QString::fromWCharArray(icon);
                        const bool own = shown.isEmpty() || exe.compare(shown, Qt::CaseInsensitive) == 0;
                        if (own && index != wanted && SUCCEEDED(file->Load(reinterpret_cast<LPCWSTR>(path.utf16()), STGM_READWRITE)) && SUCCEEDED(link->SetIconLocation(reinterpret_cast<LPCWSTR>(exe.utf16()), wanted)) && SUCCEEDED(file->Save(nullptr, TRUE)))
                            SHChangeNotify(SHCNE_UPDATEITEM, SHCNF_PATHW | SHCNF_FLUSHNOWAIT, path.utf16(), nullptr);
                    }
                    file->Release();
                }
                link->Release();
            }
        }
        CoUninitialize();
    });
    QObject::connect(worker, &QThread::finished, worker, &QObject::deleteLater);
    readers.removeAll(nullptr);
    readers.append(worker);
    worker->start(QThread::LowPriority);
}

// The launcher closes: a shortcut that is just being written is finished, the rest waits for the next start.
inline void finish()
{
    leaving = true;
    for (const auto& reader : std::as_const(readers))
        if (reader) reader->wait(1500);
}
#else
inline void finish() {}
#endif

// The window's and taskbar button's icon, and the shortcuts' once per change.
inline void apply(bool dark)
{
    static int applied = -1;
    if (applied == int(dark)) return;
    [[maybe_unused]] const bool starting = applied < 0;
    applied = int(dark);
    QIcon icon;
    for (int size : { 16, 24, 32, 48, 64, 256 })
        icon.addFile(QStringLiteral(":/qt/qml/ProjectGlass/assets/app-icon-%1-%2.png").arg(dark ? "dark" : "light").arg(size), QSize(size, size));
    // Qt gives every open window the application icon as its own the first time that
    // changes, and later changes no longer reach it (measured 2026-12-12: the window kept
    // the dark icon in light mode). So the windows showing it are set one by one; a
    // dialog with a picture of its own keeps that.
    const qint64 previous = QGuiApplication::windowIcon().cacheKey();
    QList<QWindow*> windows;
    for (QWindow* window : QGuiApplication::topLevelWindows())
        if (window->icon().cacheKey() == previous) windows.append(window);
    QGuiApplication::setWindowIcon(icon);
    for (QWindow* window : windows) window->setIcon(icon);
#ifdef Q_OS_WIN
    // Opening every shortcut of the Start menu can wait until the start is over.
    if (starting) QTimer::singleShot(12000, qApp, [] { updateShortcuts(applied == 1); });
    else updateShortcuts(dark);
#endif
}

// For changes coming from QML: while Main.qml loads, darkMode passes through its default
// before the stored settings arrive. Only the value it settles on is applied.
inline void request(bool dark)
{
    static bool wanted = false, queued = false;
    wanted = dark;
    if (queued) return;
    queued = true;
    QTimer::singleShot(0, qApp, [] {
        queued = false;
        apply(wanted);
    });
}

}  // namespace AppIcon
