// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QVariantList>
#include <QVariantMap>
#include "PgTranslate.h"
#include "MMCZip.h"
#include "archive/ArchiveWriter.h"

// Settings › Launch › Back up worlds before launch, and the instance editor's
// Worlds › Backups: a zip of each world that changed since its last backup,
// in <instance>/world-backups/<world>/<time>.zip, the oldest beyond the kept
// number removed. level.dat is rewritten on every save, so a world whose
// level.dat is older than its newest backup has nothing new to keep.
namespace WorldBackups {

inline QString root(const QString& instanceRoot) { return QDir(instanceRoot).filePath("world-backups"); }
inline QString stamp() { return QDateTime::currentDateTime().toString("yyyy-MM-dd_HH-mm-ss"); }

inline QFileInfoList backupsOf(const QString& instanceRoot, const QString& world)
{
    return QDir(QDir(root(instanceRoot)).filePath(world)).entryInfoList({ "*.zip" }, QDir::Files, QDir::Time);
}
inline bool changedSinceBackup(const QString& instanceRoot, const QFileInfo& world)
{
    const QFileInfo level(QDir(world.absoluteFilePath()).filePath("level.dat"));
    if (!level.exists()) return false;  // not a world
    const auto list = backupsOf(instanceRoot, world.fileName());
    return list.isEmpty() || list.first().lastModified() < level.lastModified();
}

// Not world data: Distant Horizons' level-of-detail cache (data/DistantHorizons.sqlite,
// often 1-2 GB, rebuilt from the world by the mod) and the lock a running game holds.
inline bool skippedInBackup(const QString& relative)
{
    if (relative.endsWith("session.lock")) return true;
    const QString file = relative.section('/', -1);
    return file.startsWith("DistantHorizons", Qt::CaseInsensitive) && relative.section('/', -2, -2).compare("data", Qt::CaseInsensitive) == 0;
}
// One world, as <world>/... inside the zip. Written beside and renamed, so a
// half-written backup never looks like a real one.
inline bool zipWorld(const QString& worldPath, const QString& target)
{
    const QString partial = target + ".partial";
    QDir().mkpath(QFileInfo(target).absolutePath());
    QFile::remove(partial);
    MMCZip::ArchiveWriter zip(partial);
    if (!zip.open()) return false;
    const QDir world(worldPath);
    const QString name = world.dirName();
    QDirIterator it(worldPath, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    bool ok = true;
    while (ok && it.hasNext()) {
        const QString path = it.next();
        const QString relative = world.relativeFilePath(path);
        if (skippedInBackup(relative)) continue;
        ok = bool(zip.addFile(path, name + '/' + relative));
    }
    ok = bool(zip.close()) && ok;
    if (!ok) { QFile::remove(partial); return false; }
    QFile::remove(target);
    return QFile::rename(partial, target);
}
inline void prune(const QString& instanceRoot, const QString& world, int keep)
{
    const auto list = backupsOf(instanceRoot, world);
    for (int i = qMax(1, keep); i < list.size(); ++i) QFile::remove(list.at(i).absoluteFilePath());
}

// Every world that changed; returns how many were saved, -1 on a failure.
inline int backUpChanged(const QString& instanceRoot, const QString& savesRoot, int keep)
{
    int saved = 0;
    for (const auto& world : QDir(savesRoot).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (!changedSinceBackup(instanceRoot, world)) continue;
        if (!zipWorld(world.absoluteFilePath(), QDir(QDir(root(instanceRoot)).filePath(world.fileName())).filePath(stamp() + ".zip"))) return -1;
        prune(instanceRoot, world.fileName(), keep);
        ++saved;
    }
    return saved;
}
inline bool anyChanged(const QString& instanceRoot, const QString& savesRoot)
{
    for (const auto& world : QDir(savesRoot).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot))
        if (changedSinceBackup(instanceRoot, world)) return true;
    return false;
}

// For the backups sheet, newest first.
inline QVariantList list(const QString& instanceRoot)
{
    QVariantList rows;
    QFileInfoList all;
    for (const auto& world : QDir(root(instanceRoot)).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) all << backupsOf(instanceRoot, world.fileName());
    std::sort(all.begin(), all.end(), [](const QFileInfo& a, const QFileInfo& b) { return a.lastModified() > b.lastModified(); });
    for (const auto& file : all)
        rows << QVariantMap{ { "world", file.dir().dirName() }, { "path", file.absoluteFilePath() }, { "size", file.size() },
                             { "time", file.lastModified().toString("yyyy-MM-dd HH:mm") }, { "beforeRestore", file.completeBaseName().endsWith("-before-restore") } };
    return rows;
}

// The world as it is now is backed up first and moved to Trash, then the
// backup is unpacked in its place.
inline QString restore(const QString& instanceRoot, const QString& savesRoot, const QString& zipPath)
{
    const QFileInfo zip(zipPath);
    if (!zip.exists() || QDir::cleanPath(zip.absolutePath()).indexOf(QDir::cleanPath(root(instanceRoot))) != 0) return pgTr("This backup is not available.");
    const QString world = zip.dir().dirName();
    const QString current = QDir(savesRoot).filePath(world);
    if (QFileInfo::exists(current)) {
        if (!zipWorld(current, QDir(QDir(root(instanceRoot)).filePath(world)).filePath(stamp() + "-before-restore.zip")))
            return pgTr("Could not back up the current world first.");
        if (!QFile::moveToTrash(current) && !QDir(current).removeRecursively()) return pgTr("Could not move the current world aside.");
    }
    QDir().mkpath(savesRoot);
    if (!MMCZip::extractDir(zipPath, savesRoot)) return pgTr("Could not unpack the backup.");
    return {};
}
}  // namespace WorldBackups

// Instance editor › Mods › Undo last update: before mods are updated, their
// files and the folder's metadata (.index) are copied aside; afterwards the
// files the update added are recorded. Undoing moves the added files to Trash
// and puts the saved ones back. Only the latest few updates are kept.
namespace ModRollback {
inline QString root(const QString& instanceRoot) { return QDir(instanceRoot).filePath("mod-rollback"); }

// Relative paths of a resource folder's files and its .index metadata.
inline QStringList files(const QString& folder)
{
    QStringList list;
    const QDir dir(folder);
    for (const auto& f : dir.entryList(QDir::Files)) list << f;
    for (const auto& f : QDir(dir.filePath(".index")).entryList(QDir::Files)) list << ".index/" + f;
    return list;
}
// Before: saves `chosen` and the metadata; returns the set's folder.
inline QString begin(const QString& instanceRoot, const QString& bucket, const QString& folder, const QStringList& chosen)
{
    const QString set = QDir(root(instanceRoot)).filePath(QDateTime::currentDateTime().toString("yyyy-MM-dd_HH-mm-ss"));
    const QDir source(folder);
    QStringList saved;
    for (const auto& relative : files(folder)) {
        if (!relative.startsWith(".index/") && !chosen.contains(relative)) continue;
        const QString target = QDir(set).filePath("files/" + relative);
        QDir().mkpath(QFileInfo(target).absolutePath());
        if (QFile::copy(source.filePath(relative), target)) saved << relative;
    }
    QJsonObject manifest{ { "bucket", bucket }, { "folder", folder }, { "before", QJsonArray::fromStringList(files(folder)) },
                          { "saved", QJsonArray::fromStringList(saved) }, { "complete", false } };
    QFile file(QDir(set).filePath("manifest.json"));
    if (!file.open(QIODevice::WriteOnly)) return {};
    file.write(QJsonDocument(manifest).toJson());
    return set;
}
// After a successful update: what it added.
inline void finish(const QString& set, int keep = 3)
{
    QFile file(QDir(set).filePath("manifest.json"));
    if (!file.open(QIODevice::ReadOnly)) return;
    auto manifest = QJsonDocument::fromJson(file.readAll()).object();
    file.close();
    QStringList before;
    for (const auto& v : manifest.value("before").toArray()) before << v.toString();
    QStringList added;
    for (const auto& relative : files(manifest.value("folder").toString()))
        if (!before.contains(relative)) added << relative;
    manifest["added"] = QJsonArray::fromStringList(added);
    manifest["complete"] = true;
    if (file.open(QIODevice::WriteOnly | QIODevice::Truncate)) file.write(QJsonDocument(manifest).toJson());
    const auto sets = QDir(QFileInfo(set).absolutePath()).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed);
    for (int i = keep; i < sets.size(); ++i) QDir(sets.at(i).absoluteFilePath()).removeRecursively();
}
inline void discard(const QString& set) { if (!set.isEmpty()) QDir(set).removeRecursively(); }
// The newest finished update: { set, bucket, time, count } or empty.
inline QVariantMap latest(const QString& instanceRoot)
{
    for (const auto& set : QDir(root(instanceRoot)).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed)) {
        QFile file(QDir(set.absoluteFilePath()).filePath("manifest.json"));
        if (!file.open(QIODevice::ReadOnly)) continue;
        const auto manifest = QJsonDocument::fromJson(file.readAll()).object();
        if (!manifest.value("complete").toBool()) continue;
        int count = 0;
        for (const auto& v : manifest.value("saved").toArray()) count += v.toString().startsWith(".index/") ? 0 : 1;
        return { { "set", set.absoluteFilePath() }, { "bucket", manifest.value("bucket").toString() }, { "count", count },
                 { "time", QDateTime::fromString(set.fileName(), "yyyy-MM-dd_HH-mm-ss").toString("yyyy-MM-dd HH:mm") } };
    }
    return {};
}
inline bool undo(const QString& set)
{
    QFile file(QDir(set).filePath("manifest.json"));
    if (!file.open(QIODevice::ReadOnly)) return false;
    const auto manifest = QJsonDocument::fromJson(file.readAll()).object();
    file.close();
    const QDir folder(manifest.value("folder").toString());
    for (const auto& v : manifest.value("added").toArray()) {
        const QString path = folder.filePath(v.toString());
        if (QFileInfo::exists(path) && !QFile::moveToTrash(path)) QFile::remove(path);
    }
    bool ok = true;
    for (const auto& v : manifest.value("saved").toArray()) {
        const QString target = folder.filePath(v.toString());
        QDir().mkpath(QFileInfo(target).absolutePath());
        QFile::remove(target);
        ok = QFile::copy(QDir(set).filePath("files/" + v.toString()), target) && ok;
    }
    if (ok) QDir(set).removeRecursively();
    return ok;
}
}  // namespace ModRollback
