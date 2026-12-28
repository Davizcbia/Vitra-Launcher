// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStringList>
#include <QUrl>
#include "PgTranslate.h"

// An instance as a small file to send to a friend who is somewhere else (InstanceSync.h reads
// the instance and makes a new one from it). It is the list a share sends over the network, as
// plain text: game, loader and, for each file, its name, version, download address and SHA-512.
// It is not encrypted: everything in it is public, and a key inside an open-source program hides
// nothing. What it says is checked like the list of any stranger.
//
// A file without "url" is missing: neither site has it, or its author allows downloads only on the
// website ("page"). "about" comes first and is for people.
namespace InstanceListFile {
inline constexpr QLatin1String Mark("vitraInstanceList");
inline constexpr QLatin1String Ending(".vitra-instance.json");
inline constexpr int Version = 1;
inline constexpr qint64 LargestFile = 8 * 1024 * 1024;

// The list in a file, or nothing and what is wrong with it.
inline QJsonObject read(const QUrl& url, QString& problem)
{
    problem = pgTr("This file is not an instance list, or it is damaged.");
    const QFileInfo info(url.toLocalFile());
    if (!url.isLocalFile() || !info.isFile() || info.size() > LargestFile) return {};
    QFile file(info.filePath());
    if (!file.open(QIODevice::ReadOnly)) {
        problem = pgTr("The file cannot be read.");
        return {};
    }
    const auto list = QJsonDocument::fromJson(file.readAll()).object();
    const int version = list.value(Mark).toInt();
    if (version < 1) return {};
    if (version > Version) {
        problem = pgTr("This list was made by a newer version of the launcher. Update the launcher to open it.");
        return {};
    }
    problem.clear();
    return list;
}
// Chat programs rename what they send, so the inside counts too. One that is damaged is still one:
// what is wrong with it is told where lists are opened.
inline bool is(const QUrl& url)
{
    const QString name = url.fileName();
    if (name.contains(QLatin1String(".vitra-instance"), Qt::CaseInsensitive)) return url.isLocalFile() && QFileInfo(url.toLocalFile()).isFile();
    static const QStringList others{ "zip", "mrpack", "jar", "disabled", "litemod", "png", "jpg", "jpeg", "webp" };
    QString problem;
    return !others.contains(QFileInfo(name).suffix().toLower()) && !read(url, problem).isEmpty();
}
inline bool write(const QUrl& url, QJsonObject list, const QStringList& about)
{
    list.insert(Mark, Version);
    list.insert("about", QJsonArray::fromStringList(about));
    QSaveFile file(url.toLocalFile());
    const QByteArray text = QJsonDocument(list).toJson(QJsonDocument::Indented);
    return url.isLocalFile() && file.open(QIODevice::WriteOnly) && file.write(text) == text.size() && file.commit();
}
// Where a file can be had by hand: CurseForge's own pages and nothing else.
inline QString page(const QString& text)
{
    const QUrl url(text);
    const bool good = url.isValid() && url.scheme() == "https" && url.host() == "www.curseforge.com" && url.userInfo().isEmpty() && url.port() < 0 &&
                      (url.path().startsWith("/minecraft/") || url.path().startsWith("/projects/"));
    return good ? url.toString(QUrl::FullyEncoded) : QString();
}
}
