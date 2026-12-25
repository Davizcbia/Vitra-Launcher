// SPDX-License-Identifier: GPL-3.0-only
#include "BatchInstall.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThreadPool>

#include "Application.h"
#include "ModrinthInstallTask.h"
#include "FolderRead.h"
#include "ModScan.h"
#include "RemoteJar.h"
#include "PgTranslate.h"
#include "ResourceDownloadTask.h"
#include "minecraft/PackProfile.h"
#include "minecraft/mod/ModFolderModel.h"
#include "modplatform/flame/FlameAPI.h"
#include "modplatform/modrinth/ModrinthAPI.h"
#include "net/ApiRequest.h"
#include "net/ChecksumValidator.h"
#include "net/RawHeaderProxy.h"
#include "settings/SettingsObject.h"

namespace {
constexpr int AtOnce = 5;          // files at a time
constexpr int StepsEach = 12;      // how far one goes back
constexpr int StepsAll = 60;

const ResourceAPI& api(ModPlatform::ResourceProvider provider)
{
    if (provider == ModPlatform::ResourceProvider::FLAME)
        return FlameAPI::get();
    return ModrinthAPI::get();
}

QCryptographicHash::Algorithm algorithm(const QString& type)
{
    return type == "sha512" ? QCryptographicHash::Sha512 : type == "md5" ? QCryptographicHash::Md5 : QCryptographicHash::Sha1;
}

bool matches(const QString& path, const QString& type, const QString& hash)
{
    QFile file(path);
    QCryptographicHash sum(algorithm(type));
    return file.open(QIODevice::ReadOnly) && sum.addData(&file) && QString::fromLatin1(sum.result().toHex()).compare(hash, Qt::CaseInsensitive) == 0;
}

// Work that would hold up the interface; `done` is called there, unless `owner` is gone.
template <typename Work, typename Done>
void aside(QObject* owner, Work work, Done done)
{
    QPointer<QObject> guard(owner);
    QThreadPool::globalInstance()->start([guard, work = std::move(work), done = std::move(done)]() mutable {
        auto result = work();
        QMetaObject::invokeMethod(qApp, [guard, done = std::move(done), result = std::move(result)]() mutable { if (guard) done(std::move(result)); }, Qt::QueuedConnection);
    });
}
}  // namespace

bool BatchInstallTask::Entry::mod() const { return pack->resourceType == ModPlatform::ResourceType::Mod; }

BatchInstallTask::BatchInstallTask(MinecraftInstance* instance, QList<Wanted> wanted, QString loader, QMap<QString, QString> fixed, bool findFitting, bool addNeeded)
    : m_instance(instance), m_loader(std::move(loader)), m_fixed(std::move(fixed)), m_fit(findFitting), m_addNeeded(addNeeded)
{
    for (auto& one : wanted) {
        auto entry = std::make_shared<Entry>();
        entry->pack = one.pack;
        entry->folder = one.folder;
        if (one.version) {
            entry->versions = { *one.version };
            entry->installed = one.installed;
            entry->chosen = entry->listed = one.fixed;
        }
        m_entries << entry;
    }
    m_look.setInterval(1000);
    connect(&m_look, &QTimer::timeout, this, &BatchInstallTask::lookInDownloads);
    // Progress comes hundreds of times a second.
    m_tell.setSingleShot(true);
    m_tell.setInterval(50);
    connect(&m_tell, &QTimer::timeout, this, &BatchInstallTask::rowsChanged);
}

BatchInstallTask::~BatchInstallTask() = default;

QString BatchInstallTask::keyOf(const ModPlatform::IndexedPack& pack)
{
    return (pack.provider == ModPlatform::ResourceProvider::FLAME ? QStringLiteral("CurseForge:") : QStringLiteral("Modrinth:")) + pack.addonId.toString();
}

QVariantList BatchInstallTask::rows() const
{
    QVariantList rows;
    for (const auto& e : m_entries) {
        const bool known = !e->versions.isEmpty();
        const QString number = known ? (e->version().versionNumber.isEmpty() ? e->version().version : e->version().versionNumber) : QString();
        rows << QVariantMap{ { "key", keyOf(*e->pack) }, { "name", e->pack->name }, { "icon", e->pack->logoUrl }, { "version", e->state == "kept" ? QString() : number }, { "phase", e->state },
                             { "note", e->note }, { "progress", e->progress }, { "needed", e->needed }, { "offline", e->offline } };
    }
    return rows;
}

QList<BatchInstallTask::Item> BatchInstallTask::alive() const
{
    QList<Item> out;
    for (const auto& e : m_entries)
        if (!e->gone())
            out << e;
    return out;
}

BatchInstallTask::Item BatchInstallTask::find(const QString& key) const
{
    for (const auto& e : m_entries)
        if (keyOf(*e->pack) == key)
            return e;
    return {};
}

void BatchInstallTask::changed()
{
    double sum = 0;
    const auto items = alive();
    for (const auto& e : items)
        sum += e->file.isEmpty() ? e->progress : 1;
    setProgress(qint64(items.isEmpty() ? 0 : 1000 * sum / double(items.size())), 1000);
    if (!m_tell.isActive())
        m_tell.start();
}

void BatchInstallTask::set(const Item& entry, const QString& state, const QString& note)
{
    entry->state = state;
    if (!note.isNull())
        entry->note = note;
    changed();
}

void BatchInstallTask::run(const Task::Ptr& task)
{
    m_tasks << task;
    // Not kept past its end; it may be the sender, so not deleted at once either.
    connect(task.get(), &Task::finished, this, [this, raw = task.get()] {
        QTimer::singleShot(0, this, [this, raw] { m_tasks.removeIf([raw](const Task::Ptr& t) { return t.get() == raw; }); });
    });
    task->start();
}

bool BatchInstallTask::abort()
{
    if (m_placing)
        return false;
    m_over = true;
    ++m_run;
    m_look.stop();
    const auto tasks = m_tasks;
    for (const auto& task : tasks)
        if (task->isRunning() && task->canAbort())
            task->abort();
    emitAborted();
    return true;
}

// ---- versions

void BatchInstallTask::executeTask()
{
    setStatus(pgTr("Looking for versions…"));
    // What was broken off long ago.
    aside(this, [folder = QDir::current().absoluteFilePath("cache/downloads")] {
        const auto old = QDateTime::currentDateTime().addDays(-3);
        for (const auto& file : QDir(folder).entryInfoList(QDir::Files))
            if (file.lastModified() < old)
                QFile::remove(file.absoluteFilePath());
        return true;
    }, [](bool) {});
    loadFolders([this] { lookForVersions(); });
}

// The lists of what is installed are made when they are first wanted, on another thread. Without them
// every required mod would count as missing, and an old file would not be found to be taken away.
void BatchInstallTask::loadFolders(std::function<void()> done)
{
    QList<ResourceFolderModel*> folders;
    for (const auto& e : m_entries)
        if (e->folder && !folders.contains(e->folder.data()))
            folders << e->folder.data();
    // What a mod requires can only be told with the list of mods.
    auto left = std::make_shared<int>(int(folders.size()));
    for (auto* folder : folders)
        connect(folder, &ResourceFolderModel::updateFinished, this, [this, folder, left, done] {
            whenRead(folder, this, [this, left, done] {
                if (--*left == 0 && !m_over)
                    done();
            });
        }, Qt::SingleShotConnection);
    for (auto* folder : folders)
        folder->update();
    if (folders.isEmpty())
        done();
}

void BatchInstallTask::lookForVersions()
{
    m_open = 1;
    const auto after = [this] {
        if (--m_open == 0 && !m_over)
            findNeeds();
    };
    for (const auto& entry : m_entries) {
        // An update has its newest version; the others are asked for when it does not fit.
        if (!entry->versions.isEmpty())
            continue;
        ++m_open;
        set(entry, "finding");
        list(entry, [this, entry, after] {
            if (entry->versions.isEmpty())
                set(entry, "failed", !entry->note.isEmpty() ? entry->note : pgTr("No version of %1 works with %2. Choose another instance or project.").arg(entry->pack->name, entry->mod() ? m_loader + ' ' + m_fixed.value("minecraft") : "Minecraft " + m_fixed.value("minecraft")));
            after();
        });
    }
    after();
}

void BatchInstallTask::list(const Item& entry, std::function<void()> done)
{
    auto* profile = m_instance ? m_instance->getPackProfile() : nullptr;
    if (!profile) {
        done();
        return;
    }
    const QString game = m_fixed.value("minecraft");
    const auto loaders = profile->getSupportedModLoaders();
    ResourceAPI::VersionSearchArgs args{ .pack = entry->pack,
                                         .mcVersions = std::vector<Version>{ Version(game) },
                                         .loaders = entry->mod() ? loaders : std::nullopt,
                                         .resourceType = entry->pack->resourceType,
                                         .includeChangelog = false,
                                         .includeBlocked = true };
    ResourceAPI::Callback<QVector<ModPlatform::IndexedVersion>> answer;
    answer.onSucceed = [this, entry, game, loaders](QVector<ModPlatform::IndexedVersion>& all) {
        if (m_over)
            return;
        QList<ModPlatform::IndexedVersion> finished, others;
        // One that starts at a finished version takes no beta on its way back.
        const bool betas = entry->versions.isEmpty() || entry->version().versionType != ModPlatform::IndexedVersionType::Release;
        for (const auto& v : all) {
            if (entry->installed.isValid() && v.fileId == entry->installed)
                break;  // newest first: from here on it would be a step back
            if (!betas && v.versionType != ModPlatform::IndexedVersionType::Release)
                continue;
            if (!v.mcVersion.contains(game) || (entry->mod() && (!loaders || !v.loaders || !v.loaders.testAnyFlags(*loaders))) || v.hash.isEmpty())
                continue;
            (v.versionType == ModPlatform::IndexedVersionType::Release ? finished : others) << v;
        }
        entry->versions = finished + others;
    };
    answer.onFail = [entry](const QString& reason, int) { entry->note = reason.isEmpty() ? pgTr("Download failed") : reason; entry->offline = true; };
    auto task = api(entry->pack->provider).getProjectVersions(args, answer);
    if (!task) {
        done();
        return;
    }
    if (auto* job = dynamic_cast<NetJob*>(task.get()))
        job->setAskRetry(false);
    connect(task.get(), &Task::finished, this, [this, entry, done = std::move(done)] {
        entry->listed = true;
        if (!m_over)
            done();
    });
    run(task);
}

// ---- required mods

void BatchInstallTask::findNeeds()
{
    if (m_over)
        return;
    const auto items = alive();
    if (items.isEmpty()) {
        finish();
        return;
    }
    QList<std::shared_ptr<GetModDependenciesTask::PackDependency>> selected;
    ModFolderModel* folder = nullptr;
    for (const auto& e : items)
        if (e->mod() && !e->needed) {
            selected << std::make_shared<GetModDependenciesTask::PackDependency>(e->pack, e->version());
            folder = qobject_cast<ModFolderModel*>(e->folder.data());
        }
    if (!folder || !m_instance) {
        // Skipped was what required them.
        m_entries.removeIf([](const Item& e) { return e->needed; });
        findAddresses();
        return;
    }
    setStatus(pgTr("Looking for required mods…"));
    auto needs = makeShared<GetModDependenciesTask>(m_instance, folder, selected);
    connect(needs.get(), &Task::finished, this, [this, needs = needs.get(), folder] {
        if (m_over)
            return;
        const auto found = needs->getDependecies();
        // One that could not be asked for ends the search: the others are not known then either.
        QStringList unknown;
        for (const auto& dep : found)
            if (dep->version.hash.isEmpty() && !(dep->pack && m_there.contains(keyOf(*dep->pack))))
                unknown << (dep->pack && !dep->pack->name.isEmpty() ? dep->pack->name : dep->dependency.addonId.toString());
        if (m_addNeeded && (!needs->wasSuccessful() || !unknown.isEmpty())) {
            stop(pgTr("The mods it requires could not be looked up, so nothing was installed: %1").arg(unknown.isEmpty() ? needs->failReason() : unknown.join(", ")));
            return;
        }
        m_warnings = needs->warnings();
        m_warnings.removeDuplicates();
        QList<Item> now;
        QStringList required;
        m_leftOut.clear();
        for (const auto& dep : found) {
            if (!m_addNeeded) {
                m_leftOut << (dep->pack && !dep->pack->name.isEmpty() ? dep->pack->name : dep->dependency.addonId.toString());
                continue;
            }
            if (!dep->pack || dep->version.hash.isEmpty() || m_there.contains(keyOf(*dep->pack)))
                continue;
            required << keyOf(*dep->pack);
            auto entry = find(keyOf(*dep->pack));
            if (entry && !entry->gone()) {
                now << entry;  // where it has got to stays
                continue;
            }
            if (entry)
                continue;  // it was tried
            entry = std::make_shared<Entry>();
            entry->pack = dep->pack;
            entry->pack->resourceType = ModPlatform::ResourceType::Mod;
            if (entry->pack->slug.isEmpty())
                entry->pack->slug = entry->pack->addonId.toString();
            entry->folder = folder;
            entry->versions = { dep->version };
            entry->needed = true;
            m_entries << entry;
            now << entry;
        }
        // Also one that failed, once nothing asks for it any more.
        m_entries.removeIf([&](const Item& e) { return e->needed && !now.contains(e) && !(e->gone() && required.contains(keyOf(*e->pack))); });
        findAddresses();
    });
    run(needs);
}

QString BatchInstallTask::missing() const
{
    QStringList lines = m_warnings;
    // One that was put there by hand has no record of the project it is from.
    const auto plain = [](const QString& name) { return QString(name).remove(QRegularExpression(QStringLiteral("[^\\p{L}\\p{N}]"))).toLower(); };
    QStringList leftOut;
    for (const auto& name : m_leftOut)
        if (std::none_of(m_installed.begin(), m_installed.end(), [&](const ModScan::JarInfo& jar) { return plain(jar.name) == plain(name); }))
            leftOut << name;
    if (!leftOut.isEmpty())
        lines.prepend(pgTr("Also needed, not installed: %1").arg(leftOut.join(", ")));
    if (m_shaderless)
        lines << pgTr("Shaders are only shown with a mod such as Iris. This instance has none.");
    return lines.join('\n');
}

// ---- files

void BatchInstallTask::findAddresses()
{
    if (m_over)
        return;
    QStringList hashes;
    for (const auto& e : alive())
        if (e->file.isEmpty() && e->state != "manual" && e->version().downloadUrl.isEmpty() && e->version().hashType == "sha1")
            hashes << e->version().hash;
    if (hashes.isEmpty()) {
        fetch();
        return;
    }
    // The author has turned off downloads by other programs on CurseForge. Often the very same
    // file is on Modrinth, put there by the author.
    auto [task, response] = ModrinthAPI::currentVersions(hashes, "sha1");
    connect(task.get(), &Task::finished, this, [this, response] {
        if (m_over)
            return;
        const auto found = QJsonDocument::fromJson(*response).object();
        for (const auto& e : alive()) {
            auto& version = e->versions[e->at];
            if (!version.downloadUrl.isEmpty())
                continue;
            for (const auto& f : found.value(version.hash).toObject().value("files").toArray())
                if (f.toObject().value("hashes").toObject().value("sha1").toString().compare(version.hash, Qt::CaseInsensitive) == 0)
                    version.downloadUrl = f.toObject().value("url").toString();
        }
        fetch();
    });
    run(task);
}

QString BatchInstallTask::stagePath(const ModPlatform::IndexedVersion& version) const
{
    return QDir::current().absoluteFilePath("cache/downloads/" + version.hash.left(40) + '.' + QFileInfo(version.fileName).suffix());
}

void BatchInstallTask::fetch()
{
    setStatus(pgTr("Downloading…"));
    m_queue.clear();
    m_open = 0;
    for (const auto& e : alive()) {
        if (!e->file.isEmpty() || e->state == "downloading")
            continue;
        if (e->version().downloadUrl.isEmpty()) {
            if (e->state != "manual") {
                m_seen.clear();  // This one may have been passed over for another version of it.
                set(e, "manual", pgTr("The author only allows this file to be downloaded from CurseForge’s website."));
            }
            continue;
        }
        if (!ModrinthInstallTask::validFile(e->version())) {
            set(e, "failed", pgTr("The selected release has invalid download metadata or no checksum."));
            continue;
        }
        m_queue << e;
    }
    QDir::current().mkpath("cache/downloads");
    ++m_run;
    for (int i = 0; i < AtOnce; ++i)
        fetchNext();
    fetched();
}

void BatchInstallTask::fetchNext()
{
    if (m_queue.isEmpty() || m_over)
        return;
    const auto entry = m_queue.takeFirst();
    const auto version = entry->version();
    const auto path = stagePath(version);
    ++m_open;
    entry->progress = 0;
    set(entry, "downloading");
    const auto after = [this, entry, path, round = m_run](const QString& error) {
        if (m_over || round != m_run)
            return;
        --m_open;
        if (error.isNull()) {
            entry->file = path;
            entry->read = false;
            set(entry, "checking");
        } else if (!entry->gone()) {
            set(entry, "failed", error);
        }
        fetchNext();
        fetched();
    };
    // Left from a try that was broken off.
    aside(this, [path, version] { return matches(path, version.hashType, version.hash); }, [this, entry, version, path, after, round = m_run](bool there) {
        if (m_over || round != m_run)
            return;
        if (there) {
            after({});
            return;
        }
        auto job = makeShared<NetJob>(entry->pack->name, APPLICATION->network());
        job->setAskRetry(false);
        auto action = Net::ApiRequest::makeFile(version.downloadUrl, path);
        action->addValidator(new Net::ChecksumValidator(algorithm(version.hashType), version.hash));
        job->addNetAction(action);
        connect(job.get(), &Task::progress, this, [this, entry](qint64 done, qint64 all) {
            entry->progress = all > 0 ? double(done) / double(all) : 0;
            changed();
        });
        connect(job.get(), &Task::succeeded, this, [after] { after({}); });
        connect(job.get(), &Task::failed, this, [after](const QString& reason) { after(reason.isEmpty() ? pgTr("Download failed") : reason); });
        run(job);
    });
}

void BatchInstallTask::fetched()
{
    if (m_open > 0 || !m_queue.isEmpty() || m_over)
        return;
    const auto items = alive();
    if (items.isEmpty()) {
        finish();
        return;
    }
    const bool manual = std::any_of(items.begin(), items.end(), [](const Item& e) { return e->state == "manual"; });
    m_waits = manual;
    if (manual) {
        setStatus(pgTr("Waiting for files from the browser…"));
        if (!m_look.isActive()) {
            m_look.start();
            lookInDownloads();
        }
        changed();
        return;
    }
    m_look.stop();
    check();
}

// The browser's download, whatever name it gave the file. It is copied, not moved.
void BatchInstallTask::lookInDownloads()
{
    if (m_looking || m_over)
        return;
    QString folder = APPLICATION->settings()->get("DownloadsDir").toString();
    if (folder.isEmpty())
        folder = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    struct Ask { QString key, type, hash, name, to; };
    QList<Ask> asks;
    for (const auto& e : alive())
        if (e->state == "manual")
            asks << Ask{ keyOf(*e->pack), e->version().hashType, e->version().hash, QFileInfo(e->version().fileName).completeBaseName().toLower(), stagePath(e->version()) };
    if (asks.isEmpty())
        return;
    m_looking = true;
    aside(this, [folder, asks, seen = m_seen]() mutable {
        QStringList found;
        const auto files = QDir(folder).entryInfoList({ "*.jar", "*.zip" }, QDir::Files, QDir::Time);
        const auto recent = QDateTime::currentDateTime().addDays(-1);
        for (const auto& file : files) {
            const auto stamp = ModScan::cacheKey(file);
            const auto name = file.fileName().toLower();
            const bool named = std::any_of(asks.begin(), asks.end(), [&name](const Ask& a) { return name.startsWith(a.name); });
            if (seen.contains(stamp) || (!named && file.lastModified() < recent))
                continue;
            // One that is still being written, or held by a virus scanner, is looked at again.
            bool looked = QFile(file.absoluteFilePath()).open(QIODevice::ReadOnly);
            for (const auto& a : asks)
                if (!found.contains(a.key) && matches(file.absoluteFilePath(), a.type, a.hash)) {
                    QFile::remove(a.to);
                    if (QFile::copy(file.absoluteFilePath(), a.to))
                        found << a.key;
                    else
                        looked = false;
                }
            if (looked)
                seen << stamp;
        }
        return std::pair(found, seen);
    }, [this](const std::pair<QStringList, QSet<QString>>& result) {
        m_looking = false;
        if (m_over)
            return;
        m_seen = result.second;
        for (const auto& key : result.first)
            if (const auto e = find(key); e && e->state == "manual") {
                e->file = stagePath(e->version());
                e->read = false;
                set(e, "checking", "");
            }
        if (!result.first.isEmpty())
            fetched();
    });
}

// ---- check

void BatchInstallTask::check()
{
    m_waits = false;
    const auto items = alive();
    if (!m_instance || std::none_of(items.begin(), items.end(), [](const Item& e) { return e->mod(); })) {
        place();
        return;
    }
    setStatus(pgTr("Checking compatibility…"));
    QList<std::pair<QString, QString>> jars;  // key, file
    for (const auto& e : items)
        if (e->mod() && !e->read)
            jars << std::pair(keyOf(*e->pack), e->file);
    struct Result { QHash<QString, ModScan::JarInfo> read, known; QList<ModScan::JarInfo> installed; };
    aside(this, [jars, known = m_jars, folder = m_instance->modsRoot()] {
        Result r;
        for (const auto& [key, file] : jars)
            r.read.insert(key, ModScan::readJar(QFileInfo(file)));
        r.known = known;
        r.installed = ModScan::scan(folder, r.known);
        return r;
    }, [this](const Result& r) {
        if (m_over)
            return;
        for (auto it = r.read.begin(); it != r.read.end(); ++it)
            if (const auto e = find(it.key())) {
                e->jar = *it;
                e->read = true;
            }
        m_jars = r.known;
        compare(r.installed);
    });
}

void BatchInstallTask::compare(const QList<ModScan::JarInfo>& all)
{
    // The same mod twice: from both sites, or a required one that is there under another name.
    QStringList ids;
    for (const auto& e : alive())
        if (e->mod() && !e->needed && !e->jar.id.isEmpty()) {
            if (ids.contains(e->jar.id))
                m_entries.removeOne(e);
            else
                ids << e->jar.id;
        }
    QStringList there;
    for (const auto& jar : all)
        there << jar.id;
    m_entries.removeIf([&](const Item& e) {
        if (!e->needed || e->gone() || e->jar.id.isEmpty() || (!ids.contains(e->jar.id) && !there.contains(e->jar.id)))
            return false;
        // Asked for again in every round otherwise.
        m_there.insert(keyOf(*e->pack));
        QFile::remove(e->file);
        return true;
    });
    // One that two mods require, each from its own site.
    for (const auto& e : alive())
        if (e->mod() && e->needed && !e->jar.id.isEmpty()) {
            if (ids.contains(e->jar.id)) {
                m_there.insert(keyOf(*e->pack));
                m_entries.removeOne(e);
            } else {
                ids << e->jar.id;
            }
        }
    // What a new one takes the place of does not count. One that was put there by hand, or came from
    // the other site, is not taken away with it: that is done here.
    QList<ModScan::JarInfo> installed, chosen;
    m_replaced.clear();
    for (const auto& jar : all) {
        if (jar.id.isEmpty() || !ids.contains(jar.id)) {
            installed << jar;
            continue;
        }
        for (const auto& e : alive())
            if (e->mod() && e->jar.id == jar.id && jar.file != e->version().fileName)
                m_replaced[keyOf(*e->pack)] << jar.file;
    }
    m_installed = installed;
    if (!m_fit || m_anyway) {
        place();
        return;
    }
    QList<Item> items;
    for (const auto& e : alive())
        if (e->mod()) {
            items << e;
            chosen << e->jar;
        }
    const auto clashes = ModSolver::clashes(installed, chosen, m_loader, m_fixed);
    if (clashes.isEmpty()) {
        place();
        return;
    }
    const auto can = [&](int i) {
        const auto& e = items[i];
        return !e->chosen && e->steps < StepsEach && m_steps < StepsAll && (!e->listed || e->at + 1 < e->versions.size());
    };
    const auto sentence = [](const ModSolver::Clash& c) {
        const QString other = c.otherId == "minecraft" ? "Minecraft " + c.have : c.other == ModSolver::Fixed ? pgTr("this loader version (%1)").arg(c.have) : c.otherName + ' ' + c.have;
        return pgTr("%1 does not work with %2").arg(c.ownerName, other);
    };
    QHash<int, QString> back;
    for (const auto& clash : clashes)
        if (const int i = ModSolver::goesBack(clash, can); i >= 0 && !back.contains(i))
            back.insert(i, sentence(clash));
    if (back.isEmpty()) {
        // An update that fits in no version is left out; what is there runs as it did.
        bool kept = false;
        for (const auto& clash : clashes)
            for (const int i : { clash.other, clash.owner })
                if (i >= 0 && items[i]->installed.isValid() && !items[i]->gone()) {
                    set(items[i], "kept", pgTr("%1, so the installed version stays").arg(sentence(clash)));
                    kept = true;
                    break;
                }
        if (kept) {
            findNeeds();
            return;
        }
        // Nothing left to try: the user decides.
        for (const auto& e : items)
            set(e, "ready");
        for (const auto& clash : clashes) {
            QString text = sentence(clash);
            if (clash.other == ModSolver::Fixed && clash.otherId != "minecraft" && clash.way == ModVersions::Fit::TooOld)
                text = pgTr("%1 needs a newer version of the mod loader (now %2)").arg(clash.ownerName, clash.have);
            for (const int i : { clash.owner, clash.other })
                if (i >= 0)
                    set(items[i], "clash", text);
        }
        m_waits = true;
        setStatus(pgTr("Some of these do not work together"));
        changed();
        return;
    }
    // Everything that is in the way goes back one version, then all of it is looked at again.
    m_open = 1;
    const auto after = [this] {
        if (--m_open == 0 && !m_over)
            findNeeds();
    };
    for (auto it = back.begin(); it != back.end(); ++it) {
        const auto e = items[it.key()];
        ++m_steps;
        ++e->steps;
        ++m_open;
        const auto step = [this, e, note = it.value(), after] {
            stepBack(e, note);
            settle(e, after);
        };
        if (e->listed) {
            step();
            continue;
        }
        // A required mod came with its newest version only.
        const auto had = e->version();
        list(e, [this, e, had, step, after] {
            qsizetype at = -1;
            for (qsizetype i = 0; i < e->versions.size(); ++i)
                if (e->versions[i].fileId == had.fileId)
                    at = i;
            if (at < 0) {
                e->versions.prepend(had);
                at = 0;
            }
            e->at = int(at);
            step();
        });
    }
    after();
}

void BatchInstallTask::stepBack(const Item& e, const QString& why)
{
    if (e->at + 1 >= e->versions.size())
        return;
    ++e->at;
    e->file.clear();
    e->read = false;
    e->progress = 0;
    set(e, "finding", pgTr("%1, so an earlier version is used").arg(why));
}

// Goes on back until the version says that it fits, before any of them is downloaded. What is said in
// jars inside the jar is not seen here: the whole file is looked at once it is there (compare).
void BatchInstallTask::settle(const Item& entry, std::function<void()> done)
{
    glance(entry, [this, entry, done = std::move(done)](std::optional<ModScan::JarInfo> jar) mutable {
        if (m_over)
            return;
        if (!jar || jar->id != entry->jar.id) {
            done();
            return;
        }
        entry->jar = *jar;
        QList<ModScan::JarInfo> chosen;
        int at = -1;
        for (const auto& e : alive())
            if (e->mod()) {
                if (e == entry)
                    at = int(chosen.size());
                chosen << e->jar;
            }
        for (const auto& clash : ModSolver::clashes(m_installed, chosen, m_loader, m_fixed))
            if (at >= 0 && entry->steps < StepsEach && m_steps < StepsAll && entry->at + 1 < entry->versions.size() && ModSolver::goesBack(clash, [at](int i) { return i == at; }) == at) {
                ++m_steps;
                ++entry->steps;
                const QString note = entry->note;
                stepBack(entry, {});
                entry->note = note;  // The first reason is the one that counts.
                settle(entry, std::move(done));
                return;
            }
        done();
    });
}

void BatchInstallTask::glance(const Item& entry, std::function<void(std::optional<ModScan::JarInfo>)> done)
{
    const QString url = entry->version().downloadUrl;
    const qint64 size = entry->version().fileSize;
    // A small one is as quick to download.
    if (url.isEmpty() || size < 4 * RemoteJar::Tail) {
        done({});
        return;
    }
    // One part of the file; empty when the server does not give parts.
    const auto part = [this, url](const QByteArray& range, std::function<void(const QByteArray&)> then) {
        auto job = makeShared<NetJob>(QStringLiteral("Jar metadata"), APPLICATION->network());
        job->setAskRetry(false);
        auto [action, response] = Net::ApiRequest::makeByteArray(url);
        action->addHeaderProxy(std::make_unique<Net::RawHeaderProxy>(QList<Net::HeaderPair>{ { "Range", "bytes=" + range } }));
        job->addNetAction(action);
        connect(job.get(), &Task::finished, this, [this, response, raw = job.get(), then = std::move(then)] {
            if (!m_over)
                then(raw->wasSuccessful() ? *response : QByteArray());
        });
        run(job);
    };
    const auto wanted = [](const QString& name) { return ModScan::metadataEntry(name); };
    const auto read = [wanted, file = entry->version().fileName, done](const QByteArray& zip) {
        ModScan::JarInfo info;
        info.file = file;
        ModScan::readMetadata(ModScan::readEntries({}, &zip, wanted), info, nullptr);
        done(info.metadata() ? std::optional(info) : std::nullopt);
    };
    // From the end by its size: "the last bytes" is not something every server knows.
    part(QByteArray::number(size - RemoteJar::Tail) + '-' + QByteArray::number(size - 1), [part, wanted, read, done](const QByteArray& tail) {
        quint32 offset = 0, size = 0;
        if (tail.size() > RemoteJar::Tail) {  // the whole file
            read(tail);
            return;
        }
        if (!RemoteJar::table(tail, &offset, &size)) {
            done({});
            return;
        }
        const auto files = [part, wanted, read, done](const QByteArray& table) {
            const auto entries = RemoteJar::entries(table, wanted);
            if (entries.isEmpty()) {
                done({});
                return;
            }
            auto parts = std::make_shared<QList<QByteArray>>(entries.size());
            auto left = std::make_shared<int>(int(entries.size()));
            for (qsizetype i = 0; i < entries.size(); ++i)
                part(QByteArray::number(entries[i].offset) + '-' + QByteArray::number(entries[i].offset + RemoteJar::reach(entries[i]) - 1), [=](const QByteArray& data) {
                    (*parts)[i] = data;
                    if (--*left)
                        return;
                    const auto zip = RemoteJar::pack(entries, *parts);
                    if (zip.isEmpty())
                        done({});
                    else
                        read(zip);
                });
        };
        // The table is often in what is there already.
        const auto end = tail.lastIndexOf(QByteArray("PK\x05\x06", 4));
        if (end >= qsizetype(size))
            files(tail.mid(end - qsizetype(size), size));
        else
            part(QByteArray::number(offset) + '-' + QByteArray::number(qint64(offset) + size - 1), files);
    });
}

void BatchInstallTask::skip(const QString& key)
{
    const auto entry = find(key);
    if (!m_waits || !entry || m_over)
        return;
    const bool wasManual = entry->state == "manual";
    m_entries.removeOne(entry);
    m_there.clear();  // It may have been the one that stood in for a required mod.
    for (const auto& e : alive())
        if (e->state == "clash")
            set(e, "checking", "");
        else if (e->state == "ready")
            set(e, "checking");
    changed();
    if (std::none_of(m_entries.begin(), m_entries.end(), [](const Item& e) { return !e->gone() && !e->needed; })) {
        // The last one.
        abort();
        return;
    }
    if (wasManual && std::any_of(m_entries.begin(), m_entries.end(), [](const Item& e) { return e->state == "manual"; }))
        return;
    m_waits = false;
    m_look.stop();
    findNeeds();
}

void BatchInstallTask::installAnyway()
{
    if (!m_waits || m_over || std::any_of(m_entries.begin(), m_entries.end(), [](const Item& e) { return e->state == "manual"; }))
        return;
    m_anyway = true;
    check();
}

QString BatchInstallTask::page(const QString& key) const
{
    const auto e = find(key);
    if (!e || e->versions.isEmpty())
        return {};
    const char* section = e->pack->resourceType == ModPlatform::ResourceType::ResourcePack ? "texture-packs" : e->pack->resourceType == ModPlatform::ResourceType::ShaderPack ? "shaders" : "mc-mods";
    // Its download begins by itself on this page.
    return QStringLiteral("https://www.curseforge.com/minecraft/%1/%2/download/%3").arg(QLatin1String(section), e->pack->slug.isEmpty() ? e->pack->addonId.toString() : e->pack->slug, e->version().fileId.toString());
}

// ---- into the instance

void BatchInstallTask::place()
{
    if (m_over)
        return;
    m_waits = false;
    const auto going = alive();
    if (std::any_of(going.begin(), going.end(), [](const Item& e) { return e->pack->resourceType == ModPlatform::ResourceType::ShaderPack; }) && m_instance) {
        static const QRegularExpression shows(QStringLiteral("iris|oculus|optifine|optifabric|canvas"), QRegularExpression::CaseInsensitiveOption);
        m_shaderless = QDir(m_instance->modsRoot()).entryList({ "*.jar" }, QDir::Files).filter(shows).isEmpty()
            && std::none_of(going.begin(), going.end(), [](const Item& e) { return e->mod() && shows.match(e->version().fileName).hasMatch(); });
    }
    // Without what it requires a mod would stop the game.
    for (const auto& e : m_entries)
        if (e->needed && e->gone()) {
            stop(e->pack->name + ": " + e->note);
            return;
        }
    if (!m_instance || m_instance->isRunning()) {
        stop(pgTr("The target instance is unavailable or running."));
        return;
    }
    // Not while files come and go: a list made half way would take a mod without its record, or a
    // record without its mod, for a leftover. finish() makes them again.
    for (const auto& e : m_entries)
        if (e->folder)
            e->folder->stopWatching();
    m_placing = true;
    emit abortStatusChanged(false);
    setStatus(pgTr("Installing…"));
    // Required ones first.
    m_queue.clear();
    for (const bool needed : { true, false })
        for (const auto& e : alive())
            if (e->needed == needed)
                m_queue << e;
    placeNext();
}

void BatchInstallTask::placeNext()
{
    if (m_queue.isEmpty()) {
        finish();
        return;
    }
    const auto e = m_queue.takeFirst();
    if (!e->folder) {
        set(e, "failed", pgTr("The target instance is unavailable or running."));
        placeNext();
        return;
    }
    set(e, "placing");
    auto task = makeShared<ResourceDownloadTask>(e->pack, e->version(), e->folder.data(), true, e->needed ? QStringLiteral("dependency") : QStringLiteral("standalone"), QString(), e->file);
    connect(task.get(), &Task::succeeded, this, [this, e] {
        set(e, "done");
        for (const auto& name : m_replaced.value(keyOf(*e->pack))) {
            const QString old = e->folder ? e->folder->dir().filePath(name) : QString();
            if (!old.isEmpty() && QFile::exists(old) && name != e->version().fileName) {
                QFile::remove(old + ".disabled");
                if (!QFile::rename(old, old + ".disabled"))
                    m_warnings << pgTr("%1 is there twice now: remove the old file %2.").arg(e->pack->name, name);
            }
        }
    });
    connect(task.get(), &Task::failed, this, [this, e](const QString& reason) { set(e, "failed", reason); });
    connect(task.get(), &Task::finished, this, [this] { QTimer::singleShot(0, this, &BatchInstallTask::placeNext); });
    run(task);
}

void BatchInstallTask::dropFiles()
{
    for (const auto& e : m_entries)
        if (!e->file.isEmpty())
            QFile::remove(e->file);
}

// Nothing was placed: every row says why.
void BatchInstallTask::stop(const QString& reason)
{
    m_over = true;
    m_look.stop();
    for (const auto& e : alive())
        set(e, "failed", reason);
    emit rowsChanged();
    emitFailed(reason);
}

void BatchInstallTask::finish()
{
    m_over = true;
    m_look.stop();
    QStringList failed;
    int done = 0;
    for (const auto& e : m_entries) {
        if (e->state == "done" || e->state == "kept")
            ++done;
        else
            failed << e->pack->name + (e->note.isEmpty() ? QString() : ": " + e->note);
        if (e->folder)
            e->folder->startWatching();
    }
    dropFiles();
    emit rowsChanged();
    if (!m_warnings.isEmpty())
        qWarning() << "Batch install: required mods:" << m_warnings;
    if (done == 0 || !failed.isEmpty()) {
        emitFailed(failed.join('\n'));
        return;
    }
    if (!m_warnings.isEmpty())
        logWarning(pgTr("Dependencies could not be fully resolved: %1").arg(m_warnings.join('\n')));
    emitSucceeded();
}
