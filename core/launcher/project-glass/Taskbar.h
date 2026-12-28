// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QWindow>
#include <functional>

// The launcher's button on the Windows taskbar: a right click lists what is pinned to the Launch
// page and what was played last, each starts at once; and a download fills the button.
class Taskbar final : public QObject {
    Q_OBJECT
    // false: the button's menu has nothing of the launcher's in it.
    Q_PROPERTY(bool listed MEMBER m_listed WRITE setListed NOTIFY changed)
    // [{key: instance, kind: "world", "server" or "friend", place, label}]
    Q_PROPERTY(QVariantList pins MEMBER m_pins WRITE setPins NOTIFY changed)
    // The menu as it was last made: [{group, title, note, arguments}]
    Q_PROPERTY(QVariantList entries READ entries NOTIFY entriesChanged)
public:
    struct Played { QString id, name; qint64 last = 0; };
    explicit Taskbar(std::function<QList<Played>()> played, const QStringList &ownArguments, QObject *parent = nullptr);
    void setListed(bool listed);
    void setPins(const QVariantList &pins);
    QVariantList entries() const { return m_entries; }
    Q_INVOKABLE void refresh() { m_soon.start(); }          // something was played, renamed or deleted
    // 0..1; 0: at work, but how far is not known; less: nothing.
    Q_INVOKABLE void setProgress(QWindow *window, qreal value);

signals:
    void changed();
    void entriesChanged();

private:
    void make();
    std::function<QList<Played>()> m_played;
    QString m_folder;           // "-d …", if this launcher was started for another data folder
    QTimer m_soon;
    bool m_listed = false, m_made = false;
    QVariantList m_pins, m_entries;
};
