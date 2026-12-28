// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>
#include <QSet>
#include <QVariantMap>
#include <functional>
#include <memory>

template <typename T>
class LateAnswer;

// The worlds and servers on the Launch page. Which ones is the interface's to keep (a setting,
// Main.qml); what they are called and look like is read here, from the instance's own files, on
// a thread of its own. Servers are asked how many play there and how far away they are.
class LaunchPins final : public QObject {
    Q_OBJECT
    // Pin id -> what is known of it:
    //     name, icon (an address for an Image, or ""), there (false: the folder is gone)
    //     world:  played (ms since 1970, 0: never), mode ("Survival", "Creative", "Adventure", "Spectator", "")
    //     server: state ("", "online", "offline"), online, most, ping (ms)
    Q_PROPERTY(QVariantMap facts READ facts NOTIFY changed)
public:
    // Where an instance keeps them.
    struct Place { QString saves, servers; };
    explicit LaunchPins(std::function<Place(const QString &)> place, QObject *parent = nullptr);
    ~LaunchPins() override;
    QVariantMap facts() const { return m_facts; }
    // [{id, key, kind: "world" or "server", place: the world's folder or the server's address}]
    Q_INVOKABLE void watch(const QVariantList &pins);
    Q_INVOKABLE void refresh();     // reads the files again
    Q_INVOKABLE void ask();         // the servers
    // Everything an instance has, to choose from. Answers with listed.
    Q_INVOKABLE void list(const QString &key);

signals:
    void changed();
    void listed(const QString &key, const QVariantList &worlds, const QVariantList &servers);

private:
    struct Pin { QString id, key, kind, place; };
    void ask(const Pin &pin);
    void put(const QString &id, const QVariantMap &facts);
    std::function<Place(const QString &)> m_place;
    std::shared_ptr<LateAnswer<LaunchPins>> m_answers;
    QList<Pin> m_pins;
    QVariantMap m_facts;
    QSet<QString> m_asked;          // servers that have not answered yet
    int m_run = 0;
};
