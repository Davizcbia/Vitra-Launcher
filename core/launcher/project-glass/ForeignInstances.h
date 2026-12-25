// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDebug>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QThread>
#include <QVariantList>
#include <QVariantMap>
#include "PgTranslate.h"
#include <atomic>
#include <functional>
#include <memory>
#ifndef FOREIGN_SCAN_ONLY  // the scan alone, for tests outside the launcher
#include "FileSystem.h"
#include "InstanceTask.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/PackProfile.h"
#include "settings/INISettingsObject.h"
#endif

// Launch › Import from another launcher: instances of the official launcher
// and of launchers that share its folder layout (HMCL, PCL: versions/<name>
// with the version's own game folder when versions are isolated), of
// MultiMC-family launchers (instance.cfg + mmc-pack.json) and of the
// CurseForge app (minecraftinstance.json). A MultiMC-format instance is
// copied as it is; the others become a new instance with the same Minecraft
// and loader, and their game folder (mods, worlds, packs, settings) is copied in.
namespace ForeignInstances {

inline QString loaderFromComponent(const QString& uid)
{
    if (uid == "net.fabricmc.fabric-loader") return "Fabric";
    if (uid == "org.quiltmc.quilt-loader") return "Quilt";
    if (uid == "net.minecraftforge") return "Forge";
    if (uid == "net.neoforged") return "NeoForge";
    return {};
}
inline QString componentFromLoader(const QString& loader)
{
    static const QHash<QString, QString> uids{ { "Fabric", "net.fabricmc.fabric-loader" },
                                               { "Quilt", "org.quiltmc.quilt-loader" },
                                               { "Forge", "net.minecraftforge" },
                                               { "NeoForge", "net.neoforged" } };
    return uids.value(loader);
}
inline int countEntries(const QString& dir, const QStringList& filters, QDir::Filters kind)
{
    return QDir(dir).entryList(filters, kind | QDir::NoDotAndDotDot).size();
}
// One search, on a worker thread.
class Scan {
   public:
    // The launcher's own instance folders: what is in them is not offered.
    explicit Scan(const QStringList& ownFolders)
    {
        for (const auto& folder : ownFolders) m_own << place(folder);
    }
    bool own(const QString& folder) const { return m_own.contains(place(folder), Qt::CaseInsensitive); }

    QVariantMap describe(QVariantMap item)
    {
        // Versions that are not isolated share one game folder: list it once.
        const QString game = item.value("gameDir").toString();
        auto it = m_counts.constFind(game);
        if (it == m_counts.cend())
            it = m_counts.insert(game, { countEntries(game + "/mods", { "*.jar" }, QDir::Files), countEntries(game + "/saves", {}, QDir::Dirs) });
        item["mods"] = it->first;
        item["worlds"] = it->second;
        return item;
    }

   private:
    // The real path, through junctions and other links.
    static QString place(const QString& folder)
    {
        const QString real = QFileInfo(folder).canonicalFilePath();
        return real.isEmpty() ? QDir::cleanPath(folder) : real;
    }
    QStringList m_own;
    QHash<QString, QPair<int, int>> m_counts;  // mods, worlds
};

// ---- Official launcher layout (also HMCL, PCL) ----
inline QVariantMap versionFolder(Scan& scan, const QString& minecraftRoot, const QString& folder)
{
    const QString name = QFileInfo(folder).fileName();
    QFile file(QDir(folder).filePath(name + ".json"));
    if (!file.open(QIODevice::ReadOnly)) return {};
    const auto o = QJsonDocument::fromJson(file.readAll()).object();
    if (o.isEmpty()) return {};
    QString game = o.value("clientVersion").toString(), loader, loaderVersion;
    if (game.isEmpty()) game = o.value("inheritsFrom").toString();
    QStringList args;
    for (const auto& a : o.value("arguments").toObject().value("game").toArray())
        if (a.isString()) args << a.toString();
    args << o.value("minecraftArguments").toString().split(' ', Qt::SkipEmptyParts);
    auto argument = [&args](const QString& flag) {
        const int i = args.indexOf(flag);
        return i >= 0 && i + 1 < args.size() ? args.at(i + 1) : QString();
    };
    bool neoforged = false;
    for (const auto& l : o.value("libraries").toArray()) {
        const QStringList parts = l.toObject().value("name").toString().split(':');
        if (parts.size() < 3) continue;
        const QString group = parts.at(0), artifact = parts.at(1), version = parts.at(2);
        if (group == "net.fabricmc" && artifact == "fabric-loader") { loader = "Fabric"; loaderVersion = version; }
        else if (group == "org.quiltmc" && artifact == "quilt-loader") { loader = "Quilt"; loaderVersion = version; }
        else if (group == "net.fabricmc" && artifact == "intermediary" && game.isEmpty()) game = version;
        else if (group == "net.minecraftforge" && (artifact == "forge" || artifact == "fmlloader") && loader.isEmpty()) {
            // 1.20.1-47.2.0 (older: 1.12.2-14.23.5.2860, 1.7.10-10.13.4.1614-1.7.10)
            loader = "Forge";
            const QStringList v = version.split('-');
            if (game.isEmpty()) game = v.value(0);
            loaderVersion = v.value(1);
        }
        else if (group.startsWith("net.neoforged")) neoforged = true;
    }
    if (!argument("--fml.neoForgeVersion").isEmpty()) { loader = "NeoForge"; loaderVersion = argument("--fml.neoForgeVersion"); }
    else if (!argument("--fml.forgeVersion").isEmpty()) { loader = neoforged ? "NeoForge" : "Forge"; loaderVersion = argument("--fml.forgeVersion"); }
    if (!argument("--fml.mcVersion").isEmpty()) game = argument("--fml.mcVersion");
    if (game.isEmpty() && loader.isEmpty()) game = o.value("id").toString();  // a plain vanilla version folder
    if (game.isEmpty() || (!loader.isEmpty() && loaderVersion.isEmpty())) return {};
    // Isolated versions keep their own game folder in the version folder.
    const QDir own(folder);
    const bool isolated = own.exists("mods") || own.exists("saves") || own.exists("config") || own.exists("options.txt");
    return scan.describe({ { "source", "Minecraft" }, { "name", name }, { "game", game }, { "loader", loader.isEmpty() ? QString("Vanilla") : loader },
                      { "loaderVersion", loaderVersion }, { "path", folder }, { "gameDir", isolated ? folder : minecraftRoot }, { "kind", "create" } });
}
inline QVariantList minecraftFolder(Scan& scan, const QString& root)
{
    QVariantList found;
    for (const auto& dir : QDir(root + "/versions").entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        auto item = versionFolder(scan, root, dir.absoluteFilePath());
        if (!item.isEmpty()) found << item;
    }
    return found;
}

// ---- MultiMC, PolyMC, Prism and other forks ----
inline QString configuredName(const QString& configFile)
{
    const QSettings settings(configFile, QSettings::IniFormat);
    if (settings.contains("ConfigVersion")) return settings.value("name").toString();
    // The older format is plain text, which QSettings would split at commas.
    QFile file(configFile);
    if (file.open(QIODevice::ReadOnly))
        for (const auto& line : QString::fromUtf8(file.readAll()).split('\n'))
            if (line.startsWith("name=")) return line.mid(5).trimmed();
    return {};
}
inline QVariantMap multiMcInstance(Scan& scan, const QString& folder)
{
    const QDir dir(folder);
    if (!dir.exists("instance.cfg") || !dir.exists("mmc-pack.json")) return {};
    QFile pack(dir.filePath("mmc-pack.json"));
    if (!pack.open(QIODevice::ReadOnly)) return {};
    QString game, loader = "Vanilla", loaderVersion;
    for (const auto& c : QJsonDocument::fromJson(pack.readAll()).object().value("components").toArray()) {
        const auto o = c.toObject();
        if (o.value("uid").toString() == "net.minecraft") game = o.value("version").toString();
        const QString l = loaderFromComponent(o.value("uid").toString());
        if (!l.isEmpty()) { loader = l; loaderVersion = o.value("version").toString(); }
    }
    QString name = configuredName(dir.filePath("instance.cfg"));
    if (name.isEmpty()) name = dir.dirName();
    const QString gameDir = dir.exists(".minecraft") ? dir.filePath(".minecraft") : dir.filePath("minecraft");
    return scan.describe({ { "source", "MultiMC" }, { "name", name }, { "game", game }, { "loader", loader }, { "loaderVersion", loaderVersion },
                      { "path", folder }, { "gameDir", gameDir }, { "kind", "copy" } });
}

// ---- CurseForge app ----
inline QVariantMap curseForgeInstance(Scan& scan, const QString& folder)
{
    QFile file(QDir(folder).filePath("minecraftinstance.json"));
    if (!file.open(QIODevice::ReadOnly)) return {};
    const auto o = QJsonDocument::fromJson(file.readAll()).object();
    const auto base = o.value("baseModLoader").toObject();
    QString game = o.value("gameVersion").toString(), loader = "Vanilla", loaderVersion;
    if (game.isEmpty()) game = base.value("minecraftVersion").toString();
    // "forge-47.2.0", "neoforge-21.1.80", "fabric-0.15.11-1.20.1", "quilt-0.26.0-1.20.1"
    const QString id = base.value("name").toString();
    static const QRegularExpression loaderName(QStringLiteral("^(forge|neoforge|fabric|quilt)-([^-]+(?:-beta[^-]*)?)"));
    if (auto m = loaderName.match(id); m.hasMatch()) {
        const QString kind = m.captured(1);
        loader = kind == "neoforge" ? "NeoForge" : kind == "forge" ? "Forge" : kind == "quilt" ? "Quilt" : "Fabric";
        loaderVersion = m.captured(2);
        // Older Forge entries carry the game version: "forge-1.12.2-14.23.5.2860"
        if (loader == "Forge" && loaderVersion == game) loaderVersion = id.section('-', 2);
    }
    if (game.isEmpty()) return {};
    return scan.describe({ { "source", "CurseForge" }, { "name", o.value("name").toString(QFileInfo(folder).fileName()) }, { "game", game },
                      { "loader", loader }, { "loaderVersion", loaderVersion }, { "path", folder }, { "gameDir", folder }, { "kind", "create" } });
}

// Whatever a chosen folder holds: a .minecraft, one of its version folders, a
// MultiMC instance or instances folder, a CurseForge instance or Instances folder.
inline QVariantList scanFolder(const QString& folder, const QStringList& ownFolders)
{
    Scan scan(ownFolders);
    QVariantList found;
    const QDir dir(folder);
    if (dir.exists("versions")) found << minecraftFolder(scan, folder);
    if (dir.exists(".minecraft/versions")) found << minecraftFolder(scan, dir.filePath(".minecraft"));
    if (QFileInfo(folder).dir().dirName() == "versions") {
        auto item = versionFolder(scan, QDir::cleanPath(QFileInfo(folder).dir().absolutePath() + "/.."), folder);
        if (!item.isEmpty()) found << item;
    }
    if (!scan.own(QFileInfo(folder).absolutePath()))
        if (auto item = multiMcInstance(scan, folder); !item.isEmpty()) found << item;
    if (auto item = curseForgeInstance(scan, folder); !item.isEmpty()) found << item;
    if (found.isEmpty() && !scan.own(folder))
        for (const auto& child : dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            if (auto item = multiMcInstance(scan, child.absoluteFilePath()); !item.isEmpty()) found << item;
            else if (auto cf = curseForgeInstance(scan, child.absoluteFilePath()); !cf.isEmpty()) found << cf;
        }
    return found;
}

// The usual places of other launchers' data on this computer.
inline QVariantList findInstalled(const QStringList& ownFolders)
{
    Scan scan(ownFolders);
    QVariantList found;
    // Roaming AppData on Windows (GenericDataLocation is Local there); ~/.local/share elsewhere.
#ifdef Q_OS_WIN
    const QString appData = qEnvironmentVariable("APPDATA", QDir::home().filePath("AppData/Roaming"));
#else
    const QString appData = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
#endif
    const QString home = QDir::homePath();
    QStringList minecraftRoots{ QDir(appData).filePath(".minecraft"), QDir(home).filePath(".minecraft") };
#ifdef Q_OS_MACOS
    minecraftRoots << QDir(home).filePath("Library/Application Support/minecraft");
#endif
    minecraftRoots.removeDuplicates();
    for (const auto& root : minecraftRoots)
        if (QDir(root).exists("versions")) found << minecraftFolder(scan, root);
    const QStringList multiMc{ QDir(appData).filePath("PolyMC/instances"), QDir(appData).filePath("MultiMC/instances"),
                               QDir(appData).filePath("PrismLauncher/instances"), QDir(home).filePath(".local/share/PrismLauncher/instances"),
                               QDir(home).filePath("Library/Application Support/PrismLauncher/instances") };
    for (const auto& root : multiMc) {
        if (!QDir(root).exists() || scan.own(root)) continue;
        for (const auto& child : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name))
            if (auto item = multiMcInstance(scan, child.absoluteFilePath()); !item.isEmpty()) found << item;
    }
    for (const auto& root : { QDir(home).filePath("curseforge/minecraft/Instances"), QDir(home).filePath("Documents/curseforge/minecraft/Instances"),
                              QDir(home).filePath("Documents/Curse/Minecraft/Instances") })
        for (const auto& child : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name))
            if (auto item = curseForgeInstance(scan, child.absoluteFilePath()); !item.isEmpty()) found << item;
    return found;
}

// A game folder's contents without what a launcher keeps there for itself.
inline bool skipped(const QString& relative)
{
    static const QStringList folders{ "versions", "libraries", "assets", "logs", "crash-reports", "natives", "runtime", "webcache", "webcache2",
                                      "PCL", ".fabric", ".mixin.out", "downloads", "debug", "profileImage", "essential/cache", "cache", ".cache" };
    static const QStringList files{ "launcher_profiles.json", "launcher_accounts.json", "launcher_settings.json", "launcher_log.txt",
                                    "launcher_ui_state.json", "usercache.json", "usernamecache.json", "minecraftinstance.json",
                                    "hmclversion.cfg", "instance.cfg", "mmc-pack.json" };
    const QString top = relative.section('/', 0, 0);
    if (folders.contains(top, Qt::CaseInsensitive) || files.contains(relative, Qt::CaseInsensitive)) return true;
    if (top.endsWith("-natives", Qt::CaseInsensitive) || relative.startsWith("essential/cache")) return true;
    return relative.endsWith(".jar") && !relative.contains('/');  // version jar beside the json
}
// What a copy on a worker thread shares with its task, which can be gone before it ends.
struct Copy {
    std::atomic_bool stop{ false };
    bool done = false;
    QString failed;  // the file that could not be copied
};
// Linked folders are copied like others: the new instance shares nothing with the old one.
inline void copyFolder(const QString& from, const QString& to, const std::function<bool(const QString&)>& skip, Copy& copy)
{
    const QDir source(from);
    QDirIterator it(from, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
    while (it.hasNext() && !copy.stop && copy.failed.isEmpty()) {
        const QString path = it.next();
        const QString relative = source.relativeFilePath(path);
        // A running game holds its worlds' session.lock, and makes it anew.
        if (relative.endsWith("/session.lock") || skip(relative)) continue;
        const QString target = QDir(to).filePath(relative);
        QDir().mkpath(QFileInfo(target).absolutePath());
        QFile::remove(target);
        if (!QFile::copy(path, target)) copy.failed = path;
    }
    copy.done = !copy.stop && copy.failed.isEmpty();
    // Here, not by the task on the interface thread: it can be many GB.
    if (!copy.done) QDir(to).removeRecursively();
}

// Through InstanceList::wrapInstanceTask, like the other instance creations.
#ifndef FOREIGN_SCAN_ONLY
class ImportTask final : public InstanceTask {
   public:
    explicit ImportTask(QVariantMap item) : m_item(std::move(item)) {}
    ~ImportTask() override { m_copy->stop = true; }

    bool abort() override
    {
        if (!m_copying) return InstanceTask::abort();
        m_copy->stop = true;  // Ends as aborted once the worker has cleaned up.
        return true;
    }

   protected:
    void executeTask() override
    {
        setStatus(pgTr("Importing %1…").arg(name()));
        const QString kind = m_item.value("kind").toString();
        const QString from = kind == "copy" ? m_item.value("path").toString() : m_item.value("gameDir").toString();
        const bool versionFolder = m_item.value("path").toString() == from && m_item.value("source").toString() == "Minecraft";
        if (kind != "copy") {
            m_instance = std::make_unique<MinecraftInstance>(m_globalSettings,
                std::make_unique<INISettingsObject>(FS::PathCombine(m_stagingPath, "instance.cfg")), m_stagingPath);
            const SettingsObject::Lock lock(m_instance->settings());
            auto* components = m_instance->getPackProfile();
            components->buildingFromScratch();
            components->setComponentVersion("net.minecraft", m_item.value("game").toString(), true);
            const QString uid = componentFromLoader(m_item.value("loader").toString());
            if (!uid.isEmpty()) components->setComponentVersion(uid, m_item.value("loaderVersion").toString());
            m_instance->setName(name());
            m_instance->setIconKey(m_instIcon);
            components->saveNow();
        }
        const QString to = kind == "copy" ? m_stagingPath : m_instance->gameRoot();
        auto* worker = QThread::create([copy = m_copy, from, to, kind, versionFolder] {
            const auto skip = [&kind, versionFolder](const QString& relative) {
                if (kind == "copy") return relative.startsWith(".vitra-sync-tmp-");
                return skipped(relative) || (versionFolder && relative.endsWith(".json") && !relative.contains('/'));
            };
            copyFolder(from, to, skip, *copy);
        });
        QObject::connect(worker, &QThread::finished, worker, &QObject::deleteLater);
        QObject::connect(worker, &QThread::finished, this, [this, kind] {
            m_copying = false;
            setAbortable(false);
            if (m_copy->stop) return emitAborted();
            if (!m_copy->done) {
                qWarning().noquote() << "Import: could not copy" << m_copy->failed;
                return emitFailed(pgTr("Could not copy the game folder.") + " " + QDir::toNativeSeparators(m_copy->failed));
            }
            if (kind == "copy") {
                // The copy keeps the source's name unless it is renamed here.
                MinecraftInstance copy(m_globalSettings, std::make_unique<INISettingsObject>(FS::PathCombine(m_stagingPath, "instance.cfg")), m_stagingPath);
                copy.setName(name());
                copy.regenerateUuid();  // a shortcut starts the instance with this id
                copy.setShortcuts({});  // those of the other launcher are not ours to remove
                return emitSucceeded();
            }
            downloadFiles(m_instance.get());
        });
        m_copying = true;
        setAbortable(true);
        worker->start();
    }

   private:
    QVariantMap m_item;
    std::unique_ptr<MinecraftInstance> m_instance;
    std::shared_ptr<Copy> m_copy = std::make_shared<Copy>();
    bool m_copying = false;
};
#endif  // FOREIGN_SCAN_ONLY
}  // namespace ForeignInstances
