// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "PlayLog.h"
#include <QObject>
#include <QVariantMap>

// What the play history says about a week, a month or a year, for the sheet that shows it
// (PlayTimeSheet.qml). The history is read when that opens, away from the interface, and let go
// when it closes.
class PlayStats final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    Q_PROPERTY(int revision READ revision NOTIFY changed) // read by what calls view()
public:
    struct Known { QString key, name; };
    // known: the instances there are now, by uuid. language: the interface's.
    PlayStats(PlayLog &log, std::function<QHash<QString, Known>()> known, std::function<QString()> language, QObject *parent = nullptr);
    bool ready() const { return m_ready; }
    int revision() const { return m_revision; }
    Q_INVOKABLE void open();
    Q_INVOKABLE void close();
    Q_INVOKABLE void clear() { m_log.clear(); }
    // unit: week, month or year; back: how many of them ago; bar: only that day or month, -1 for all.
    // bars    [{seconds, label, name, ahead}]
    // rows    [{key, name, seconds, launches, gone}], the most played first
    // title, seconds, before (the same of the one before), average (of a day that has been),
    // launches, longest, longestName, days, older and newer: whether there is something to turn to,
    // since: the first day of the history
    Q_INVOKABLE QVariantMap view(const QString &unit, int back, int bar) const;

signals:
    void changed();

private:
    void read();
    PlayLog &m_log;
    std::function<QHash<QString, Known>()> m_known;
    std::function<QString()> m_language;
    QList<PlayLog::Session> m_sessions;
    bool m_open = false, m_ready = false;
    int m_revision = 0, m_run = 0;
};
