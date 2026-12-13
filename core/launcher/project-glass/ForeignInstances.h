// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThread>
#include <QVariantList>
#include <QVariantMap>
#include "PgTranslate.h"
#include <atomic>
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
inline QVariantMap describe(QVariantMap item)
{
    const QString game = item.value("gameDir").toString();
    item["mods"] = countEntries(game + "/mods", { "*.jar" }, QDir::Files);
    item["worlds"] = countEntries(game + "/saves", {}, QDir::Dirs);
    return item;
}

// ---- Official launcher layout (also HMCL, PCL) ----
inline QVariantMap versionFolder(const QString& minecraftRoot, const QString& folder)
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
    return describe({ { "source", "Minecraft" }, { "name", name }, { "game", game }, { "loader", loader.isEmpty() ? QString("Vanilla") : loader },
                      { "loaderVersion", loaderVersion }, { "path", folder }, { "gameDir", isolated ? folder : minecraftRoot }, { "kind", "create" } });
}
inline QVariantList minecraftFolder(const QString& root)
{
    QVariantList found;
    for (const auto& dir : QDir(root + "/versions").entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        auto item = versionFolder(root, dir.absoluteFilePath());
        if (!item.isEmpty()) found << item;
    }
    return found;
}

// ---- MultiMC, PolyMC, Prism and other forks ----
inline QVariantMap multiMcInstance(const QString& folder)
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
    QString name = dir.dirName();
    QFile cfg(dir.filePath("instance.cfg"));
    if (cfg.open(QIODevice::ReadOnly))
        for (const auto& line : QString::fromUtf8(cfg.readAll()).split('\n'))
            if (line.startsWith("name=")) name = line.mid(5).trimmed();
    const QString gameDir = dir.exists(".minecraft") ? dir.filePath(".minecraft") : dir.filePath("minecraft");
    return describe({ { "source", "MultiMC" }, { "name", name }, { "game", game }, { "loader", loader }, { "loaderVersion", loaderVersion },
                      { "path", folder }, { "gameDir", gameDir }, { "kind", "copy" } });
}

// ---- CurseForge app ----
inline QVariantMap curseForgeInstance(const QString& folder)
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
    return describe({ { "source", "CurseForge" }, { "name", o.value("name").toString(QFileInfo(folder).fileName()) }, { "game", game },
                      { "loader", loader }, { "loaderVersion", loaderVersion }, { "path", folder }, { "gameDir", folder }, { "kind", "create" } });
}

// Whatever a chosen folder holds: a .minecraft, one of its version folders, a
// MultiMC instance or instances folder, a CurseForge instance or Instances folder.
inline QVariantList scanFolder(const QString& folder, const QString& ownInstances)
{
    QVariantList found;
    const QDir dir(folder);
    auto own = [&ownInstances](const QString& path) {
        return !ownInstances.isEmpty() && QDir::cleanPath(QFileInfo(path).absolutePath()).compare(QDir::cleanPath(ownInstances), Qt::CaseInsensitive) == 0;
    };
    if (dir.exists("versions")) found << minecraftFolder(folder);
    if (dir.exists(".minecraft/versions")) found << minecraftFolder(dir.filePath(".minecraft"));
    if (QFileInfo(folder).dir().dirName() == "versions") {
        auto item = versionFolder(QFileInfo(folder).dir().absolutePath() + "/..", folder);
        if (!item.isEmpty()) { item["gameDir"] = QDir::cleanPath(item.value("gameDir").toString()); found << item; }
    }
    if (auto item = multiMcInstance(folder); !item.isEmpty() && !own(folder)) found << item;
    if (auto item = curseForgeInstance(folder); !item.isEmpty()) found << item;
    if (found.isEmpty())
        for (const auto& child : dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            if (own(child.absoluteFilePath())) continue;
            if (auto item = multiMcInstance(child.absoluteFilePath()); !item.isEmpty()) found << item;
            else if (auto cf = curseForgeInstance(child.absoluteFilePath()); !cf.isEmpty()) found << cf;
        }
    return found;
}

// The usual places of other launchers' data on this computer.
inline QVariantList findInstalled(const QString& ownInstances)
{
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
        if (QDir(root).exists("versions")) found << minecraftFolder(root);
    const QStringList multiMc{ QDir(appData).filePath("PolyMC/instances"), QDir(appData).filePath("MultiMC/instances"),
                               QDir(appData).filePath("PrismLauncher/instances"), QDir(home).filePath(".local/share/PrismLauncher/instances"),
                               QDir(home).filePath("Library/Application Support/PrismLauncher/instances") };
    for (const auto& root : multiMc) {
        if (!QDir(root).exists() || QDir::cleanPath(root).compare(QDir::cleanPath(ownInstances), Qt::CaseInsensitive) == 0) continue;
        for (const auto& child : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name))
            if (auto item = multiMcInstance(child.absoluteFilePath()); !item.isEmpty()) found << item;
    }
    for (const auto& root : { QDir(home).filePath("curseforge/minecraft/Instances"), QDir(home).filePath("Documents/curseforge/minecraft/Instances"),
                              QDir(home).filePath("Documents/Curse/Minecraft/Instances") })
        for (const auto& child : QDir(root).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name))
            if (auto item = curseForgeInstance(child.absoluteFilePath()); !item.isEmpty()) found << item;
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
inline bool copyGameFolder(const QString& from, const QString& to, const std::atomic_bool& stop, bool versionFolder)
{
    const QDir source(from);
    QDirIterator it(from, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        if (stop) return false;
        const QString path = it.next();
        const QString relative = source.relativeFilePath(path);
        if (skipped(relative)) continue;
        if (versionFolder && relative.endsWith(".json") && !relative.contains('/')) continue;
        const QString target = QDir(to).filePath(relative);
        QDir().mkpath(QFileInfo(target).absolutePath());
        QFile::remove(target);
        if (!QFile::copy(path, target)) return false;
    }
    return true;
}

// Through InstanceList::wrapInstanceTask, like the other instance creations.
#ifndef FOREIGN_SCAN_ONLY
class ImportTask final : public InstanceTask {
   public:
    // Not abortable while copying (the worker uses this task); the game file
    // download after it is, through InstanceTask.
    explicit ImportTask(QVariantMap item) : m_item(std::move(item)) {}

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
        auto* worker = QThread::create([this, from, to, kind, versionFolder] {
            m_copied = kind == "copy" ? FS::copy(from, to)() : copyGameFolder(from, to, m_stop, versionFolder);
        });
        QObject::connect(worker, &QThread::finished, this, [this, worker, kind] {
            worker->deleteLater();
            if (!m_copied) { emitFailed(pgTr("Could not copy the game folder.")); return; }
            if (kind == "copy") {
                // The copy keeps the source's name unless it is renamed here.
                MinecraftInstance copy(m_globalSettings, std::make_unique<INISettingsObject>(FS::PathCombine(m_stagingPath, "instance.cfg")), m_stagingPath);
                copy.setName(name());
                emitSucceeded();
                return;
            }
            downloadFiles(m_instance.get());
        });
        worker->start();
    }

   private:
    QVariantMap m_item;
    std::unique_ptr<MinecraftInstance> m_instance;
    std::atomic_bool m_stop{ false };
    bool m_copied = false;
};
#endif  // FOREIGN_SCAN_ONLY
}  // namespace ForeignInstances
