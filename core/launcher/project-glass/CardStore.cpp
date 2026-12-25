// SPDX-License-Identifier: GPL-3.0-only
#include "CardStore.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QEvent>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QThread>
#include <algorithm>
#include "InstanceBackground.h"
#include "LateAnswer.h"
#include "SettingsStore.h"

namespace {
const QString Picture = QStringLiteral("background");
const QString ImportedKeys = QStringLiteral("Cards/imported");  // whose old record is taken over
constexpr qint64 MaxRecordBytes = 64 * 1024;

// The only values a record holds; anything else in a patch or a file is left out.
const QStringList& fields()
{
    static const QStringList names{ Picture, QStringLiteral("backgroundFit"), QStringLiteral("backgroundScale"), QStringLiteral("backgroundX"),
                                    QStringLiteral("backgroundY"), QStringLiteral("backgroundColor"), QStringLiteral("iconFill"),
                                    QStringLiteral("glassTint"), QStringLiteral("glassTintOpacity") };
    return names;
}
QJsonObject cleaned(const QJsonObject& record)
{
    QJsonObject result;
    for (const auto& name : fields())
        if (record.contains(name))
            result.insert(name, record.value(name));
    return result;
}
QString recordFile(const QString& root) { return QDir(InstanceBackground::folder(root)).filePath(QStringLiteral("card.json")); }
QFileInfoList pictures(const QString& root)
{
    return QDir(InstanceBackground::folder(root)).entryInfoList({ QStringLiteral("background-*") }, QDir::Files, QDir::Time);
}
// What InstanceBackground::store and InstanceSync write; nothing that leads out of the folder.
bool pictureName(const QString& name)
{
    static const QRegularExpression plain(QStringLiteral("^background-[A-Za-z0-9._-]+$"));
    return plain.match(name).hasMatch();
}
QString pathOf(const QString& root, const QString& picture)
{
    return picture.isEmpty() ? QString() : QDir(InstanceBackground::folder(root)).filePath(picture);
}
bool inFolder(const QString& root, const QFileInfo& picture)
{
    return picture.absolutePath() == QFileInfo(recordFile(root)).absolutePath() && pictureName(picture.fileName());
}
qint64 stampOf(const QString& name)
{
    const QFileInfo info(name);
    return info.exists() ? info.lastModified().toMSecsSinceEpoch() * 31 + info.size() : 0;
}
// Returns the file's new stamp. A deleted instance's folder is not made again.
qint64 writeRecord(const QString& root, const QByteArray& bytes, QString* error)
{
    const auto name = recordFile(root);
    QDir().mkdir(InstanceBackground::folder(root));
    QSaveFile file(name);
    if (file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit())
        return stampOf(name);
    *error = file.errorString();
    return 0;
}
}  // namespace

CardStore::CardStore(QObject* parent) : QObject(parent), m_answers(std::make_shared<LateAnswer<CardStore>>(this))
{
    m_disk.setMaxThreadCount(1);
    m_retry.setSingleShot(true);
    connect(&m_retry, &QTimer::timeout, this, &CardStore::retry);
    m_fetch.setSingleShot(true);
    m_fetch.setInterval(3000);  // the start comes first
    connect(&m_fetch, &QTimer::timeout, this, &CardStore::fetch);
}

CardStore::~CardStore()
{
    m_answers->gone();
    // The write under way, what has changed since, and a few more tries should a file be held.
    for (int i = 0; i < 10 && (m_writing || !m_unsaved.isEmpty() || anyWaiting()); ++i) {
        if (i > 1)
            QThread::msleep(100);
        retry();
        m_disk.waitForDone();
        QCoreApplication::sendPostedEvents(this, QEvent::MetaCall);  // the answer of the write
    }
}

bool CardStore::hasPicture(const QString& key) const
{
    return !m_records.value(key).toMap().value(Picture).toString().isEmpty();
}

// One by one, not all at once: an instance on a drive that is not connected now gets its
// record when it is back, and one made anew under an old name does not inherit it.
void CardStore::readOldRecords()
{
    m_oldRead = true;
    m_old = QJsonDocument::fromJson(SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/cardMetadataJson")).toString().toUtf8()).object();
    const auto done = SettingsStore::value(ImportedKeys).toStringList();
    for (const auto& key : done)
        m_old.remove(key);
}

void CardStore::imported(const QString& key)
{
    if (!m_old.contains(key))
        return;
    m_old.remove(key);
    SettingsStore::instance().write(ImportedKeys, SettingsStore::value(ImportedKeys).toStringList() << key);
}

CardStore::Card CardStore::load(const QString& key, const QString& root)
{
    Card card;
    card.root = root;
    const auto name = recordFile(root);
    card.stamp = stampOf(name);
    if (card.stamp) {
        QFile file(name);
        QJsonParseError parse;
        if (!file.open(QIODevice::ReadOnly)) {
            if (!m_cards.value(key).unread)
                qWarning().noquote() << "Cards: cannot read" << name << "-" << file.errorString();
            card.stamp = 0;
            card.unread = true;
            return card;
        }
        const auto record = QJsonDocument::fromJson(file.read(MaxRecordBytes), &parse).object();
        file.close();
        if (parse.error == QJsonParseError::NoError) {
            card.saved = cleaned(record);
            card.origin = QStringLiteral("file");
        } else {
            qWarning().noquote() << "Cards: cannot read" << name << "-" << parse.errorString();
            QFile::remove(name + QStringLiteral(".damaged"));
            QFile::rename(name, name + QStringLiteral(".damaged"));
            card.stamp = 0;
        }
    } else if (m_old.contains(key)) {
        card.saved = cleaned(m_old.value(key).toObject());
        card.saved.remove(Picture);  // a path: findPicture
        card.origin = QStringLiteral("registry");
    }
    findPicture(key, card);
    if (card.origin == QLatin1String("file") && !card.pending)
        imported(key);
    if (card.pending)
        m_fetch.start();
    return card;
}

// Makes the record name a picture that is there, if the instance has one.
void CardStore::findPicture(const QString& key, Card& card) const
{
    if (card.saved.contains(Picture)) {
        const auto name = card.saved.value(Picture).toString();
        if (name.isEmpty() && card.saved.value(Picture).isString())
            return;  // the user wants none
        if (!pictureName(name))
            card.saved.remove(Picture);
        else if (QFileInfo::exists(pathOf(card.root, name)))
            return;
    }
    if (const auto path = QUrl(m_old.value(key).toObject().value(Picture).toString()).toLocalFile(); !path.isEmpty()) {
        const QFileInfo picture(path);
        if (inFolder(card.root, picture)) {
            if (picture.exists()) {
                card.saved.insert(Picture, picture.fileName());
                return;
            }
        } else {
            // The folder was moved, or the picture is somewhere else, perhaps on a network place
            // that is off: not looked for here, where the start would wait for it.
            card.elsewhere = path;
            card.pending = true;
            return;
        }
    }
    searchFolder(card);
}

// A picture nothing points to: its record was lost.
void CardStore::searchFolder(Card& card)
{
    for (const auto& found : pictures(card.root))
        if (pictureName(found.fileName()) && InstanceBackground::readable(found.filePath())) {
            card.saved.insert(Picture, found.fileName());
            card.origin = QStringLiteral("found again");
            card.pending = false;
            return;
        }
}

// Makes copies of our own of the old records' pictures that are somewhere else.
void CardStore::fetch()
{
    static auto* pool = newLatePool();
    for (auto it = m_cards.begin(); it != m_cards.end(); ++it) {
        if (!it->pending || it->elsewhere.isEmpty())
            continue;
        pool->start([answers = m_answers, key = it.key(), root = it->root, path = it->elsewhere] {
            const auto name = InstanceBackground::readable(path) ? InstanceBackground::store(root, path) : QString();
            answers->post([key, root, name](CardStore* store) { store->fetched(key, root, name); });
        });
        it->elsewhere.clear();
    }
}

void CardStore::fetched(const QString& key, const QString& root, const QString& name)
{
    const auto it = m_cards.find(key);
    // Another picture or none was chosen meanwhile, or the record is held or was written by another launcher.
    if (it == m_cards.end() || it->root != root || !it->pending || it->unread || (!m_unsaved.contains(key) && stampOf(recordFile(root)) != it->stamp)) {
        if (!name.isEmpty())
            QFile::remove(pathOf(root, name));
        return;
    }
    if (name.isEmpty()) {
        searchFolder(*it);
    } else {
        it->saved.insert(Picture, name);
        it->pending = false;
    }
    if (it->pending)
        return;
    touch(key, *it);
    show({ key }, "copied");
}

// With what is still waiting.
QJsonObject CardStore::current(const Card& card)
{
    auto record = card.saved;
    for (auto value = card.waiting.constBegin(); value != card.waiting.constEnd(); ++value)
        record.insert(value.key(), value.value());
    return record;
}

QVariantMap CardStore::shown(Card& card)
{
    auto record = current(card).toVariantMap();
    const auto path = pathOf(card.root, record.value(Picture).toString());
    card.missing = !path.isEmpty() && !QFileInfo::exists(path);
    // Without the file the card shows its loader's icon; the record stays for when it is back.
    record.insert(Picture, path.isEmpty() || card.missing ? QString() : QUrl::fromLocalFile(path).toString());
    return record;
}

void CardStore::sync(const QHash<QString, QString>& roots)
{
    QStringList changed;
    for (auto it = m_cards.begin(); it != m_cards.end();) {
        if (roots.value(it.key()) == it->root) {
            ++it;
            continue;
        }
        m_unsaved.remove(it.key());
        changed << it.key();
        it = m_cards.erase(it);
    }
    if (!m_oldRead && !roots.isEmpty())
        readOldRecords();
    for (auto it = roots.constBegin(); it != roots.constEnd(); ++it) {
        const auto known = m_cards.value(it.key());
        if (!known.root.isEmpty() && !known.unread)
            continue;
        auto& card = *m_cards.insert(it.key(), load(it.key(), it.value()));
        card.waiting = known.waiting;
        if (card.unread)
            card.saved = known.saved;
        changed << it.key();
        if (card.origin == QLatin1String("found again"))
            qWarning().noquote() << "Cards: took back the picture of" << it.key();
        if (card.origin == QLatin1String("found again") || (card.origin == QLatin1String("registry") && !card.saved.isEmpty()))
            touch(it.key(), card);
        if (!card.unread && !card.waiting.isEmpty())
            change(it.key(), {});
    }
    if (!changed.isEmpty())
        show(changed, "instances");
}

void CardStore::publish(const QStringList& keys, const char* reason)
{
    const auto count = [this] {
        int pictures = 0;
        for (const auto& record : std::as_const(m_records))
            pictures += !record.toMap().value(Picture).toString().isEmpty();
        return pictures;
    };
    const int before = count();
    bool changed = false;
    for (const auto& key : keys) {
        const auto card = m_cards.find(key);
        if (card == m_cards.end()) {
            changed = m_records.remove(key) || changed;
            continue;
        }
        const QVariant record = shown(*card);
        if (m_records.value(key) == record)
            continue;
        m_records.insert(key, record);
        changed = true;
    }
    if (!changed)
        return;
    const int after = count(), missing = int(std::count_if(m_cards.cbegin(), m_cards.cend(), [](const Card& card) { return card.missing; }));
    if (before != after || missing)
        qInfo("Cards: %d of %d instances have a picture (%d before, %d missing) - %s", after, int(m_cards.size()), before, missing, reason);
    emit recordsChanged();
}

// Also takes what was waiting. False: there is no such card (any more).
bool CardStore::change(const QString& key, QJsonObject values)
{
    const auto it = m_cards.find(key);
    if (it == m_cards.end())
        return false;
    if (values.contains(Picture)) {
        const auto url = values.value(Picture).toString();
        const QFileInfo picture(QUrl(url).toLocalFile());
        if (url.isEmpty() || inFolder(it->root, picture))
            values.insert(Picture, url.isEmpty() ? QString() : picture.fileName());
        else
            values.remove(Picture);
    }
    for (auto value = it->waiting.constBegin(); value != it->waiting.constEnd(); ++value)
        if (!values.contains(value.key()))
            values.insert(value.key(), value.value());
    // Another launcher on this folder has written the record since, or it could not be read.
    if (it->unread || (!m_unsaved.contains(key) && stampOf(recordFile(it->root)) != it->stamp)) {
        auto card = load(key, it->root);
        if (card.unread) {
            it->unread = true;
            it->waiting = values;
            return true;
        }
        *it = card;
    }
    it->waiting = {};
    auto next = it->saved;
    for (auto value = values.constBegin(); value != values.constEnd(); ++value)
        next.insert(value.key(), value.value());
    if (next != it->saved) {
        it->saved = next;
        if (values.contains(Picture)) {
            it->prune = true;
            it->pending = false;
        }
        touch(key, *it);
    }
    return true;
}

void CardStore::updateMany(const QStringList& keys, const QVariantMap& patch)
{
    const auto values = cleaned(QJsonObject::fromVariantMap(patch));
    QStringList changed;
    for (const auto& key : keys)
        if (change(key, values))
            changed << key;
    show(changed, "changed");
}

bool CardStore::setPictures(const QStringList& keys, const QUrl& source)
{
    const auto path = source.toLocalFile();
    if (!InstanceBackground::readable(path))
        return false;
    bool all = true;
    QStringList changed;
    for (const auto& key : keys) {
        const auto it = m_cards.constFind(key);
        const auto name = it == m_cards.constEnd() ? QString() : InstanceBackground::store(it->root, path);
        if (!name.isEmpty() && change(key, { { Picture, QUrl::fromLocalFile(pathOf(it->root, name)).toString() } }))
            changed << key;
        else
            all = false;
    }
    show(changed, "changed");
    return all;
}

void CardStore::touch(const QString& key, Card& card)
{
    card.version = ++m_version;
    m_unsaved.insert(key);
}

bool CardStore::anyWaiting() const
{
    return std::any_of(m_cards.cbegin(), m_cards.cend(), [](const Card& card) { return !card.waiting.isEmpty(); });
}
bool CardStore::anyHeld() const
{
    return std::any_of(m_cards.cbegin(), m_cards.cend(), [](const Card& card) { return card.unread || !card.waiting.isEmpty(); });
}

// Publishes and saves the changed cards.
void CardStore::show(const QStringList& changed, const char* reason)
{
    publish(changed, reason);
    save();
    // One that can only not be read yet has cost the user nothing.
    if (anyWaiting())
        tell(QStringLiteral("card.json"));
    else if (m_unsaved.isEmpty())
        m_told = false;
    if (!anyHeld())
        m_retries = m_unsaved.isEmpty() ? 0 : m_retries;
    else if (!m_retry.isActive())
        again();
}

void CardStore::retry()
{
    QStringList held, changed;
    for (auto it = m_cards.cbegin(); it != m_cards.cend(); ++it)
        if (it->unread || !it->waiting.isEmpty())
            held << it.key();
    for (const auto& key : std::as_const(held))
        if (change(key, {}) && !m_cards.value(key).unread)
            changed << key;
    show(changed, "tried again");
}

// Once, until everything is saved again.
void CardStore::tell(const QString& reason)
{
    if (!m_told)
        emit failed(reason);
    m_told = true;
}

void CardStore::again()
{
    m_retries = qMin(m_retries + 1, 6);
    m_retry.start(1000 << m_retries);
}

// One write at a time; what changes meanwhile goes with the next one.
void CardStore::save()
{
    if (m_writing || m_unsaved.isEmpty())
        return;
    QList<Job> jobs;
    for (const auto& key : std::as_const(m_unsaved)) {
        const auto& card = *m_cards.constFind(key);
        jobs.append(Job{ key, card.root, {}, QJsonDocument(card.saved).toJson(), card.version });
    }
    m_writing = true;
    m_disk.start([this, jobs]() mutable {
        for (auto& job : jobs)
            job.stamp = writeRecord(job.root, job.bytes, &job.error);
        QMetaObject::invokeMethod(this, [this, jobs] { saved(jobs); }, Qt::QueuedConnection);
    });
}

void CardStore::saved(const QList<Job>& jobs)
{
    m_writing = false;
    QString error;
    for (const auto& job : jobs) {
        const auto it = m_cards.find(job.key);
        if (it == m_cards.end() || it->root != job.root)
            continue;
        if (!job.error.isEmpty()) {
            if (error.isEmpty())
                qWarning().noquote() << "Cards: cannot write" << recordFile(job.root) << "-" << job.error;
            error = job.error;
            continue;
        }
        it->stamp = job.stamp;
        if (it->version != job.version)
            continue;
        m_unsaved.remove(job.key);
        if (!it->pending)
            imported(job.key);
        if (it->prune)
            prune(*it);
        it->prune = false;
    }
    if (error.isEmpty()) {
        if (!anyWaiting())
            m_told = false;
        if (!anyHeld())
            m_retries = 0;
        save();
        return;
    }
    tell(error);
    again();
}

// The pictures the saved record does not use.
void CardStore::prune(const Card& card)
{
    const auto used = card.saved.value(Picture).toString();
    if (!used.isEmpty() && !QFileInfo::exists(pathOf(card.root, used)))
        return;
    for (const auto& picture : pictures(card.root))
        if (picture.fileName() != used)
            QFile::remove(picture.filePath());
}

QStringList CardStore::report() const
{
    QStringList lines;
    int n = 0;
    auto keys = m_cards.keys();
    keys.sort();
    for (const auto& key : keys) {
        const auto& card = m_cards.value(key);
        const auto path = pathOf(card.root, current(card).value(Picture).toString());
        QString picture = QStringLiteral("no picture");
        if (!path.isEmpty()) {
            QImageReader reader(path);
            reader.setDecideFormatFromContent(true);
            // Asking for the size reads a drawing (SVG) with everything it names.
            const auto size = InstanceBackground::imageType(path).isEmpty() ? QSize() : reader.size();
            picture = card.missing ? QStringLiteral("PICTURE MISSING")
                                   : QStringLiteral("picture %1x%2 %3, %4 KB, %5")
                                         .arg(size.width()).arg(size.height()).arg(QString::fromLatin1(reader.format())).arg(QFileInfo(path).size() / 1024)
                                         .arg(reader.canRead() ? QStringLiteral("readable") : QStringLiteral("NOT READABLE"));
        }
        lines << QStringLiteral("instance %1: %2; record from: %3; pictures in folder: %4%5")
                     .arg(++n).arg(picture, card.origin.isEmpty() ? QStringLiteral("none") : card.origin).arg(pictures(card.root).size())
                     .arg(m_unsaved.contains(key) || !card.waiting.isEmpty() ? QStringLiteral("; NOT SAVED YET") : QString());
    }
    return lines;
}
