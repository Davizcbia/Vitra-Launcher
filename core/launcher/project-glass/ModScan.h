// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <archive.h>
#include <archive_entry.h>
#include <toml++/toml.h>
#include <QByteArray>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <algorithm>
#include <functional>
#include "ModJar.h"

// Settings › Launch › Check mods before launch: reads the metadata of every
// enabled jar in an instance's mods folder (and of the jars nested inside them,
// one level, since those provide mods too) and finds what makes a game stop at
// mod loading: mods for another loader, the same mod twice, required mods that
// are missing. That check asks only whether a mod is there: with a wrong version the game
// still loads far enough for the loader to say which one (CrashAnalysis). Downloads look at the
// versions too, before anything is installed (ModSolver.h).
namespace ModScan {

// One pass over a zip (a file, or the bytes of a nested jar): the entries `want` accepts.
inline QHash<QString, QByteArray> readEntries(const QString& path, const QByteArray* memory, const std::function<bool(const QString&)>& want)
{
    QHash<QString, QByteArray> found;
    archive* a = archive_read_new();
    archive_read_support_format_zip_seekable(a);
#ifdef Q_OS_WIN
    const auto openFile = [a, &path] { return archive_read_open_filename_w(a, reinterpret_cast<const wchar_t*>(QDir::toNativeSeparators(path).utf16()), 64 * 1024); };
#else
    const auto openFile = [a, &path] { return archive_read_open_filename(a, QFile::encodeName(path).constData(), 64 * 1024); };
#endif
    const int opened = memory ? archive_read_open_memory(a, memory->constData(), size_t(memory->size())) : openFile();
    if (opened != ARCHIVE_OK) {
        archive_read_free(a);
        return found;
    }
    archive_entry* entry = nullptr;
    while (archive_read_next_header(a, &entry) == ARCHIVE_OK) {
        const char* utf8 = archive_entry_pathname_utf8(entry);
        const QString name = utf8 ? QString::fromUtf8(utf8) : QString::fromLocal8Bit(archive_entry_pathname(entry));
        if (!want(name)) {
            archive_read_data_skip(a);
            continue;
        }
        QByteArray data;
        const la_int64_t size = archive_entry_size(entry);
        if (size > 64 * 1024 * 1024) continue;  // not metadata
        data.reserve(size > 0 ? int(size) : 0);
        char buffer[16384];
        for (la_ssize_t n; (n = archive_read_data(a, buffer, sizeof(buffer))) > 0;) data.append(buffer, int(n));
        found.insert(name, data);
    }
    archive_read_free(a);
    return found;
}

inline QStringList jsonIds(const QJsonValue& value)
{
    QStringList ids;
    const auto add = [&ids](const QJsonValue& v) {
        const QString id = v.isObject() ? v.toObject().value("id").toString() : v.toString();
        if (!id.isEmpty()) ids << id;
    };
    if (value.isArray())
        for (const auto& v : value.toArray()) add(v);
    else if (!value.isUndefined())
        add(value);
    return ids;
}

inline void addVersion(JarInfo& info, const QString& id, const QString& version)
{
    if (id.isEmpty() || version.isEmpty() || version.contains('$')) return;
    auto& known = info.versions[idKey(id)];
    if (!known.contains(version)) known << version;
}
// A version or a list of them (Fabric), or { "any": [...] } (Quilt).
inline QStringList jsonRanges(const QJsonValue& value)
{
    QStringList out;
    if (value.isString()) out << value.toString();
    else if (value.isObject()) return jsonRanges(value.toObject().value("any"));
    else for (const auto& v : value.toArray()) out << jsonRanges(v);
    return out;
}

// The metadata files of one jar into `info`; nested jar entry names into `nested`.
inline void readMetadata(const QHash<QString, QByteArray>& entries, JarInfo& info, QStringList* nested)
{
    if (entries.contains("fabric.mod.json")) {
        const auto o = QJsonDocument::fromJson(entries.value("fabric.mod.json")).object();
        info.loaders << "fabric";
        const QString id = o.value("id").toString();
        if (!id.isEmpty()) { info.ids << id; if (info.id.isEmpty()) { info.id = id; info.name = o.value("name").toString(id); } }
        info.provides << jsonIds(o.value("provides"));
        const auto depends = o.value("depends").toObject(), breaks = o.value("breaks").toObject();
        info.depends["fabric"] << depends.keys();
        const QString version = o.value("version").toString();
        addVersion(info, id, version);
        for (const auto& other : jsonIds(o.value("provides"))) addVersion(info, other, version);
        for (auto it = depends.begin(); it != depends.end(); ++it) info.needs["fabric"] << Need{ it.key(), jsonRanges(it.value()), false };
        for (auto it = breaks.begin(); it != breaks.end(); ++it) info.needs["fabric"] << Need{ it.key(), jsonRanges(it.value()), true };
        if (nested)
            for (const auto& jar : o.value("jars").toArray()) *nested << jar.toObject().value("file").toString();
    }
    if (entries.contains("quilt.mod.json")) {
        const auto q = QJsonDocument::fromJson(entries.value("quilt.mod.json")).object().value("quilt_loader").toObject();
        info.loaders << "quilt";
        const QString id = q.value("id").toString();
        if (!id.isEmpty()) { info.ids << id; if (info.id.isEmpty()) { info.id = id; info.name = q.value("metadata").toObject().value("name").toString(id); } }
        info.provides << jsonIds(q.value("provides"));
        addVersion(info, id, q.value("version").toString());
        for (const auto& p : q.value("provides").toArray()) addVersion(info, p.isObject() ? p.toObject().value("id").toString() : p.toString(), p.toObject().value("version").toString(q.value("version").toString()));
        for (const auto& d : q.value("depends").toArray()) {
            if (d.isObject() && d.toObject().value("optional").toBool()) continue;
            info.depends["quilt"] << jsonIds(d);
        }
        for (const char* kind : { "depends", "breaks" })
            for (const auto& d : q.value(kind).toArray()) {
                if (d.isArray() || (d.isObject() && d.toObject().value("optional").toBool())) continue;
                // An id may have its group before it: "org.quiltmc:quilt_loader".
                const auto versions = d.toObject().value("versions");
                // More than a list of alternatives, or an exception to it: not judged here.
                if ((versions.isObject() && !versions.toObject().contains("any")) || (*kind == 'b' && d.toObject().contains("unless"))) continue;
                QStringList ranges = jsonRanges(versions);
                // A plain version means this one and later ones of the same kind.
                for (auto& range : ranges) if (!range.isEmpty() && range[0].isDigit()) range.prepend('^');
                info.needs["quilt"] << Need{ jsonIds(d).value(0).section(':', -1), ranges, *kind == 'b' };
            }
        if (nested)
            for (const auto& jar : q.value("jars").toArray()) *nested << jar.toString();
    }
    static const QRegularExpression implementation(QStringLiteral("^Implementation-Version:\\s*(\\S+)"), QRegularExpression::MultilineOption);
    const QString manifestVersion = implementation.match(QString::fromUtf8(entries.value("META-INF/MANIFEST.MF"))).captured(1);
    for (const char* tomlName : { "META-INF/neoforge.mods.toml", "META-INF/mods.toml" }) {
        if (!entries.contains(tomlName)) continue;
        const QString kind = QByteArray(tomlName).contains("neoforge") ? "neoforge" : "forge";
        info.loaders << kind;
        toml::table table;
#if TOML_EXCEPTIONS
        try { table = toml::parse(entries.value(tomlName).toStdString()); } catch (const std::exception&) { continue; }
#else
        auto parsed = toml::parse(entries.value(tomlName).toStdString());
        if (!parsed) continue;
        table = parsed.table();
#endif
        if (auto* mods = table["mods"].as_array())
            for (auto& m : *mods)
                if (auto* t = m.as_table()) {
                    const QString id = QString::fromStdString((*t)["modId"].value_or(std::string()));
                    if (id.isEmpty()) continue;
                    info.ids << id;
                    if (info.id.isEmpty()) { info.id = id; info.name = QString::fromStdString((*t)["displayName"].value_or(id.toStdString())); }
                    QString version = QString::fromStdString((*t)["version"].value_or(std::string()));
                    if (version.contains(QLatin1String("jarVersion"))) version = manifestVersion;
                    addVersion(info, id, version);
                }
        if (auto* deps = table["dependencies"].as_table())
            for (auto& [owner, list] : *deps)
                // Tables for mods that are not in the jar (left from a template) are not read by Forge.
                if (auto* array = info.ids.contains(QString::fromUtf8(owner.str().data(), qsizetype(owner.str().size()))) ? list.as_array() : nullptr)
                    for (auto& d : *array)
                        if (auto* t = d.as_table()) {
                            const bool required = (*t)["mandatory"].value_or(false) || (*t)["type"].value_or(std::string()) == "required";
                            const auto side = QString::fromStdString((*t)["side"].value_or(std::string("BOTH"))).toUpper();
                            const QString id = QString::fromStdString((*t)["modId"].value_or(std::string()));
                            if (required && side != "SERVER" && !id.isEmpty()) info.depends[kind] << id;
                            // An optional mod must have the right version as well, if it is there.
                            const auto type = QString::fromStdString((*t)["type"].value_or(std::string()));
                            const auto range = QString::fromStdString((*t)["versionRange"].value_or(std::string())).trimmed();
                            if (side != "SERVER" && !id.isEmpty() && type != "discouraged")
                                info.needs[kind] << Need{ id, range.isEmpty() ? QStringList() : QStringList(range), type == "incompatible" };
                        }
    }
    if (entries.contains("mcmod.info")) {
        const auto doc = QJsonDocument::fromJson(entries.value("mcmod.info"));
        const QJsonArray list = doc.isArray() ? doc.array() : doc.object().value("modList").toArray();
        if (!info.loaders.contains("forge")) info.loaders << "forge";
        for (const auto& m : list) {
            const QString id = m.toObject().value("modid").toString();
            if (id.isEmpty()) continue;
            info.ids << id;
            if (info.id.isEmpty()) { info.id = id; info.name = m.toObject().value("name").toString(id); }
        }
    }
}

inline bool metadataEntry(const QString& name)
{
    return name == "fabric.mod.json" || name == "quilt.mod.json" || name == "META-INF/mods.toml" || name == "META-INF/neoforge.mods.toml" ||
           name == "mcmod.info" || name == "META-INF/MANIFEST.MF";
}

inline JarInfo readJar(const QFileInfo& file)
{
    JarInfo info;
    info.file = file.fileName();
    const auto top = readEntries(file.absoluteFilePath(), nullptr, [](const QString& name) {
        return metadataEntry(name) || ((name.startsWith("META-INF/jars/") || name.startsWith("META-INF/jarjar/")) && name.endsWith(".jar"));
    });
    QStringList nested;
    // A damaged jar is one without metadata; one that is locked right now is not known.
    info.read = !top.isEmpty() || QFile(file.absoluteFilePath()).open(QIODevice::ReadOnly);
    readMetadata(top, info, &nested);
    const bool wrapper = !info.metadata();
    for (auto it = top.constBegin(); it != top.constEnd(); ++it) {
        if (!it.key().endsWith(".jar")) continue;
        JarInfo inner;
        readMetadata(readEntries({}, &it.value(), metadataEntry), inner, nullptr);
        info.provides << inner.ids << inner.provides;
        for (auto v = inner.versions.constBegin(); v != inner.versions.constEnd(); ++v)
            for (const auto& version : v.value()) addVersion(info, v.key(), version);
        // A jar that is only a wrapper (Sinytra Connector's "full" jar, Kotlin for
        // Forge): the mod is the nested jar.
        if (wrapper && inner.metadata() && !info.metadata()) {
            info.loaders = inner.loaders;info.id = inner.id;info.name = inner.name;info.ids = inner.ids;info.depends = inner.depends;info.needs = inner.needs;
        }
    }
    if (info.name.isEmpty()) info.name = file.completeBaseName();
    info.ids.removeDuplicates();
    info.provides.removeDuplicates();
    for (auto& list : info.depends) list.removeDuplicates();
    return info;
}

inline QString cacheKey(const QFileInfo& file)
{
    return file.absoluteFilePath() + ':' + QString::number(file.size()) + ':' + QString::number(file.lastModified().toMSecsSinceEpoch());
}

// One jar, read again only when changed.
inline JarInfo readCached(const QFileInfo& file, QHash<QString, JarInfo>& cache)
{
    const QString key = cacheKey(file);
    if (const auto it = cache.constFind(key); it != cache.constEnd()) return *it;
    const JarInfo info = readJar(file);
    if (info.read) cache.insert(key, info);
    return info;
}
// The enabled jars of a mods folder.
inline QList<JarInfo> scan(const QString& modsRoot, QHash<QString, JarInfo>& cache)
{
    QList<JarInfo> jars;
    for (const auto& file : QDir(modsRoot).entryInfoList({ "*.jar" }, QDir::Files, QDir::Name)) jars << readCached(file, cache);
    return jars;
}

// Which of these files has each class ("a.b.Foo"): in the file itself, or, for those in none, in
// a jar inside it. For a crash only (ModBlame.h): it opens every file.
inline QHash<QString, QString> classOwners(const QString& modsRoot, const QList<JarInfo>& jars, const QStringList& classes, const std::function<bool()>& stop = {})
{
    QHash<QString, QString> wanted, owners;  // entry -> class; class -> file
    for (const auto& name : classes) wanted.insert(QString(name).replace('.', '/') + QStringLiteral(".class"), name);
    const auto look = [&wanted, &owners](const QString& path, const QByteArray* memory, const QString& file, const std::function<bool(const QString&)>& also) {
        return readEntries(path, memory, [&](const QString& entry) {
            if (const auto it = wanted.constFind(entry); it != wanted.constEnd() && !owners.contains(*it)) owners.insert(*it, file);
            return also && also(entry);
        });
    };
    for (const auto& jar : jars) {
        if (stop && stop()) return {};
        look(QDir(modsRoot).filePath(jar.file), nullptr, jar.file, {});
    }
    if (!owners.isEmpty()) return owners;
    for (const auto& jar : jars) {
        if (stop && stop()) return {};
        const auto inner = look(QDir(modsRoot).filePath(jar.file), nullptr, jar.file, [](const QString& entry) {
            return entry.endsWith(QLatin1String(".jar")) && (entry.startsWith(QLatin1String("META-INF/jars/")) || entry.startsWith(QLatin1String("META-INF/jarjar/")));
        });
        for (const auto& bytes : inner) look({}, &bytes, jar.file, {});
    }
    return owners;
}

// The cache on disk, so the first check of a session does not open every jar again.
// Keys hold path, size and time; entries whose file is gone are not written.
inline constexpr int CacheVersion = 4;
inline QByteArray saveCache(const QHash<QString, JarInfo>& cache)
{
    QJsonObject jars;
    for (auto it = cache.constBegin(); it != cache.constEnd(); ++it) {
        if (!it->read || !QFileInfo::exists(it.key().section(':', 0, -3))) continue;
        const JarInfo& j = it.value();
        QJsonObject depends;
        for (auto d = j.depends.constBegin(); d != j.depends.constEnd(); ++d) depends[d.key()] = QJsonArray::fromStringList(d.value());
        jars[it.key()] = QJsonObject{ { "file", j.file }, { "loaders", QJsonArray::fromStringList(j.loaders) }, { "id", j.id }, { "name", j.name },
                                      { "ids", QJsonArray::fromStringList(j.ids) }, { "provides", QJsonArray::fromStringList(j.provides) },
                                      { "depends", depends } };
        QJsonObject needs, versions;
        for (auto n = j.needs.constBegin(); n != j.needs.constEnd(); ++n) {
            QJsonArray list;
            for (const auto& need : n.value()) list << QJsonArray{ need.id, QJsonArray::fromStringList(need.ranges), need.breaks };
            needs[n.key()] = list;
        }
        for (auto v = j.versions.constBegin(); v != j.versions.constEnd(); ++v) versions[v.key()] = QJsonArray::fromStringList(v.value());
        auto jar = jars[it.key()].toObject();
        jar["needs"] = needs; jar["versions"] = versions;
        jars[it.key()] = jar;
    }
    return QJsonDocument(QJsonObject{ { "version", CacheVersion }, { "jars", jars } }).toJson(QJsonDocument::Compact);
}
inline QHash<QString, JarInfo> loadCache(const QByteArray& data)
{
    QHash<QString, JarInfo> cache;
    const QJsonObject root = QJsonDocument::fromJson(data).object();
    if (root.value("version").toInt() != CacheVersion) return cache;  // another layout: scan again
    const auto list = [](const QJsonValue& v) { QStringList out; for (const auto& s : v.toArray()) out << s.toString(); return out; };
    const QJsonObject jars = root.value("jars").toObject();
    for (auto it = jars.constBegin(); it != jars.constEnd(); ++it) {
        const QJsonObject o = it.value().toObject();
        JarInfo j;
        j.file = o.value("file").toString(); j.loaders = list(o.value("loaders")); j.id = o.value("id").toString(); j.name = o.value("name").toString();
        j.ids = list(o.value("ids")); j.provides = list(o.value("provides"));
        const QJsonObject depends = o.value("depends").toObject();
        for (auto d = depends.constBegin(); d != depends.constEnd(); ++d) j.depends[d.key()] = list(d.value());
        const QJsonObject needs = o.value("needs").toObject(), versions = o.value("versions").toObject();
        for (auto n = needs.constBegin(); n != needs.constEnd(); ++n)
            for (const auto& need : n.value().toArray()) j.needs[n.key()] << Need{ need.toArray().at(0).toString(), list(need.toArray().at(1)), need.toArray().at(2).toBool() };
        for (auto v = versions.constBegin(); v != versions.constEnd(); ++v) j.versions[v.key()] = list(v.value());
        cache.insert(it.key(), j);
    }
    return cache;
}

// Names of a mods folder's enabled jars with size and time: unchanged = same check result.
inline QString signature(const QString& modsRoot)
{
    QStringList parts;
    for (const auto& file : QDir(modsRoot).entryInfoList({ "*.jar" }, QDir::Files, QDir::Name))
        parts << file.fileName() + '|' + QString::number(file.size()) + '|' + QString::number(file.lastModified().toMSecsSinceEpoch());
    return parts.join('\n');
}

inline QStringList activeDepends(const QString& loader, const JarInfo& jar) { return jar.depends.value(activeKind(loader, jar)); }
inline QString loaderTitle(const JarInfo& jar)
{
    QStringList titles;
    for (const auto& l : jar.loaders) titles << (l == "neoforge" ? "NeoForge" : l == "forge" ? "Forge" : l == "quilt" ? "Quilt" : "Fabric");
    titles.removeDuplicates();
    return titles.join(" / ");
}

// Fabric API's modules (fabric-*-v1, fabric-api-base, the old id "fabric") all
// come from one download: report them as Fabric API.
inline QString downloadableId(const QString& id)
{
    static const QRegularExpression module(QStringLiteral("^fabric-.+-v\\d+$"));
    if (id == "fabric" || id == "fabric-api-base" || module.match(id).hasMatch()) return QStringLiteral("fabric-api");
    if (id == "quilted_fabric_api" || id == "qsl") return QStringLiteral("qsl");
    return id;
}

// Issues: { kind: "loader" | "duplicate" | "missing", ... } (see Main.qml, preLaunchSheet).
inline QVariantList check(const QList<JarInfo>& jars, const QString& loader)
{
    QVariantList issues;
    if (loader.isEmpty() || loader == "Vanilla") return issues;
    QSet<QString> available{ "minecraft", "java", "mixinextras" };
    if (loader == "Fabric" || loader == "Quilt") available += QSet<QString>{ "fabricloader" };
    if (loader == "Quilt") available += QSet<QString>{ "quiltloader", "quiltbase" };
    if (loader == "Forge" || loader == "NeoForge") available += QSet<QString>{ "forge", "javafml", "lowcodefml", "mcp" };
    if (loader == "NeoForge") available += QSet<QString>{ "neoforge" };
    bool connector = false;
    for (const auto& jar : jars)
        if (jar.ids.contains("connector") || jar.provides.contains("connector")) connector = true;
    if (connector && loader == "NeoForge") available += QSet<QString>{ "fabricloader", "connector" };
    QList<JarInfo> loaded;
    for (const auto& jar : jars) {
        if (!jar.metadata()) continue;  // a plain library jar
        if (!accepts(loader, jar, connector)) {
            issues << QVariantMap{ { "kind", "loader" }, { "file", jar.file }, { "name", jar.name }, { "modLoader", loaderTitle(jar) } };
            continue;
        }
        loaded << jar;
        for (const auto& id : jar.ids) available << idKey(id);
        for (const auto& id : jar.provides) available << idKey(id);
    }
    QHash<QString, QStringList> owners;
    QHash<QString, QString> names;
    for (const auto& jar : loaded)
        if (!jar.id.isEmpty()) { owners[jar.id] << jar.file; names[jar.id] = jar.name; }
    for (auto it = owners.constBegin(); it != owners.constEnd(); ++it)
        if (it.value().size() > 1) issues << QVariantMap{ { "kind", "duplicate" }, { "modId", it.key() }, { "name", names.value(it.key()) }, { "files", it.value() } };
    // A jar that could not be read may be the one that is asked for.
    if (std::any_of(jars.begin(), jars.end(), [](const JarInfo& jar) { return !jar.read; })) return issues;
    QMap<QString, QStringList> missing;
    for (const auto& jar : loaded)
        for (const auto& dep : activeDepends(loader, jar))
            if (!available.contains(idKey(dep)) && !available.contains(idKey(downloadableId(dep)))) {
                auto& by = missing[downloadableId(dep)];
                if (!by.contains(jar.name)) by << jar.name;
            }
    for (auto it = missing.constBegin(); it != missing.constEnd(); ++it)
        issues << QVariantMap{ { "kind", "missing" }, { "modId", it.key() }, { "requiredBy", it.value() } };
    return issues;
}

// Mod ids of a folder's jars (the download page marks installed projects).
inline QStringList installedIds(const QList<JarInfo>& jars)
{
    QStringList ids;
    for (const auto& jar : jars) ids << jar.ids;
    ids.removeDuplicates();
    return ids;
}

// Minecraft's Java: 25 for the year-numbered releases (26.x), 21 from 1.20.5, 17 from 1.18, 16 for 1.17, else 8.
// 0 when the name does not tell: weekly snapshots (24w33a) and other one-off versions.
inline int requiredJava(const QString& game)
{
    static const QRegularExpression ancient(QStringLiteral("^(?:[abc]|rd-|inf?-)\\d"));
    static const QRegularExpression release(QStringLiteral("^(\\d+)\\.(\\d+)(?:\\.(\\d+))?(?!\\w)"));  // also 1.21-rc1, "1.14 Pre-Release 1"
    if (ancient.match(game).hasMatch()) return 8;
    const auto match = release.match(game);
    if (!match.hasMatch()) return 0;
    const int major = match.captured(1).toInt(), minor = match.captured(2).toInt(), patch = match.captured(3).toInt();
    if (major > 1) return 25;
    if (minor > 20 || (minor == 20 && patch >= 5)) return 21;
    if (minor >= 18) return 17;
    if (minor == 17) return 16;
    return 8;
}
inline int javaMajor(const QString& version)
{
    const auto parts = version.split(QRegularExpression("[._+-]"));
    const int first = parts.value(0).toInt();
    return first == 1 ? parts.value(1).toInt() : first;
}
}  // namespace ModScan
