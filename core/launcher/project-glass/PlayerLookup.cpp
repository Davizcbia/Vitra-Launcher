// SPDX-License-Identifier: GPL-3.0-only
#include "PlayerLookup.h"
#include "BuildConfig.h"
#include "FaceImage.h"
#include "InputMode.h"
#include "PgTranslate.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QUuid>

namespace {
constexpr qint64 LargestAnswer = 256 * 1024;

// Tests have a server of their own.
QString place(const QString &mojang)
{
    static const QString own = InputMode::dry() ? qEnvironmentVariable("VITRA_PLAYER_API") : QString();
    return own.isEmpty() ? mojang : own + QUrl(mojang).path();
}
QUrl skinOf(const QJsonObject &profile)
{
    for (const auto &value : profile.value("properties").toArray()) {
        const auto property = value.toObject();
        if (property.value("name").toString() != QLatin1String("textures")) continue;
        const auto textures = QJsonDocument::fromJson(QByteArray::fromBase64(property.value("value").toString().toLatin1())).object();
        QUrl url(textures.value("textures").toObject().value("SKIN").toObject().value("url").toString());
        if (url.host() != QLatin1String("textures.minecraft.net")) return {};
        url.setScheme(QStringLiteral("https")); // Mojang still writes http.
        return QUrl(place(url.toString()));
    }
    return {};
}
}

void PlayerLookup::stop()
{
    ++m_run;
    if (m_reply) m_reply->abort();
}

void PlayerLookup::get(const QUrl &url, std::function<void(int, const QByteArray &)> answer)
{
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", BuildConfig.USER_AGENT.toUtf8());
    request.setTransferTimeout(10000);
    auto *reply = m_network()->get(request);
    m_reply = reply;
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 got) { if (got > LargestAnswer) reply->abort(); });
    connect(reply, &QNetworkReply::finished, this, [this, reply, answer, run = m_run] {
        reply->deleteLater();
        if (run == m_run) answer(reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(), reply->error() == QNetworkReply::NoError ? reply->readAll() : QByteArray());
    });
}

void PlayerLookup::find(const QString &asked)
{
    stop();
    const QString name = asked.trimmed();
    static const QRegularExpression good(QStringLiteral("^[A-Za-z0-9_]{2,16}$"));
    if (!good.match(name).hasMatch()) {
        emit found(asked, {}, pgTr("A Minecraft name has up to 16 letters, digits or underscores."));
        return;
    }
    get(QUrl(place(QStringLiteral("https://api.mojang.com/users/profiles/minecraft/")) + name), [this, asked](int status, const QByteArray &data) {
        const auto player = QJsonDocument::fromJson(data).object();
        // Mojang writes it without dashes.
        const QUuid id = QUuid::fromString(QString(player.value("id").toString()).insert(20, '-').insert(16, '-').insert(12, '-').insert(8, '-'));
        const QString right = player.value("name").toString();
        if (id.isNull() || right.isEmpty()) {
            emit found(asked, {}, status == 404 || status == 204 ? pgTr("There is no Minecraft player with this name.")
                                  : status == 429 ? pgTr("Too many questions in a short time. Try again in a minute.") : pgTr("Mojang could not be reached. Check your connection and try again."));
            return;
        }
        QVariantMap result{{"id", id.toString(QUuid::WithoutBraces)}, {"name", right}, {"face", QString()}};
        // The face is nice to have: whatever goes wrong from here, the player is known.
        get(QUrl(place(QStringLiteral("https://sessionserver.mojang.com/session/minecraft/profile/")) + id.toString(QUuid::Id128)), [this, asked, result](int, const QByteArray &data) {
            const QUrl skin = skinOf(QJsonDocument::fromJson(data).object());
            if (skin.isEmpty()) {
                emit found(asked, result, {});
                return;
            }
            get(skin, [this, asked, result](int, const QByteArray &data) mutable {
                const QImage face = faceOf(QImage::fromData(data, "PNG"));
                // As large as the picture of a world or a server, which its place on the card is made for.
                if (!face.isNull()) result.insert("face", imageAddress(face.scaled(64, 64, Qt::IgnoreAspectRatio, Qt::FastTransformation)));
                emit found(asked, result, {});
            });
        });
    });
}
