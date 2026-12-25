// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QElapsedTimer>
#include <QPointer>
#include <QTimer>
#include <QVariantList>
#include <optional>
#include "ModSolver.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/mod/tasks/GetModDependenciesTask.h"
#include "net/NetJob.h"

// Several mods, resource packs and shaders for one instance at once (Download page › Select;
// a card's Download button is one of one).
//
//   versions   the releases of each project that fit the instance's game and loader
//   needs      the mods they require
//   files      into cache/downloads. The author of a file may allow it on CurseForge's website
//              only: then the same file (by its checksum) is taken from Modrinth, where the
//              author has it as well, and if it is not there the user downloads it in the
//              browser and it is found in the Downloads folder.
//   check      the jars are read and compared with each other and with the instance's
//              (ModSolver.h). One that does not fit goes back a version, and again.
//   place      only now something changes in the instance.
class BatchInstallTask final : public Task {
    Q_OBJECT
public:
    struct Wanted {
        ModPlatform::IndexedPack::Ptr pack;
        ResourceFolderModel* folder = nullptr;
        std::optional<ModPlatform::IndexedVersion> version;
        bool fixed = true;     // the version is the user's choice: never another one. Else it is where to start
        // An update: the version that is installed. It goes back as far as this one, and then the mod
        // stays as it is.
        QVariant installed;
    };
    // fixed: the versions of the game and the loader by mod id (ModSolver.h).
    BatchInstallTask(MinecraftInstance* instance, QList<Wanted> wanted, QString loader, QMap<QString, QString> fixed, bool findFitting, bool addNeeded);
    ~BatchInstallTask() override;

    static QString keyOf(const ModPlatform::IndexedPack& pack);
    // One per project: { key, name, icon, version, phase, note, progress, needed, offline }.
    // phase: kept (an update that does not fit: nothing changes), waiting, finding, downloading, manual (the user has to), checking, ready, clash, placing, done, failed.
    QVariantList rows() const;
    // The task stands still until the user has decided: skip, installAnyway or abort.
    bool waitsForUser() const { return m_waits; }
    void skip(const QString& key);
    void installAnyway();
    QString page(const QString& key) const;
    // Required mods that could not be found, or were left out as the settings say.
    QString missing() const;

    bool canAbort() const override { return !m_placing; }
    bool abort() override;

signals:
    void rowsChanged();

protected:
    void executeTask() override;

private:
    struct Entry {
        ModPlatform::IndexedPack::Ptr pack;
        QPointer<ResourceFolderModel> folder;
        QList<ModPlatform::IndexedVersion> versions;  // finished ones first, newest first
        int at = 0, steps = 0;
        bool chosen = false;   // by the user
        bool needed = false;   // required by another one
        bool listed = false;   // versions are all there are
        bool offline = false;  // they could not be asked for
        QString state = QStringLiteral("waiting"), note, file;
        double progress = 0;
        ModScan::JarInfo jar;
        bool read = false;
        QVariant installed;    // see Wanted
        bool mod() const;
        bool gone() const { return state == "failed" || state == "kept"; }
        const ModPlatform::IndexedVersion& version() const { return versions[at]; }
    };
    using Item = std::shared_ptr<Entry>;

    void loadFolders(std::function<void()> done);
    void lookForVersions();
    void list(const Item& entry, std::function<void()> done);
    void findNeeds();
    void findAddresses();
    void fetch();
    void fetchNext();
    void fetched();
    void check();
    void compare(const QList<ModScan::JarInfo>& installed);
    void stepBack(const Item& entry, const QString& why);
    void settle(const Item& entry, std::function<void()> done);
    void glance(const Item& entry, std::function<void(std::optional<ModScan::JarInfo>)> done);
    void place();
    void placeNext();
    void lookInDownloads();
    void finish();
    void stop(const QString& reason);
    void set(const Item& entry, const QString& state, const QString& note = {});
    void run(const Task::Ptr& task);
    void changed();
    QList<Item> alive() const;
    Item find(const QString& key) const;
    QString stagePath(const ModPlatform::IndexedVersion& version) const;
    void dropFiles();

    QPointer<MinecraftInstance> m_instance;
    QList<Item> m_entries;
    QString m_loader;
    QMap<QString, QString> m_fixed;
    bool m_fit, m_addNeeded, m_anyway = false, m_waits = false, m_placing = false, m_over = false;
    int m_run = 0;            // answers of an earlier round are not for this one
    int m_open = 0;           // questions still out
    int m_steps = 0;
    QList<Item> m_queue;
    QStringList m_warnings, m_leftOut;
    bool m_shaderless = false; // shaders, and no mod that shows them
    QList<ModScan::JarInfo> m_installed;                  // without the ones that are replaced
    QHash<QString, QStringList> m_replaced;               // files of the same mod, by the key of the new one
    QHash<QString, ModScan::JarInfo> m_jars;              // read before: every round asks for all of them
    QSet<QString> m_there;    // required projects that the instance has after all, as a file put there by hand
    QList<Task::Ptr> m_tasks;
    QTimer m_look, m_tell;
    QSet<QString> m_seen;     // files in Downloads that were looked at
    bool m_looking = false;
};
