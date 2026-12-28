// SPDX-License-Identifier: GPL-3.0-only
#include "PlayLog.h"
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>

namespace {
constexpr int Minute = 60000;
constexpr qint64 LongestStep = 100000;  // ms: a longer one was spent asleep
}  // namespace

PlayLog::PlayLog(const QString& folder, QObject* parent)
    : QObject(parent), m_history(QDir(folder).filePath("play-history.jsonl")), m_open(QDir(folder).filePath("play-open.json"))
{
    ticks = [clock = [] { QElapsedTimer t; t.start(); return t; }()] { return clock.elapsed(); };
    m_writer.setMaxThreadCount(1);
    m_minute.setInterval(Minute);
    connect(&m_minute, &QTimer::timeout, this, &PlayLog::tick);
}

PlayLog::~PlayLog()
{
    flush();
}

PlayLog& PlayLog::instance()
{
    // The launcher works in its data folder.
    static auto* log = new PlayLog(QDir::currentPath(), qApp);
    return *log;
}

void PlayLog::flush()
{
    m_writer.waitForDone();
}

void PlayLog::begin(const QString& instance, const QString& name)
{
    if (instance.isEmpty())
        return;
    end(instance);  // Two of one uuid: the first one's time is kept.
    Open open;
    open.session.instance = instance;
    open.session.name = name;
    open.session.start = now();
    open.last = ticks();
    m_running.insert(instance, open);
    if (!m_minute.isActive())  // Another game's minute goes on.
        m_minute.start();
    keepOpen();
}

void PlayLog::count(Open& open)
{
    const qint64 at = ticks(), step = qMin(LongestStep, at - open.last);
    // Whole seconds; the rest waits for the next step.
    const qint64 seconds = step / 1000;
    open.last = at - (step == LongestStep ? 0 : step % 1000);
    if (seconds <= 0)
        return;
    open.session.seconds += seconds;
    open.session.days[now().addSecs(-seconds / 2).date()] += seconds;  // the minute before midnight is still today's
}

void PlayLog::tick()
{
    for (Open& open : m_running)
        count(open);
    keepOpen();
}

qint64 PlayLog::played(const QString& instance) const
{
    const auto it = m_running.constFind(instance);
    return it == m_running.cend() ? 0 : it->session.seconds + qBound<qint64>(0, ticks() - it->last, LongestStep) / 1000;
}

qint64 PlayLog::end(const QString& instance)
{
    if (!m_running.contains(instance))
        return 0;
    Open open = m_running.take(instance);
    count(open);
    if (m_running.isEmpty())
        m_minute.stop();
    // The history first: what is in both is found twice, what is in neither is lost. A line that
    // could not be written stays with the open ones.
    if (open.session.seconds > 0)
        append(open.session);
    keepOpen();
    if (open.session.seconds > 0)
        m_writer.start([this] { QMetaObject::invokeMethod(this, &PlayLog::changed, Qt::QueuedConnection); });
    return open.session.seconds;
}

QByteArray PlayLog::line(const Session& session)
{
    QJsonObject days;
    for (auto it = session.days.cbegin(); it != session.days.cend(); ++it)
        days.insert(it.key().toString(Qt::ISODate), it.value());
    return QJsonDocument(QJsonObject{ { "i", session.instance },
                                      { "n", session.name },
                                      { "t", session.start.toMSecsSinceEpoch() },
                                      { "s", session.seconds },
                                      { "d", days } })
        .toJson(QJsonDocument::Compact);
}

bool PlayLog::parse(const QByteArray& line, Session& session)
{
    const QJsonObject o = QJsonDocument::fromJson(line).object();
    session.instance = o["i"].toString();
    session.name = o["n"].toString();
    session.start = QDateTime::fromMSecsSinceEpoch(o["t"].toInteger());
    session.seconds = o["s"].toInteger();
    session.days.clear();
    const QJsonObject days = o["d"].toObject();
    for (auto it = days.begin(); it != days.end(); ++it) {
        const QDate day = QDate::fromString(it.key(), Qt::ISODate);
        // A day has no more than that; anything else is damage.
        if (const qint64 seconds = it.value().toInteger(); day.isValid() && seconds > 0 && seconds <= 26 * 3600)
            session.days.insert(day, seconds);
    }
    return !session.instance.isEmpty() && session.seconds > 0 && !session.days.isEmpty();
}

namespace {
// On the writer's thread: the lines that wait, all or none.
void writeLines(const QString& path, QByteArrayList& lines)
{
    if (lines.isEmpty())
        return;
    QFile file(path);
    if (!file.open(QIODevice::ReadWrite)) {
        qWarning() << "Play history: not written yet:" << file.errorString();
        return;
    }
    const qint64 size = file.size();
    // A line that was cut off by a power failure must not swallow this one.
    bool cut = false;
    if (size > 0) {
        file.seek(size - 1);
        cut = file.read(1) != "\n";
    }
    file.seek(size);
    const QByteArray text = (cut ? "\n" : "") + lines.join('\n') + '\n';
    if (file.write(text) != text.size() || !file.flush()) {
        qWarning() << "Play history: not written yet:" << file.errorString();
        file.resize(size);
        return;
    }
    lines.clear();
}
}  // namespace

void PlayLog::append(const Session& session)
{
    m_writer.start([path = m_history, text = line(session), waiting = m_waiting] {
        *waiting << text;
        writeLines(path, *waiting);
    });
}

void PlayLog::keepOpen()
{
    QJsonArray all;
    for (const Open& open : std::as_const(m_running))
        all.append(QJsonDocument::fromJson(line(open.session)).object());
    m_writer.start([path = m_open, history = m_history, all, waiting = m_waiting]() mutable {
        writeLines(history, *waiting);
        for (const QByteArray& text : std::as_const(*waiting))
            all.append(QJsonDocument::fromJson(text).object());
        if (all.isEmpty()) {
            QFile::remove(path);
            return;
        }
        QSaveFile file(path);
        if (file.open(QIODevice::WriteOnly)) {
            file.write(QJsonDocument(all).toJson(QJsonDocument::Compact));
            file.commit();
        }
    });
}

QList<PlayLog::Session> PlayLog::recover()
{
    flush();
    QList<Session> found;
    QFile file(m_open);
    if (!m_running.isEmpty() || !file.open(QIODevice::ReadOnly))
        return found;
    const QJsonArray all = QJsonDocument::fromJson(file.readAll()).array();
    file.close();
    // It can have been entered already, just before the end.
    const QList<Session> known = all.isEmpty() ? QList<Session>() : read(m_history);
    for (const auto& value : all) {
        Session session;
        if (!parse(QJsonDocument(value.toObject()).toJson(QJsonDocument::Compact), session))
            continue;
        const bool entered = std::any_of(known.begin(), known.end(), [&](const Session& s) { return s.instance == session.instance && s.start == session.start; });
        if (entered)
            continue;
        append(session);
        found << session;
    }
    keepOpen();  // Nothing is open: only what could not be entered is left in it.
    return found;
}

QList<PlayLog::Session> PlayLog::read(const QString& historyPath)
{
    QList<Session> all;
    QFile file(historyPath);
    if (!file.open(QIODevice::ReadOnly))
        return all;
    while (!file.atEnd()) {
        Session session;
        const QByteArray text = file.readLine(1 << 16);
        if (parse(text, session))
            all << session;
    }
    std::stable_sort(all.begin(), all.end(), [](const Session& a, const Session& b) { return a.start < b.start; });
    return all;
}

void PlayLog::clear()
{
    m_writer.start([this, path = m_history, waiting = m_waiting] {
        waiting->clear();
        QFile::remove(path);
        QMetaObject::invokeMethod(this, &PlayLog::changed, Qt::QueuedConnection);
    });
}
