// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QSet>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <memory>

// How each instance's card looks: its own picture, where it sits, the colour behind it.
//
// Every instance keeps this itself, in <instance>/.vitra/card.json beside its picture
// (InstanceBackground.h), with the picture's name instead of its full path. So it goes along
// when the folder is moved, renamed or copied to another computer, and one bad file can cost
// one card at most. Until 2026-12-24 all of them were one string in the registry with full
// paths, which could be lost as a whole while the pictures were still there.
//
// Files are replaced in one step, on a thread of their own. An old picture is only deleted
// after the user chose another one or none, once the record that no longer needs it is on
// the disk. A picture without a record is taken back.
//
// While another program holds a record, changes to that card are shown and kept waiting, and go
// into the record once it can be read.
//
// The record can come from a stranger, inside an imported instance: a picture is only ever a
// plain name in the instance's own folder, never a path.
template <typename T>
class LateAnswer;

class CardStore final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap records READ records NOTIFY recordsChanged)
public:
    explicit CardStore(QObject* parent = nullptr);
    ~CardStore() override; // Writes what is still waiting.

    // Instance key -> {background: <file URL or "">, backgroundFit, backgroundScale, ...}.
    QVariantMap records() const { return m_records; }
    bool hasPicture(const QString& key) const;

    // The instances there are now, key -> folder. Reads the records of new ones.
    void sync(const QHash<QString, QString>& roots);

    // Merges the patch into the instance's record and saves it.
    Q_INVOKABLE void update(const QString& key, const QVariantMap& patch) { updateMany({ key }, patch); }
    // The same patch for many cards, with one recordsChanged for all of them.
    Q_INVOKABLE void updateMany(const QStringList& keys, const QVariantMap& patch);
    // A copy of the picture becomes the cards' picture. False: not an acceptable picture, or
    // it could not be copied for every card; those cards then stay as they are.
    Q_INVOKABLE bool setPicture(const QString& key, const QUrl& source) { return setPictures({ key }, source); }
    Q_INVOKABLE bool setPictures(const QStringList& keys, const QUrl& source);

    // For the diagnostic report: one line per instance, without names or paths.
    QStringList report() const;

signals:
    void recordsChanged();
    void failed(const QString& reason);

private:
    struct Card {
        QString root;
        QJsonObject saved;     // as in the file: background is a name in the folder; "" was chosen, absent is not known
        QString origin;        // "file", "registry", "found again", ""
        qint64 stamp = 0;      // the file as last read or written; 0: not there, or not read
        int version = 0;       // of the last change, to know whether a write brought the newest
        bool missing = false;  // it names a picture that is not there
        QJsonObject waiting;   // changed while the file was held: goes on top of what is in it
        QString elsewhere;     // the old record's picture outside the instance's folder, to be copied (fetch)
        bool unread = false;   // another program held the file: read again soon, at the next sync and before writing
        bool pending = false;  // that picture is not copied yet; if it cannot be, tried again at the next start
        bool prune = false;    // the user changed the picture: the others can go once this is saved
    };
    struct Job {
        QString key, root, error;
        QByteArray bytes;
        int version;
        qint64 stamp = 0;
    };
    void readOldRecords();
    void imported(const QString& key);
    Card load(const QString& key, const QString& root);
    void findPicture(const QString& key, Card& card) const;
    static void searchFolder(Card& card);
    void fetch();
    void fetched(const QString& key, const QString& root, const QString& name);
    bool change(const QString& key, QJsonObject values);
    void touch(const QString& key, Card& card);
    bool anyWaiting() const;
    bool anyHeld() const;  // also those that could only not be read
    void retry();
    void tell(const QString& reason);
    void again();
    void show(const QStringList& changed, const char* reason);
    void save();
    void saved(const QList<Job>& jobs);
    static void prune(const Card& card);
    void publish(const QStringList& keys, const char* reason);
    static QJsonObject current(const Card& card);
    static QVariantMap shown(Card& card);

    QHash<QString, Card> m_cards;
    QVariantMap m_records;
    QJsonObject m_old;  // Records of the time they were in the registry, not taken over yet.
    QSet<QString> m_unsaved;
    QThreadPool m_disk;
    QTimer m_retry, m_fetch;
    std::shared_ptr<LateAnswer<CardStore>> m_answers;
    int m_retries = 0, m_version = 0;
    bool m_oldRead = false, m_writing = false, m_told = false;
};
