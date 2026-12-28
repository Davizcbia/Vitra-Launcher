// SPDX-License-Identifier: GPL-3.0-only
#include "Album.h"
#include "LateAnswer.h"
#include "PictureStore.h"
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QRegularExpression>
#include <algorithm>
#include <utility>

namespace {
QThreadPool *files()
{
    static QThreadPool *const pool = newLatePool();
    return pool;
}

// The game writes when it was taken into the name; a copied file has lost its own time.
qint64 takenAt(const QFileInfo &file)
{
    static const QRegularExpression stamp(QStringLiteral("^(\\d{4}-\\d\\d-\\d\\d_\\d\\d\\.\\d\\d\\.\\d\\d)"));
    const auto time = QDateTime::fromString(stamp.match(file.fileName()).captured(1), QStringLiteral("yyyy-MM-dd_HH.mm.ss"));
    return (time.isValid() ? time : file.lastModified()).toMSecsSinceEpoch();
}
}

Album::Album(std::function<QList<Place>()> places, QObject *parent) : QObject(parent), m_places(std::move(places)), m_answers(std::make_shared<LateAnswer<Album>>(this)) {}
Album::~Album() { m_answers->gone(); }

void Album::setShots(const QVariantList &shots)
{
    if (m_shots == shots)
        return;
    m_shots = shots;
    ++m_edition;
    emit changed();
}

void Album::setBusy(bool on)
{
    if (std::exchange(m_busy, on) != on)
        emit busyChanged();
}

void Album::read()
{
    if (m_busy)
        return;
    setBusy(true);
    files()->start([places = m_places(), run = ++m_run, answers = m_answers] {
        struct Shot { qint64 time; QVariantMap facts; };
        QList<Shot> found;
        for (const Place &place : places)
            for (const QFileInfo &file : QDir(place.folder).entryInfoList({"*.png", "*.jpg", "*.jpeg", "*.webp"}, QDir::Files | QDir::Readable)) {
                const qint64 time = takenAt(file);
                found.append({time, {{"key", place.key}, {"from", place.name}, {"file", QUrl::fromLocalFile(file.absoluteFilePath()).toString(QUrl::FullyEncoded)}, {"name", file.fileName()}, {"time", time}}});
            }
        std::stable_sort(found.begin(), found.end(), [](const Shot &a, const Shot &b) { return a.time > b.time; });
        QVariantList shots;
        shots.reserve(found.size());
        for (const Shot &shot : std::as_const(found))
            shots.append(shot.facts);
        answers->post([shots, run](Album *self) {
            if (run != self->m_run)
                return;
            // Read at each return to the window, and mostly nothing is new.
            self->setShots(shots);
            self->setBusy(false);
        });
    });
}

void Album::forget()
{
    ++m_run;
    setBusy(false);
    setShots({});
}

bool Album::has(const QUrl &file) const
{
    const QString address = file.toString(QUrl::FullyEncoded);
    return std::any_of(m_shots.cbegin(), m_shots.cend(), [&address](const QVariant &shot) { return shot.toMap().value("file").toString() == address; });
}

void Album::copy(const QUrl &file)
{
    if (!has(file)) {
        emit copied(false);
        return;
    }
    files()->start([file, answers = m_answers] {
        const QImage picture = PictureStore::read(file.toLocalFile(), 0);
        answers->post([file, picture](Album *self) {
            if (!picture.isNull()) {
                auto *data = new QMimeData;
                data->setImageData(picture);
                data->setUrls({file});
                QGuiApplication::clipboard()->setMimeData(data);
            }
            emit self->copied(!picture.isNull());
        });
    });
}

void Album::remove(const QUrl &file)
{
    if (!has(file)) {
        emit removed(file, false);
        return;
    }
    files()->start([file, answers = m_answers] {
        const bool ok = QFile::moveToTrash(file.toLocalFile());
        answers->post([file, ok](Album *self) {
            if (ok) {
                const QString address = file.toString(QUrl::FullyEncoded);
                QVariantList left = self->m_shots;
                left.removeIf([&address](const QVariant &shot) { return shot.toMap().value("file").toString() == address; });
                self->setShots(left);
            }
            emit self->removed(file, ok);
        });
    });
}
