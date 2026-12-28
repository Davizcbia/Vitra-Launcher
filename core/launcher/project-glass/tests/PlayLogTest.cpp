// SPDX-License-Identifier: GPL-3.0-only
// The play history: midnight, sleep, a clock set back, two games at once, a power cut, damage, many lines.
#include "../../PlayLog.h"
#include "../PlayStats.h"
#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QTemporaryDir>
#include <QTimeZone>
#include <cstdio>

static int failures = 0;
#define CHECK(x) do { if (!(x)) { ++failures; std::printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)

struct Clock {
    QDateTime wall; qint64 ms = 1000;
    void on(PlayLog& log) { log.now = [this] { return wall; }; log.ticks = [this] { return ms; }; }
    void pass(PlayLog& log, int minutes) { for (int i = 0; i < minutes; ++i) { wall = wall.addSecs(60); ms += 60000; log.tick(); } }
};
static void settle() { for (int i = 0; i < 20; ++i) { QCoreApplication::processEvents(); QThread::msleep(5); } }

int main(int argc, char** argv)
{
    QCoreApplication app(argc, argv);
    QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedStates));
    { // Over midnight, then asleep for eight hours
        QTemporaryDir dir; PlayLog log(dir.path()); Clock c{QDateTime(QDate(2026, 12, 26), QTime(23, 30))}; c.on(log);
        log.begin("a", "Alpha"); c.pass(log, 60);
        CHECK(log.played("a") == 3600);
        c.wall = c.wall.addSecs(8 * 3600); c.ms += 8LL * 3600000; log.tick();
        CHECK(log.played("a") <= 3600 + 100);
        c.wall = c.wall.addSecs(-3 * 3600); c.pass(log, 5); // set back: never less
        CHECK(log.end("a") >= 3900); CHECK(log.end("a") == 0); log.flush();
        const auto all = PlayLog::read(log.historyPath());
        CHECK(all.size() == 1); CHECK(all[0].days.size() == 2); CHECK(all[0].days[QDate(2026, 12, 26)] >= 1740 && all[0].days[QDate(2026, 12, 26)] <= 1860);
        qint64 sum = 0; for (auto s : all[0].days) sum += s; CHECK(sum == all[0].seconds); CHECK(!QFile::exists(dir.filePath("play-open.json")));
    }
    { // Another time zone in the middle: the days are those on the clock at the time
        QTemporaryDir dir; PlayLog log(dir.path()); Clock c{QDateTime(QDate(2026, 6, 1), QTime(22, 0), QTimeZone("Asia/Shanghai"))}; c.on(log);
        log.begin("a", "Alpha"); c.pass(log, 60); c.wall = c.wall.toTimeZone(QTimeZone("America/New_York")); c.pass(log, 60); log.end("a"); log.flush();
        const auto all = PlayLog::read(log.historyPath()); CHECK(all.size() == 1 && all[0].seconds == 7200 && all[0].days.value(QDate(2026, 6, 1)) == 7200);
    }
    { // Two at once; one still open as the power goes; found at the next start, once
        QTemporaryDir dir; Clock c{QDateTime(QDate(2026, 12, 26), QTime(12, 0))};
        { PlayLog log(dir.path()); c.on(log); log.begin("a", "Alpha"); c.pass(log, 10); log.begin("b", "Beta"); c.pass(log, 10); CHECK(log.end("a") == 1200); }
        QFile::copy(dir.filePath("play-open.json"), dir.filePath("kept"));
        { PlayLog log(dir.path()); c.on(log); const auto left = log.recover(); CHECK(left.size() == 1 && left[0].instance == "b" && left[0].seconds == 600); log.flush(); CHECK(PlayLog::read(log.historyPath()).size() == 2); CHECK(log.recover().isEmpty()); }
        QFile::rename(dir.filePath("kept"), dir.filePath("play-open.json")); // Entered, but not taken off the list yet
        { PlayLog log(dir.path()); c.on(log); CHECK(log.recover().isEmpty()); log.flush(); CHECK(PlayLog::read(log.historyPath()).size() == 2); }
    }
    { // Damage: a cut last line, nonsense, a day of 90 hours; the next one is whole all the same
        QTemporaryDir dir; Clock c{QDateTime(QDate(2026, 12, 26), QTime(12, 0))}; PlayLog log(dir.path()); c.on(log);
        QFile f(log.historyPath()); f.open(QIODevice::WriteOnly);
        f.write("{\"i\":\"x\",\"n\":\"X\",\"t\":1766000000000,\"s\":60,\"d\":{\"2026-12-01\":60}}\n\0\0garbage\n[]\n{\"i\":\"y\",\"n\":\"Y\",\"t\":1,\"s\":324000,\"d\":{\"2026-12-01\":324000}}\n{\"i\":\"z\",\"n\":\"cut of"); f.close();
        log.begin("a", "Alpha"); c.pass(log, 3); log.end("a"); log.flush();
        const auto all = PlayLog::read(log.historyPath()); CHECK(all.size() == 2); CHECK(all.last().instance == "a" || all.first().instance == "a");
        QFile(dir.filePath("play-open.json")).open(QIODevice::WriteOnly); CHECK(log.recover().isEmpty());
        log.clear(); log.flush(); CHECK(PlayLog::read(log.historyPath()).isEmpty());
    }
    { // The history cannot be written (locked, a full disk): the time waits, over an end as well, and is entered once
        QTemporaryDir dir; Clock c{QDateTime(QDate(2026, 12, 26), QTime(12, 0))}; const QString path = dir.filePath("play-history.jsonl"); QDir().mkpath(path);
        { PlayLog log(dir.path()); c.on(log); log.begin("a", "Alpha"); c.pass(log, 10); CHECK(log.end("a") == 600); log.flush(); CHECK(QFile::exists(dir.filePath("play-open.json"))); log.begin("b", "Beta"); c.pass(log, 5); CHECK(log.end("b") == 300); }
        { PlayLog log(dir.path()); c.on(log); log.recover(); log.flush(); CHECK(QFile::exists(dir.filePath("play-open.json"))); QDir().rmdir(path); log.begin("c", "Gamma"); c.pass(log, 1); log.end("c"); log.flush(); }
        const auto all = PlayLog::read(path); CHECK(all.size() == 3 && all[0].seconds == 600 && all[1].seconds == 300 && all[2].instance == "c"); CHECK(!QFile::exists(dir.filePath("play-open.json")));
    }
    { // A folder copied by hand has the uuid of the first: neither's time is lost
        QTemporaryDir dir; Clock c{QDateTime(QDate(2026, 12, 26), QTime(12, 0))}; PlayLog log(dir.path()); c.on(log);
        log.begin("a", "Alpha"); c.pass(log, 10); log.begin("a", "Alpha copy"); c.pass(log, 5); log.end("a"); log.end("a"); log.flush();
        const auto all = PlayLog::read(log.historyPath()); CHECK(all.size() == 2 && all[0].seconds == 600 && all[1].seconds == 300);
    }
    { // The sheet's numbers
        QTemporaryDir dir; Clock c{QDateTime(QDate(2026, 12, 24), QTime(23, 0))}; PlayLog log(dir.path()); c.on(log); // A Thursday
        log.begin("a", "Old name"); c.pass(log, 120); log.end("a"); log.begin("gone", "Gone"); c.pass(log, 30); log.end("gone");
        c.wall = QDateTime(QDate(2026, 12, 31), QTime(20, 0)); log.begin("a", "Old name"); c.pass(log, 60); log.end("a"); log.flush();
        PlayStats stats(log, [] { return QHash<QString, PlayStats::Known>{{"a", {"prism:A", "New name"}}}; }, [] { return QString("en_US"); });
        stats.open(); for (int i = 0; i < 100 && !stats.ready(); ++i) settle(); CHECK(stats.ready());
        const auto now = stats.view("week", 0, -1), last = stats.view("week", 1, -1); // Weeks begin on Sunday there
        CHECK(now["seconds"].toLongLong() == 3600 && now["before"].toLongLong() == 9000 && now["launches"].toInt() == 1 && now["older"].toBool() && !now["newer"].toBool());
        CHECK(last["seconds"].toLongLong() == 9000 && last["launches"].toInt() == 2 && last["days"].toInt() == 2 && last["longest"].toLongLong() == 7200 && last["longestName"].toString() == "New name");
        const auto rows = last["rows"].toList(); CHECK(rows.size() == 2 && rows[0].toMap()["name"] == "New name" && rows[1].toMap()["gone"].toBool());
        const auto bars = last["bars"].toList(); CHECK(bars.size() == 7 && bars[4].toMap()["seconds"].toLongLong() == 3600 && bars[5].toMap()["seconds"].toLongLong() == 5400);
        CHECK(stats.view("week", 1, 5)["seconds"].toLongLong() == 5400 && stats.view("week", 1, 5)["launches"].toInt() == 1);
        CHECK(last["average"].toLongLong() == 9000 / 3); // Thursday to Saturday: nothing is known of before
        CHECK(stats.view("month", 0, -1)["bars"].toList().size() == 31 && stats.view("month", 0, -1)["seconds"].toLongLong() == 12600);
        CHECK(stats.view("year", 0, -1)["bars"].toList().size() == 12 && stats.view("year", 0, 11)["seconds"].toLongLong() == 12600);
    }
    { // Fifty thousand
        QTemporaryDir dir; PlayLog log(dir.path()); QFile f(log.historyPath()); f.open(QIODevice::WriteOnly); QDate d(2015, 1, 1);
        for (int i = 0; i < 50000; ++i) { const auto day = d.addDays(i / 12).toString(Qt::ISODate).toUtf8(); f.write("{\"i\":\"u" + QByteArray::number(i % 40) + "\",\"n\":\"Instance\",\"t\":" + QByteArray::number(1420070400000LL + i * 7200000LL) + ",\"s\":3000,\"d\":{\"" + day + "\":3000}}\n"); }
        f.close(); QElapsedTimer t; t.start(); const auto all = PlayLog::read(log.historyPath()); const auto read = t.elapsed(); CHECK(all.size() == 50000);
        PlayStats stats(log, [] { return QHash<QString, PlayStats::Known>(); }, [] { return QString("zh_CN"); }); log.now = [] { return QDateTime(QDate(2026, 5, 1), QTime(12, 0)); };
        stats.open(); for (int i = 0; i < 200 && !stats.ready(); ++i) settle(); t.restart(); const auto v = stats.view("year", 1, -1); std::printf("50000 sessions: read %lld ms, a view %lld ms, %s\n", read, t.elapsed(), v["since"].toString().toUtf8().constData());
        CHECK(v["seconds"].toLongLong() > 0);
    }
    std::printf(failures ? "%d failures\n" : "PlayLog: all passed\n", failures);
    return failures ? 1 : 0;
}
