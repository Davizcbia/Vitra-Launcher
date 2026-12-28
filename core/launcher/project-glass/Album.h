// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>
#include <QSet>
#include <QUrl>
#include <QVariantList>
#include <functional>
#include <memory>

template <typename T>
class LateAnswer;

// The screenshots of all instances (AlbumPage.qml). Read when the page opens, on a thread of its
// own, and let go when it closes; the pictures themselves come from PictureStore.
class Album final : public QObject {
    Q_OBJECT
    // Newest first: [{key, from (the instance's name), file (an address), name, time (ms since 1970)}]
    Q_PROPERTY(QVariantList shots READ shots NOTIFY changed)
    // Counts the lists there have been.
    Q_PROPERTY(int edition READ edition NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    struct Place { QString key, name, folder; };
    explicit Album(std::function<QList<Place>()> places, QObject *parent = nullptr);
    ~Album() override;
    QVariantList shots() const { return m_shots; }
    int edition() const { return m_edition; }
    bool busy() const { return m_busy; }
    Q_INVOKABLE void read();
    Q_INVOKABLE void forget();
    // The picture and the file: whatever it is pasted into takes the one it can use. Answers with copied.
    Q_INVOKABLE void copy(const QUrl &file);
    // To the Recycle Bin. Answers with removed.
    Q_INVOKABLE void remove(const QUrl &file);

signals:
    void changed();
    void busyChanged();
    void copied(bool ok);
    void removed(const QUrl &file, bool ok);

private:
    bool has(const QUrl &file) const;
    void setShots(const QVariantList &shots);
    void setBusy(bool on);
    std::function<QList<Place>()> m_places;
    std::shared_ptr<LateAnswer<Album>> m_answers;
    QVariantList m_shots;
    bool m_busy = false;
    int m_run = 0;
    int m_edition = 0;
};
