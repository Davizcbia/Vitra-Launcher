// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QHash>
#include <QObject>
#include <QUrl>
#include <functional>

// Settings › Updates › Export diagnostic report: one zip with what is needed to find a fault on
// somebody else's computer. It is only saved, never sent. Nothing that says who the user is
// goes into it: names, addresses, keys, the user's folder and the places of files in the settings
// are replaced on the way in, and accounts, worlds, pictures and chats are left out altogether.
class Diagnostics final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    // names: what must not appear (account names), read when a report is made.
    // sections: extra parts, title -> lines, read on the interface thread.
    Diagnostics(std::function<QStringList()> names, std::function<QHash<QString, QStringList>()> sections, QObject* parent = nullptr);

    bool busy() const { return m_busy; }
    Q_INVOKABLE QUrl suggestedName() const;
    Q_INVOKABLE void exportReport(const QUrl& target);

    // Notes in the logs folder that the launcher is running, and leaves a short note there if it
    // crashes (which module, which addresses; nothing of what was in memory).
    static void begin();
    static void end();

signals:
    void busyChanged();
    void finished(const QUrl& file, const QString& error);

private:
    static QString cleaned(QString text, const QStringList& names);
    std::function<QStringList()> m_names;
    std::function<QHash<QString, QStringList>()> m_sections;
    bool m_busy = false;
};
