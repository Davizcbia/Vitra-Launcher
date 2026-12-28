// SPDX-License-Identifier: GPL-3.0-only
#include "PlayStats.h"
#include <QCoreApplication>
#include <QLocale>
#include <QPointer>
#include <QThreadPool>

namespace {
struct Span { QDate from, to; }; // both included

Span spanOf(const QString &unit, int back, const QLocale &locale, QDate today)
{
    if (unit == QLatin1String("year")) {
        const QDate from(today.year() - back, 1, 1);
        return {from, from.addYears(1).addDays(-1)};
    }
    if (unit == QLatin1String("month")) {
        const QDate from = QDate(today.year(), today.month(), 1).addMonths(-back);
        return {from, from.addMonths(1).addDays(-1)};
    }
    const int into = (today.dayOfWeek() - int(locale.firstDayOfWeek()) + 7) % 7;
    const QDate from = today.addDays(-into - 7 * back);
    return {from, from.addDays(6)};
}

bool east(const QLocale &l) { return l.language() == QLocale::Chinese || l.language() == QLocale::Japanese; }
QString dayName(const QLocale &l, QDate d)
{
    if (east(l)) return l.toString(d, u"M月d日");
    if (l.language() == QLocale::Korean) return l.toString(d, u"M월 d일");
    return l.toString(d, l.language() == QLocale::English ? u"MMM d" : u"d MMM");
}
QString titleOf(const QString &unit, const Span &span, const QLocale &l, QDate today)
{
    if (unit == QLatin1String("year")) return east(l) ? QString::number(span.from.year()) + u'年' : QString::number(span.from.year());
    if (unit == QLatin1String("month"))
        return east(l) ? l.toString(span.from, u"yyyy年M月") : l.language() == QLocale::Korean ? l.toString(span.from, u"yyyy년 M월") : l.toString(span.from, u"MMMM yyyy");
    QString title = dayName(l, span.from) + QStringLiteral(" – ") + dayName(l, span.to);
    if (span.to.year() != today.year()) title += QStringLiteral(", ") + QString::number(span.to.year());
    return title;
}
}

PlayStats::PlayStats(PlayLog &log, std::function<QHash<QString, Known>()> known, std::function<QString()> language, QObject *parent)
    : QObject(parent), m_log(log), m_known(std::move(known)), m_language(std::move(language))
{
    connect(&log, &PlayLog::changed, this, [this] { if (m_open) read(); });
}

void PlayStats::open()
{
    m_open = true;
    read();
}

void PlayStats::close()
{
    m_open = m_ready = false;
    ++m_run;
    m_sessions = {};
}

void PlayStats::read()
{
    const int run = ++m_run;
    QThreadPool::globalInstance()->start([self = QPointer<PlayStats>(this), path = m_log.historyPath(), run] {
        auto all = PlayLog::read(path);
        QMetaObject::invokeMethod(qApp, [self, run, all = std::move(all)]() mutable {
            if (!self || self->m_run != run) return;
            self->m_sessions = std::move(all);
            self->m_ready = true;
            ++self->m_revision;
            emit self->changed();
        }, Qt::QueuedConnection);
    });
}

QVariantMap PlayStats::view(const QString &unit, int back, int bar) const
{
    const QLocale locale(m_language());
    const QDate today = m_log.now().date();
    const Span span = spanOf(unit, back, locale, today), earlier = spanOf(unit, back + 1, locale, today);
    const bool year = unit == QLatin1String("year");
    const int count = year ? 12 : int(span.from.daysTo(span.to)) + 1;
    const auto barOf = [&](QDate day) { return year ? day.month() - 1 : int(span.from.daysTo(day)); };
    const auto inside = [](const Span &s, QDate day) { return day >= s.from && day <= s.to; };

    struct Row { QString name; qint64 seconds = 0; int launches = 0; };
    QList<qint64> bars(count);
    QHash<QString, Row> rows;
    QMap<QDate, qint64> days;
    qint64 before = 0, longest = 0;
    int launches = 0;
    QString longestName;
    QDate first, last;
    const auto known = m_known();
    for (const auto &session : m_sessions) {
        qint64 here = 0;
        for (auto it = session.days.cbegin(); it != session.days.cend(); ++it) {
            if (!first.isValid() || it.key() < first) first = it.key();
            if (it.key() > last) last = it.key();
            if (inside(earlier, it.key())) before += it.value();
            if (!inside(span, it.key())) continue;
            const int at = barOf(it.key());
            bars[at] += it.value();
            if (bar >= 0 && at != bar) continue;
            days[it.key()] += it.value();
            here += it.value();
        }
        if (!here) continue;
        Row &row = rows[session.instance];
        const auto now = known.constFind(session.instance);
        row.name = now != known.cend() ? now->name : session.name;
        row.seconds += here;
        // Counted where it began, or a night would be two.
        const QDate begun = session.days.firstKey();
        if (inside(span, begun) && (bar < 0 || barOf(begun) == bar)) { ++row.launches; ++launches; }
        if (session.seconds > longest) { longest = session.seconds; longestName = row.name; }
    }

    QVariantList barList, rowList;
    qint64 total = 0;
    for (int i = 0; i < count; ++i) {
        const QDate day = year ? QDate(span.from.year(), i + 1, 1) : span.from.addDays(i);
        QString label, name;
        if (year) { label = locale.standaloneMonthName(i + 1, east(locale) ? QLocale::ShortFormat : QLocale::NarrowFormat); name = locale.standaloneMonthName(i + 1); }
        else if (count == 7) { label = locale.dayName(day.dayOfWeek(), QLocale::ShortFormat); name = locale.dayName(day.dayOfWeek()) + QStringLiteral(", ") + dayName(locale, day); }
        else { label = i % 7 == 0 ? QString::number(day.day()) : QString(); name = dayName(locale, day); }
        if (bar < 0 || bar == i) total += bars[i];
        barList << QVariantMap{{"seconds", bars[i]}, {"label", label}, {"name", name}, {"ahead", day > today}};
    }
    for (auto it = rows.cbegin(); it != rows.cend(); ++it) {
        const auto now = known.constFind(it.key());
        rowList << QVariantMap{{"key", now != known.cend() ? now->key : QString()}, {"name", it->name}, {"seconds", it->seconds}, {"launches", it->launches}, {"gone", now == known.cend()}};
    }
    std::stable_sort(rowList.begin(), rowList.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()["seconds"].toLongLong() > b.toMap()["seconds"].toLongLong(); });
    // A day's average: of the days that have been, from the first one ever recorded.
    const QDate from = first.isValid() ? qMax(span.from, first) : span.from, to = qMin(span.to, today);
    const qint64 been = from <= to ? from.daysTo(to) + 1 : 0;
    qint64 all = 0;
    for (const qint64 seconds : std::as_const(bars)) all += seconds;
    return {{"title", bar >= 0 ? barList[qMin(bar, count - 1)].toMap()["name"] : titleOf(unit, span, locale, today)},
            {"bars", barList}, {"rows", rowList}, {"seconds", total}, {"before", before}, {"average", been ? all / been : 0}, {"launches", launches}, {"longest", longest},
            {"longestName", longestName}, {"days", days.size()}, {"older", first.isValid() && first < span.from}, {"newer", back > 0},
            {"since", first.isValid() ? east(locale) ? locale.toString(first, u"yyyy年M月d日") : locale.toString(first, QLocale::LongFormat) : QString()}, {"empty", m_sessions.isEmpty()}};
}
