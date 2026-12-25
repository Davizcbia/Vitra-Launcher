// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSet>
#include <QTemporaryDir>
#include <QThread>
#include <QTimer>
#include <QUrl>
#include <functional>
#include <memory>
#include "BuildConfig.h"
#include "CardStore.h"
#include "InstanceBackground.h"
#include "SettingsStore.h"
#include "modplatform/helpers/HashUtils.h"

// A modpack's project icon as the new instance's card picture.
//  - From the download page the icon address is known (search results).
//  - A local .mrpack / .zip carries no icon: its file is looked up by hash on
//    Modrinth (SHA-512) and then CurseForge (fingerprint); a pack that is not
//    published on either keeps the default artwork.
// Icons come only from the two sites' image hosts and are decoded and size
// checked (InstanceBackground) before use.
namespace ModpackArtwork {

enum class Answer { Found, None, Failed };  // None: the site has nothing; Failed: it could not be asked
using IconDone = std::function<void(Answer, const QUrl&)>;
using FileDone = std::function<void(Answer, const QString&)>;

inline bool allowedIcon(const QUrl& url)
{
    static const QStringList hosts{ "cdn.modrinth.com", "media.forgecdn.net", "mediafilez.forgecdn.net", "edge.forgecdn.net" };
    return url.isValid() && url.scheme() == "https" && hosts.contains(url.host().toLower());
}

inline QNetworkRequest request(const QUrl& url)
{
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, BuildConfig.USER_AGENT);
    request.setTransferTimeout(20000);
    return request;
}
// Worth another try, unlike "not found" and other refusals.
inline bool failed(const QNetworkReply* reply)
{
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const bool refused = status >= 400 && status < 500 && status != 408 && status != 429;
    return reply->error() != QNetworkReply::NoError && !refused;
}

// Downloads `icon` to a file that exists during the call of `done`.
inline void download(QNetworkAccessManager* network, QObject* context, const QUrl& icon, FileDone done)
{
    if (!allowedIcon(icon)) return done(Answer::None, {});
    QNetworkReply* reply = network->get(request(icon));
    auto tooLarge = std::make_shared<bool>(false);
    QObject::connect(reply, &QNetworkReply::downloadProgress, reply, [reply, tooLarge](qint64 received, qint64) {
        if (received <= InstanceBackground::MaxBytes) return;
        *tooLarge = true;
        reply->abort();
    });
    QObject::connect(reply, &QNetworkReply::finished, context, [reply, tooLarge, done] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) return done(failed(reply) && !*tooLarge ? Answer::Failed : Answer::None, {});
        QTemporaryDir temp;
        QFile file(temp.filePath(QStringLiteral("icon")));
        const QByteArray bytes = reply->readAll();
        if (!temp.isValid() || !file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.flush()) return done(Answer::Failed, {});
        file.close();
        done(Answer::Found, file.fileName());
    });
}

// The project icon of a modpack file, found by its hashes.
inline void find(QNetworkAccessManager* network, QObject* context, const QString& sha512, qint64 fingerprint, const QString& curseForgeKey, IconDone done)
{
    auto finish = [done](const QUrl& icon, bool incomplete) {
        if (allowedIcon(icon)) return done(Answer::Found, icon);
        done(incomplete ? Answer::Failed : Answer::None, {});
    };
    // incomplete: Modrinth could not be asked, so finding nothing here is not the last word.
    auto tryCurseForge = [network, context, fingerprint, curseForgeKey, finish](bool incomplete) {
        if (curseForgeKey.isEmpty() || fingerprint < 0) return finish({}, incomplete);
        QNetworkRequest post = request(QUrl(BuildConfig.FLAME_BASE_URL + QStringLiteral("/fingerprints/432")));
        post.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
        post.setRawHeader("x-api-key", curseForgeKey.toUtf8());
        QNetworkReply* reply = network->post(post, QJsonDocument(QJsonObject{ { "fingerprints", QJsonArray{ fingerprint } } }).toJson(QJsonDocument::Compact));
        QObject::connect(reply, &QNetworkReply::finished, context, [network, context, reply, curseForgeKey, finish, incomplete] {
            reply->deleteLater();
            const auto matches = QJsonDocument::fromJson(reply->readAll()).object().value("data").toObject().value("exactMatches").toArray();
            const qint64 modId = matches.isEmpty() ? 0 : matches.first().toObject().value("file").toObject().value("modId").toInteger();
            if (modId <= 0) return finish({}, incomplete || failed(reply));
            QNetworkRequest get = request(QUrl(BuildConfig.FLAME_BASE_URL + QStringLiteral("/mods/%1").arg(modId)));
            get.setRawHeader("x-api-key", curseForgeKey.toUtf8());
            QNetworkReply* mod = network->get(get);
            QObject::connect(mod, &QNetworkReply::finished, context, [mod, finish, incomplete] {
                mod->deleteLater();
                const auto logo = QJsonDocument::fromJson(mod->readAll()).object().value("data").toObject().value("logo").toObject();
                finish(QUrl(logo.value("thumbnailUrl").toString(logo.value("url").toString())), incomplete || failed(mod));
            });
        });
    };
    if (sha512.isEmpty()) return tryCurseForge(false);
    QNetworkReply* version = network->get(request(QUrl(QStringLiteral("https://api.modrinth.com/v2/version_file/%1?algorithm=sha512").arg(sha512))));
    QObject::connect(version, &QNetworkReply::finished, context, [network, context, version, finish, tryCurseForge] {
        version->deleteLater();
        const QString project = QJsonDocument::fromJson(version->readAll()).object().value("project_id").toString();
        static const QRegularExpression id(QStringLiteral("^[A-Za-z0-9]{1,32}$"));
        if (!id.match(project).hasMatch()) return tryCurseForge(failed(version));
        QNetworkReply* info = network->get(request(QUrl(QStringLiteral("https://api.modrinth.com/v2/project/%1").arg(project))));
        QObject::connect(info, &QNetworkReply::finished, context, [info, finish, tryCurseForge] {
            info->deleteLater();
            const QUrl icon(QJsonDocument::fromJson(info->readAll()).object().value("icon_url").toString());
            if (icon.isEmpty()) return tryCurseForge(failed(info));
            finish(icon, false);
        });
    });
}

inline void hashes(QObject* context, const QString& path, std::function<void(const QString& sha512, qint64 fingerprint)> done)
{
    auto result = std::make_shared<std::pair<QString, qint64>>(QString(), -1);
    auto* thread = QThread::create([path, result] {
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly)) return;
        result->first = Hashing::hash(&file, Hashing::Algorithm::Sha512);
        QFile again(path);
        if (again.open(QIODevice::ReadOnly)) result->second = Hashing::hash(&again, Hashing::Algorithm::Murmur2).toLongLong();
    });
    QObject::connect(thread, &QThread::finished, thread, &QObject::deleteLater);
    QObject::connect(thread, &QThread::finished, context, [result, done] { done(result->first, result->second); });
    thread->start();
}

// The new instances that still wait for their pack's icon. One failed request must not
// leave the default icon for good, so each is kept in the settings until its card has a
// picture or the sites are known to have none: tried again soon after a failure, and once
// more at each start.
class Icons final : public QObject {
   public:
    Icons(QNetworkAccessManager* network, std::function<QString()> curseForgeKey, CardStore* cards, QObject* parent)
        : QObject(parent), m_network(network), m_curseForgeKey(std::move(curseForgeKey)), m_cards(cards)
    {
        QTimer::singleShot(10000, this, [this] {
            const auto keys = waiting().keys();
            for (const auto& key : keys) begin(key);
        });
    }
    // The icon's address when it is known, or else the pack file the instance was made from.
    void want(const QString& key, const QUrl& icon, const QString& pack)
    {
        if (!icon.isEmpty()) {
            remember(key, { { "icon", icon.toString() } });
            begin(key);
        } else if (!pack.isEmpty()) {
            hashes(this, pack, [this, key](const QString& sha512, qint64 fingerprint) {
                remember(key, { { "sha512", sha512 }, { "fingerprint", QString::number(fingerprint) } });
                begin(key);
            });
        }
    }

   private:
    static constexpr auto Setting = "Cards/pendingIcons";
    static QVariantMap waiting() { return SettingsStore::value(Setting).toMap(); }
    static void remember(const QString& key, const QVariantMap& entry)
    {
        auto all = waiting();
        if (entry.isEmpty()) all.remove(key);
        else all.insert(key, entry);
        SettingsStore::instance().write(Setting, all);
    }
    void begin(const QString& key)
    {
        if (m_active.contains(key)) return;
        m_active.insert(key);
        attempt(key, 0);
    }
    void end(const QString& key)
    {
        m_active.remove(key);
        remember(key, {});
    }
    void retry(const QString& key, int tries)
    {
        static constexpr int seconds[] = { 2, 10, 60 };
        qWarning().noquote() << "Cards: could not get the modpack icon of" << key;
        if (tries < 3) QTimer::singleShot(seconds[tries] * 1000, this, [this, key, tries] { attempt(key, tries + 1); });
        else m_active.remove(key);
    }
    void attempt(const QString& key, int tries)
    {
        const auto entry = waiting().value(key).toMap();
        // Also over when the user has chosen a picture meanwhile, or deleted the instance.
        if (entry.isEmpty() || !m_cards->records().contains(key) || m_cards->hasPicture(key)) return end(key);
        if (const QUrl icon(entry.value("icon").toString()); !icon.isEmpty())
            return download(m_network, this, icon, [this, key, tries](Answer answer, const QString& file) {
                if (answer == Answer::Failed) return retry(key, tries);
                if (answer == Answer::Found && !m_cards->hasPicture(key)) m_cards->setPicture(key, QUrl::fromLocalFile(file));
                end(key);
            });
        find(m_network, this, entry.value("sha512").toString(), entry.value("fingerprint").toString().toLongLong(), m_curseForgeKey(),
             [this, key, tries](Answer answer, const QUrl& icon) {
                 if (answer == Answer::Failed) return retry(key, tries);
                 if (answer == Answer::None) return end(key);
                 remember(key, { { "icon", icon.toString() } });
                 attempt(key, tries);
             });
    }

    QNetworkAccessManager* m_network;
    std::function<QString()> m_curseForgeKey;
    CardStore* m_cards;
    QSet<QString> m_active;
};

}  // namespace ModpackArtwork
