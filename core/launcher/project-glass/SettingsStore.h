// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QElapsedTimer>
#include <QJsonObject>
#include <QObject>
#include <QSet>
#include <QThreadPool>
#include <QTimer>
#include <QVariant>

// The interface's settings: one JSON file in the data folder (vitra-settings.json), so they
// belong to that folder and travel with a portable copy.
//
// They used to be in the registry through Qt's QML Settings, which writes every value again
// whenever one of them changes. Two launchers open at once (an old one still closing after an
// update, or two copies in different folders: the registry key was shared) overwrote each
// other's values with old ones, and records kept as one string, such as the instances'
// pictures, were lost as a whole (2026-12-24).
//
// Here only what has changed is written. The file is replaced in one step, never half written,
// and the last one that was read without fault is kept beside it (.bak). If another process
// has written the file in between, its values stay and only ours are put on top. While another
// program holds the file and it cannot be read, nothing is written over it.
//
// GUI thread only; the disk is written on a thread of its own.
class SettingsStore final : public QObject {
    Q_OBJECT
public:
    static SettingsStore& instance();

    // "category/name", as with QSettings.
    static QVariant value(const QString& path, const QVariant& fallback = {}) { return instance().read(path, fallback); }

    QVariant read(const QString& path, const QVariant& fallback = {});
    bool contains(const QString& path);
    // Nothing of this category was ever kept: a first start, not an update.
    bool untouched(const QString& category);
    void write(const QString& path, const QVariant& value);
    static QJsonValue toJson(QVariant value);
    // Writes what is still waiting, and waits for the disk; about a second at most if it cannot be written.
    void flush();

    QString fileName() const { return m_file; }
    // For the diagnostic report: where the values came from at this start.
    QString origin();
    QString lastError() const { return m_error; }

signals:
    void failed(const QString& reason);
    void aboutToFlush();

private:
    SettingsStore();
    void load();
    void importRegistry();
    void save();
    void saved(const QString& error, qint64 stamp);
    enum class Read { Good, Missing, Held, Damaged };  // Held: it is there but cannot be read now
    static Read readFile(const QString& name, QJsonObject* values, QString* error);
    static qint64 stampOf(const QString& name);

    QString m_file, m_origin, m_error;
    QJsonObject m_values;       // "category/name" -> value
    QSet<QString> m_changed;    // since the last write
    QTimer m_delay;
    QElapsedTimer m_waiting;    // since the first of those changes
    QThreadPool m_disk;
    qint64 m_stamp = 0;         // the file as we last read or wrote it
    int m_retries = 0;
    bool m_loaded = false, m_writing = false, m_held = false;
};
