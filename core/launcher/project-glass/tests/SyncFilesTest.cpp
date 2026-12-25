// SPDX-License-Identifier: GPL-3.0-only
#include "../SyncFiles.h"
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
// A sync that was cut off after `done` of its moves: the journal is there, its process is not.
static void journalCase(const QString& base, int done)
{
    const QString data = base + "/data", instance = base + "/instance", temp = instance + "/" + SyncFiles::TempPrefix + "x";
    const QString manifest = instance + "/mmc-pack.json", kept = instance + "/" + SyncFiles::BackupFolder + "/1/mmc-pack.json";
    const QString backup = instance + "/" + SyncFiles::BackupFolder + "/2/mods/";
    const SyncFiles::Moves moves{ { instance + "/mods/extra.jar", backup + "extra.jar" },
                                  { instance + "/mods/a.jar", backup + "a.jar" },
                                  { temp + "/0", instance + "/mods/a.jar" } };
    write(instance + "/mods/extra.jar", "extra"); write(instance + "/mods/a.jar", "old"); write(temp + "/0", "new");
    write(manifest, "new versions"); write(kept, "old versions");
    {
        SyncFiles::Journal journal;
        check(journal.begin(data, temp) && journal.setVersions(manifest, kept) && journal.setMoves(moves), "write journal");
        SyncFiles::Transaction transaction;
        for (int i = 0; i < done; ++i) check(transaction.move(moves[i].first, moves[i].second), "planned move");
        const auto busy = SyncFiles::Journal::recover(data);
        check(busy.roots.isEmpty() && read(manifest) == "new versions", "leave a running sync alone");
    }
    const auto undone = SyncFiles::Journal::recover(data);
    check(undone.failures.isEmpty() && undone.roots.size() == 1 && undone.tempFolders == QStringList{ temp }, "report what was undone");
    check(read(instance + "/mods/extra.jar") == "extra" && read(instance + "/mods/a.jar") == "old", "old content is back");
    check(read(manifest) == "old versions" && !QFileInfo::exists(kept), "old versions are back");
    check(SyncFiles::Journal::removeTemp(temp) && !QFileInfo::exists(temp), "downloads are removed");
    check(SyncFiles::Journal::removeTemp(instance) && QFileInfo::exists(instance), "no other folder is ever removed");
    check(SyncFiles::Journal::recover(data).roots.isEmpty(), "undone once");
}
// A new file that cannot go back yet keeps the old one from its place: both wait for the next start.
static void blockedCase(const QString& base)
{
    const QString data = base + "/data", instance = base + "/instance", temp = instance + "/" + SyncFiles::TempPrefix + "z";
    const QString mod = instance + "/mods/a.jar", kept = instance + "/" + SyncFiles::BackupFolder + "/1/mods/a.jar";
    write(mod, "new"); write(kept, "old");
    write(temp, "a file where the folder should be");
    {
        SyncFiles::Journal journal;
        check(journal.begin(data, temp) && journal.setMoves({ { mod, kept }, { temp + "/0", mod } }), "write journal");
    }
    const auto first = SyncFiles::Journal::recover(data);
    check(first.failures.size() == 2 && read(mod) == "new" && read(kept) == "old", "both are reported and stay");
    check(QFile::remove(temp), "clear the way");
    const auto second = SyncFiles::Journal::recover(data);
    check(second.failures.isEmpty() && read(mod) == "old" && read(temp + "/0") == "new", "undone at the next start");
    {
        SyncFiles::Journal journal;
        check(journal.begin(data, temp) && journal.setMoves({ { temp + "/1", mod } }), "write journal");
    }
    check(QDir(instance).removeRecursively() && SyncFiles::Journal::recover(data).roots.isEmpty() && QDir(SyncFiles::Journal::folder(data)).isEmpty(),
          "a deleted instance's journal goes");
}
// The whole portable folder was moved after the cut, or copied: only the files beside the journal change.
static void movedCase(const QString& base, bool copied)
{
    const QString before = base + "/before", after = base + "/after", instance = "/instances/i", temp = instance + "/" + SyncFiles::TempPrefix + "m";
    const auto fill = [&](const QString& data) {
        write(data + instance + "/mods/a.jar", "new"); write(data + instance + "/kept/a.jar", "old");
        write(data + instance + "/mmc-pack.json", "new versions"); write(data + instance + "/kept/mmc-pack.json", "old versions");
        check(QDir().mkpath(data + temp), "download folder");
    };
    fill(before);
    {
        SyncFiles::Journal journal;
        check(journal.begin(before, before + temp) && journal.setVersions(before + instance + "/mmc-pack.json", before + instance + "/kept/mmc-pack.json") &&
              journal.setMoves({ { before + instance + "/mods/a.jar", before + instance + "/kept/a.jar" }, { before + temp + "/0", before + instance + "/mods/a.jar" } }), "write journal");
    }
    check(QDir().rename(before, after), "move the data folder");
    if (copied) fill(before);
    const auto undone = SyncFiles::Journal::recover(after);
    check(undone.failures.isEmpty() && undone.roots == QStringList{ after + instance } && undone.tempFolders == QStringList{ after + temp }, "undone in the new place");
    check(read(after + instance + "/mods/a.jar") == "old" && read(after + instance + "/mmc-pack.json") == "old versions", "old content in the new place");
    if (copied) check(read(before + instance + "/mods/a.jar") == "new" && read(before + instance + "/mmc-pack.json") == "new versions", "the other folder is left alone");
    else check(!QFileInfo::exists(before), "nothing is made in the old place");
}
int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir temporary;
    check(temporary.isValid(), "temporary folder");
    const QString root = temporary.path();
    const QString old = root + "/mods/a.jar", backup = root + "/backup/a.jar", incoming = root + "/tmp/new";
    write(old, "original"); write(incoming, "replacement");
    {
        SyncFiles::Transaction transaction;
        check(transaction.move(old, backup), "back up original");
        check(transaction.move(incoming, old), "install replacement");
        write(root + "/mods/conflict.jar", "existing");
        check(!transaction.move(root + "/missing", root + "/mods/conflict.jar"), "reject failing later operation");
        check(transaction.rollback(), "roll back completed moves");
        check(read(old) == "original" && read(incoming) == "replacement", "restore original and staged content");
    }
    {
        SyncFiles::Transaction transaction;
        write(backup, "existing backup");
        check(!transaction.move(old, backup), "never overwrite a backup");
        check(read(old) == "original" && read(backup) == "existing backup", "collision preserves both files");
        check(QFile::remove(backup), "clear collision fixture");
        check(transaction.move(old, backup), "back up for rollback conflict");
        write(old, "external change");
        check(!transaction.rollback() && !transaction.error.isEmpty(), "report rollback obstruction");
        check(read(backup) == "original", "retain recoverable original");
        check(QFile::remove(old) && transaction.rollback(), "retry rollback after obstruction clears");
    }
    {
        SyncFiles::Transaction transaction;
        check(transaction.move(old, backup) && transaction.move(incoming, old), "successful replacement");
        transaction.commit();
        check(transaction.pending().isEmpty() && transaction.rollback() && read(old) == "replacement" && read(backup) == "original", "commit keeps new file and backup");
    }
    {
        // One file that cannot go back must not keep the others from it.
        SyncFiles::Transaction transaction;
        const QString first = root + "/set/first.jar", second = root + "/set/second.jar", third = root + "/set/third.jar";
        for (const auto& path : { first, second, third }) {
            write(path, "mod");
            check(transaction.move(path, path + ".kept"), "set aside");
        }
        write(second, "in the way");
        check(!transaction.rollback() && transaction.error.contains(second) && transaction.pending().size() == 1, "report the one that stayed");
        check(QFileInfo::exists(first) && QFileInfo::exists(third) && read(second + ".kept") == "mod", "the others are back");
    }
    for (int done = 0; done <= 3; ++done) journalCase(root + "/journal" + QString::number(done), done);
    blockedCase(root + "/blocked");
    movedCase(root + "/moved", false);
    movedCase(root + "/copied", true);
    {
        SyncFiles::Journal journal;
        const QString data = root + "/finished", temp = root + "/" + SyncFiles::TempPrefix + "y";
        write(temp + "/0", "download");
        check(journal.begin(data, temp) && journal.setMoves({ { temp + "/0", root + "/finished.jar" } }), "write journal");
        journal.settle();
        journal.close();
        check(!QFileInfo::exists(temp) && QDir(SyncFiles::Journal::folder(data)).isEmpty(), "nothing is left of a finished sync");
    }
    const QByteArray bytes("verified content");
    const QString hash = QString::fromLatin1(QCryptographicHash::hash(bytes, QCryptographicHash::Sha512).toHex()), download = root + "/download";
    std::atomic_bool stop{ false };
    write(download, bytes);
    check(SyncFiles::verified(download, bytes.size(), hash, stop), "verify file on disk");
    write(download, bytes.left(3));
    check(!SyncFiles::verified(download, bytes.size(), hash, stop), "reject truncated file");
    write(download, QByteArray(bytes.size(), 'x'));
    check(!SyncFiles::verified(download, bytes.size(), hash, stop), "reject equal-size corrupt file");
    write(download, bytes);
    stop = true;
    check(!SyncFiles::verified(download, bytes.size(), hash, stop), "a check that was called off proves nothing");
    std::cout << "SyncFilesTest passed\n";
}
