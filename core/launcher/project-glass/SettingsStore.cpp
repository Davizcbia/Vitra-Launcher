// SPDX-License-Identifier: GPL-3.0-only
#include "SettingsStore.h"
#include <QColor>
#include <QCoreApplication>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QSaveFile>
#include <QSessionManager>
#include <QSettings>
#include <QThread>
#include <algorithm>

namespace {
constexpr int WriteDelay = 400;
constexpr int LongestDelay = 3000;
// What the registry held before 2026-12-24.
const QStringList& categories()
{
    static const QStringList names{ QStringLiteral("ProjectGlassPrototype091"), QStringLiteral("ProjectGlassLiquidGlass") };
    return names;
}

// A copy for looking into. The one before goes only once there is a new one.
void setAside(const QString& name)
{
    const auto kept = name + QStringLiteral(".damaged"), part = kept + QStringLiteral(".new");
    QFile::remove(part);
    if (QFile::copy(name, part)) {
        QFile::remove(kept);
        QFile::rename(part, kept);
    }
}
}  // namespace

QJsonValue SettingsStore::toJson(QVariant value)
{
    if (value.metaType() == QMetaType::fromType<QJSValue>())
        value = value.value<QJSValue>().toVariant();
    if (value.metaType() == QMetaType::fromType<QColor>())
        return value.value<QColor>().name(QColor::HexArgb);
    return QJsonValue::fromVariant(value);
}

SettingsStore& SettingsStore::instance()
{
    // Never destroyed: settings are still written while the interface is torn down.
    static auto* store = new SettingsStore;
    return *store;
}

SettingsStore::SettingsStore() : m_file(QDir::current().absoluteFilePath(QStringLiteral("vitra-settings.json")))
{
    m_disk.setMaxThreadCount(1);
    m_delay.setSingleShot(true);
    m_delay.setInterval(WriteDelay);
    connect(&m_delay, &QTimer::timeout, this, &SettingsStore::save);
    if (qApp)
        connect(qApp, &QCoreApplication::aboutToQuit, this, &SettingsStore::flush);
    // Windows is shutting down or the user is signing out.
    if (auto* gui = qobject_cast<QGuiApplication*>(qApp))
        connect(gui, &QGuiApplication::commitDataRequest, this, &SettingsStore::flush);
}

qint64 SettingsStore::stampOf(const QString& name)
{
    const QFileInfo info(name);
    return info.exists() ? info.lastModified().toMSecsSinceEpoch() * 31 + info.size() : 0;
}

SettingsStore::Read SettingsStore::readFile(const QString& name, QJsonObject* values, QString* error)
{
    QFile file(name);
    if (!file.exists()) {
        *error = QStringLiteral("missing");
        return Read::Missing;
    }
    QByteArray bytes;
    if (file.open(QIODevice::ReadOnly))
        bytes = file.readAll();
    if (file.error() != QFileDevice::NoError) {
        *error = file.errorString();
        return Read::Held;
    }
    QJsonParseError parse;
    const auto found = QJsonDocument::fromJson(bytes, &parse).object().value(QStringLiteral("values")).toObject();
    if (found.isEmpty()) {
        *error = parse.error != QJsonParseError::NoError ? parse.errorString() : QStringLiteral("empty");
        return Read::Damaged;
    }
    *values = found;
    return Read::Good;
}

void SettingsStore::load()
{
    if (m_loaded)
        return;
    m_loaded = true;
    const QString backup = m_file + QStringLiteral(".bak");
    QString error;
    // A virus scanner or a backup program usually lets go of it after a moment.
    const auto patiently = [this, &error](const QString& name) {
        auto result = readFile(name, &m_values, &error);
        for (int i = 0; i < 10 && result == Read::Held; ++i) {
            QThread::msleep(50);
            result = readFile(name, &m_values, &error);
        }
        return result;
    };
    const auto own = patiently(m_file);
    if (own == Read::Good) {
        m_origin = QStringLiteral("file");
        m_stamp = stampOf(m_file);
        // A good file: keep it, in one step, as what to fall back on.
        m_disk.start([from = m_file, backup] {
            QFile source(from);
            QSaveFile target(backup);
            if (source.open(QIODevice::ReadOnly) && target.open(QIODevice::WriteOnly) && target.write(source.readAll()) == source.size())
                target.commit();
        });
        return;
    }
    if (own != Read::Missing)
        qWarning().noquote() << "Settings: cannot read" << m_file << "-" << error;
    if (own == Read::Damaged)
        setAside(m_file);
    if (patiently(backup) == Read::Good) {
        m_origin = QStringLiteral("backup");
        qWarning() << "Settings: restored from the backup";
    } else {
        importRegistry();
    }
    // The file itself is good and newer: these values are only for showing, and save() puts what
    // the user changes from now on into the file's own.
    if (own == Read::Held) {
        m_held = true;
        m_origin += QStringLiteral(" (the file was held by another program)");
        return;
    }
    for (auto it = m_values.constBegin(); it != m_values.constEnd(); ++it)
        m_changed.insert(it.key());
    m_waiting.start();
    if (!m_changed.isEmpty())
        m_delay.start();
}

void SettingsStore::importRegistry()
{
    // Only read: an older launcher started afterwards still finds its own.
    QSettings old;
    int count = 0;
    for (const auto& category : categories()) {
        old.beginGroup(category);
        for (const auto& key : old.childKeys()) {
            m_values.insert(category + QLatin1Char('/') + key, toJson(old.value(key)));
            ++count;
        }
        old.endGroup();
    }
    m_origin = count ? QStringLiteral("registry") : QStringLiteral("defaults");
    qInfo() << "Settings: first use of the settings file," << count << "values taken over";
}

QString SettingsStore::origin()
{
    load();
    return m_origin;
}

bool SettingsStore::contains(const QString& path)
{
    load();
    return m_values.contains(path);
}

bool SettingsStore::untouched(const QString& category)
{
    load();
    if (m_held)
        return false;  // There is a file, only not to be read now.
    const auto from = category + QLatin1Char('/');
    const auto keys = m_values.keys();
    return std::none_of(keys.begin(), keys.end(), [&from](const QString& key) { return key.startsWith(from); });
}

QVariant SettingsStore::read(const QString& path, const QVariant& fallback)
{
    load();
    const auto it = m_values.constFind(path);
    return it == m_values.constEnd() || it->isNull() ? fallback : it->toVariant();
}

void SettingsStore::write(const QString& path, const QVariant& value)
{
    load();
    const auto json = toJson(value);
    if (json.isUndefined())
        return;
    const auto it = m_values.constFind(path);
    if (it != m_values.constEnd() && *it == json)
        return;
    m_values.insert(path, json);
    if (m_changed.isEmpty())
        m_waiting.start();
    m_changed.insert(path);
    // Once it has been quiet for a moment: moving the canvas changes something in every frame.
    if (!m_delay.isActive() || (m_retries == 0 && m_waiting.elapsed() < LongestDelay))
        m_delay.start(WriteDelay);
}

void SettingsStore::save()
{
    if (m_changed.isEmpty())
        return;
    if (m_writing) {  // Once that write is through.
        m_delay.start(WriteDelay);
        return;
    }
    if (const auto now = stampOf(m_file); now != m_stamp && now != 0) {
        QString error;
        QJsonObject theirs;
        const auto result = readFile(m_file, &theirs, &error);
        // What is in it is not known: writing now could put old values over newer ones.
        if (result == Read::Held)
            return saved(error, 0);
        if (result == Read::Good) {
            for (const auto& path : std::as_const(m_changed))
                theirs.insert(path, m_values.value(path));
            m_values = theirs;
        } else {
            setAside(m_file);
        }
    }
    const auto written = m_changed;
    m_changed.clear();
    m_writing = true;
    const auto bytes = QJsonDocument(QJsonObject{ { QStringLiteral("version"), 1 }, { QStringLiteral("values"), m_values } }).toJson();
    m_disk.start([this, bytes, written, name = m_file] {
        QSaveFile file(name);
        QString error;
        if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
            error = file.errorString();
        const auto stamp = error.isEmpty() ? stampOf(name) : 0;
        QMetaObject::invokeMethod(this, [this, error, stamp, written] {
            if (!error.isEmpty())
                m_changed.unite(written);
            saved(error, stamp);
        }, Qt::QueuedConnection);
    });
}

void SettingsStore::saved(const QString& error, qint64 stamp)
{
    m_writing = false;
    if (error.isEmpty()) {
        m_stamp = stamp;
        m_retries = 0;
        m_error.clear();
        return;
    }
    // Disk full, folder read only, file held by another program: try again, more and more rarely.
    if (m_error != error) {
        m_error = error;
        qWarning().noquote() << "Settings: cannot write" << m_file << "-" << error;
        emit failed(error);
    }
    m_retries = qMin(m_retries + 1, 7);
    m_delay.start(250 << m_retries);
}

void SettingsStore::flush()
{
    if (!m_loaded)
        return;
    emit aboutToFlush();
    const auto settle = [this] {
        m_disk.waitForDone();
        QCoreApplication::sendPostedEvents(this, QEvent::MetaCall);  // the answer of the write
    };
    settle();
    // At closing nothing tries again later. One that has failed for long will not work now either.
    const int tries = m_retries > 3 ? 1 : 10;
    for (int i = 0; i < tries && !m_changed.isEmpty(); ++i) {
        if (i > 0)
            QThread::msleep(100);
        save();
        settle();
    }
}
