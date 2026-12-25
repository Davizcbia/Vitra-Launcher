// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QList>
#include <QLockFile>
#include <QPair>
#include <QSaveFile>
#include <QStringList>
#include <QThread>
#include <QUuid>
#include <algorithm>
#include <atomic>
#include <memory>
#include "PgTranslate.h"

namespace SyncFiles {
using Moves = QList<QPair<QString, QString>>;  // from, to

inline constexpr QLatin1String TempPrefix(".vitra-sync-tmp-");
inline constexpr QLatin1String BackupFolder(".vitra-sync-backup");

// Its SHA-512, or empty when it cannot be read or `stop` is set. On a worker thread.
inline QString fileHash(const QString& path, const std::atomic_bool& stop)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    QCryptographicHash hash(QCryptographicHash::Sha512);
    while (!file.atEnd()) {
        const QByteArray data = file.read(1024 * 1024);
        if (stop || data.isEmpty()) return {};
        hash.addData(data);
    }
    return QString::fromLatin1(hash.result().toHex());
}
// Checks the file as it is on the disk, not the bytes that were received.
inline bool verified(const QString& path, qint64 size, const QString& sha512, const std::atomic_bool& stop)
{
    return QFileInfo(path).size() == size && fileHash(path, stop) == sha512;
}

// Puts back a copied file in one step.
inline bool replaceFile(const QString& from, const QString& to)
{
    QFile source(from);
    QSaveFile target(to);
    if (!source.open(QIODevice::ReadOnly) || !target.open(QIODevice::WriteOnly)) return false;
    const QByteArray bytes = source.readAll();
    return source.error() == QFileDevice::NoError && target.write(bytes) == bytes.size() && target.commit();
}

// Record each completed move so a later failure can undo it in reverse order.
// Keep unsuccessful rollback entries for a retry and report their locations.
class Transaction {
public:
    bool move(const QString& from, const QString& to)
    {
        if (!QFileInfo::exists(from) || QFileInfo::exists(to) ||
            !QDir().mkpath(QFileInfo(to).absolutePath()) || !rename(from, to)) {
            error = pgTr("Cannot move %1 to %2").arg(from, to);
            return false;
        }
        moves.append({from, to});
        return true;
    }
    // Every move that can be undone is, also after one that cannot: a move that
    // depends on that one finds its place taken and stays as it is.
    bool rollback()
    {
        QStringList failures;
        Moves left;
        patience = Patience;
        while (!moves.isEmpty()) {
            const auto entry = moves.takeLast();
            if (!QFileInfo::exists(entry.first) && QDir().mkpath(QFileInfo(entry.first).absolutePath()) && rename(entry.second, entry.first)) continue;
            failures.prepend(pgTr("Cannot restore %1 from %2").arg(entry.first, entry.second));
            left.prepend(entry);
        }
        moves = left;
        error = failures.join('\n');
        return failures.isEmpty();
    }
    void commit() { moves.clear(); patience = Patience; }
    const Moves& pending() const { return moves; }
    QString error;
private:
    // A virus scanner often holds a file that was just written, for a moment. All
    // waits together stay under a second: this runs on the interface thread.
    static constexpr int Patience = 8;
    bool rename(const QString& from, const QString& to)
    {
        while (!QDir().rename(from, to)) {
            if (patience <= 0 || !QFileInfo::exists(from)) return false;
            --patience;
            QThread::msleep(100);
        }
        return true;
    }
    Moves moves;
    int patience = Patience;
};

// What a sync is changing, on the disk before it does, so that the next start can undo a sync
// that was cut off by a crash, a kill or a power cut. One file per sync in the launcher's data
// folder, not in the instance: an imported instance must not bring moves of its own along.
class Journal {
public:
    static QString folder(const QString& dataRoot) { return QDir(dataRoot).filePath("vitra-sync"); }

    // tempFolder: where the downloads go, removed with the journal.
    bool begin(const QString& dataRoot, const QString& tempFolder)
    {
        if (!QDir().mkpath(folder(dataRoot))) return false;
        m_base = absolute(dataRoot);
        m_file = QDir(folder(dataRoot)).filePath(QUuid::createUuid().toString(QUuid::WithoutBraces) + ".json");
        m_temp = tempFolder;
        m_lock = std::make_unique<QLockFile>(m_file + ".lock");
        m_lock->setStaleLockTime(0);  // A sync can take long; one whose process is gone is stale anyway.
        return m_lock->tryLock(0) && write();
    }
    bool setVersions(const QString& file, const QString& backup) { m_versions = {backup, file}; return write(); }
    bool setMoves(const Moves& moves) { m_moves = moves; return write(); }
    void versionsRestored() { m_versions = {}; write(); }
    // The changes are complete, or undone: only the downloads are left to remove.
    void settle()
    {
        m_versions = {}; m_moves.clear();
        if (!write()) QFile::remove(m_file);
    }
    // Removes the downloads and the settled journal. On a worker thread.
    void close()
    {
        bool removed = removeTemp(m_temp);
        // A check that was just called off may still hold a file.
        for (int i = 0; i < 10 && !removed; ++i) { QThread::msleep(200); removed = removeTemp(m_temp); }
        if (removed) QFile::remove(m_file);
        m_lock.reset();
    }

    // At the start, before any instance is used: undoes what earlier syncs left half done.
    // The instances' folders and the files that could not be put back, for the user.
    struct Recovered {
        QStringList roots, failures;
        QStringList tempFolders;  // for the caller to remove, on a worker thread
    };
    static Recovered recover(const QString& dataRoot)
    {
        Recovered result;
        const QDir journals(folder(dataRoot));
        for (const auto& info : journals.entryInfoList({"*.json"}, QDir::Files)) {
            const QString lockName = info.filePath() + ".lock";
            QLockFile lock(lockName);
            lock.setStaleLockTime(0);
            qint64 pid; QString host, app;
            // Another launcher is syncing, unless a power cut left a lock that says nothing.
            if (!lock.tryLock(0) && (lock.getLockInfo(&pid, &host, &app) || !QFile::remove(lockName) || !lock.tryLock(0))) continue;
            QFile file(info.filePath());
            if (!file.open(QIODevice::ReadOnly)) continue;
            const auto journal = QJsonDocument::fromJson(file.readAll()).object();
            file.close();
            // A portable launcher can have been moved since, or its drive has another letter now. Its journal
            // is only about its own files, also when the folder was copied and the old one is still there.
            const auto here = [from = journal.value("base").toString(), to = absolute(dataRoot)](const QJsonValue& value) {
                const QString path = QDir::cleanPath(value.toString()), inside = from.endsWith('/') ? from : from + '/';
#ifdef Q_OS_WIN
                constexpr auto sensitivity = Qt::CaseInsensitive;
#else
                constexpr auto sensitivity = Qt::CaseSensitive;
#endif
                return !from.isEmpty() && path.startsWith(inside, sensitivity) ? QDir(to).filePath(path.mid(inside.size())) : path;
            };
            const QString temp = here(journal.value("temp")), root = QFileInfo(temp).absolutePath();
            if (!QFileInfo::exists(root)) {
                // Deleted, unless its drive is not connected now. One made anew under that name is another instance.
                if (QFileInfo::exists(QFileInfo(root).absolutePath())) QFile::remove(info.filePath());
                continue;
            }
            QStringList failures;
            Moves left;
            bool changed = false;
            const auto moves = journal.value("moves").toArray();
            for (auto i = moves.size(); i-- > 0;) {
                const auto entry = moves.at(i).toArray();
                const QString from = here(entry.at(0)), to = here(entry.at(1));
                if (!QFileInfo::exists(to)) continue;  // It was not made, or is undone already.
                if (QFileInfo::exists(from)) {
                    // Not made either, unless a file that could not go back now is in its place.
                    if (std::none_of(left.cbegin(), left.cend(), [&from](const auto& move) { return move.second.compare(from, Qt::CaseInsensitive) == 0; })) continue;
                } else if (QDir().mkpath(QFileInfo(from).absolutePath()) && QDir().rename(to, from)) {
                    changed = true;
                    continue;
                }
                failures << pgTr("Cannot restore %1 from %2").arg(from, to);
                left.prepend({from, to});
            }
            const auto versions = journal.value("versions").toArray();
            const QString backup = here(versions.at(0)), manifest = here(versions.at(1));
            const bool haveVersions = QFileInfo::exists(backup);
            const bool restored = haveVersions && replaceFile(backup, manifest);
            if (haveVersions && !restored) failures << pgTr("Cannot restore %1 from %2").arg(manifest, backup);
            if (changed || restored || !failures.isEmpty()) result.roots << root;
            result.failures << failures;
            if (failures.isEmpty()) {
                if (restored) removeBackup(backup);
                result.tempFolders << temp;
                QFile::remove(info.filePath());
                continue;
            }
            // Again at the next start; the downloads among the moves stay for that.
            Journal again;
            again.m_file = info.filePath(); again.m_base = absolute(dataRoot); again.m_temp = temp; again.m_moves = left;
            if (haveVersions && !restored) again.m_versions = {backup, manifest};
            again.write();
        }
        return result;
    }

    // Only a folder made for a sync, whatever the journal says.
    static bool removeTemp(const QString& path)
    {
        return !QFileInfo(path).fileName().startsWith(TempPrefix) || !QFileInfo::exists(path) || QDir(path).removeRecursively();
    }
    // The copied manifest and its folders, unless replaced mods are kept there too.
    static void removeBackup(const QString& path)
    {
        QFile::remove(path);
        QDir().rmpath(QFileInfo(path).absolutePath());
    }

private:
    static QString absolute(const QString& path) { return QDir::cleanPath(QDir(path).absolutePath()); }
    bool write() const
    {
        QJsonArray moves;
        for (const auto& move : m_moves) moves.append(QJsonArray{move.first, move.second});
        QSaveFile file(m_file);
        const auto bytes = QJsonDocument(QJsonObject{{"base", m_base}, {"temp", m_temp}, {"versions", QJsonArray{m_versions.first, m_versions.second}}, {"moves", moves}}).toJson();
        return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
    }
    QString m_file, m_temp, m_base;  // m_base: the data folder as it is called now
    QPair<QString, QString> m_versions;  // copy of mmc-pack.json, mmc-pack.json
    Moves m_moves;
    std::unique_ptr<QLockFile> m_lock;
};
}
