// SPDX-License-Identifier: GPL-3.0-only
#include "../../updater/prismupdater/InstallFiles.h"
#include <QCoreApplication>
#include <QTemporaryDir>
#include <cstdlib>
#include <iostream>

static void check(bool value, const char* label)
{
    if (!value) { std::cerr << "FAILED: " << label << '\n'; std::exit(1); }
}
static void write(const QString& path, const QByteArray& bytes)
{
    check(QDir().mkpath(QFileInfo(path).absolutePath()), "create fixture folder");
    QFile file(path);
    check(file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size(), "write fixture");
}
static QByteArray read(const QString& path)
{
    QFile file(path);
    check(file.open(QIODevice::ReadOnly), "read fixture");
    return file.readAll();
}
int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir temporary;
    check(temporary.isValid(), "temporary folder");
    const QString from = temporary.filePath("new"), root = temporary.filePath("installed");
    const QStringList names{ "a.dll", "qml/b.qml", "Launcher.exe" };
    for (const auto& name : names) write(from + '/' + name, "new " + name.toUtf8());
    write(root + "/a.dll", "old");
    int steps = 0;
    check(InstallFiles::put(from, root, names, [&] { ++steps; }).isEmpty() && steps == 2 * names.size(), "put all files, counted twice");
    for (const auto& name : names)
        check(read(root + '/' + name) == "new " + name.toUtf8() && !QFileInfo::exists(InstallFiles::staged(root, name)), "new content, nothing staged left");

    write(root + "/a.dll", "old");
    check(InstallFiles::put(from, root, { "a.dll", "missing.dll" }, [] {}) == "missing.dll" && read(root + "/a.dll") == "old", "nothing is changed unless every copy is finished");
#ifdef Q_OS_WIN
    {
        write(root + "/a.dll", "old");
        QFile held(root + "/Launcher.exe");
        // Without FILE_SHARE_DELETE, as a running program holds its files.
        const HANDLE handle = CreateFileW(InstallFiles::native(held.fileName()).c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, 0, nullptr);
        check(handle != INVALID_HANDLE_VALUE && InstallFiles::busy(root, names) == "Launcher.exe", "a held file is found");
        check(InstallFiles::put(from, root, names, [] {}) == "Launcher.exe" && !QFileInfo::exists(InstallFiles::staged(root, "Launcher.exe")), "the held file is named, its copy removed");
        CloseHandle(handle);
    }
#endif
    const QString lockName = temporary.filePath("update.running");
    {
        QLockFile first(lockName), second(lockName);
        check(!InstallFiles::heldByOther(first, 0) && first.isLocked(), "a free lock is taken");
        check(InstallFiles::heldByOther(second, 0) && first.isLocked(), "a held one is left alone");
    }
    write(lockName, {});
    QLockFile lock(lockName);
    check(!InstallFiles::heldByOther(lock, 0) && lock.isLocked(), "one that names nobody is taken over");
    std::cout << "InstallFilesTest passed\n";
}
