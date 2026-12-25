// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QString>
#include <QUrl>

// Instance card backgrounds live in the instance folder (<instance>/.vitra/),
// so they survive moving the original picture and can go along when the
// instance is shared (InstanceSync). Only images of a common format and a
// bounded size are accepted, by their content, not their name.
namespace InstanceBackground {

inline constexpr qint64 MaxBytes = 16 * 1024 * 1024;
inline constexpr int MaxSide = 8192;

inline QString folder(const QString& instanceRoot)
{
    return QDir(instanceRoot).filePath(QStringLiteral(".vitra"));
}

// The file's real image type ("png", "jpg", "webp", "bmp"), or empty when it
// is not an acceptable picture. Reads the header only.
inline QString imageType(const QString& path)
{
    const QFileInfo info(path);
    if (!info.isFile() || info.size() <= 0 || info.size() > MaxBytes) return {};
    QImageReader reader(path);
    reader.setDecideFormatFromContent(true);
    const QByteArray format = reader.format().toLower();
    static const QList<QByteArray> allowed{ "png", "jpeg", "jpg", "webp", "bmp" };
    if (!allowed.contains(format)) return {};
    const QSize size = reader.size();
    if (!size.isValid() || size.width() > MaxSide || size.height() > MaxSide) return {};
    return format == "jpeg" ? QStringLiteral("jpg") : QString::fromLatin1(format);
}

// Whether the picture can be shown: a file cut off half way still has its header.
// Decodes it, which takes a moment for a large one.
inline bool readable(const QString& path)
{
    if (imageType(path).isEmpty()) return false;
    QImageReader reader(path);
    reader.setDecideFormatFromContent(true);
    reader.setScaledSize(reader.size().scaled(64, 64, Qt::KeepAspectRatio).expandedTo(QSize(1, 1)));
    return !reader.read().isNull();
}

inline bool allowedExtension(const QString& extension)
{
    static const QStringList allowed{ "png", "jpg", "webp", "bmp" };
    return allowed.contains(extension);
}

// Copies `source` into the instance as background-<time>.<type> (a new name, so image caches
// show the new picture). Returns that name, or empty when the picture is not acceptable or
// could not be copied whole. Older pictures stay: CardStore removes them once its record no
// longer names them. Whether it can be shown is the caller's question (readable).
inline QString store(const QString& instanceRoot, const QString& source)
{
    const QString type = imageType(source);
    if (type.isEmpty()) return {};
    QDir dir(folder(instanceRoot));
    if (!dir.mkpath(QStringLiteral("."))) return {};
    // Copies that were cut off; one under way is newer.
    for (const auto& left : dir.entryInfoList({ QStringLiteral("copying-background-*") }, QDir::Files))
        if (left.lastModified().secsTo(QDateTime::currentDateTime()) > 300) QFile::remove(left.filePath());
    const QString name = QStringLiteral("background-%1.%2").arg(QDateTime::currentMSecsSinceEpoch()).arg(type);
    const QString target = dir.filePath(name), part = dir.filePath(QStringLiteral("copying-") + name);
    QFile::remove(part);
    if (!QFile::copy(source, part) || QFileInfo(part).size() != QFileInfo(source).size() || !QFile::rename(part, target)) {
        QFile::remove(part);
        return {};
    }
    // A copy of a read-only file is read-only, and could then not be removed again.
    QFile::setPermissions(target, QFile::permissions(target) | QFileDevice::WriteOwner | QFileDevice::WriteUser);
    return name;
}

}  // namespace InstanceBackground
