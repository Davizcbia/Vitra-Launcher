// SPDX-License-Identifier: GPL-3.0-only
#pragma once

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMessageAuthenticationCode>
#include <QNetworkAccessManager>
#include <QNetworkAddressEntry>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QPointer>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSet>
#include <QTcpServer>
#include <QTcpSocket>
#include <QThread>
#include <QTimer>
#include <QUdpSocket>
#include <QUuid>
#include <QVariantMap>
#include <atomic>
#include <functional>
#include <memory>
#include <optional>
#include <utility>
#include "Application.h"
#include "BuildConfig.h"
#include "InstanceBackground.h"
#include "InstanceListFile.h"
#include "PgTranslate.h"
#include "SyncFiles.h"
#include "minecraft/MinecraftInstance.h"
#include "minecraft/MinecraftLoadAndCheck.h"
#include "minecraft/PackProfile.h"
#include "modplatform/helpers/HashUtils.h"
#include "net/DownloadMirror.h"
#include "tasks/SequentialTask.h"

// Shares an instance's content list with another computer on the same network:
// game components plus, for each mod, resource pack and shader pack, a public
// download address and its SHA-512. The sharer looks each file up on Modrinth by
// SHA-512, then on CurseForge by fingerprint. The receiving side downloads the
// files itself from the official CDNs and verifies them, so it needs no API key.
//
// A file neither site offers is marked "direct": the receiver may take it from
// the sharer over TCP. That is code from another computer instead of from a
// site, so it happens only if the receiver turns it on for this sync, after
// seeing the file names.
//
// Protocol: the receiver broadcasts a hash of the PIN over UDP and the sharer
// answers with its TCP port. Over TCP the sharer sends a nonce, the receiver
// answers HMAC-SHA256(PIN, nonce), and the sharer sends the manifest with an
// HMAC over the nonce and manifest, showing that it holds the PIN too, plus a
// ticket for direct files. Each direct file is one more connection: nonce, then
// "file <id> <HMAC(ticket, nonce|id)>". Five wrong answers end the share.
// A six-digit PIN keeps out mistakes and casual neighbours, not someone set on
// attacking the network: its hashes can be searched offline.
//
// A receiver without a target instance gets a new one: the core installs the
// shared game and loader, then the content downloads into it.
//
// The same list goes into a file for a friend elsewhere (InstanceListFile.h): prepareList and
// writeList, openList. There is no computer to take a file from then, so what neither site has
// is missing, until the receiver has it from the friend and gives it (giveFiles, by SHA-512).
//
// The instance changes only once everything has arrived. What changes then is written to a
// journal first (SyncFiles.h), and a sync that was cut off is undone at the next start.
class InstanceSync final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(QString pin READ pin NOTIFY changed)
    Q_PROPERTY(int secondsLeft READ secondsLeft NOTIFY changed)
    Q_PROPERTY(QString address READ address NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    Q_PROPERTY(QVariantMap preview READ preview NOTIFY changed)
    Q_PROPERTY(int completed READ completed NOTIFY changed)
    Q_PROPERTY(int total READ total NOTIFY changed)
    Q_PROPERTY(QStringList failures READ failures NOTIFY changed)
    // Of an opened list: [{name, page (CurseForge's, or ""), given}]
    Q_PROPERTY(QVariantList missing READ missing NOTIFY changed)
   public:
    using Resolver = std::function<MinecraftInstance*(const QString&)>;
    // game version, loader name ("Vanilla", "Fabric"…), loader version, instance name
    using Creator = std::function<bool(const QString&, const QString&, const QString&, const QString&)>;
    // Set from outside: whether the instance is being started, copied or installed just now.
    std::function<bool(const QString&)> busy;
    explicit InstanceSync(Application* app, Resolver resolver, Creator creator, QObject* parent = nullptr)
        : QObject(parent), m_app(app), m_resolver(std::move(resolver)), m_creator(std::move(creator))
    {
        m_tick.setInterval(1000);
        connect(&m_tick, &QTimer::timeout, this, [this] {
            if (--m_secondsLeft <= 0) {
                stopServing();
                setState("expired", pgTr("This code has expired."));
            } else
                emit changed();
        });
        connect(&m_server, &QTcpServer::newConnection, this, &InstanceSync::acceptClient);
        connect(&m_discovery, &QUdpSocket::readyRead, this, &InstanceSync::answerDiscovery);
        // While the instances, the network and the interface still exist. What cannot be
        // undone now stays in the journal.
        connect(app, &QCoreApplication::aboutToQuit, this, [this] {
            cancel();
            leaveToNextStart();
        });
        undoCutOffSyncs();
    }
    ~InstanceSync() override
    {
        *m_stop = true;
        for (auto* worker : std::as_const(m_workers))
            if (worker->wait(3000)) delete worker;
    }

    QString state() const { return m_state; }
    QString pin() const { return m_pin; }
    int secondsLeft() const { return m_secondsLeft; }
    QString address() const { return m_address; }
    QString message() const { return m_message; }
    QVariantMap preview() const { return m_preview; }
    int completed() const { return m_completed; }
    int total() const { return m_downloads.size(); }
    QStringList failures() const { return m_failures; }
    QVariantList missing() const
    {
        QVariantList list;
        for (const auto& file : m_downloads)
            if (file.missing) list.append(QVariantMap{ { "name", file.name }, { "page", file.page }, { "given", !file.localPath.isEmpty() } });
        return list;
    }
    // Once: what was undone at this start, or empty.
    Q_INVOKABLE QString takeNotice() { return std::exchange(m_notice, QString()); }

    // ---- Sharing side ----
    // kinds: any of "mods", "resourcepacks", "shaderpacks", "background". Game
    // versions always go along. background: the card picture (file URL or path),
    // sent from this computer like a direct file when "background" is chosen.
    // placement: JSON of how the picture sits on the card (CardArtwork).
    Q_INVOKABLE void startShare(const QString& key, int minutes, bool singleUse, const QStringList& kinds, const QString& background = QString(),
                                const QString& placement = QString())
    {
        cancel();
        if (m_state == "error") return;
        const QUrl backgroundUrl(background);
        m_shareBackground = !kinds.contains("background") || background.isEmpty() ? QString()
                            : backgroundUrl.isLocalFile() ? backgroundUrl.toLocalFile() : background;
        auto* instance = m_resolver(key);
        if (!instance) return setState("error", pgTr("Instance unavailable. Refresh the list."));
        m_singleUse = singleUse;
        m_lifetime = qBound(1, minutes, 30) * 60;
        setState("preparing", pgTr("Reading the instance…"));
        auto folders = contentFolders(instance);
        for (const auto& kind : folders.keys())
            if (!kinds.contains(kind)) folders.remove(kind);
        Share share;
        share.components = sharedComponents(instance->instanceRoot());
        share.kinds = kinds;
        share.name = instance->name();
        const auto sits = cleanPlacement(QJsonDocument::fromJson(placement.toUtf8()).object());
        runAsync(
            [share, folders, picture = m_shareBackground, sits, stop = m_stop]() mutable {
                share.files = scan(folders, *stop);
                share.background = sharedPicture(picture, sits, *stop);
                return share;
            },
            [this](const Share& share) { lookUpDownloads(share); });
    }

    // ---- A list as a file ----
    // Reads the instance and looks its files up: state "listed", with what is in it as preview.
    Q_INVOKABLE void prepareList(const QString& key)
    {
        cancel();
        if (m_state == "error") return;
        auto* instance = m_resolver(key);
        if (!instance) return setState("error", pgTr("Instance unavailable. Refresh the list."));
        m_forFile = true;
        setState("preparing", pgTr("Reading the instance…"));
        const auto folders = contentFolders(instance);
        Share share;
        share.components = sharedComponents(instance->instanceRoot());
        share.kinds = folders.keys();
        share.name = instance->name();
        runAsync(
            [share, folders, stop = m_stop]() mutable {
                share.files = scan(folders, *stop);
                return share;
            },
            [this](const Share& share) { lookUpDownloads(share); });
    }
    Q_INVOKABLE void writeList(const QUrl& target, const QStringList& kinds)
    {
        if (m_state != "listed" && m_state != "saved") return;
        const auto chosen = [&kinds](const QJsonArray& entries) {
            QJsonArray list;
            for (const auto& entry : entries)
                if (kinds.contains(entry.toObject().value("kind").toString())) list.append(entry);
            return list;
        };
        auto list = m_manifest;
        const auto files = chosen(list.value("files").toArray()), folders = chosen(list.value("unavailable").toArray());
        list.insert("files", files);
        list.insert("unavailable", folders);
        list.insert("kinds", QJsonArray::fromStringList(kinds));
        QStringList versions, missing;
        for (const auto& component : list.value("components").toArray())
            versions << componentName(component.toObject()) + " " + component.toObject().value("version").toString();
        for (const auto& entry : files)
            if (!entry.toObject().contains("url")) missing << entry.toObject().value("name").toString();
        for (const auto& entry : folders) missing << entry.toObject().value("name").toString();
        QStringList about{ pgTr("An instance list of Vitra Launcher. Drop this file on the launcher and it creates the same instance."),
                           versions.join(", "), pgTr("%1 files to download").arg(files.size() + folders.size() - missing.size()) };
        if (!missing.isEmpty()) about << pgTr("Not available for download: %1").arg(missing.join(", "));
        if (InstanceListFile::write(target, list, about)) setState("saved", QString());
        else setState("listed", pgTr("The list could not be saved there."));
    }
    Q_INVOKABLE bool isList(const QUrl& url) const { return InstanceListFile::is(url); }
    // An empty key makes a new instance of it.
    Q_INVOKABLE void openList(const QString& key, const QUrl& url)
    {
        cancel();
        if (m_state == "error") return;
        QString problem;
        const auto list = InstanceListFile::read(url, problem);
        if (!problem.isEmpty()) return setState("error", problem);
        m_targetKey = key;
        m_createNew = key.isEmpty();
        m_fromFile = true;
        receiveManifest(list);
    }
    // Files the user has from elsewhere. Which one of the missing it is, its content tells.
    Q_INVOKABLE void giveFiles(const QList<QUrl>& urls)
    {
        if (m_state != "review") return;
        QStringList paths;
        for (const auto& url : urls)
            if (url.isLocalFile() && QFileInfo(url.toLocalFile()).isFile()) paths << url.toLocalFile();
        runAsync(
            [paths, stop = m_stop] {
                QHash<QString, QString> hashes;
                for (const auto& path : paths) hashes.insert(path, SyncFiles::fileHash(path, *stop));
                return hashes;
            },
            [this](const QHash<QString, QString>& hashes) {
                if (m_state != "review") return;
                QStringList strange;
                for (auto it = hashes.begin(); it != hashes.end(); ++it) {
                    bool wanted = false;
                    for (auto& file : m_downloads)
                        if (file.missing && file.sha512 == it.value()) {
                            file.localPath = it.key();
                            wanted = true;
                        }
                    if (!wanted) strange << QFileInfo(it.key()).fileName();
                }
                setState("review", strange.isEmpty() ? QString() : pgTr("Not one of the missing files, or another version: %1").arg(strange.join(", ")));
            });
    }
    // The downloads that failed, once more; the others are here already. False: that is not what went wrong.
    Q_INVOKABLE bool retry()
    {
        if (m_state != "error" || m_failures.isEmpty() || !m_journal || !changeable(m_resolver(m_targetKey))) return false;
        m_failures.clear();
        m_next = m_active = 0;
        m_completed = int(std::count_if(m_downloads.cbegin(), m_downloads.cend(), [](const Download& file) { return file.ok; }));
        for (auto& file : m_downloads) file.sourceResolved = false;
        setState("downloading", pgTr("Downloading…"));
        pump();
        return true;
    }

    // ---- Receiving side ----
    // A code is the six digits, or digits@host:port where broadcasts don't arrive.
    // An empty key creates a new instance from the share.
    Q_INVOKABLE void connectCode(const QString& key, const QString& code)
    {
        cancel();
        if (m_state == "error") return;
        m_targetKey = key;
        m_createNew = key.isEmpty();
        const auto match = QRegularExpression(QStringLiteral("^(\\d{6})(?:@([^:\\s]+):(\\d{1,5}))?$")).match(code.trimmed());
        if (!match.hasMatch()) return setState("error", pgTr("Enter the 6-digit code shown on the other computer."));
        m_pin = match.captured(1);
        setState("connecting", pgTr("Looking for the other computer…"));
        if (!match.captured(2).isEmpty()) return connectTo(match.captured(2), quint16(match.captured(3).toUInt()));
        discover();
    }
    // The sharer chose the content; the receiver only decides about the versions.
    Q_INVOKABLE void apply(bool syncVersions, bool allowDirect = false)
    {
        // A background is a decoded picture, not a program: it needs no consent.
        if (m_state == "review" && !allowDirect)
            m_downloads.removeIf([](const Download& file) { return file.direct && file.kind != "background"; });
        if (m_state == "review")
            m_downloads.removeIf([this](const Download& file) {
                const bool without = file.missing && file.localPath.isEmpty();
                if (without) m_leftOut << file.name;
                return without;
            });
        if (m_state == "review" && m_createNew) return createInstance();
        auto* instance = m_resolver(m_targetKey);
        if (m_state != "review" || !changeable(instance)) return setState("error", pgTr("Stop the instance before syncing."));
        m_componentChanges = m_componentChanges && syncVersions;
        startDownloads(instance);
    }
    // From the core, once the new instance and its game files are in place.
    void instanceCreated(const QString& key)
    {
        if (m_state != "creating") return;
        auto* instance = m_resolver(key);
        if (!instance) return setState("error", pgTr("Instance unavailable. Refresh the list."));
        m_targetKey = key;
        m_createNew = false;
        const auto folders = contentFolders(instance);
        for (auto& file : m_downloads)
            file.folder = file.kind == "background" ? InstanceBackground::folder(instance->instanceRoot()) : folders.value(file.kind);
        const auto mine = componentMap(sharedComponents(instance->instanceRoot()));
        const auto theirs = componentMap(m_manifest.value("components").toArray());
        m_componentChanges = false;
        for (auto it = theirs.begin(); it != theirs.end(); ++it)
            if (mine.value(it.key()).first != it.value().first) m_componentChanges = true;
        startDownloads(instance);
    }
    void creationFailed(const QString& reason)
    {
        if (m_state == "creating") setState("error", reason);
    }
    void startDownloads(MinecraftInstance* instance)
    {
        m_root = instance->instanceRoot();
        m_completed = 0;
        m_active = 0;
        m_next = 0;
        m_failures.clear();
        m_tempDir = QDir(m_root).filePath(SyncFiles::TempPrefix + QUuid::createUuid().toString(QUuid::WithoutBraces));
        removeOldDownloads(m_root);
        m_journal = std::make_shared<SyncFiles::Journal>();
        if (!m_journal->begin(m_app->dataRoot(), m_tempDir) || !QDir().mkpath(m_tempDir)) {
            endJournal();
            return setState("error", pgTr("Cannot create the sync download folder."));
        }
        setState("downloading", pgTr("Downloading…"));
        pump();
    }
    Q_INVOKABLE void cancel()
    {
        ++m_run;
        *m_stop = true;
        m_stop = std::make_shared<std::atomic_bool>(false);
        stopServing();
        if (m_gameFiles) m_gameFiles->abort();
        m_gameFiles.reset();
        // The instance was deleted meanwhile, or its drive is gone.
        if (unfinished() && !QFileInfo::exists(m_root)) leaveToNextStart();
        QStringList problems{ restoreComponents() };
        if (!m_transaction.rollback()) problems << m_transaction.error;
        problems.removeAll(QString());
        m_finder.reset();
        m_client.reset();
        for (auto& reply : m_replies)
            if (reply) reply->abort();
        m_replies.clear();
        for (auto& socket : m_peers)
            if (socket) socket->abort();
        m_peers.clear();
        m_direct.clear();
        m_ticket.clear();
        m_peerHost.clear();
        endJournal();
        m_pin.clear();
        m_address.clear();
        m_preview.clear();
        m_downloads.clear();
        m_moves.clear();
        m_renames.clear();
        m_failures.clear();
        m_leftOut.clear();
        m_forFile = m_fromFile = false;
        m_completed = 0;
        setState(problems.isEmpty() ? "idle" : "error", problems.join('\n'));
    }

   signals:
    void changed();
    // A shared card background was placed in the instance (file URL), with its
    // placement on the card (JSON: fit, scale, x, y, color).
    void backgroundReceived(const QString& key, const QString& url, const QString& placement);

   private:
    struct LocalFile {
        QString kind, name, path, sha512;
        bool enabled = true;
        bool directory = false;
        qint64 size = 0;
        QString url;  // from the folder's .index metadata, then the sites
        QString version;
        QString page;         // CurseForge's, where its author allows downloads only there
        qint64 projectId = 0, fileId = 0;
        bool listed = false;  // a site knows this file: no need to ask the next one
    };
    struct Share {
        QList<LocalFile> files;
        QJsonArray components;
        QStringList kinds;
        QString name;
        QJsonObject background;    // the card picture's size, sha512, type and placement; empty: none
        bool unreachable = false;  // a site did not answer, so its files count as direct
    };
    struct Download {
        QString kind, folder, name, url, sha512;
        bool enabled = true;
        qint64 size = 0;
        QString tempPath;
        QString replaces;  // existing file to back up once this one is verified
        bool ok = false;
        bool direct = false;  // from the sharer, not from a site
        int directId = -1;
        bool missing = false;  // no site has it: only from a file the user gives
        QString page, localPath;
        // Download source setting: the address actually requested (mirror or
        // official) and the other one, tried once after a failure. url stays
        // the official address.
        QString fetchUrl, fallbackUrl;
        bool sourceResolved = false;
    };

    static constexpr quint16 DiscoveryPort = 47821;
    static constexpr qint64 MaxLine = 16 * 1024 * 1024;
    static constexpr qint64 MaxDirectFile = qint64(2) * 1024 * 1024 * 1024;
    static constexpr int MinecraftGameId = 432;

    void setState(const QString& state, const QString& message)
    {
        m_state = state;
        m_message = message;
        emit changed();
    }
    // `done` is left out when the sync has been cancelled meanwhile.
    template <class Work, class Done>
    void runAsync(Work work, Done done)
    {
        auto result = std::make_shared<decltype(work())>();
        auto* thread = QThread::create([work, result]() mutable { *result = work(); });
        m_workers.insert(thread);
        connect(thread, &QThread::finished, this, [this, result, done, thread, run = m_run] {
            m_workers.remove(thread);
            thread->deleteLater();
            if (run == m_run) done(*result);
        });
        thread->start();
    }
    void undoCutOffSyncs()
    {
        const auto undone = SyncFiles::Journal::recover(m_app->dataRoot());
        if (!undone.tempFolders.isEmpty())
            runAsync([folders = undone.tempFolders] {
                for (const auto& folder : folders) SyncFiles::Journal::removeTemp(folder);
                return true;
            }, [](bool) {});
        if (undone.roots.isEmpty()) return;
        QStringList names;
        for (const auto& root : undone.roots) names << QFileInfo(root).fileName();
        m_notice = (undone.failures.isEmpty() ? pgTr("A sync of %1 was cut off when the launcher closed. The instance is back as it was before.")
                                              : pgTr("A sync of %1 was cut off when the launcher closed, and not everything could be put back. This is tried again at the next start."))
                       .arg(names.join(", "));
        if (!undone.failures.isEmpty()) m_notice += "\n" + undone.failures.join('\n');
        qWarning().noquote() << "Sync:" << m_notice;
    }
    // Downloads of syncs that were cut off before there was a journal; one under way is newer.
    void removeOldDownloads(const QString& root)
    {
        runAsync([root] {
            const auto limit = QDateTime::currentDateTime().addDays(-1);
            for (const auto& folder : QDir(root).entryInfoList({ SyncFiles::TempPrefix + QString("*") }, QDir::Dirs | QDir::Hidden))
                if (folder.lastModified() < limit) SyncFiles::Journal::removeTemp(folder.filePath());
            return true;
        }, [](bool) {});
    }
    bool changeable(const MinecraftInstance* instance) const { return instance && !instance->isRunning() && !(busy && busy(m_targetKey)); }
    // Something could not be put back yet.
    bool unfinished() const { return !m_componentBackup.isEmpty() || !m_transaction.pending().isEmpty(); }
    // The journal's file stays as it is.
    void leaveToNextStart()
    {
        m_componentBackup.clear();
        m_transaction.commit();
        m_journal.reset();
    }
    // The downloads and the journal go on a worker thread. Both stay while something is still
    // to be undone, for the next cancel or the next start.
    void endJournal()
    {
        if (unfinished()) return;
        m_tempDir.clear();
        if (!m_journal) return;
        m_journal->settle();
        runAsync([journal = std::exchange(m_journal, nullptr)] {
            journal->close();
            return true;
        }, [](bool) {});
    }
    static QMap<QString, QString> contentFolders(MinecraftInstance* instance)
    {
        return { { "mods", instance->modsRoot() }, { "resourcepacks", instance->resourcePacksDir() }, { "shaderpacks", instance->shaderPacksDir() } };
    }
    static QString activeName(const QString& name)
    {
        return name.endsWith(".disabled", Qt::CaseInsensitive) ? name.chopped(9) : name;
    }
    // Prism's download metadata, for files Modrinth doesn't know by hash.
    static QHash<QString, QString> indexedUrls(const QString& folder)
    {
        QHash<QString, QString> urls;
        const QDir index(QDir(folder).filePath(".index"));
        for (const auto& entry : index.entryInfoList({ "*.pw.toml" }, QDir::Files)) {
            QFile file(entry.filePath());
            if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) continue;
            const QString text = QString::fromUtf8(file.readAll());
            static const QRegularExpression filename(QStringLiteral("^filename\\s*=\\s*[\"'](.+)[\"']\\s*$"), QRegularExpression::MultilineOption);
            static const QRegularExpression url(QStringLiteral("^url\\s*=\\s*[\"'](.+)[\"']\\s*$"), QRegularExpression::MultilineOption);
            static const QRegularExpression fileId(QStringLiteral("^file-id\\s*=\\s*(\\d+)\\s*$"), QRegularExpression::MultilineOption);
            const QString name = filename.match(text).captured(1);
            if (name.isEmpty()) continue;
            QString address = url.match(text).captured(1);
            const qint64 id = fileId.match(text).captured(1).toLongLong();
            if (address.isEmpty() && id > 0)
                address = QStringLiteral("https://edge.forgecdn.net/files/%1/%2/%3").arg(id / 1000).arg(id % 1000).arg(QString::fromUtf8(QUrl::toPercentEncoding(name)));
            if (!address.isEmpty()) urls.insert(name, address);
        }
        return urls;
    }
    static QList<LocalFile> scan(const QMap<QString, QString>& folders, const std::atomic_bool& stop)
    {
        QList<LocalFile> files;
        for (auto folder = folders.begin(); folder != folders.end(); ++folder) {
            const auto urls = indexedUrls(folder.value());
            for (const auto& entry : QDir(folder.value()).entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot)) {
                if (stop) return files;
                const QString name = activeName(entry.fileName());
                const QString extension = QFileInfo(name).suffix().toLower();
                if (name.startsWith('.')) continue;  // .index and the like: a program's own notes
                if (!entry.isDir() && extension != "jar" && extension != "litemod" && extension != "zip") continue;
                LocalFile file;
                file.kind = folder.key();
                file.name = name;
                file.path = entry.filePath();
                file.enabled = name == entry.fileName();
                file.directory = entry.isDir();
                file.size = entry.size();
                file.url = urls.value(name);
                if (!file.directory) file.sha512 = SyncFiles::fileHash(entry.filePath(), stop);
                files.append(file);
            }
        }
        return files;
    }
    static QJsonArray sharedComponents(const QString& root)
    {
        QJsonArray list;
        QFile file(QDir(root).filePath("mmc-pack.json"));
        if (!file.open(QIODevice::ReadOnly)) return list;
        for (const auto& value : QJsonDocument::fromJson(file.readAll()).object().value("components").toArray()) {
            const auto component = value.toObject();
            if (component.value("dependencyOnly").toBool()) continue;
            list.append(QJsonObject{ { "uid", component.value("uid") }, { "version", component.value("version") }, { "name", component.value("cachedName") } });
        }
        return list;
    }

    // An instance that never ran has no names in its list yet.
    static QString componentName(const QJsonObject& component)
    {
        static const QHash<QString, QString> known{ { "net.minecraft", "Minecraft" }, { "net.fabricmc.fabric-loader", "Fabric Loader" }, { "org.quiltmc.quilt-loader", "Quilt Loader" },
                                                    { "net.minecraftforge", "Forge" }, { "net.neoforged", "NeoForge" } };
        const QString uid = component.value("uid").toString(), name = component.value("name").toString();
        return name.isEmpty() ? known.value(uid, uid) : name;
    }
    static QJsonObject sharedPicture(const QString& path, const QJsonObject& placement, const std::atomic_bool& stop)
    {
        const QString type = path.isEmpty() ? QString() : InstanceBackground::imageType(path);
        const QString hash = type.isEmpty() ? QString() : SyncFiles::fileHash(path, stop);
        if (hash.isEmpty()) return {};
        return { { "size", QFileInfo(path).size() }, { "sha512", hash }, { "type", type }, { "placement", placement } };
    }

    static QNetworkRequest apiRequest(const QString& url)
    {
        QNetworkRequest request{ QUrl(url) };
        request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        request.setRawHeader("User-Agent", BuildConfig.USER_AGENT.toUtf8());
        request.setTransferTimeout(20000);
        return request;
    }
    // Once more after a failure; done(false, {}) when that fails too.
    void ask(const QNetworkRequest& request, const QJsonObject& body, std::function<void(bool, const QJsonObject&)> done, bool again = true)
    {
        auto* reply = m_app->network()->post(request, QJsonDocument(body).toJson(QJsonDocument::Compact));
        m_replies.append(reply);
        connect(reply, &QNetworkReply::finished, this, [this, reply, run = m_run, request, body, done, again] {
            reply->deleteLater();
            if (run != m_run) return;
            m_replies.removeAll(reply);
            if (reply->error() == QNetworkReply::NoError) return done(true, QJsonDocument::fromJson(reply->readAll()).object());
            qWarning().noquote() << "Sync:" << request.url().host() << "-" << reply->errorString();
            if (!again) return done(false, {});
            QTimer::singleShot(2000, this, [this, run, request, body, done] {
                if (run == m_run) ask(request, body, done, false);
            });
        });
    }
    void lookUpDownloads(const Share& share)
    {
        setState("preparing", pgTr("Finding download addresses…"));
        QJsonArray hashes;
        for (const auto& file : share.files)
            if (!file.sha512.isEmpty()) hashes.append(file.sha512);
        if (hashes.isEmpty()) return publish(share);
        ask(apiRequest(QStringLiteral("https://api.modrinth.com/v2/version_files")), { { "hashes", hashes }, { "algorithm", "sha512" } },
            [this, share](bool answered, const QJsonObject& found) {
                auto resolved = share;
                resolved.unreachable = !answered;
                for (auto& file : resolved.files) {
                    const auto version = found.value(file.sha512).toObject();
                    for (const auto& candidate : version.value("files").toArray()) {
                        const auto object = candidate.toObject();
                        if (object.value("hashes").toObject().value("sha512").toString() == file.sha512) file.url = object.value("url").toString();
                    }
                    file.version = version.value("version_number").toString();
                    file.listed = !version.isEmpty();
                }
                lookUpCurseForge(resolved);
            });
    }
    // What Modrinth doesn't have, by CurseForge's own file fingerprint.
    void lookUpCurseForge(const Share& share)
    {
        QStringList paths;
        for (const auto& file : share.files)
            if (!file.listed && !file.sha512.isEmpty()) paths.append(file.path);
        const QString key = m_app->getFlameAPIKey();
        if (paths.isEmpty() || key.isEmpty()) return publish(share);
        setState("preparing", pgTr("Looking on CurseForge…"));
        runAsync(
            [paths, stop = m_stop] {
                QHash<QString, qint64> fingerprints;
                for (const auto& path : paths) {
                    QFile file(path);
                    if (!*stop && file.open(QIODevice::ReadOnly)) fingerprints.insert(path, Hashing::hash(&file, Hashing::Algorithm::Murmur2).toLongLong());
                }
                return fingerprints;
            },
            [this, share, key](const QHash<QString, qint64>& fingerprints) {
                QJsonArray list;
                for (const auto fingerprint : fingerprints) list.append(fingerprint);
                auto request = apiRequest(BuildConfig.FLAME_BASE_URL + QStringLiteral("/fingerprints/%1").arg(MinecraftGameId));
                request.setRawHeader("x-api-key", key.toUtf8());
                ask(request, { { "fingerprints", list } }, [this, share, fingerprints, key](bool answered, const QJsonObject& reply) {
                    QHash<qint64, QJsonObject> found;
                    for (const auto& value : reply.value("data").toObject().value("exactMatches").toArray()) {
                        const auto file = value.toObject().value("file").toObject();
                        found.insert(file.value("fileFingerprint").toInteger(), file);
                    }
                    auto resolved = share;
                    resolved.unreachable = resolved.unreachable || !answered;
                    for (auto& file : resolved.files) {
                        const auto match = found.constFind(fingerprints.value(file.path, -1));
                        if (file.listed || match == found.cend()) continue;
                        // An empty address is the author's refusal of third-party
                        // downloads, whatever an older .index entry says.
                        file.url = match->value("downloadUrl").toString();
                        file.version = match->value("displayName").toString();
                        if (file.url.isEmpty()) {
                            file.projectId = match->value("modId").toInteger();
                            file.fileId = match->value("id").toInteger();
                        }
                        file.listed = true;
                    }
                    if (m_forFile) return lookUpPages(resolved, key);
                    publish(resolved);
                });
            });
    }
    // Where the files can be had by hand whose authors want that: the page of this very version.
    void lookUpPages(const Share& share, const QString& key)
    {
        QJsonArray ids;
        for (const auto& file : share.files)
            if (file.projectId && !ids.contains(file.projectId)) ids.append(file.projectId);
        if (ids.isEmpty()) return publish(share);
        auto request = apiRequest(BuildConfig.FLAME_BASE_URL + QStringLiteral("/mods"));
        request.setRawHeader("x-api-key", key.toUtf8());
        ask(request, { { "modIds", ids } }, [this, share](bool, const QJsonObject& reply) {
            QHash<qint64, QString> pages;
            for (const auto& value : reply.value("data").toArray())
                pages.insert(value.toObject().value("id").toInteger(), value.toObject().value("links").toObject().value("websiteUrl").toString());
            auto resolved = share;
            for (auto& file : resolved.files)
                if (const QString page = pages.value(file.projectId); !page.isEmpty()) file.page = InstanceListFile::page(page + QStringLiteral("/download/%1").arg(file.fileId));
            publish(resolved);
        });
    }
    void publish(const Share& share)
    {
        if (m_forFile) return offerList(share);
        QJsonArray entries, unavailable;
        for (const auto& file : share.files) {
            QJsonObject entry{ { "kind", file.kind }, { "name", file.name }, { "sha512", file.sha512 }, { "size", file.size }, { "enabled", file.enabled }, { "version", file.version } };
            // No hash: a folder, or a file that could not be read.
            if (!file.sha512.isEmpty() && !file.url.isEmpty() && allowedUrl(file.url)) {
                entry.insert("url", file.url);
            } else if (!file.sha512.isEmpty() && file.size <= MaxDirectFile) {
                entry.insert("direct", true);
                entry.insert("id", int(m_direct.size()));
                m_direct.append(file.path);
            } else {
                unavailable.append(QJsonObject{ { "kind", file.kind }, { "name", file.name } });
                continue;
            }
            entries.append(entry);
        }
        const int directFiles = int(m_direct.size());
        m_manifest = QJsonObject{ { "format", 2 }, { "name", share.name }, { "kinds", QJsonArray::fromStringList(share.kinds) }, { "components", share.components }, { "files", entries }, { "unavailable", unavailable } };
        const bool unreachable = share.unreachable && directFiles > 0;
        if (unreachable) m_manifest.insert("unreachable", true);  // Older versions ignore it.
        // The card background, served by id like a direct file.
        if (!share.background.isEmpty()) {
            auto background = share.background;
            background.insert("id", directFiles);
            m_direct.append(m_shareBackground);
            m_manifest.insert("background", background);
        }
        if (!m_direct.isEmpty()) m_ticket = QByteArray::number(QRandomGenerator::system()->generate64(), 16) + QByteArray::number(QRandomGenerator::system()->generate64(), 16);
        m_preview = QVariantMap{ { "shared", int(entries.size()) }, { "unavailableCount", int(unavailable.size()) }, { "directCount", directFiles },
                                 { "background", !share.background.isEmpty() }, { "unreachable", unreachable } };
        serve();
    }
    void offerList(const Share& share)
    {
        QJsonArray entries, folders;
        QMap<QString, QPair<int, QStringList>> kinds;  // to download, missing
        for (const auto& kind : share.kinds) kinds[kind];
        for (const auto& file : share.files) {
            auto& kind = kinds[file.kind];
            // No hash: a folder, or a file that could not be read. Its name is all there is to tell.
            if (file.sha512.isEmpty()) {
                folders.append(QJsonObject{ { "kind", file.kind }, { "name", file.name } });
                kind.second << file.name;
                continue;
            }
            QJsonObject entry{ { "kind", file.kind }, { "name", file.name }, { "sha512", file.sha512 }, { "size", file.size }, { "enabled", file.enabled }, { "version", file.version } };
            if (allowedUrl(file.url)) {
                entry.insert("url", file.url);
                ++kind.first;
            } else {
                if (!file.page.isEmpty()) entry.insert("page", file.page);
                kind.second << file.name;
            }
            entries.append(entry);
        }
        m_manifest = QJsonObject{ { "format", 2 }, { "name", share.name }, { "components", share.components }, { "files", entries }, { "unavailable", folders } };
        QVariantList plans;
        bool missing = false;
        for (auto kind = kinds.cbegin(); kind != kinds.cend(); ++kind) {
            missing = missing || !kind->second.isEmpty();
            if (kind->first || !kind->second.isEmpty()) plans.append(QVariantMap{ { "kind", kind.key() }, { "count", kind->first }, { "missing", kind->second } });
        }
        QStringList versions;
        for (const auto& component : share.components) versions << componentName(component.toObject()) + " " + component.toObject().value("version").toString();
        m_preview = QVariantMap{ { "name", sharedName() }, { "versions", versions }, { "kinds", plans }, { "unreachable", share.unreachable && missing } };
        setState("listed", QString());
    }
    void serve()
    {
        if (!m_server.listen(QHostAddress::Any)) return setState("error", pgTr("Could not start sharing on this network."));
        m_discovery.bind(QHostAddress::AnyIPv4, DiscoveryPort, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint);
        m_pin = QStringLiteral("%1").arg(QRandomGenerator::system()->bounded(1000000), 6, 10, QLatin1Char('0'));
        m_failedProofs = 0;
        m_secondsLeft = m_lifetime;
        m_address = lanAddress();
        if (!m_address.isEmpty()) m_address += QStringLiteral(":%1").arg(m_server.serverPort());
        m_tick.start();
        setState("sharing", QString());
    }
    static QString lanAddress()
    {
        for (const auto& interface : QNetworkInterface::allInterfaces()) {
            if (!(interface.flags() & QNetworkInterface::IsUp) || (interface.flags() & QNetworkInterface::IsLoopBack)) continue;
            for (const auto& entry : interface.addressEntries())
                if (entry.ip().protocol() == QAbstractSocket::IPv4Protocol && !entry.broadcast().isNull()) return entry.ip().toString();
        }
        return {};
    }
    void stopServing()
    {
        m_tick.stop();
        m_server.close();
        m_discovery.close();
        m_secondsLeft = 0;
    }
    static QByteArray discoveryToken(const QString& pin)
    {
        return QCryptographicHash::hash("vitra-sync|" + pin.toUtf8(), QCryptographicHash::Sha256).toHex();
    }
    static QByteArray proofFor(const QString& pin, const QByteArray& nonce)
    {
        return QMessageAuthenticationCode::hash(nonce, pin.toUtf8(), QCryptographicHash::Sha256).toHex();
    }
    static QByteArray sharerProof(const QString& pin, const QByteArray& nonce, const QByteArray& manifest)
    {
        const QByteArray digest = QCryptographicHash::hash(manifest, QCryptographicHash::Sha256);
        return QMessageAuthenticationCode::hash("sharer|" + nonce + "|" + digest, pin.toUtf8(), QCryptographicHash::Sha256).toHex();
    }
    static QByteArray fileProof(const QByteArray& ticket, const QByteArray& nonce, const QByteArray& id)
    {
        return QMessageAuthenticationCode::hash(nonce + "|" + id, ticket, QCryptographicHash::Sha256).toHex();
    }
    void answerDiscovery()
    {
        while (m_discovery.hasPendingDatagrams()) {
            QHostAddress sender;
            quint16 port = 0;
            QByteArray data(int(qMin<qint64>(m_discovery.pendingDatagramSize(), 256)), Qt::Uninitialized);
            m_discovery.readDatagram(data.data(), data.size(), &sender, &port);
            if (m_state == "sharing" && data == discoveryToken(m_pin))
                m_discovery.writeDatagram(QByteArray::number(m_server.serverPort()), sender, port);
        }
    }
    void acceptClient()
    {
        while (auto* socket = m_server.nextPendingConnection()) {
            const QByteArray nonce = QByteArray::number(QRandomGenerator::system()->generate64(), 16);
            connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            auto* guard = new QTimer(socket);
            guard->setSingleShot(true);
            connect(guard, &QTimer::timeout, socket, [socket] { socket->abort(); });
            guard->start(10000);
            connect(socket, &QTcpSocket::readyRead, this, [this, socket, nonce, guard] {
                if (!socket->canReadLine()) {
                    if (socket->bytesAvailable() > 256) socket->abort();
                    return;
                }
                const QByteArray line = socket->readLine().trimmed();
                if (line.startsWith("file ")) return sendFile(socket, nonce, line, guard);
                const bool accepted = m_state == "sharing" && line == proofFor(m_pin, nonce);
                if (!accepted) {
                    socket->write("{\"ok\":false}\n");
                    socket->disconnectFromHost();
                    if (m_state == "sharing" && ++m_failedProofs >= 5) {
                        stopServing();
                        setState("expired", pgTr("Too many wrong codes. Sharing has stopped."));
                    }
                    return;
                }
                const QByteArray manifest = QJsonDocument(m_manifest).toJson(QJsonDocument::Compact);
                socket->write(QJsonDocument(QJsonObject{ { "ok", true }, { "manifestText", QString::fromUtf8(manifest) },
                                                         { "proof", QString::fromLatin1(sharerProof(m_pin, nonce, manifest)) },
                                                         { "ticket", QString::fromLatin1(m_ticket) } })
                                  .toJson(QJsonDocument::Compact) + "\n");
                socket->disconnectFromHost();
                if (!m_singleUse) return;
                if (m_direct.isEmpty()) {
                    stopServing();
                    setState("expired", pgTr("The code was used and has expired."));
                } else {
                    // The code is spent, but the receiver may still ask for its files.
                    m_discovery.close();
                    setState("serving", pgTr("Code used. Keep this open until the other computer has finished syncing."));
                }
            });
            socket->write(nonce + "\n");
        }
    }

    // Only a file this share listed, by its number; a request carries no path.
    void sendFile(QTcpSocket* socket, const QByteArray& nonce, const QByteArray& line, QTimer* guard)
    {
        const auto parts = line.split(' ');
        bool valid = false;
        const int id = parts.size() == 3 ? parts[1].toInt(&valid) : -1;
        if (!valid || m_ticket.isEmpty() || id < 0 || id >= m_direct.size() || parts[2] != fileProof(m_ticket, nonce, parts[1])) return socket->abort();
        auto file = std::make_shared<QFile>(m_direct[id]);
        if (!file->open(QIODevice::ReadOnly)) return socket->abort();
        disconnect(socket, &QTcpSocket::readyRead, this, nullptr);
        socket->write("ok " + QByteArray::number(file->size()) + "\n");
        const int run = m_run;
        auto send = [this, socket, file, guard, run] {
            if (run != m_run) return socket->abort();
            guard->start(60000);
            m_secondsLeft = qMax(m_secondsLeft, 120);  // The share does not end while its files are on their way.
            while (socket->bytesToWrite() < 256 * 1024 && !file->atEnd()) {
                const QByteArray data = file->read(64 * 1024);
                if (data.isEmpty()) return socket->abort();  // A read error never reaches the end; the receiver sees a failed file.
                socket->write(data);
            }
            if (file->atEnd()) socket->disconnectFromHost();
        };
        connect(socket, &QTcpSocket::bytesWritten, socket, send);
        send();
    }

    void discover()
    {
        m_finder = std::make_unique<QUdpSocket>();
        m_finder->bind(QHostAddress::AnyIPv4, 0);
        m_probing = true;
        const int run = m_run;
        auto* finder = m_finder.get();
        connect(finder, &QUdpSocket::readyRead, this, [this, finder, run] {
            if (run != m_run) return;
            QHostAddress sender;
            QByteArray data(16, Qt::Uninitialized);
            const auto size = finder->readDatagram(data.data(), data.size(), &sender);
            const quint16 port = data.left(qMax<qint64>(size, 0)).toUShort();
            if (port && m_probing) {
                m_probing = false;
                connectTo(sender.toString(), port);
            }
        });
        sendProbe(0, run);
    }
    void sendProbe(int attempt, int run)
    {
        if (run != m_run || !m_finder || !m_probing) return;
        if (attempt >= 8) return setState("error", pgTr("No computer is sharing with this code. If both are on one network, enter the code with the address shown beside it, like 123456@192.168.1.5:50000."));
        const QByteArray token = discoveryToken(m_pin);
        m_finder->writeDatagram(token, QHostAddress::Broadcast, DiscoveryPort);
        m_finder->writeDatagram(token, QHostAddress::LocalHost, DiscoveryPort);
        for (const auto& interface : QNetworkInterface::allInterfaces())
            for (const auto& entry : interface.addressEntries())
                if (!entry.broadcast().isNull()) m_finder->writeDatagram(token, entry.broadcast(), DiscoveryPort);
        QTimer::singleShot(500, this, [this, attempt, run] { sendProbe(attempt + 1, run); });
    }
    void connectTo(const QString& host, quint16 port)
    {
        m_client = std::make_unique<QTcpSocket>();
        auto* client = m_client.get();
        const int run = m_run;
        auto stage = std::make_shared<int>(0);
        auto nonce = std::make_shared<QByteArray>();
        auto fail = [this, run](const QString& text) {
            if (run == m_run && m_state == "connecting") setState("error", text);
        };
        connect(client, &QTcpSocket::errorOccurred, this, [fail, stage] {
            if (*stage < 2) fail(pgTr("Could not reach the other computer. Check that both are on the same network and the firewall allows Vitra Launcher."));
        });
        connect(client, &QTcpSocket::readyRead, this, [this, client, stage, nonce, fail, run, host, port] {
            if (run != m_run) return;
            if (client->bytesAvailable() > MaxLine) return client->abort();
            while (client->canReadLine()) {
                const QByteArray line = client->readLine().trimmed();
                if (*stage == 0) {
                    *stage = 1;
                    *nonce = line;
                    client->write(proofFor(m_pin, line) + "\n");
                } else {
                    *stage = 2;
                    const auto reply = QJsonDocument::fromJson(line).object();
                    client->disconnectFromHost();
                    if (!reply.value("ok").toBool()) return fail(pgTr("That code is wrong or has expired."));
                    // Older versions send the list without proving they hold the PIN.
                    const QByteArray text = reply.value("manifestText").toString().toUtf8();
                    if (text.isEmpty()) return receiveManifest(reply.value("manifest").toObject());
                    if (reply.value("proof").toString().toLatin1() != sharerProof(m_pin, *nonce, text)) return fail(pgTr("The other computer did not prove it holds this code."));
                    m_ticket = reply.value("ticket").toString().toLatin1();
                    m_peerHost = host;
                    m_peerPort = port;
                    receiveManifest(QJsonDocument::fromJson(text).object());
                    return;
                }
            }
        });
        QTimer::singleShot(10000, client, [fail, stage] {
            if (*stage < 2) fail(pgTr("The other computer did not respond."));
        });
        client->connectToHost(host, port);
    }

    // Everything below handles data from another machine, so nothing is trusted:
    // only https addresses on the official CDNs, plain file names, and a hash.
    // Direct files are the one exception to the CDN rule, and only on request.
    static bool allowedUrl(const QString& text)
    {
        const QUrl url(text);
        static const QStringList hosts{ "cdn.modrinth.com", "edge.forgecdn.net", "mediafilez.forgecdn.net", "media.forgecdn.net" };
        return url.isValid() && url.scheme() == "https" && hosts.contains(url.host().toLower());
    }
    static bool allowedName(const QString& kind, const QString& name)
    {
        static const QRegularExpression plain(QStringLiteral("^[^/\\\\:*?\"<>|\\x00-\\x1f]+$"));
        if (!plain.match(name).hasMatch() || name.startsWith('.')) return false;
        const QString extension = QFileInfo(name).suffix().toLower();
        return kind == "mods" ? extension == "jar" || extension == "litemod" || extension == "zip" : (kind == "resourcepacks" || kind == "shaderpacks") && extension == "zip";
    }
    static bool validHash(const QString& hash)
    {
        static const QRegularExpression hex(QStringLiteral("^[0-9a-f]{128}$"));
        return hex.match(hash).hasMatch();
    }
    void receiveManifest(const QJsonObject& manifest)
    {
        const int format = manifest.value("format").toInt();
        if (format != 1 && format != 2) return setState("error", pgTr("The other computer runs an incompatible version."));
        if (m_createNew) {
            // Nothing local to compare; the folders are known once it exists.
            m_manifest = manifest;
            return buildPlan({}, { { "mods", QString() }, { "resourcepacks", QString() }, { "shaderpacks", QString() } }, QString());
        }
        auto* instance = m_resolver(m_targetKey);
        if (!instance) return setState("error", pgTr("Instance unavailable. Refresh the list."));
        const auto folders = contentFolders(instance);
        const QString root = instance->instanceRoot();
        m_manifest = manifest;
        setState("connecting", pgTr("Comparing with this instance…"));
        runAsync([folders, stop = m_stop] { return scan(folders, *stop); }, [this, folders, root](const QList<LocalFile>& files) { buildPlan(files, folders, root); });
    }
    void buildPlan(const QList<LocalFile>& local, const QMap<QString, QString>& folders, const QString& root)
    {
        m_downloads.clear();
        m_moves.clear();
        m_renames.clear();
        // One name can stand for two files, x.jar and x.jar.disabled, on either side.
        const auto keyOf = [](const QString& kind, const QString& name) { return kind + "/" + name.toLower(); };
        QHash<QString, QList<LocalFile>> present;
        for (const auto& file : local) present[keyOf(file.kind, file.name)].append(file);
        const auto sharedFiles = m_manifest.value("files").toArray();
        QHash<QString, int> listed;
        for (const auto& value : sharedFiles) ++listed[keyOf(value.toObject().value("kind").toString(), value.toObject().value("name").toString())];
        const auto takeExisting = [&present, &listed](const QString& key, const Download& file) -> std::optional<LocalFile> {
            auto& candidates = present[key];
            qsizetype best = -1;
            int bestScore = -1;
            for (qsizetype i = 0; i < candidates.size(); ++i) {
                const auto& candidate = candidates.at(i);
                if (listed.value(key) > 1 && candidate.enabled != file.enabled) continue;
                const int score = (candidate.sha512 == file.sha512 ? 2 : 0) + (candidate.enabled ? 1 : 0);
                if (score > bestScore) { best = i; bestScore = score; }
            }
            if (best < 0) return {};
            return candidates.takeAt(best);
        };

        // Only what the sharer included is compared: a kind left out says nothing
        // about this instance's own files.
        QStringList sharedKinds;
        for (const auto& value : m_manifest.value("kinds").toArray())
            if (folders.contains(value.toString())) sharedKinds.append(value.toString());
        struct KindPlan {
            int add = 0, replace = 0, remove = 0, unchanged = 0;
            qint64 bytes = 0;
            QStringList unavailable;
        };
        QMap<QString, KindPlan> plans;
        for (const auto& kind : sharedKinds) plans[kind];

        QStringList wanted, direct;
        for (const auto& value : m_manifest.value("unavailable").toArray()) {
            const auto entry = value.toObject();
            const QString kind = entry.value("kind").toString();
            if (!plans.contains(kind)) continue;
            plans[kind].unavailable.append(entry.value("name").toString());
            wanted.append(keyOf(kind, entry.value("name").toString()));
        }
        QStringList matched;
        for (const auto& value : sharedFiles) {
            const auto entry = value.toObject();
            Download file;
            file.kind = entry.value("kind").toString();
            file.name = entry.value("name").toString();
            file.url = entry.value("url").toString();
            file.sha512 = entry.value("sha512").toString();
            file.size = entry.value("size").toInteger();
            file.enabled = entry.value("enabled").toBool(true);
            file.folder = folders.value(file.kind);
            file.direct = entry.value("direct").toBool() && !m_ticket.isEmpty() && file.size <= MaxDirectFile;
            file.directId = entry.value("id").toInt(-1);
            if (!plans.contains(file.kind)) continue;
            auto& plan = plans[file.kind];
            // Also when it cannot be offered: this instance's own copy is not an extra mod.
            const QString key = keyOf(file.kind, file.name);
            wanted.append(key);
            file.missing = m_fromFile && file.url.isEmpty();
            file.page = file.missing ? InstanceListFile::page(entry.value("page").toString()) : QString();
            if (!allowedName(file.kind, file.name) || (!file.direct && !file.missing && !allowedUrl(file.url)) || !validHash(file.sha512) || file.size <= 0) {
                plan.unavailable.append(file.name);
                continue;
            }
            if (!file.missing) matched.append(key);
            const auto existing = takeExisting(key, file);
            if (existing && existing->sha512 == file.sha512) {
                ++plan.unchanged;
                if (existing->enabled != file.enabled)
                    m_renames.append({ existing->path, QDir(file.folder).filePath(file.enabled ? file.name : file.name + ".disabled") });
                continue;
            }
            if (existing) file.replaces = existing->path;
            if (file.missing) {
                m_downloads.append(file);
                continue;
            }
            ++(existing ? plan.replace : plan.add);
            plan.bytes += file.size;
            if (file.direct) direct.append(file.name);
            m_downloads.append(file);
        }
        // The card background: only from the sharer, a picture of bounded size.
        bool hasBackground = false;
        const auto background = m_manifest.value("background").toObject();
        if (!background.isEmpty() && !m_ticket.isEmpty()) {
            Download file;
            file.kind = "background";
            const QString type = background.value("type").toString();
            file.sha512 = background.value("sha512").toString();
            file.size = background.value("size").toInteger();
            file.directId = background.value("id").toInt(-1);
            file.direct = true;
            file.name = "background-" + file.sha512.left(16) + "." + type;
            file.folder = root.isEmpty() ? QString() : InstanceBackground::folder(root);
            if (InstanceBackground::allowedExtension(type) && validHash(file.sha512) && file.size > 0 &&
                file.size <= InstanceBackground::MaxBytes && file.directId >= 0) {
                m_downloads.append(file);
                hasBackground = true;
                m_receivedPlacement = cleanPlacement(background.value("placement").toObject());
            }
        }
        // The other file of a shared name would be in the way, or load a second time.
        matched.removeDuplicates();
        for (const auto& key : std::as_const(matched))
            for (const auto& file : present.value(key)) {
                m_moves.append(file.path);
                ++plans[file.kind].remove;
            }
        // Extra mods would break the set; packs beside the list do no harm.
        if (plans.contains("mods"))
            for (const auto& file : local)
                if (file.kind == "mods" && !file.directory && !wanted.contains(keyOf(file.kind, file.name))) {
                    m_moves.append(file.path);
                    ++plans["mods"].remove;
                }

        QStringList versionChanges;
        const QHash<QString, QPair<QString, QString>> mine = root.isEmpty() ? QHash<QString, QPair<QString, QString>>() : componentMap(sharedComponents(root));
        m_componentChanges = false;
        const auto theirs = m_manifest.value("components").toArray();
        QSet<QString> theirIds;
        static const QRegularExpression safe(QStringLiteral("^[A-Za-z0-9][A-Za-z0-9._+\\-]*$"));
        for (const auto& value : theirs) {
            const auto component = value.toObject();
            const QString uid = component.value("uid").toString(), version = component.value("version").toString();
            if (!safe.match(uid).hasMatch() || !safe.match(version).hasMatch()) return setState("error", m_fromFile ? pgTr("This file is not an instance list, or it is damaged.") : pgTr("The list from the other computer is not valid."));
            theirIds.insert(uid);
            const auto current = mine.constFind(uid);
            const QString label = componentName(component);
            if (current == mine.cend())
                versionChanges.append(label + " " + version);
            else if (current->first != version)
                versionChanges.append(label + " " + current->first + " → " + version);
        }
        for (auto it = mine.begin(); it != mine.end(); ++it)
            if (!theirIds.contains(it.key())) versionChanges.append(pgTr("Remove %1").replace("%1", it.value().second.isEmpty() ? it.key() : it.value().second));
        m_componentChanges = !versionChanges.isEmpty();

        QVariantList kinds;
        for (auto plan = plans.begin(); plan != plans.end(); ++plan)
            kinds.append(QVariantMap{ { "kind", plan.key() }, { "add", plan->add }, { "replace", plan->replace }, { "remove", plan->remove }, { "unchanged", plan->unchanged },
                                      { "unavailable", plan->unavailable }, { "megabytes", int((plan->bytes + 524288) / 1048576) } });
        m_preview = QVariantMap{ { "versions", versionChanges }, { "kinds", kinds }, { "name", sharedName() }, { "direct", direct }, { "background", hasBackground },
                                 { "unreachable", m_manifest.value("unreachable").toBool() } };
        setState("review", QString());
    }
    QString sharedName() const
    {
        static const QRegularExpression unsafe(QStringLiteral("[/\\\\:*?\"<>|\\x00-\\x1f]"));
        QString name = m_manifest.value("name").toString();
        name = name.remove(unsafe).trimmed().left(64);
        return name.isEmpty() ? QStringLiteral("Minecraft %1").arg(componentMap(m_manifest.value("components").toArray()).value("net.minecraft").first) : name;
    }
    void createInstance()
    {
        static const QList<QPair<QString, QString>> loaders{ { "net.fabricmc.fabric-loader", "Fabric" }, { "net.minecraftforge", "Forge" },
                                                             { "net.neoforged", "NeoForge" }, { "org.quiltmc.quilt-loader", "Quilt" } };
        const auto theirs = componentMap(m_manifest.value("components").toArray());
        const QString game = theirs.value("net.minecraft").first;
        if (game.isEmpty()) return setState("error", pgTr("The shared instance has no Minecraft version."));
        QString loader = QStringLiteral("Vanilla"), loaderVersion;
        for (const auto& known : loaders)
            if (theirs.contains(known.first)) {
                loader = known.second;
                loaderVersion = theirs.value(known.first).first;
                break;
            }
        setState("creating", pgTr("Installing the game and mod loader…"));
        if (!m_creator(game, loader, loaderVersion, sharedName())) setState("error", pgTr("Another installation is running. Wait for it to finish."));
    }
    static QHash<QString, QPair<QString, QString>> componentMap(const QJsonArray& list)
    {
        QHash<QString, QPair<QString, QString>> map;
        for (const auto& value : list) {
            const auto component = value.toObject();
            map.insert(component.value("uid").toString(), { component.value("version").toString(), component.value("name").toString() });
        }
        return map;
    }

    void pump()
    {
        while (m_active < 4 && m_next < m_downloads.size())
            if (const int index = m_next++; !m_downloads.at(index).ok && !fetch(index)) record(index, false);
        // The state: a connection that fails at once has already come through here from fetch().
        if (m_state == "downloading" && m_active == 0 && m_next >= m_downloads.size()) install();
    }
    // False: the file for it cannot be made, and nothing was started.
    bool fetch(int index)
    {
        auto& file = m_downloads[index];
        file.tempPath = QDir(m_tempDir).filePath(QString::number(index));
        if (file.direct) return fetchDirect(index);
        if (!file.localPath.isEmpty()) return fetchGiven(index);
        auto output = std::make_shared<QFile>(file.tempPath);
        auto received = std::make_shared<qint64>(0);
        if (!output->open(QIODevice::WriteOnly)) return false;
        ++m_active;
        if (!file.sourceResolved) {
            file.sourceResolved = true;
            file.fetchUrl = file.url;
            const int mode = m_app->settings()->get("DownloadMirror").toInt();
            const QUrl mirrored = Net::DownloadMirror::mirrorFor(QUrl(file.url));
            if (!mirrored.isEmpty() && Net::DownloadMirror::usesMirror(mode)) {
                if (Net::DownloadMirror::mirrorFirst(mode, QUrl(file.url))) {
                    file.fetchUrl = mirrored.toString();
                    file.fallbackUrl = file.url;
                } else {
                    file.fallbackUrl = mirrored.toString();
                }
            }
        }
        QNetworkRequest request{ QUrl(file.fetchUrl) };
        request.setRawHeader("User-Agent", BuildConfig.USER_AGENT.toUtf8());
        request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
        request.setTransferTimeout(30000);
        auto* reply = m_app->network()->get(request);
        m_replies.append(reply);
        const qint64 size = file.size;
        connect(reply, &QIODevice::readyRead, this, [reply, output, received, size] {
            const QByteArray data = reply->readAll();
            *received += data.size();
            if (*received > size) return reply->abort();
            if (output->write(data) != data.size()) reply->abort();
        });
        const int run = m_run;
        connect(reply, &QNetworkReply::finished, this, [this, reply, output, received, size, index, run] {
            reply->deleteLater();
            if (run != m_run) return output->close();
            m_replies.removeAll(reply);
            verify(index, *output, reply->error() == QNetworkReply::NoError && *received == size, [this, index](bool valid) {
                auto& file = m_downloads[index];
                if (valid || file.fallbackUrl.isEmpty()) return downloadFinished(index, valid);
                // The other download source, once; fetch() reopens the file.
                file.fetchUrl = std::exchange(file.fallbackUrl, QString());
                --m_active;
                if (!fetch(index)) record(index, false);
                pump();
            });
        });
        return true;
    }
    // Compared once more: it can have changed since it was given.
    bool fetchGiven(int index)
    {
        ++m_active;
        const auto file = m_downloads.at(index);
        runAsync(
            [file, stop = m_stop] {
                QFile::remove(file.tempPath);
                return QFile::copy(file.localPath, file.tempPath) && SyncFiles::verified(file.tempPath, file.size, file.sha512, *stop);
            },
            [this, index](bool ok) { downloadFinished(index, ok); });
        return true;
    }
    // The file is read again as it is on the disk, by a worker: a pack can have hundreds of MB.
    void verify(int index, QFile& output, bool complete, std::function<void(bool)> done)
    {
        const bool written = output.flush();
        output.close();
        if (!complete || !written) return done(false);
        const auto& file = m_downloads[index];
        runAsync([path = file.tempPath, size = file.size, hash = file.sha512, stop = m_stop] { return SyncFiles::verified(path, size, hash, *stop); }, done);
    }
    void record(int index, bool ok)
    {
        auto& file = m_downloads[index];
        file.ok = ok;
        // A missing background never stops the sync of the content.
        if (!ok && file.kind != "background") m_failures.append(file.name);
        ++m_completed;
        emit changed();
    }
    void downloadFinished(int index, bool ok)
    {
        --m_active;
        record(index, ok);
        pump();
    }
    // The same checks as a site download: nothing unverified reaches the instance.
    bool fetchDirect(int index)
    {
        const auto file = m_downloads[index];
        auto output = std::make_shared<QFile>(file.tempPath);
        if (!output->open(QIODevice::WriteOnly)) return false;
        ++m_active;
        auto* socket = new QTcpSocket(this);
        m_peers.append(socket);
        auto* guard = new QTimer(socket);
        guard->setSingleShot(true);
        guard->setInterval(30000);
        connect(guard, &QTimer::timeout, socket, [socket] { socket->abort(); });
        auto received = std::make_shared<qint64>(0);
        auto stage = std::make_shared<int>(0);
        auto ended = std::make_shared<bool>(false);
        const int run = m_run;
        auto end = [this, socket, output, ended, run, index](bool complete) {
            if (*ended) return;
            *ended = true;
            socket->deleteLater();
            if (run != m_run) return output->close();
            verify(index, *output, complete, [this, index](bool ok) { downloadFinished(index, ok); });
        };
        connect(socket, &QTcpSocket::readyRead, this, [socket, guard, output, received, stage, end, file, ticket = m_ticket] {
            guard->start();
            if (*stage == 0 && socket->canReadLine()) {
                const QByteArray id = QByteArray::number(file.directId);
                socket->write("file " + id + " " + fileProof(ticket, socket->readLine().trimmed(), id) + "\n");
                *stage = 1;
            }
            if (*stage == 1 && socket->canReadLine()) {
                if (socket->readLine().trimmed() != "ok " + QByteArray::number(file.size)) return end(false);
                *stage = 2;
            }
            if (*stage != 2) return;
            const QByteArray data = socket->read(file.size - *received);
            *received += data.size();
            if (output->write(data) != data.size()) return end(false);
            if (*received == file.size) end(true);
        });
        connect(socket, &QTcpSocket::disconnected, this, [end] { end(false); });
        connect(socket, &QTcpSocket::errorOccurred, this, [end] { end(false); });
        guard->start();
        socket->connectToHost(m_peerHost, m_peerPort);
        return true;
    }
    void syncError(const QString& reason)
    {
        const QString restoreError = restoreComponents();
        setState("error", reason + (restoreError.isEmpty() ? QString() : "\n" + restoreError));
    }
    // Prepare game files before changing the content set. A failed download
    // must not remove mods from a previously working instance.
    void install()
    {
        if (!m_failures.isEmpty())
            return syncError(pgTr("Sync stopped because some downloads failed. Instance content was not changed."));
        auto* instance = m_resolver(m_targetKey);
        if (!changeable(instance))
            return syncError(pgTr("Stop the instance before syncing."));
        if (m_componentChanges) {
            instance->getPackProfile()->saveNow();
            // Removing or reverting a custom component can delete local patch
            // files and jar mods. A manifest backup cannot restore those.
            const auto mine = componentMap(sharedComponents(m_root));
            const auto theirs = componentMap(m_manifest.value("components").toArray());
            for (auto it = mine.begin(); it != mine.end(); ++it) {
                if ((!theirs.contains(it.key()) || theirs.value(it.key()).first != it.value().first) &&
                    QFileInfo::exists(instance->getPackProfile()->patchFilePathForUid(it.key())))
                    return syncError(pgTr("Cannot replace custom game components. Sync without changing versions."));
            }
            const QString source = QDir(m_root).filePath("mmc-pack.json");
            m_componentBackup = QDir(newBackupFolder()).filePath("mmc-pack.json");
            if (!QDir().mkpath(QFileInfo(m_componentBackup).absolutePath()) || !QFile::copy(source, m_componentBackup) ||
                !m_journal->setVersions(source, m_componentBackup)) {
                SyncFiles::Journal::removeBackup(std::exchange(m_componentBackup, QString()));
                return syncError(pgTr("Cannot back up game and loader versions."));
            }
            if (!applyComponents(instance)) return syncError(pgTr("Cannot update game and loader versions."));
            fetchGameFiles(instance);
        } else installContent();
    }
    QString newBackupFolder() const
    {
        return QDir(m_root).filePath(SyncFiles::BackupFolder + QString("/") + QUuid::createUuid().toString(QUuid::WithoutBraces));
    }
    QString restoreComponents()
    {
        if (m_componentBackup.isEmpty()) return {};
        auto* instance = m_resolver(m_targetKey);
        if (instance) {
            auto profile = instance->getPackProfile();
            if (auto task = profile->getCurrentTask()) task->abort();
            profile->saveNow();
        }
        if (!SyncFiles::replaceFile(m_componentBackup, QDir(m_root).filePath("mmc-pack.json")))
            return pgTr("Cannot restore game and loader versions. Backup: ") + m_componentBackup;
        SyncFiles::Journal::removeBackup(std::exchange(m_componentBackup, QString()));
        if (m_journal) m_journal->versionsRestored();
        if (instance && !instance->getPackProfile()->reload(Net::Mode::Offline))
            return pgTr("Versions were restored. Restart the launcher before using this instance.");
        return {};
    }
    void installContent()
    {
        auto* instance = m_resolver(m_targetKey);
        if (!changeable(instance)) return syncError(pgTr("Stop the instance before syncing."));
        const QDir backup(newBackupFolder());
        SyncFiles::Moves moves;
        auto keep = [&backup, &moves](const QString& path) {
            const QFileInfo file(path);
            moves.append({ path, backup.filePath(file.dir().dirName() + "/" + file.fileName()) });
        };
        for (const auto& path : std::as_const(m_moves)) keep(path);
        moves.append(m_renames);
        for (const auto& file : std::as_const(m_downloads)) {
            if (file.kind == "background") continue;  // placed after the content, below
            if (!file.replaces.isEmpty()) keep(file.replaces);
            moves.append({ file.tempPath, QDir(file.folder).filePath(file.enabled ? file.name : file.name + ".disabled") });
        }
        if (!m_journal->setMoves(moves)) return syncError(pgTr("Cannot create the sync download folder."));
        for (const auto& move : std::as_const(moves)) {
            if (m_transaction.move(move.first, move.second)) continue;
            QString reason = m_transaction.error;
            if (!m_transaction.rollback()) reason += "\n" + m_transaction.error;
            return syncError(reason);
        }
        m_transaction.commit();
        m_componentBackup.clear();
        const QString background = placeBackground();
        endJournal();
        QString summary = pgTr("Sync complete. %1 files downloaded.").replace("%1", QString::number(m_downloads.size()));
        if (!m_leftOut.isEmpty()) summary += "\n" + pgTr("Still missing: %1. When you have them, add them in the instance's editor.").arg(m_leftOut.join(", "));
        setState("done", summary);
        if (!background.isEmpty())
            emit backgroundReceived(m_targetKey, QUrl::fromLocalFile(background).toString(),
                                    QString::fromUtf8(QJsonDocument(m_receivedPlacement).toJson(QJsonDocument::Compact)));
    }
    // Only known fields with values in range: the other side decides nothing else.
    static QJsonObject cleanPlacement(const QJsonObject& placement)
    {
        static const QStringList fits{ "fill", "fit", "stretch", "original" };
        static const QRegularExpression colour(QStringLiteral("^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$"));
        const QString fit = placement.value("fit").toString();
        const QString color = placement.value("color").toString();
        return QJsonObject{ { "fit", fits.contains(fit) ? fit : QStringLiteral("fill") },
                            { "scale", qBound(0.1, placement.value("scale").toDouble(1.0), 4.0) },
                            { "x", qBound(-1.0, placement.value("x").toDouble(0.0), 1.0) },
                            { "y", qBound(-1.0, placement.value("y").toDouble(0.0), 1.0) },
                            // A colour, "glass" (no base: the card's liquid glass) or "" (automatic).
                            { "color", colour.match(color).hasMatch() || color == QLatin1String("glass") ? color : QString() } };
    }
    // The received card background, verified again as a picture; the same
    // picture already in place is reused. Returns its path, or empty.
    QString placeBackground()
    {
        for (const auto& file : m_downloads) {
            if (file.kind != "background" || !file.ok || file.folder.isEmpty()) continue;
            if (InstanceBackground::imageType(file.tempPath).isEmpty()) return {};
            const QString target = QDir(file.folder).filePath(file.name);
            if (!QFileInfo::exists(target) && (!QDir().mkpath(file.folder) || !QFile::rename(file.tempPath, target))) return {};
            return target;  // CardStore removes the picture before it once the card names this one.
        }
        return {};
    }
    // The changed game and loader are ready to play, as after a new install.
    void fetchGameFiles(MinecraftInstance* instance)
    {
        setState("finishing", pgTr("Downloading game files…"));
        auto task = makeShared<SequentialTask>();
        task->addTask(makeShared<MinecraftLoadAndCheck>(instance, Net::Mode::Online));
        for (const auto& step : instance->createUpdateTask()) task->addTask(step);
        const int run = m_run;
        connect(task.get(), &Task::finished, this, [this, task, run] {
            if (run != m_run) return;
            const bool successful = task->wasSuccessful();
            m_gameFiles.reset();
            if (!successful) return syncError(pgTr("Cannot download game files. Instance content was not changed."));
            installContent();
        }, Qt::SingleShotConnection);
        m_gameFiles = task;
        task->start();
    }
    bool applyComponents(MinecraftInstance* instance)
    {
        auto profile = instance->getPackProfile();
        // An unloaded profile accepts changes but refuses to save them.
        if (!profile->reload(Net::Mode::Offline)) return false;
        const auto mine = componentMap(sharedComponents(instance->instanceRoot()));
        const auto theirs = componentMap(m_manifest.value("components").toArray());
        for (auto it = mine.begin(); it != mine.end(); ++it)
            if (!theirs.contains(it.key()) && !profile->remove(it.key())) return false;
        for (auto it = theirs.begin(); it != theirs.end(); ++it)
            if (it.key() != "net.minecraft" && mine.value(it.key()).first != it.value().first &&
                !profile->setComponentVersion(it.key(), it.value().first)) return false;
        profile->saveNow();
        // Last and important: this resolves dependencies (LWJGL, mappings) for the new set.
        const QString game = theirs.value("net.minecraft").first;
        if (!game.isEmpty() && mine.value("net.minecraft").first != game) {
            if (!profile->setComponentVersion("net.minecraft", game, true)) return false;
        } else if (!profile->reload(Net::Mode::Online)) return false;
        profile->saveNow();
        const auto saved = componentMap(sharedComponents(instance->instanceRoot()));
        for (auto it = theirs.begin(); it != theirs.end(); ++it)
            if (saved.value(it.key()).first != it.value().first) {
                return false;
            }
        return true;
    }

    Application* m_app;
    Resolver m_resolver;
    Creator m_creator;
    Task::Ptr m_gameFiles;
    QString m_state = "idle", m_message, m_notice, m_pin, m_address, m_targetKey, m_root, m_tempDir;
    QVariantMap m_preview;
    QString m_componentBackup;
    std::shared_ptr<SyncFiles::Journal> m_journal;
    SyncFiles::Transaction m_transaction;  // Holds moves only while they are made, or could not be undone.
    std::shared_ptr<std::atomic_bool> m_stop = std::make_shared<std::atomic_bool>(false);  // for the workers of this run
    QSet<QThread*> m_workers;
    QStringList m_failures;
    QStringList m_leftOut;  // missing files the user went on without
    QJsonObject m_manifest;
    QTcpServer m_server;
    QUdpSocket m_discovery;
    std::unique_ptr<QUdpSocket> m_finder;
    std::unique_ptr<QTcpSocket> m_client;
    QTimer m_tick;
    QList<Download> m_downloads;
    QStringList m_moves;
    SyncFiles::Moves m_renames;
    QList<QPointer<QNetworkReply>> m_replies;
    QList<QPointer<QTcpSocket>> m_peers;
    QStringList m_direct;  // sharing side: what "file <id>" may ask for
    QString m_shareBackground;  // sharing side: the card picture to offer, if any
    QJsonObject m_receivedPlacement;  // how the received picture sits on the card
    QByteArray m_ticket;
    QString m_peerHost;
    quint16 m_peerPort = 0;
    int m_run = 0, m_secondsLeft = 0, m_lifetime = 300, m_failedProofs = 0, m_completed = 0, m_active = 0, m_next = 0;
    bool m_singleUse = true, m_componentChanges = false, m_probing = false, m_createNew = false;
    bool m_forFile = false, m_fromFile = false;  // the list goes into, or came from, a file
};
