// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDate>
#include <QDateTime>
#include <QHash>
#include <QList>
#include <QMap>
#include <QObject>
#include <QString>
#include <QThreadPool>
#include <QTimer>
#include <functional>
#include <memory>

// Every time a game was played: one line each in play-history.jsonl, on this computer only.
//
// The time is counted while the game runs, minute by minute, onto the day it is at that moment.
// So midnight, another time zone, summer time and a clock that is set back need no thought
// afterwards, and the hours a computer sleeps with a game open are nobody's play time. What is
// under way is kept in play-open.json: a launcher that went away in the middle (a crash, a power
// cut) finds it at the next start and enters it then, up to the last minute.
class PlayLog final : public QObject {
    Q_OBJECT
   public:
    struct Session {
        QString instance;             // the instance's uuid: it survives a new name or folder
        QString name;                 // as it was then: a deleted instance keeps it
        QDateTime start;
        qint64 seconds = 0;
        QMap<QDate, qint64> days;
    };
    explicit PlayLog(const QString& folder, QObject* parent = nullptr);
    ~PlayLog() override;
    // The launcher's, in its data folder.
    static PlayLog& instance();

    void begin(const QString& instance, const QString& name);
    qint64 end(const QString& instance);           // seconds; 0 for one that was not begun
    qint64 played(const QString& instance) const;  // so far
    // What an earlier launcher left behind; entered in the history by this.
    QList<Session> recover();
    void clear();
    void flush();                                  // until everything is written

    QString historyPath() const { return m_history; }
    // All of them, oldest first. Lines that are damaged are left out. For any thread.
    static QList<Session> read(const QString& historyPath);

    // Tests put a clock of their own here.
    std::function<QDateTime()> now = [] { return QDateTime::currentDateTime(); };
    std::function<qint64()> ticks;                 // ms, never set back
    void tick();

   signals:
    void changed();                                // a time was entered, or all of them are gone

   private:
    struct Open {
        Session session;
        qint64 last = 0;
    };
    void count(Open& open);
    void keepOpen();
    void append(const Session& session);
    static QByteArray line(const Session& session);
    static bool parse(const QByteArray& line, Session& session);

    QString m_history, m_open;
    QHash<QString, Open> m_running;
    QTimer m_minute;
    // Lines that could not be written yet; for the writer's thread only.
    std::shared_ptr<QByteArrayList> m_waiting = std::make_shared<QByteArrayList>();
    QThreadPool m_writer;  // one thread: in order, and away from the interface
};
