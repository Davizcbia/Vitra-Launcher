// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include "ModBlame.h"

// Why a game that just stopped did not start, or crashed while running, from
// the crash report, the log and the JVM's own crash file it left behind.
// "Game crashed." alone says nothing; the cause is usually in the mod set, the
// Java or the memory rather than in the launcher. The result goes to the
// crash sheet (Main.qml, crashSheet) with what can be fixed from there.
namespace LaunchDiagnosis {
enum class Kind {
    Unknown,
    // NeoForge's FMLServiceProvider reloads fml.toml while the early window's
    // render thread reads it, and the reload starts from an empty config. Only
    // timing decides it, so the next attempt normally passes.
    EarlyWindowRace,
    MissingMods,       // a required mod is not installed
    IncompatibleMods,  // a mod declares itself incompatible with another
    DuplicateMods,     // the same mod in two files
    WrongLoaderMods,   // a jar the loader does not take
    ModLoading,        // the loader's own failure messages, none of the above
    MixinFailure,      // a mod's mixin could not be applied
    WrongJava,         // classes built for a newer Java
    OutOfMemory,       // the heap ran out
    MemoryReserve,     // the JVM could not reserve the heap it was given
    GraphicsDriver,    // no usable OpenGL, or a crash inside the driver
    OtherProgram,      // another program had put itself into the game, and crashed there
    DiskFull,
    ModCode            // none of the above, but the error came from a mod's code (ModBlame.h)
};
struct Missing {
    QString id, name;
    QStringList requiredBy;
};
struct Result {
    Kind kind = Kind::Unknown;
    QStringList issues;       // the loader's own messages, as written
    QString conflictingMod;   // id of a mod that declares itself incompatible
    QStringList suspects;     // mod ids named by mixin errors or "Suspected Mods"
    QList<Missing> missing;
    QStringList files;        // jar files named by the loader
    int javaRequired = 0;
    // For ModBlame: ids the loader names as the one that failed, the code the game was in, and
    // the entity or block it was busy with ("create:belt").
    QStringList named;
    QList<ModBlame::Frame> trace;
    QString thing;
    bool otherVersion = false;  // code was called that is not there: made for another version
    QString program;            // OtherProgram: its name
    QString exception, description;
    QString reportPath, logPath, nativePath;
    bool gameRan = false;     // the game wrote a log, report or JVM crash file this launch
};

inline QString tail(const QString& path, qint64 limit)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return {};
    if (file.size() > limit) file.seek(file.size() - limit);
    return QString::fromUtf8(file.read(limit));
}
// Java's own crash file says what happened first, then lists memory and libraries at length.
inline QString head(const QString& path, qint64 limit)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.read(limit)) : QString();
}
inline void addUnique(QStringList& list, const QString& value)
{
    const QString v = value.trimmed();
    if (!v.isEmpty() && !list.contains(v)) list << v;
}
// Lines that contain `needle`, at most `limit`, trimmed and without repeats.
inline QStringList linesWith(const QString& text, const QString& needle, int limit = 8)
{
    QStringList lines;
    for (const auto& line : text.split('\n'))
        if (line.contains(needle, Qt::CaseInsensitive)) {
            QString l = line.trimmed();
            static const QRegularExpression prefix(QStringLiteral("^\\[[^\\]]*\\]\\s*(\\[[^\\]]*\\]\\s*)?(\\([^)]*\\)\\s*)?:?\\s*"));
            l.remove(prefix);
            addUnique(lines, l.left(300));
            if (lines.size() >= limit) break;
        }
    return lines;
}

// Without a crash report: what the log says about the end, if it says something. Mods write many
// errors that harm nothing, so only one that is marked as the end counts, and only near the end.
inline QString lastFailure(const QString& log)
{
    static const QRegularExpression end(QStringLiteral("Exception in thread \"(?:main|Render thread|Server thread)|Unreported exception thrown|Reported exception thrown|Failed to start (?:Minecraft|the minecraft server)|"
                                                       "Minecraft has crashed|A mod crashed on startup|Could not execute entrypoint|/FATAL\\]|Encountered an unexpected exception"));
    const auto at = log.lastIndexOf(end);
    if (at < 0) return {};
    const QString rest = log.mid(at);
    return rest.count('\n') <= 400 ? rest : QString();
}

inline Result analyze(const QString& report, const QString& log, const QString& native = {})
{
    Result result;
    const QString all = report + '\n' + log;
    if (report.contains(QStringLiteral("FMLConfig.getBoolConfigValue")) && report.contains(QStringLiteral("DisplayWindow.initRender"))) {
        result.kind = Kind::EarlyWindowRace;
        return result;
    }

    // ---- Missing mods ----
    // Fabric / Quilt: "Mod 'Sodium Extra' (sodium-extra) 0.5 requires version 0.5.4 or later of mod 'Sodium' (sodium), which is missing!"
    //                 "... requires any version of fabric-api, which is missing!"
    static const QRegularExpression fabricMissing(QStringLiteral(
        "Mod '([^'\\n]+)' \\(([^)\\n]+)\\)[^\\n]*? requires [^\\n]*? of (?:mod )?(?:'([^'\\n]+)' \\(([^)\\n]+)\\)|([A-Za-z0-9_.\\-]+)),? which is missing"));
    // Forge / NeoForge: "Mod ID: 'architectury', Requested by: 'rei', Expected range: '[9.1.12,)', Actual version: '[MISSING]'".
    // The same line with a version at the end is about a mod that is there, in the wrong version.
    static const QRegularExpression forgeMissing(QStringLiteral("Mod ID: '([^']+)', Requested by: '([^']+)'(?:, Expected range: '[^'\\n]*', Actual version: '([^'\\n]*)')?"));
    // NeoForge crash report: "Mod rei requires architectury 9.0 or above ... Currently, architectury is not installed"
    static const QRegularExpression neoMissing(QStringLiteral("Mod (\\S+) requires (\\S+)[^\\n]*\\n?[^\\n]*Currently, \\2 is not installed"));
    auto addMissing = [&result](const QString& id, const QString& name, const QString& by) {
        if (id.isEmpty() || id == "java" || id == "minecraft") return;
        for (auto& m : result.missing)
            if (m.id == id) { addUnique(m.requiredBy, by); return; }
        Missing m{ id, name.isEmpty() ? id : name, {} };
        addUnique(m.requiredBy, by);
        result.missing << m;
    };
    for (auto it = fabricMissing.globalMatch(all); it.hasNext();) {
        const auto m = it.next();
        addMissing(m.captured(4).isEmpty() ? m.captured(5) : m.captured(4), m.captured(3), m.captured(1));
    }
    for (auto it = forgeMissing.globalMatch(all); it.hasNext();) {
        const auto m = it.next();
        const QString installed = m.captured(3);
        if (installed.isEmpty() || installed == "[MISSING]") addMissing(m.captured(1), {}, m.captured(2));
        else addUnique(result.issues, m.captured(0));
    }
    for (auto it = neoMissing.globalMatch(all); it.hasNext();) {
        const auto m = it.next();
        addMissing(m.captured(2), {}, m.captured(1));
    }

    // ---- The loader's own failure messages (Forge / NeoForge crash report) ----
    static const QRegularExpression failure(QStringLiteral("^\\s*Failure message:\\s*(.+?)\\s*$"), QRegularExpression::MultilineOption);
    static const QRegularExpression forgeConflict(QStringLiteral("^Mod (\\S+) is incompatible with \\S+"));
    for (auto match = failure.globalMatch(report); match.hasNext();) {
        const QString issue = match.next().captured(1);
        addUnique(result.issues, issue);
        if (result.conflictingMod.isEmpty()) result.conflictingMod = forgeConflict.match(issue).captured(1);
    }
    // Fabric: "Mod 'X' (x) 1.0 is incompatible with any version of mod 'Y' (y), but a matching version is present"
    static const QRegularExpression fabricConflict(QStringLiteral("Mod '([^'\\n]+)' \\(([^)\\n]+)\\)[^\\n]*? is incompatible with"));
    for (auto it = fabricConflict.globalMatch(all); it.hasNext();) {
        const auto m = it.next();
        if (result.conflictingMod.isEmpty()) result.conflictingMod = m.captured(2);
    }
    // Duplicates. Forge: "Mod ID: 'x' from mod files: a.jar, b.jar". Fabric: "Found duplicate mods" / "duplicate mod".
    static const QRegularExpression forgeDuplicate(QStringLiteral("Mod ID: '([^']+)' from mod files: ([^\\n]+)"));
    for (auto it = forgeDuplicate.globalMatch(all); it.hasNext();) {
        const auto m = it.next();
        addUnique(result.suspects, m.captured(1));
        for (const auto& f : m.captured(2).split(',')) addUnique(result.files, f);
    }
    const bool duplicate = !result.files.isEmpty() || all.contains(QStringLiteral("uplicate mod"));
    static const QRegularExpression invalidFile(QStringLiteral("File (\\S+?\\.jar) is not a valid mod file"));
    QStringList invalid;
    for (auto it = invalidFile.globalMatch(all); it.hasNext();) addUnique(invalid, QFileInfo(it.next().captured(1)).fileName());

    // ---- Java, memory, graphics ----
    static const QRegularExpression classVersion(QStringLiteral("class file version (\\d+)\\.\\d+"));
    static const QRegularExpression fabricJava(QStringLiteral("requires (?:version |any version of |)(\\d+)[^\\n]*? of (?:mod )?(?:'[^'\\n]*' \\()?java\\)?"));
    if (all.contains(QStringLiteral("UnsupportedClassVersionError")))
        if (auto m = classVersion.match(all); m.hasMatch()) result.javaRequired = m.captured(1).toInt() - 44;
    if (!result.javaRequired)
        if (auto m = fabricJava.match(all); m.hasMatch()) result.javaRequired = m.captured(1).toInt();
    const bool outOfMemory = all.contains(QStringLiteral("java.lang.OutOfMemoryError")) || all.contains(QStringLiteral("GC overhead limit exceeded"));
    const bool reserve = all.contains(QStringLiteral("Could not reserve enough space")) || all.contains(QStringLiteral("Invalid maximum heap size")) ||
                         native.contains(QStringLiteral("Native memory allocation (mmap) failed"));
    static const QRegularExpression driverFrame(QStringLiteral("\\[(atio6axx|atig6pxx|atioglxx|nvoglv(?:64|32)|ig\\w*icd(?:64|32))\\.dll"), QRegularExpression::CaseInsensitiveOption);
    const bool graphics = all.contains(QStringLiteral("GLFW error 65542")) || all.contains(QStringLiteral("WGL: The driver does not appear to support OpenGL")) ||
                          all.contains(QStringLiteral("Pixel format not accelerated")) || all.contains(QStringLiteral("GLFW error 65543")) ||
                          driverFrame.match(native).hasMatch();
    if (graphics) {
        if (auto m = driverFrame.match(native); m.hasMatch()) addUnique(result.issues, m.captured(1) + QStringLiteral(".dll"));
        for (const auto& l : linesWith(all, QStringLiteral("GLFW error"), 2)) addUnique(result.issues, l);
    }

    // ---- Mixins and suspected mods ----
    static const QRegularExpression mixinMod(QStringLiteral("(?:Mixin apply for mod ([A-Za-z0-9_\\-]+) failed|from mod ([A-Za-z0-9_\\-]+)\\]|Mixin \\[([A-Za-z0-9_\\-]+?)(?:[.\\-_]mixins?)?\\.json)"));
    for (auto it = mixinMod.globalMatch(all); it.hasNext();) {
        const auto m = it.next();
        addUnique(result.suspects, m.captured(1) + m.captured(2) + m.captured(3));
    }
    const bool mixin = all.contains(QStringLiteral("MixinApplyError")) || all.contains(QStringLiteral("MixinTransformerError")) ||
                       all.contains(QStringLiteral("Mixin apply for mod"));
    static const QRegularExpression suspected(QStringLiteral("Suspected Mods?:\\s*([^\\n]*)((?:\\n\\t\\t[^\\n]+)*)"));
    if (auto m = suspected.match(report); m.hasMatch()) {
        static const QRegularExpression idInParens(QStringLiteral("\\(([A-Za-z0-9_\\-]+)\\)"));
        const QString block = m.captured(1) + m.captured(2);
        if (!block.contains(QStringLiteral("NONE")))
            for (auto it = idInParens.globalMatch(block); it.hasNext();) addUnique(result.suspects, it.next().captured(1));
    }
    for (const char* platform : { "minecraft", "forge", "neoforge", "fabricloader", "java", "mixinextras" }) result.suspects.removeAll(platform);

    // ---- Who was at work ----
    // Fabric: "Could not execute entrypoint stage 'client' due to errors, provided by 'sodium' at '...'"
    static const QRegularExpression entrypoint(QStringLiteral("Could not execute entrypoint[^\\n]*? provided by '([^'\\n]+)'"));
    for (auto it = entrypoint.globalMatch(all); it.hasNext();) addUnique(result.named, it.next().captured(1));
    // NeoForge, Forge: "Failure message: Create (create) encountered an error during the common_setup event phase", "... has failed to load correctly"
    static const QRegularExpression failed(QStringLiteral("\\(([a-z0-9_.\\-]+)\\) (?:encountered an error|has failed to load|has class loading errors)"));
    for (auto it = failed.globalMatch(all); it.hasNext();) addUnique(result.named, it.next().captured(1));
    if (mixin)
        for (auto it = mixinMod.globalMatch(all); it.hasNext();) {
            const auto m = it.next();
            addUnique(result.named, m.captured(1) + m.captured(2) + m.captured(3));
        }
    const QString trace = report.isEmpty() ? lastFailure(log) : report.section(QStringLiteral("A detailed walkthrough of the error"), 0, 0);
    result.trace = ModBlame::frames(trace);
    if (report.isEmpty() && !native.isEmpty()) result.trace << ModBlame::frames(native);
    static const QRegularExpression missingCode(QStringLiteral("(?:NoSuchMethodError|NoSuchFieldError|NoClassDefFoundError|AbstractMethodError|IncompatibleClassChangeError|ClassNotFoundException)\\b"));
    result.otherVersion = missingCode.match(trace).hasMatch();
    static const QRegularExpression thing(QStringLiteral("^\\s*(?:Entity Type|Item Type|Name):\\s*([a-z0-9_.\\-]+:[a-z0-9_./\\-]+)"), QRegularExpression::MultilineOption);
    if (const auto m = thing.match(report); m.hasMatch() && !m.captured(1).startsWith(QLatin1String("minecraft:"))) result.thing = m.captured(1);
    // Java's own crash file: "# C  [RTSSHooks64.dll+0x1234]". These draw over games or change their sound.
    static const QRegularExpression problemFrame(QStringLiteral("^#\\s+C\\s+\\[([^\\]+]+)"), QRegularExpression::MultilineOption);
    const QString library = problemFrame.match(native).captured(1).toLower();
    static const QList<QPair<QString, QString>> programs{ { "rtsshooks", "RivaTuner Statistics Server" }, { "nahimic", "Nahimic" }, { "discordhook", "Discord" }, { "owclient", "Overwolf" }, { "owutils", "Overwolf" },
                                                          { "gameoverlayrenderer", "Steam" }, { "bdcam", "Bandicam" }, { "fraps", "Fraps" }, { "graphics-hook", "OBS Studio" }, { "action_x", "Action!" },
                                                          { "medal", "Medal" }, { "sonicaudio", "ASUS Sonic Studio" }, { "a-volute", "Nahimic" }, { "eosovh", "Epic Games" } };
    for (const auto& known : programs)
        if (library.contains(known.first)) result.program = known.second;
    static const QRegularExpression noRoom(QStringLiteral("There is not enough space on the disk|No space left on device|磁盘空间不足|磁碟空間不足|ディスクに十分な空き領域がありません"));
    const bool diskFull = noRoom.match(all).hasMatch();

    // ---- What it says ----
    static const QRegularExpression description(QStringLiteral("^Description:\\s*(.+)$"), QRegularExpression::MultilineOption);
    result.description = description.match(report).captured(1).trimmed();
    static const QRegularExpression exception(QStringLiteral("^\\s*((?:Caused by: )?[a-zA-Z_$][\\w$]*(?:\\.[\\w$]+)+(?:Exception|Error)(?::[^\\n]*)?)$"),
                                              QRegularExpression::MultilineOption);
    if (auto m = exception.match(report); m.hasMatch())
        result.exception = m.captured(1).trimmed().left(400);
    else {
        // The log: the last one written is closest to the end of the game.
        QString last;
        for (auto it = exception.globalMatch(log); it.hasNext();) last = it.next().captured(1);
        result.exception = last.trimmed().left(400);
    }

    if (!result.missing.isEmpty()) result.kind = Kind::MissingMods;
    else if (!result.conflictingMod.isEmpty()) result.kind = Kind::IncompatibleMods;
    else if (duplicate) result.kind = Kind::DuplicateMods;
    else if (!invalid.isEmpty()) { result.kind = Kind::WrongLoaderMods; result.files = invalid; }
    else if (result.javaRequired > 0) result.kind = Kind::WrongJava;
    else if (!result.issues.isEmpty() && !graphics) result.kind = Kind::ModLoading;
    else if (reserve) result.kind = Kind::MemoryReserve;
    else if (outOfMemory) result.kind = Kind::OutOfMemory;
    else if (diskFull) result.kind = Kind::DiskFull;
    else if (graphics) result.kind = Kind::GraphicsDriver;
    else if (!result.program.isEmpty()) result.kind = Kind::OtherProgram;
    else if (mixin) result.kind = Kind::MixinFailure;
    if (result.kind == Kind::MissingMods) result.issues = linesWith(all, QStringLiteral("which is missing"), 8) + result.issues;
    if (result.kind == Kind::DuplicateMods && result.issues.isEmpty()) result.issues = linesWith(all, QStringLiteral("uplicate mod"), 6);
    return result;
}

// Only files written by this launch count: an old report describes an old failure.
inline Result diagnose(const QString& gameRoot, const QDateTime& since)
{
    const QDir game(gameRoot);
    QString reportPath, logPath, nativePath, log, native;
    const auto reports = QDir(game.filePath("crash-reports")).entryInfoList({ "*.txt" }, QDir::Files, QDir::Time);
    if (!reports.isEmpty() && reports.first().lastModified() >= since) reportPath = reports.first().filePath();
    const QFileInfo latest(game.filePath("logs/latest.log"));
    if (latest.exists() && latest.lastModified() >= since) { logPath = latest.filePath(); log = tail(logPath, 1024 * 1024); }
    const auto jvmCrashes = game.entryInfoList({ "hs_err_pid*.log" }, QDir::Files, QDir::Time);
    if (!jvmCrashes.isEmpty() && jvmCrashes.first().lastModified() >= since) { nativePath = jvmCrashes.first().filePath(); native = head(nativePath, 256 * 1024); }
    Result result = analyze(reportPath.isEmpty() ? QString() : tail(reportPath, 4 * 1024 * 1024), log, native);
    result.reportPath = reportPath;
    result.logPath = logPath;
    result.nativePath = nativePath;
    result.gameRan = !reportPath.isEmpty() || !logPath.isEmpty() || !nativePath.isEmpty();
    return result;
}

inline QString kindName(Kind kind)
{
    switch (kind) {
        case Kind::EarlyWindowRace: return QStringLiteral("earlyWindow");
        case Kind::MissingMods: return QStringLiteral("missing");
        case Kind::IncompatibleMods: return QStringLiteral("incompatible");
        case Kind::DuplicateMods: return QStringLiteral("duplicate");
        case Kind::WrongLoaderMods: return QStringLiteral("loaderMods");
        case Kind::ModLoading: return QStringLiteral("modLoading");
        case Kind::MixinFailure: return QStringLiteral("mixin");
        case Kind::WrongJava: return QStringLiteral("java");
        case Kind::OutOfMemory: return QStringLiteral("memory");
        case Kind::MemoryReserve: return QStringLiteral("memoryReserve");
        case Kind::GraphicsDriver: return QStringLiteral("graphics");
        case Kind::OtherProgram: return QStringLiteral("program");
        case Kind::DiskFull: return QStringLiteral("disk");
        case Kind::ModCode: return QStringLiteral("modCode");
        default: return QStringLiteral("unknown");
    }
}

// For the crash sheet.
inline QVariantMap toMap(const Result& r)
{
    QVariantList missing;
    for (const auto& m : r.missing) missing << QVariantMap{ { "id", m.id }, { "name", m.name }, { "requiredBy", m.requiredBy } };
    return { { "kind", kindName(r.kind) }, { "issues", r.issues }, { "conflictingMod", r.conflictingMod }, { "suspects", r.suspects },
             { "missing", missing }, { "files", r.files }, { "javaRequired", r.javaRequired }, { "exception", r.exception },
             { "description", r.description }, { "reportPath", r.reportPath }, { "logPath", r.logPath }, { "nativePath", r.nativePath } };
}
}  // namespace LaunchDiagnosis
