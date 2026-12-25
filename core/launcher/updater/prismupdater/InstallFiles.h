// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// The file work of an update, without the interface around it. Two rules hold
// everywhere: a file of the installed program is only ever changed by renaming
// a finished copy over it, never by writing into it, and nothing is changed
// before all copies are finished. So a full disk, a read-only folder or a
// process killed in the middle leaves whole files, old or new.
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QLockFile>
#include <QMutex>
#include <QSet>
#include <QStringList>
#include <QThread>
#include <QThreadPool>
#include <functional>
#ifdef Q_OS_WIN
#include <io.h>
#include <qt_windows.h>
#else
#include <unistd.h>
#include <cstdio>
#endif

namespace InstallFiles {

using Step = std::function<void()>;

// In the data folder: held by an updater for as long as it works. The mark
// ".prism_launcher_update.lock" beside it only says that an update is not finished.
inline constexpr QLatin1String Running(".prism_launcher_update.running");
// In the unpacked package: names the folder to install to, until that is done.
inline constexpr QLatin1String Unpacked(".prism_launcher_updater_unpack.marker");
// Takes that lock. True if another process holds it, false also where it cannot be made at all.
inline bool heldByOther(QLockFile& lock, int wait)
{
    lock.setStaleLockTime(0);  // an update can take long; the lock of a process that is gone is stale anyway
    if (lock.tryLock(wait) || lock.error() != QLockFile::LockFailedError)
        return false;
    qint64 pid;
    QString host, app;
    // A power cut can leave one that names nobody.
    return lock.getLockInfo(&pid, &host, &app) || !QFile::remove(lock.fileName()) || !lock.tryLock(0);
}

inline QString at(const QString& root, const QString& name)
{
    return root + '/' + name;
}
// A finished copy waiting beside the file it is going to replace.
inline constexpr QLatin1String Staged(".vitra-update");
inline QString staged(const QString& root, const QString& name)
{
    return at(root, name) + Staged;
}
// File names that mean the same file have the same key.
inline QString key(const QString& name)
{
#ifdef Q_OS_WIN
    return name.toCaseFolded();
#else
    return name;
#endif
}

// The program files that the manifest.txt in `root` lists, with "/" and
// relative to it; nothing that would lie outside. Empty without a manifest.
inline QStringList listed(const QString& root)
{
    QFile file(at(root, "manifest.txt"));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QStringList names;
    QSet<QString> known;
    for (const auto& line : (QString::fromUtf8(file.readAll()) + "\nmanifest.txt").split('\n')) {
        const auto name = QDir::cleanPath(line.trimmed());
        if (name.isEmpty() || name == "." || name == ".." || name.startsWith("../") || name.startsWith('/') || name.contains(':') ||
            known.contains(key(name)))
            continue;
        known.insert(key(name));
        names << name;
    }
    return names;
}

inline bool same(const QString& a, const QString& b)
{
    QFile one(a), two(b);
    if (!one.open(QIODevice::ReadOnly) || !two.open(QIODevice::ReadOnly) || one.size() != two.size())
        return false;
    while (!one.atEnd()) {
        const auto part = one.read(1 << 20);
        if (part.isEmpty() || part != two.read(part.size()))
            return false;
    }
    return true;
}

// Virus scanners and programs that are just closing hold files for a moment.
template <typename Attempt>
bool patiently(Attempt&& attempt, int tries = 12)
{
    while (!attempt()) {
        if (--tries <= 0)
            return false;
        QThread::msleep(250);
    }
    return true;
}

#ifdef Q_OS_WIN
// Also for paths beyond 260 characters.
inline std::wstring native(const QString& path)
{
    const auto full = QDir::toNativeSeparators(QFileInfo(path).absoluteFilePath());
    return (full.startsWith("\\\\") ? "\\\\?\\UNC\\" + full.mid(2) : "\\\\?\\" + full).toStdWString();
}
#endif

// Writes a file out of the system's cache. After a power cut one that was never
// written out has its full length, but holds zeros.
inline bool flush(const QString& path)
{
    QFile file(path);
#ifdef Q_OS_WIN
    SetFileAttributesW(native(path).c_str(), FILE_ATTRIBUTE_NORMAL);  // a read-only one cannot be opened for this
    return file.open(QIODevice::ReadWrite | QIODevice::ExistingOnly) && _commit(file.handle()) == 0;
#else
    return file.open(QIODevice::ReadOnly) && fsync(file.handle()) == 0;
#endif
}

// The same for many files, eight at a time: each one waits for the disk.
// Returns one that failed, or empty.
inline QString flush(const QString& root, const QStringList& names)
{
    QMutex mutex;
    QString failed;
    const auto givenUp = [&] {
        const QMutexLocker lock(&mutex);
        return !failed.isEmpty();
    };
    QThreadPool pool;
    pool.setMaxThreadCount(8);
    for (const auto& name : names) {
        pool.start([&, name] {
            if (givenUp() || patiently([&] { return flush(at(root, name)); }))
                return;
            const QMutexLocker lock(&mutex);
            failed = name;
        });
    }
    pool.waitForDone();
    return failed;
}

inline bool copy(const QString& from, const QString& to)
{
    if (!QDir().mkpath(QFileInfo(to).path()))
        return false;
    QFile::remove(to);
    if (!QFile::copy(from, to))
        return false;
#ifdef Q_OS_WIN
    SetFileAttributesW(native(to).c_str(), FILE_ATTRIBUTE_NORMAL);  // not the original's "read-only"
#endif
    return QFileInfo(to).size() == QFileInfo(from).size();
}

// Puts `from` in the place of `to`, in one step.
inline bool replace(const QString& from, const QString& to)
{
    if (!QFile::exists(from) || !QDir().mkpath(QFileInfo(to).path()))
        return false;
#ifdef Q_OS_WIN
    const auto target = native(to);
    SetFileAttributesW(target.c_str(), FILE_ATTRIBUTE_NORMAL);  // a read-only file cannot be replaced
    return MoveFileExW(native(from).c_str(), target.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) != 0;
#else
    return std::rename(QFile::encodeName(from).constData(), QFile::encodeName(to).constData()) == 0;
#endif
}

// The first of these files that another program holds, or empty.
inline QString busy(const QString& root, const QStringList& names)
{
#ifdef Q_OS_WIN
    for (const auto& name : names) {
        const HANDLE file = CreateFileW(native(at(root, name)).c_str(), GENERIC_READ | GENERIC_WRITE | DELETE,
                                        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, 0, nullptr);
        if (file != INVALID_HANDLE_VALUE)
            CloseHandle(file);
        else if (const auto error = GetLastError(); error == ERROR_SHARING_VIOLATION || error == ERROR_LOCK_VIOLATION)
            return name;
    }
#else
    Q_UNUSED(root);
    Q_UNUSED(names);
#endif
    return {};
}

// Puts the files `names` of `from` into `root`, in this order. Returns the
// first one that failed (then some may be new and some old), or empty.
// `step` is called twice for each file.
inline QString put(const QString& from, const QString& root, const QStringList& names, const Step& step)
{
    QString failed;
    QStringList copies;
    for (const auto& name : names) {
        step();
        if (!patiently([&] { return copy(at(from, name), staged(root, name)); })) {
            failed = name;
            break;
        }
        copies << name + Staged;
    }
    if (failed.isEmpty())
        failed = names.value(copies.indexOf(flush(root, copies)));
    if (failed.isEmpty()) {
        for (const auto& name : names) {
            step();
            if (!patiently([&] { return replace(staged(root, name), at(root, name)); })) {
                failed = name;
                break;
            }
        }
    }
    if (!failed.isEmpty())
        for (const auto& name : names)
            QFile::remove(staged(root, name));
    return failed;
}

// Makes `root` hold every file of `backup` again. Returns those that failed:
// they are still in `backup`.
inline QStringList restore(const QString& backup, const QString& root, const Step& step)
{
    QStringList names, failed;
    for (QDirIterator it(backup, QDir::Files | QDir::Hidden | QDir::System, QDirIterator::Subdirectories); it.hasNext();)
        names << QDir(backup).relativeFilePath(it.next());
    bool roomToCopy = true;
    for (const auto& name : names) {
        step();
        const auto from = at(backup, name), to = at(root, name), copied = staged(root, name);
        if (same(from, to))
            continue;
        roomToCopy = roomToCopy && copy(from, copied) && flush(copied);
        // On a full disk the backup itself moves back, which needs no room.
        // Once several files refuse, the others are not waited for.
        if (!patiently([&] { return replace(roomToCopy ? copied : from, to); }, failed.size() < 3 ? 12 : 1))
            failed << name;
        QFile::remove(copied);
    }
    return failed;
}

// Removes the files that the version before listed and the new one does not.
inline void removeObsolete(const QString& root, const QStringList& before, const QStringList& now)
{
    QSet<QString> kept{ key("portable.txt") };  // without it the launcher would look for its data elsewhere
    for (const auto& name : now)
        kept.insert(key(name));
    for (const auto& name : before) {
        if (kept.contains(key(name)) || !QFile::remove(at(root, name)))
            continue;
        QDir().rmpath(QFileInfo(at(root, name)).path());  // only as far as folders are empty
    }
}

}  // namespace InstallFiles
