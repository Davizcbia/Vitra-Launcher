// SPDX-License-Identifier: GPL-3.0-only
#include "SkinLibrary.h"
#include "FaceImage.h"
#include "Application.h"
#include "DesktopServices.h"
#include "FileSystem.h"
#include "InputMode.h"
#include "PgTranslate.h"
#include "minecraft/auth/AccountList.h"
#include "minecraft/auth/AuthFlow.h"
#include "minecraft/auth/Parsers.h"
#include "minecraft/skins/SkinList.h"
#include "settings/SettingsObject.h"
#include <QBuffer>
#include <QFileInfo>
#include <QHttpMultiPart>
#include <QImageReader>
#include <QNetworkReply>
#include <QPainter>
#include <QSaveFile>

namespace {
constexpr qint64 LargestFile = 512 * 1024; // a skin has a few KB

// Tests have a server of their own, and an account that is made up.
bool tested() { return InputMode::dry() && qEnvironmentVariableIsSet("VITRA_SKIN_API"); }
QString api(const QString &path)
{
    return (tested() ? qEnvironmentVariable("VITRA_SKIN_API") : QStringLiteral("https://api.minecraftservices.com/minecraft/profile")) + path;
}

// A file from anywhere: looked at before it is copied. Nothing means that it is a skin.
QString wrongWith(const QString &file)
{
    const QFileInfo info(file);
    if (!info.isFile() || !info.isReadable()) return pgTr("The file cannot be read.");
    if (info.size() > LargestFile) return pgTr("This is not a skin: a skin is a PNG picture of 64 × 64 or 64 × 32 pixels.");
    QImageReader reader(file, "png");
    const QSize size = reader.size();
    if (size != QSize(64, 64) && size != QSize(64, 32)) return pgTr("This is not a skin: a skin is a PNG picture of 64 × 64 or 64 × 32 pixels.");
    return reader.read().isNull() ? pgTr("The picture is damaged.") : QString();
}

QString cleanName(const QString &name)
{
    QString clean = FS::RemoveInvalidFilenameChars(name.trimmed(), '-').left(60).trimmed();
    while (clean.endsWith('.')) clean.chop(1);
    while (clean.startsWith('.')) clean.remove(0, 1);
    return clean;
}

// Slim arms are three pixels wide: the fourth column of the arm is empty then.
bool looksSlim(const QImage &skin)
{
    if (skin.height() != 64) return false;
    for (int y = 20; y < 32; ++y)
        if (skin.pixelColor(54, y).alpha() || skin.pixelColor(55, y).alpha()) return false;
    return true;
}
}

SkinLibrary::SkinLibrary(Application *app, QObject *parent) : QObject(parent), m_app(app)
{
    const auto again = [this] { updateFace(); if (m_list) read(); emit changed(); };
    connect(app->accounts(), &AccountList::defaultAccountChanged, this, [this, again] {
        if (m_list) { close(); open(); } // Another account, other capes.
        again();
    });
    connect(app->accounts(), &AccountList::listChanged, this, again);
    updateFace();
}

SkinLibrary::~SkinLibrary() = default;

MinecraftAccountPtr SkinLibrary::account() const
{
    auto account = m_app->accounts()->defaultAccount();
    return account && account->accountType() == AccountType::MSA ? account : MinecraftAccountPtr();
}

QString SkinLibrary::wornCape() const
{
    const auto a = account();
    return a ? a->accountData()->minecraftProfile.currentCape : QString();
}

void SkinLibrary::updateFace()
{
    const auto a = account();
    const QByteArray data = a ? a->accountData()->minecraftProfile.skin.data : QByteArray();
    QImage skin;
    QString face;
    if (!data.isEmpty() && skin.loadFromData(data, "PNG") && skin.width() == 64) {
        const QImage head = faceOf(skin);
        // Round, and large enough that its pixels stay square.
        QImage round(96, 96, QImage::Format_ARGB32_Premultiplied);
        round.fill(Qt::transparent);
        QPainter painter(&round);
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setPen(Qt::NoPen);
        painter.setBrush(head.scaled(96, 96, Qt::IgnoreAspectRatio, Qt::FastTransformation));
        painter.drawEllipse(0, 0, 96, 96);
        painter.end();
        face = imageAddress(round);
    }
    if (face == m_face) return;
    m_face = face;
    emit faceChanged();
}

void SkinLibrary::open()
{
    m_closeLater = false;
    if (m_list) return;
    m_list = std::make_unique<SkinList>(nullptr, m_app->settings()->get("SkinsDir").toString(), account());
    // The one that is worn, as it is worn: it can have been changed elsewhere.
    if (const auto a = account())
        if (const int worn = m_list->getSelectedAccountSkin(); worn >= 0) {
            const auto &profile = a->accountData()->minecraftProfile;
            auto *skin = m_list->skin(m_list->index(worn).data(Qt::UserRole).toString());
            skin->setCapeId(profile.currentCape);
            skin->setModel(profile.skin.variant.compare("slim", Qt::CaseInsensitive) == 0 ? SkinModel::SLIM : SkinModel::CLASSIC);
        }
    connect(m_list.get(), &QAbstractItemModel::modelReset, this, &SkinLibrary::read);
    connect(m_list.get(), &QAbstractItemModel::dataChanged, this, &SkinLibrary::read);
    readCapes();
    read();
}

void SkinLibrary::close()
{
    if (m_busy) {
        m_closeLater = true;
        return;
    }
    m_closeLater = false;
    m_capesAsked.clear();
    ++m_run;
    m_list.reset(); // Saves.
    m_rows.clear();
    m_capes.clear();
    m_capeImages.clear();
    emit changed();
}

void SkinLibrary::read()
{
    if (!m_list) return;
    const auto a = account();
    const QString worn = a ? a->accountData()->minecraftProfile.skin.url : QString();
    QVariantList rows;
    for (int i = 0; i < m_list->rowCount(); ++i) {
        const auto *skin = m_list->skin(m_list->index(i).data(Qt::UserRole).toString());
        if (!skin) continue;
        rows << QVariantMap{{"key", skin->name()}, {"picture", imageAddress(skin->getPreview().copy(0, 2, 16, 32))}, {"slim", skin->getModel() == SkinModel::SLIM},
                            {"cape", skin->getCapeId()}, {"worn", !worn.isEmpty() && skin->getURL() == worn}};
    }
    if (rows == m_rows) return;
    m_rows = rows;
    emit changed();
}

void SkinLibrary::readCapes()
{
    const auto a = account();
    if (!a) return;
    const QString folder = QDir(m_list->getDir()).filePath("capes");
    m_capes.clear();
    for (const Cape &cape : std::as_const(a->accountData()->minecraftProfile.capes)) {
        const QString file = QDir(folder).filePath(cleanName(cape.id) + ".png");
        QImage image;
        if (!cape.data.isEmpty()) image.loadFromData(cape.data, "PNG");
        if (image.isNull()) image.load(file, "PNG");
        if (image.width() < 64 || image.height() < 32) image = {};
        if (!image.isNull()) m_capeImages[cape.id] = image.scaled(64, 32).convertToFormat(QImage::Format_RGBA8888);
        m_capes << QVariantMap{{"id", cape.id}, {"name", cape.alias}, {"picture", imageAddress(m_capeImages.value(cape.id).copy(1, 1, 10, 16))}};
        const QUrl url(cape.url);
        if (!image.isNull() || m_capesAsked.contains(cape.id) || url.scheme() != QLatin1String("https") || url.host() != QLatin1String("textures.minecraft.net")) continue;
        m_capesAsked.insert(cape.id);
        auto *reply = m_app->network()->get(QNetworkRequest(url));
        connect(reply, &QNetworkReply::finished, this, [this, reply, folder, file, run = m_run] {
            reply->deleteLater();
            const QByteArray bytes = reply->error() == QNetworkReply::NoError ? reply->read(LargestFile) : QByteArray();
            QImage got;
            if (run != m_run || !m_list || !got.loadFromData(bytes, "PNG")) return;
            QDir().mkpath(folder);
            QSaveFile out(file);
            if (!out.open(QIODevice::WriteOnly) || out.write(bytes) != bytes.size() || !out.commit()) return;
            readCapes();
            emit changed();
        });
    }
}

QImage SkinLibrary::texture(const QString &key) const
{
    const auto *skin = m_list ? static_cast<const SkinList *>(m_list.get())->skin(key) : nullptr;
    return skin ? skin->getTexture().convertToFormat(QImage::Format_RGBA8888) : QImage();
}

QImage SkinLibrary::capeTexture(const QString &id) const { return m_capeImages.value(id); }

QString SkinLibrary::add(const QList<QUrl> &files)
{
    if (!m_list) return {};
    QString problem, last;
    QStringList fresh;
    for (const QUrl &url : files) {
        const QString file = url.toLocalFile();
        QString wrong = file.isEmpty() ? pgTr("The file cannot be read.") : wrongWith(file);
        if (wrong.isEmpty()) {
            // Its name is all that is taken over from outside.
            QString name = cleanName(QFileInfo(file).completeBaseName());
            if (name.isEmpty()) name = QStringLiteral("skin");
            QString free = name;
            for (int n = 2; QFileInfo::exists(QDir(m_list->getDir()).filePath(free + ".png")); ++n) free = name + QStringLiteral(" %1").arg(n);
            if (QFile::copy(file, QDir(m_list->getDir()).filePath(free + ".png"))) fresh << (last = free);
            else wrong = pgTr("The file could not be copied.");
        }
        if (!wrong.isEmpty()) problem = files.size() > 1 ? QFileInfo(file).fileName() + ": " + wrong : wrong;
    }
    if (!last.isEmpty()) {
        QMetaObject::invokeMethod(m_list.get(), "update");
        for (const QString &key : std::as_const(fresh))
            if (auto *skin = m_list->skin(key); skin && looksSlim(QImage(skin->getPath()))) skin->setModel(SkinModel::SLIM);
        m_list->save();
        read();
        emit added(last);
    }
    return problem;
}

QString SkinLibrary::rename(const QString &key, const QString &name)
{
    auto *skin = m_list ? m_list->skin(key) : nullptr;
    const QString clean = cleanName(name);
    if (!skin || clean == key) return {};
    if (clean.isEmpty()) return pgTr("Enter a name.");
    for (const auto &row : std::as_const(m_rows))
        if (const QString other = row.toMap()["key"].toString(); other != key && !other.compare(clean, Qt::CaseInsensitive)) return pgTr("There is a skin of this name already.");
    if (!skin->rename(clean)) return pgTr("The file could not be renamed.");
    m_list->save();
    read();
    return {};
}

QString SkinLibrary::remove(const QString &key)
{
    if (!m_list || !m_list->skin(key)) return {};
    for (const auto &row : std::as_const(m_rows))
        if (row.toMap()["key"].toString() == key && row.toMap()["worn"].toBool()) return pgTr("This skin is worn at the moment. Put on another one first.");
    if (!m_list->deleteSkin(key, true)) return pgTr("The file could not be moved to the Recycle Bin.");
    read();
    return {};
}

void SkinLibrary::setSlim(const QString &key, bool slim)
{
    auto *skin = m_list ? m_list->skin(key) : nullptr;
    if (!skin) return;
    skin->setModel(slim ? SkinModel::SLIM : SkinModel::CLASSIC);
    m_list->save();
    read();
}

void SkinLibrary::setCape(const QString &key, const QString &id)
{
    auto *skin = m_list ? m_list->skin(key) : nullptr;
    if (!skin) return;
    skin->setCapeId(id);
    m_list->save();
    read();
}

void SkinLibrary::showFolder()
{
    if (m_list) DesktopServices::openPath(m_list->getDir(), true);
}

// ── Mojang ──

void SkinLibrary::setBusy(bool busy)
{
    if (m_busy == busy) return;
    m_busy = busy;
    emit busyChanged();
    if (!busy && m_closeLater) close();
}

void SkinLibrary::keep(const MinecraftAccountPtr &account)
{
    emit account->changed(); // Written with the accounts.
    updateFace();
    read();
    emit changed();
}

void SkinLibrary::fail(const QString &reason)
{
    const bool skinDone = std::exchange(m_skinDone, false);
    setBusy(false);
    emit finished(skinDone ? pgTr("The skin is on, but the cape could not be changed.") + ' ' + reason : reason);
}

void SkinLibrary::ready(const MinecraftAccountPtr &account, Next next)
{
    if (tested() || !account->shouldRefresh()) {
        next();
        return;
    }
    auto flow = account->refresh();
    if (!flow) {
        next();
        return;
    }
    connect(flow.get(), &Task::finished, this, [this, account, next = std::move(next)] {
        const auto state = account->accountState();
        if (state == AccountState::Expired || state == AccountState::Gone || state == AccountState::Disabled)
            fail(pgTr("The sign-in has expired. Sign in again under Accounts."));
        else if (state == AccountState::Offline || state == AccountState::Errored)
            fail(pgTr("Mojang cannot be reached. Check the connection and try again."));
        else
            next();
    }, Qt::SingleShotConnection);
    if (!flow->isRunning()) flow->start();
}

void SkinLibrary::send(const MinecraftAccountPtr &account, const QString &path, const std::function<QNetworkReply *(QNetworkRequest)> &how, Next next)
{
    QNetworkRequest request{QUrl(api(path))};
    request.setRawHeader("Authorization", "Bearer " + account->accessToken().toLatin1());
    request.setTransferTimeout(20000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy); // The sign-in goes nowhere else.
    QNetworkReply *reply = how(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply, account, next = std::move(next)] {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray answer = reply->read(1 << 20);
        if (status >= 200 && status < 300) {
            takeProfile(account, answer);
            next();
            return;
        }
        qWarning("Skins: Mojang answered %d (%s)", status, qPrintable(reply->errorString()));
        fail(status == 401 || status == 403 ? pgTr("The sign-in has expired. Sign in again under Accounts.")
             : status == 429                ? pgTr("Mojang allows only a few changes at a time. Wait a minute and try again.")
             : status == 400 || status == 413 ? pgTr("Mojang does not accept this picture.")
             : status >= 500                ? pgTr("Mojang’s server has a problem at the moment. Try again later.")
             : status == 0                  ? pgTr("Mojang cannot be reached. Check the connection and try again.")
                                            : pgTr("The skin could not be changed (%1).").arg(status));
    });
}

void SkinLibrary::takeProfile(const MinecraftAccountPtr &account, const QByteArray &answer)
{
    // A cape that is taken off is answered with nothing on some days.
    MinecraftProfile now;
    if (answer.isEmpty() || !Parsers::parseMinecraftProfile(answer, now)) return;
    auto &profile = account->accountData()->minecraftProfile;
    if (now.id != profile.id) return;
    if (now.skin.url == profile.skin.url) now.skin.data = profile.skin.data;
    for (auto it = now.capes.begin(); it != now.capes.end(); ++it) it->data = profile.capes.value(it.key()).data;
    profile = now;
}

void SkinLibrary::wear(const QString &key)
{
    const auto a = account();
    const auto *skin = m_list ? static_cast<const SkinList *>(m_list.get())->skin(key) : nullptr;
    if (m_busy || !a || !skin) return;
    const QString path = skin->getPath(), cape = skin->getCapeId();
    const QByteArray variant = skin->getModel() == SkinModel::SLIM ? "slim" : "classic";
    if (const QString wrong = wrongWith(path); !wrong.isEmpty()) {
        fail(wrong);
        return;
    }
    QFile file(path);
    const QByteArray bytes = file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
    setBusy(true);
    ready(a, [=, this] {
        send(a, QStringLiteral("/skins"), [=, this](const QNetworkRequest &request) {
            auto *parts = new QHttpMultiPart(QHttpMultiPart::FormDataType);
            QHttpPart model, picture;
            model.setHeader(QNetworkRequest::ContentDispositionHeader, "form-data; name=\"variant\"");
            model.setBody(variant);
            picture.setHeader(QNetworkRequest::ContentTypeHeader, "image/png");
            picture.setHeader(QNetworkRequest::ContentDispositionHeader, "form-data; name=\"file\"; filename=\"skin.png\""); // Not its name here.
            picture.setBody(bytes);
            parts->append(model);
            parts->append(picture);
            auto *reply = m_app->network()->post(request, parts);
            parts->setParent(reply);
            return reply;
        }, [=, this] {
            auto &profile = a->accountData()->minecraftProfile;
            profile.skin.data = bytes;
            if (auto *mine = m_list ? m_list->skin(key) : nullptr) {
                mine->setURL(profile.skin.url);
                m_list->save();
            }
            keep(a); // Whatever becomes of the cape.
            const auto done = [=, this] {
                m_skinDone = false;
                keep(a);
                setBusy(false);
                emit finished({});
            };
            // A cape of another account that uses this library is not asked for.
            if (cape == profile.currentCape || (!cape.isEmpty() && !profile.capes.contains(cape))) {
                done();
                return;
            }
            m_skinDone = true;
            send(a, QStringLiteral("/capes/active"), [=, this](QNetworkRequest request) {
                if (cape.isEmpty()) return m_app->network()->deleteResource(request);
                request.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
                return m_app->network()->put(request, QJsonDocument(QJsonObject{{"capeId", cape}}).toJson(QJsonDocument::Compact));
            }, [=] {
                a->accountData()->minecraftProfile.currentCape = cape;
                done();
            });
        });
    });
}

void SkinLibrary::wearDefault()
{
    const auto a = account();
    if (m_busy || !a) return;
    setBusy(true);
    ready(a, [=, this] {
        send(a, QStringLiteral("/skins/active"), [this](const QNetworkRequest &request) { return m_app->network()->deleteResource(request); }, [=, this] {
            auto &skin = a->accountData()->minecraftProfile.skin;
            const auto done = [=, this] {
                keep(a);
                setBusy(false);
                emit finished({});
            };
            const QUrl url(skin.url);
            if (!skin.data.isEmpty() || url.scheme() != QLatin1String("https") || url.host() != QLatin1String("textures.minecraft.net")) {
                done();
                return;
            }
            auto *reply = m_app->network()->get(QNetworkRequest(url)); // The face of the default skin.
            connect(reply, &QNetworkReply::finished, this, [=, this] {
                reply->deleteLater();
                if (reply->error() == QNetworkReply::NoError) a->accountData()->minecraftProfile.skin.data = reply->read(LargestFile);
                done();
            });
        });
    });
}
