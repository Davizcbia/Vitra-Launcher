// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <archive.h>
#include <archive_entry.h>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QThread>
#include <QUuid>
#include <QVariantList>
#include <QVariantMap>
#include <algorithm>
#include <functional>
#include <memory>
#include "PgTranslate.h"
#include "archive/ArchiveWriter.h"

// Settings › Launch › Back up worlds before launch, and the instance editor's
// Worlds › Backups: a zip of each world that changed since its last backup,
// in <instance>/world-backups/<world>/<time>.zip, the oldest beyond the kept
// number removed. level.dat is rewritten on every save, so a world whose
// level.dat is older than its newest backup has nothing new to keep.
namespace WorldBackups {
// Asked between files: true ends the work early (the launcher is closing).
using Stop = std::function<bool()>;
// Folders a backup is unpacked in, inside the saves folder.
inline constexpr QLatin1String Staging(".vitra-restore-");

inline QString root(const QString& instanceRoot) { return QDir(instanceRoot).filePath("world-backups"); }
inline QString stamp() { return QDateTime::currentDateTime().toString("yyyy-MM-dd_HH-mm-ss"); }

// Times after this one come from a clock that was wrong. They must not pass for the newest.
inline QDateTime latestTime() { return QDateTime::currentDateTime().addSecs(300); }

// Newest first; those from the future, whose age is not known, after them.
inline QFileInfoList backupsOf(const QString& instanceRoot, const QString& world)
{
    auto list = QDir(QDir(root(instanceRoot)).filePath(world)).entryInfoList({ "*.zip" }, QDir::Files, QDir::Time);
    const auto limit = latestTime();
    std::stable_partition(list.begin(), list.end(), [&limit](const QFileInfo& zip) { return zip.lastModified() <= limit; });
    return list;
}
inline bool changedSinceBackup(const QString& instanceRoot, const QFileInfo& world)
{
    const QFileInfo level(QDir(world.absoluteFilePath()).filePath("level.dat"));
    if (!level.exists()) return false;  // not a world
    const auto list = backupsOf(instanceRoot, world.fileName());
    return list.isEmpty() || list.first().lastModified() > latestTime() || list.first().lastModified() < level.lastModified();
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
inline bool zipWorld(const QString& worldPath, const QString& target, const Stop& stop)
{
    const QString partial = target + ".partial";
    QDir().mkpath(QFileInfo(target).absolutePath());
    QFile::remove(partial);
    MMCZip::ArchiveWriter zip(partial);
    auto result = zip.open();
    const QDir world(worldPath);
    const QString name = world.dirName();
    QDirIterator it(worldPath, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (result && it.hasNext() && !stop()) {
        const QString path = it.next();
        const QString relative = world.relativeFilePath(path);
        if (!skippedInBackup(relative)) result = zip.addFile(path, name + '/' + relative);
    }
    const auto closed = zip.close();
    if (!result || !closed) qWarning() << "Backup of" << worldPath << "failed:" << (result ? closed.error() : result.error());
    if (!result || !closed || stop()) {
        QFile::remove(partial);
        return false;
    }
    QFile::remove(target);
    return QFile::rename(partial, target);
}
inline void prune(const QString& instanceRoot, const QString& world, int keep, const QString& justWritten)
{
    const auto list = backupsOf(instanceRoot, world);
    for (int i = qMax(1, keep); i < list.size(); ++i)
        if (list.at(i).fileName() != justWritten) QFile::remove(list.at(i).absoluteFilePath());
}
// What a launcher that was ended during a backup or a restore left behind. Work
// in progress, of another copy of the launcher, is newer than an hour.
inline void removeLeftovers(const QString& instanceRoot, const QString& savesRoot)
{
    const auto limit = QDateTime::currentDateTime().addSecs(-3600);
    QDirIterator zips(root(instanceRoot), { "*.zip.partial" }, QDir::Files, QDirIterator::Subdirectories);
    while (zips.hasNext())
        if (zips.nextFileInfo().lastModified() < limit) QFile::remove(zips.filePath());
    for (const auto& folder : QDir(savesRoot).entryInfoList({ QString(Staging) + '*' }, QDir::Dirs | QDir::Hidden))
        if (folder.lastModified() < limit) QDir(folder.absoluteFilePath()).removeRecursively();
}

struct Report {
    int saved = 0;
    QStringList failed;  // names of the worlds that could not be saved
};
// Every world, or only those that changed. One that fails does not stop the others.
inline Report backUp(const QString& instanceRoot, const QString& savesRoot, int keep, bool onlyChanged, const Stop& stop)
{
    removeLeftovers(instanceRoot, savesRoot);
    Report report;
    for (const auto& world : QDir(savesRoot).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString name = world.fileName();
        if (onlyChanged ? !changedSinceBackup(instanceRoot, world) : !QFileInfo::exists(QDir(world.absoluteFilePath()).filePath("level.dat"))) continue;
        const QString zip = stamp() + ".zip";
        const bool saved = zipWorld(world.absoluteFilePath(), QDir(root(instanceRoot)).filePath(name + '/' + zip), stop);
        if (stop()) break;
        if (saved) {
            prune(instanceRoot, name, keep, zip);
            ++report.saved;
        } else report.failed << name;
    }
    return report;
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

// The entry `in` stands at, as `path`; false unless all of it is there.
inline bool unpackEntry(archive* in, archive* disk, archive_entry* entry, const QString& path)
{
    archive_entry_set_pathname_utf8(entry, path.toUtf8().constData());
    if (archive_write_header(disk, entry) < ARCHIVE_WARN) return false;
    const void* data = nullptr;
    size_t size = 0;
    la_int64_t offset = 0;
    int status = ARCHIVE_OK;
    while ((status = archive_read_data_block(in, &data, &size, &offset)) == ARCHIVE_OK)
        if (archive_write_data_block(disk, data, size, offset) < ARCHIVE_OK) return false;
    return status == ARCHIVE_EOF && archive_write_finish_entry(disk) >= ARCHIVE_WARN;
}
// Unlike MMCZip::extractDir, a damaged entry is an error here and not the end of the zip.
inline bool unpack(const QString& zipPath, const QString& target, const Stop& stop)
{
    const std::unique_ptr<archive, decltype(&archive_read_free)> in(archive_read_new(), archive_read_free);
    archive_read_support_format_zip_seekable(in.get());
#ifdef Q_OS_WIN
    const int opened = archive_read_open_filename_w(in.get(), QDir::toNativeSeparators(zipPath).toStdWString().c_str(), 64 * 1024);
#else
    const int opened = archive_read_open_filename(in.get(), QFile::encodeName(zipPath).constData(), 64 * 1024);
#endif
    if (opened != ARCHIVE_OK) return false;
    const auto disk = MMCZip::ArchiveWriter::createDiskWriter();  // refuses ".." and links that lead out
    archive_entry* entry = nullptr;
    for (;;) {
        const int status = archive_read_next_header(in.get(), &entry);
        if (status == ARCHIVE_EOF) return true;
        const char* utf8 = status < ARCHIVE_WARN ? nullptr : archive_entry_pathname_utf8(entry);
        if (!utf8 || stop() || !unpackEntry(in.get(), disk.get(), entry, target + '/' + QString::fromUtf8(utf8))) return false;
    }
}
// Renames a folder. A virus scanner may hold one of its files for a moment.
inline bool moveFolder(const QString& from, const QString& to)
{
    for (int attempt = 0; attempt < 10; ++attempt) {
        if (QDir().rename(from, to)) return true;
        QThread::msleep(100);
    }
    return false;
}

struct Restored {
    QString error;  // empty: the backup is in place
    QString kept;   // where the previous world is, when it is neither in its place nor in the Recycle Bin
};
// The backup is unpacked beside the worlds and checked, the world as it is now
// is backed up, and only then the two change places, by renaming. So whatever
// goes wrong, or if the launcher is ended, a whole world is in the saves folder.
inline Restored restore(const QString& instanceRoot, const QString& savesRoot, const QString& zipPath, const Stop& stop)
{
    const QFileInfo zip(zipPath);
    const QDir backups(zip.absolutePath());
    const QString world = backups.dirName();
    if (!zip.exists() || QDir::cleanPath(backups.absolutePath()) != QDir::cleanPath(QDir(QDir(root(instanceRoot)).absolutePath()).filePath(world)))
        return { pgTr("This backup is not available."), {} };
    const QDir saves(savesRoot);
    const QString current = saves.filePath(world);
    // In the saves folder: that may be on another drive than the instance. The game lists only folders with a level.dat.
    const QString staging = saves.filePath(Staging + QUuid::createUuid().toString(QUuid::Id128).left(8)), unpacked = staging + '/' + world;
    const auto failed = [&staging](const QString& error) {
        QDir(staging).removeRecursively();
        return Restored{ error, {} };
    };
    if (!QDir().mkpath(staging) || !unpack(zipPath, staging, stop) || !QFileInfo::exists(unpacked + "/level.dat"))
        return failed(pgTr("Could not unpack the backup."));
    QString previous;
    if (QFileInfo::exists(current)) {
        if (!zipWorld(current, backups.filePath(stamp() + "-before-restore.zip"), stop)) return failed(pgTr("Could not back up the current world first."));
        previous = saves.filePath(world + " (" + stamp() + ')');
        if (!moveFolder(current, previous)) return failed(pgTr("Could not move the current world aside."));
    }
    if (!moveFolder(unpacked, current)) {
        auto result = failed(pgTr("Could not unpack the backup."));
        if (!previous.isEmpty() && !moveFolder(previous, current)) result.kept = previous;
        return result;
    }
    QDir(staging).removeRecursively();
    const bool gone = previous.isEmpty() || QFile::moveToTrash(previous);
    return { {}, gone ? QString() : previous };
}
}  // namespace WorldBackups

// Instance editor › Mods › Undo last update: before mods are updated, their
// files and the folder's metadata (.index) are copied aside; afterwards what the
// update changed is recorded. Undoing puts the saved files back and moves the
// added ones to Trash. Only the latest few updates are kept.
namespace ModRollback {
inline QString root(const QString& instanceRoot) { return QDir(instanceRoot).filePath("mod-rollback"); }
inline constexpr QLatin1String TimeFormat("yyyy-MM-dd_HH-mm-ss");

// The kept updates in `folder`, newest first; those named by a clock that was ahead come last.
inline QFileInfoList sets(const QString& folder)
{
    auto list = QDir(folder).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed);
    const QString limit = WorldBackups::latestTime().toString(TimeFormat);
    std::stable_partition(list.begin(), list.end(), [&limit](const QFileInfo& set) { return set.fileName() <= limit; });
    return list;
}

// Relative paths of a resource folder's files and its .index metadata.
inline QStringList files(const QString& folder)
{
    QStringList list;
    const QDir dir(folder);
    for (const auto& f : dir.entryList(QDir::Files)) list << f;
    for (const auto& f : QDir(dir.filePath(".index")).entryList(QDir::Files)) list << ".index/" + f;
    return list;
}
inline bool isMetadata(const QString& relative) { return relative.startsWith(".index/"); }
// Names from a manifest, which may have come with an imported instance: only files of the folder itself.
inline QStringList names(const QJsonValue& value)
{
    QStringList list;
    for (const auto& v : value.toArray()) {
        const QString name = v.toString(), plain = isMetadata(name) ? name.mid(7) : name;
        if (!plain.isEmpty() && plain != "." && plain != ".." && !plain.contains('/') && !plain.contains('\\') && !plain.contains(':')) list << name;
    }
    return list;
}
inline QJsonObject manifest(const QString& set)
{
    QFile file(QDir(set).filePath("manifest.json"));
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}
inline bool writeManifest(const QString& set, const QJsonObject& manifest)
{
    QSaveFile file(QDir(set).filePath("manifest.json"));
    return file.open(QIODevice::WriteOnly) && file.write(QJsonDocument(manifest).toJson()) > 0 && file.commit();
}
inline bool sameContent(const QString& a, const QString& b)
{
    QFile first(a), second(b);
    if (!first.open(QIODevice::ReadOnly) || !second.open(QIODevice::ReadOnly) || first.size() != second.size()) return false;
    while (!first.atEnd())
        if (first.read(1 << 20) != second.read(1 << 20)) return false;
    return true;
}
// The manifest first: without it, what is left of a removal that was cut off counts as no set.
inline void discard(const QString& set)
{
    if (set.isEmpty()) return;
    QFile::remove(QDir(set).filePath("manifest.json"));
    QDir(set).removeRecursively();
}
// Before: saves `chosen` (all files when a name is unknown) and the metadata.
// Returns the set's folder, or nothing if any of them could not be copied.
inline QString begin(const QString& instanceRoot, const QString& bucket, const QString& folder, const QStringList& chosen)
{
    const QString set = QDir(root(instanceRoot)).filePath(QDateTime::currentDateTime().toString(TimeFormat));
    const QDir source(folder);
    const QStringList before = files(folder);
    const bool all = chosen.contains(QString());
    QStringList saved;
    bool ok = true;
    for (const auto& relative : before) {
        if (!all && !isMetadata(relative) && !chosen.contains(relative)) continue;
        const QString target = QDir(set).filePath("files/" + relative);
        ok = ok && QDir().mkpath(QFileInfo(target).absolutePath()) && QFile::copy(source.filePath(relative), target);
        saved << relative;
    }
    for (const auto& name : chosen) ok = ok && (all || saved.contains(name));
    ok = ok && writeManifest(set, { { "bucket", bucket }, { "before", QJsonArray::fromStringList(before) },
                                    { "saved", QJsonArray::fromStringList(saved) }, { "complete", false } });
    if (ok) return set;
    discard(set);
    return {};
}
// Puts the named files of a set back in the folder.
inline bool putBack(const QString& set, const QString& folder, const QStringList& saved)
{
    for (const auto& relative : saved) {
        const QString target = QDir(folder).filePath(relative), fresh = target + ".vitra-undo", copy = QDir(set).filePath("files/" + relative);
        QFile::remove(fresh);
        if (!QDir().mkpath(QFileInfo(target).absolutePath()) || !QFile::copy(copy, fresh)) return false;
        if ((!QFileInfo::exists(target) || QFile::remove(target)) && QFile::rename(fresh, target)) continue;
        QFile::remove(fresh);
        return false;
    }
    return true;
}
// After an update, also one that failed or was cancelled half way: keeps what it
// replaced and records what it added. False if no file of the folder changed.
inline bool finish(const QString& set, const QString& folder, int keep = 3)
{
    auto data = manifest(set);
    if (data.isEmpty() || folder.isEmpty()) return false;
    const QStringList before = names(data.value("before"));
    QStringList saved, added;
    bool changed = false;
    for (const auto& relative : names(data.value("saved"))) {
        // The unchanged ones stay out, or undoing would bring back metadata of mods removed since.
        const QString copy = QDir(set).filePath("files/" + relative);
        if (!QFileInfo::exists(copy)) continue;  // found unchanged by an earlier run, which was cut off
        if (sameContent(copy, QDir(folder).filePath(relative))) { QFile::remove(copy); continue; }
        saved << relative;
        changed = changed || !isMetadata(relative);
    }
    for (const auto& relative : files(folder))
        if (!before.contains(relative)) { added << relative; changed = changed || !isMetadata(relative); }
    if (!changed) {
        // The metadata is rewritten before a download starts, so a failed one leaves it wrong.
        putBack(set, folder, saved);
        for (const auto& relative : added) QFile::remove(QDir(folder).filePath(relative));
        discard(set);
        return false;
    }
    data["saved"] = QJsonArray::fromStringList(saved);
    data["added"] = QJsonArray::fromStringList(added);
    data["complete"] = true;
    if (!writeManifest(set, data)) return false;
    const auto all = sets(QFileInfo(set).absolutePath());
    for (int i = keep; i < all.size(); ++i)
        if (all.at(i).fileName() != QFileInfo(set).fileName()) discard(all.at(i).absoluteFilePath());
    return true;
}
// The set of the last update if that was cut off with the launcher, for finish(); otherwise empty.
inline QString cutOff(const QString& instanceRoot)
{
    for (const auto& set : sets(root(instanceRoot))) {
        const auto data = manifest(set.absoluteFilePath());
        if (data.isEmpty()) continue;  // cut off while saving: that update never began
        // Sets with a "folder" are of older versions, which left them open whenever an update failed.
        return data.value("complete").toBool() || data.contains("folder") ? QString() : set.absoluteFilePath();
    }
    return {};
}
// The last update, if it is finished: { set, bucket, time, count } or empty. Never an
// older one: undoing that would put its files beside those of the last.
inline QVariantMap latest(const QString& instanceRoot)
{
    for (const auto& set : sets(root(instanceRoot))) {
        const auto data = manifest(set.absoluteFilePath());
        if (data.isEmpty()) continue;
        if (!data.value("complete").toBool()) break;
        int count = 0;
        for (const auto& name : names(data.value("saved"))) count += isMetadata(name) ? 0 : 1;
        return { { "set", set.absoluteFilePath() }, { "bucket", data.value("bucket").toString() }, { "count", count },
                 { "time", QDateTime::fromString(set.fileName(), TimeFormat).toString("yyyy-MM-dd HH:mm") } };
    }
    return {};
}
// The added files go only once every saved one is back.
inline bool undo(const QString& set, const QString& folder)
{
    const auto data = manifest(set);
    if (data.isEmpty() || folder.isEmpty() || !putBack(set, folder, names(data.value("saved")))) return false;
    for (const auto& name : names(data.value("added"))) {
        const QString path = QDir(folder).filePath(name);
        if (QFileInfo::exists(path) && (isMetadata(name) || !QFile::moveToTrash(path))) QFile::remove(path);
    }
    discard(set);
    return true;
}
}  // namespace ModRollback
