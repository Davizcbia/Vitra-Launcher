// SPDX-License-Identifier: GPL-3.0-only
#include "LaunchPins.h"
#include "InstanceEditorFiles.h"
#include "LateAnswer.h"
#include "minecraft/World.h"
#include "minecraft/launch/MinecraftTarget.h"
#include "ui/pages/instance/McClient.h"
#include "ui/pages/instance/McResolver.h"
#include <QElapsedTimer>
#include <QPointer>
#include <QTimer>
#include <QtEndian>

namespace {
constexpr int Patience = 6000;                  // ms, for a server's answer
constexpr qsizetype LargestIcon = 256 * 1024;   // of a server's, as text

QThreadPool *files()
{
    static QThreadPool *const pool = newLatePool();
    return pool;
}

QString modeName(const World &world)
{
    switch (world.gameType().type) {
    case GameType::Survival: return QStringLiteral("Survival");
    case GameType::Creative: return QStringLiteral("Creative");
    case GameType::Adventure: return QStringLiteral("Adventure");
    case GameType::Spectator: return QStringLiteral("Spectator");
    default: return {};
    }
}

QVariantMap readWorld(const QString &saves, const QString &folder)
{
    const QFileInfo place(QDir(saves).filePath(folder));
    if (saves.isEmpty() || folder.isEmpty() || !place.isDir() || !QFileInfo::exists(QDir(place.filePath()).filePath(QStringLiteral("level.dat"))))
        return {{"there", false}};
    World world(place);
    world.loadMetadata();
    // The game writes the picture anew under the same name: its time makes it another address.
    const QFileInfo icon(QDir(place.filePath()).filePath(QStringLiteral("icon.png")));
    QString address;
    if (icon.isFile()) {
        QUrl url = QUrl::fromLocalFile(icon.absoluteFilePath());
        url.setFragment(QString::number(icon.lastModified().toMSecsSinceEpoch()));
        address = url.toString(QUrl::FullyEncoded);
    }
    return {{"there", true}, {"name", world.isValid() && !world.name().isEmpty() ? world.name() : folder}, {"icon", address},
            {"played", world.isValid() && world.lastPlayed().isValid() ? world.lastPlayed().toMSecsSinceEpoch() : 0}, {"mode", world.isValid() ? modeName(world) : QString()}};
}

// Only a small PNG, whatever a server or its entry says.
QString serverIcon(QString text)
{
    text.remove(QLatin1Char('\n')).remove(QLatin1Char('\r'));
    static const QString start = QStringLiteral("data:image/png;base64,");
    if (text.startsWith(start))
        text.remove(0, start.size());
    if (text.isEmpty() || text.size() > LargestIcon)
        return {};
    // The size it unpacks to is in its first bytes; the game uses 64 x 64.
    const QByteArray png = QByteArray::fromBase64(text.toLatin1());
    if (png.size() < 24 || !png.startsWith("\x89PNG") || qFromBigEndian<quint32>(png.constData() + 16) > 512 || qFromBigEndian<quint32>(png.constData() + 20) > 512)
        return {};
    return start + text;
}
}

LaunchPins::LaunchPins(std::function<Place(const QString &)> place, QObject *parent)
    : QObject(parent), m_place(std::move(place)), m_answers(std::make_shared<LateAnswer<LaunchPins>>(this))
{
}

LaunchPins::~LaunchPins() { m_answers->gone(); }

void LaunchPins::watch(const QVariantList &pins)
{
    QList<Pin> next;
    QSet<QString> ids;
    for (const QVariant &value : pins) {
        const QVariantMap pin = value.toMap();
        next.append({pin.value("id").toString(), pin.value("key").toString(), pin.value("kind").toString(), pin.value("place").toString()});
        ids.insert(next.last().id);
    }
    QList<Pin> fresh;
    for (const Pin &pin : std::as_const(next))
        if (pin.kind == QLatin1String("server") && std::none_of(m_pins.cbegin(), m_pins.cend(), [&pin](const Pin &old) { return old.id == pin.id; }))
            fresh.append(pin);
    m_pins = next;
    m_facts.removeIf([&ids](const auto &fact) { return !ids.contains(fact.key()); });
    refresh();
    for (const Pin &pin : std::as_const(fresh))
        ask(pin);
}

void LaunchPins::refresh()
{
    struct Job { Pin pin; Place place; };
    QList<Job> jobs;
    for (const Pin &pin : std::as_const(m_pins))
        jobs.append({pin, m_place(pin.key)});
    const int run = ++m_run;
    if (jobs.isEmpty()) {
        emit changed();
        return;
    }
    files()->start([jobs, run, answers = m_answers] {
        QVariantMap found;
        QHash<QString, QVariantList> lists;
        for (const Job &job : jobs) {
            if (job.pin.kind == QLatin1String("world")) {
                found.insert(job.pin.id, readWorld(job.place.saves, job.pin.place));
                continue;
            }
            if (!lists.contains(job.place.servers)) {
                QStringList errors;
                lists.insert(job.place.servers, InstanceEditorFiles::servers(job.place.servers, errors));
            }
            // One that is not in the game's list any more can still be joined.
            QVariantMap facts{{"there", true}};
            for (const QVariant &value : std::as_const(lists[job.place.servers]))
                if (const QVariantMap server = value.toMap(); server.value("address").toString() == job.pin.place) {
                    facts.insert("name", server.value("name"));
                    facts.insert("icon", serverIcon(server.value("icon").toString()));
                    break;
                }
            found.insert(job.pin.id, facts);
        }
        answers->post([found, run](LaunchPins *self) {
            if (run != self->m_run)
                return;
            bool news = false;
            for (auto it = found.cbegin(); it != found.cend(); ++it) {
                // What a server answered stays, and so does its picture.
                QVariantMap facts = self->m_facts.value(it.key()).toMap();
                const QVariantMap before = facts, now = it.value().toMap();
                for (auto fact = now.cbegin(); fact != now.cend(); ++fact)
                    if (!(fact.key() == QLatin1String("icon") && fact.value().toString().isEmpty() && facts.contains("state")))
                        facts.insert(fact.key(), fact.value());
                if (facts != before) {
                    self->m_facts.insert(it.key(), facts);
                    news = true;
                }
            }
            if (news)
                emit self->changed();
        });
    });
}

void LaunchPins::list(const QString &key)
{
    files()->start([key, place = m_place(key), answers = m_answers] {
        QVariantList worlds, servers;
        const auto folders = QDir(place.saves).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QFileInfo &folder : folders)
            if (QVariantMap world = place.saves.isEmpty() ? QVariantMap() : readWorld(place.saves, folder.fileName()); world.value("there").toBool()) {
                world.insert("place", folder.fileName());
                worlds.append(world);
            }
        std::sort(worlds.begin(), worlds.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value("played").toLongLong() > b.toMap().value("played").toLongLong(); });
        QStringList errors;
        const auto known = InstanceEditorFiles::servers(place.servers, errors);
        for (const QVariant &value : known) {
            const QVariantMap server = value.toMap();
            servers.append(QVariantMap{{"place", server.value("address")}, {"name", server.value("name")}, {"icon", serverIcon(server.value("icon").toString())}});
        }
        answers->post([key, worlds, servers](LaunchPins *self) { emit self->listed(key, worlds, servers); });
    });
}

void LaunchPins::ask()
{
    for (const Pin &pin : std::as_const(m_pins))
        if (pin.kind == QLatin1String("server"))
            ask(pin);
}

void LaunchPins::put(const QString &id, const QVariantMap &news)
{
    m_asked.remove(id);
    if (std::none_of(m_pins.cbegin(), m_pins.cend(), [&id](const Pin &pin) { return pin.id == id; }))
        return;
    QVariantMap facts = m_facts.value(id).toMap();
    const QVariantMap before = facts;
    facts.insert(news);
    if (facts == before)
        return;
    m_facts.insert(id, facts);
    emit changed();
}

void LaunchPins::ask(const Pin &pin)
{
    if (m_asked.contains(pin.id))
        return;
    m_asked.insert(pin.id);
    const MinecraftTarget target = MinecraftTarget::parse(pin.place, false);
    // Everything for this question goes with it: with the answer, or once the patience is over.
    auto *question = new QObject(this);
    const auto answer = [this, question = QPointer<QObject>(question), id = pin.id](const QVariantMap &facts) {
        if (!question || question->property("answered").toBool())
            return;
        question->setProperty("answered", true);
        question->deleteLater();
        put(id, facts);
    };
    const QVariantMap silent{{"state", QStringLiteral("offline")}};
    QTimer::singleShot(Patience, question, [answer, silent] { answer(silent); });
    auto *resolver = new McResolver(question, target.address, target.port);
    connect(resolver, &McResolver::failed, question, [answer, silent] { answer(silent); });
    connect(resolver, &McResolver::succeeded, question, [question, answer, silent, address = target.address](const QString &ip, int port) {
        auto *client = new McClient(question, address, ip, quint16(port));
        connect(client, &McClient::failed, question, [answer, silent] { answer(silent); });
        connect(client, &McClient::succeeded, question, [client, answer](const QJsonObject &data) {
            const QJsonObject players = data.value("players").toObject();
            QVariantMap facts{{"state", QStringLiteral("online")}, {"online", players.value("online").toInt()}, {"most", players.value("max").toInt()}, {"ping", client->roundTrip()}};
            if (const QString icon = serverIcon(data.value("favicon").toString()); !icon.isEmpty())
                facts.insert("icon", icon);
            answer(facts);
        });
        client->getStatusData();
    });
    resolver->ping();
}
