// SPDX-License-Identifier: GPL-3.0-only
#ifdef _WIN32
#include <windows.h>
// after windows.h
#include <dxgi1_4.h>
#include <psapi.h>
#include <wrl/client.h>
#endif
#include "Diagnostics.h"
#include "GraphicsPreference.h"
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QScreen>
#include <QStandardPaths>
#include <QSysInfo>
#include <QThread>
#include <algorithm>
#include "BuildConfig.h"
#include "HardwareInfo.h"
#include "PictureStore.h"
#include "SettingsStore.h"
#include "archive/ArchiveWriter.h"

namespace {
const QString Running = QStringLiteral("logs/launcher-running");
bool endedBadly = false;

#ifdef Q_OS_WIN
wchar_t crashFile[MAX_PATH];

// In a process that is already broken: no Qt, no allocations.
void put(HANDLE file, const char* text)
{
    DWORD written;
    WriteFile(file, text, DWORD(strlen(text)), &written, nullptr);
}
void putAddress(HANDLE file, const void* address)
{
    HMODULE module = nullptr;
    char name[MAX_PATH] = "?", line[MAX_PATH + 64];
    GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, static_cast<const char*>(address), &module);
    if (module)
        GetModuleFileNameA(module, name, MAX_PATH);
    const char* base = strrchr(name, '\\');
    wsprintfA(line, "%s + 0x%lx\r\n", base ? base + 1 : name, DWORD(static_cast<const char*>(address) - reinterpret_cast<const char*>(module)));
    put(file, line);
}
LONG WINAPI crashed(EXCEPTION_POINTERS* what)
{
    const HANDLE file = CreateFileW(crashFile, GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file != INVALID_HANDLE_VALUE) {
        char line[96];
        wsprintfA(line, "exception 0x%08lx on thread %lu\r\nat ", what->ExceptionRecord->ExceptionCode, GetCurrentThreadId());
        put(file, line);
        putAddress(file, what->ExceptionRecord->ExceptionAddress);
        void* frames[48];
        const auto count = RtlCaptureStackBackTrace(0, 48, frames, nullptr);
        put(file, "stack:\r\n");
        for (USHORT i = 0; i < count; ++i)
            putAddress(file, frames[i]);
        CloseHandle(file);
    }
    return EXCEPTION_CONTINUE_SEARCH;
}
#endif

// Only the interface thread may ask for these.
QStringList screens()
{
    QStringList lines;
    for (const auto* screen : QGuiApplication::screens())
        lines << QStringLiteral("screen: %1x%2 at %3 %, %4 Hz").arg(screen->size().width()).arg(screen->size().height()).arg(qRound(screen->devicePixelRatio() * 100)).arg(qRound(screen->refreshRate()));
    return lines;
}

QStringList graphics()
{
#ifdef Q_OS_WIN
    using Microsoft::WRL::ComPtr;
    QStringList lines;
    ComPtr<IDXGIFactory1> factory;
    if (FAILED(CreateDXGIFactory1(IID_PPV_ARGS(&factory))))
        return { QStringLiteral("graphics: unknown") };
    ComPtr<IDXGIAdapter1> adapter;
    for (UINT i = 0; factory->EnumAdapters1(i, &adapter) == S_OK; ++i) {
        DXGI_ADAPTER_DESC1 desc;
        if (FAILED(adapter->GetDesc1(&desc)) || (desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE))
            continue;
        LARGE_INTEGER driver{};
        adapter->CheckInterfaceSupport(__uuidof(IDXGIDevice), &driver);
        QString line = QStringLiteral("graphics: %1, %2 MB, driver %3.%4.%5.%6")
                           .arg(QString::fromWCharArray(desc.Description)).arg(desc.DedicatedVideoMemory >> 20)
                           .arg(HIWORD(driver.HighPart)).arg(LOWORD(driver.HighPart)).arg(HIWORD(driver.LowPart)).arg(LOWORD(driver.LowPart));
        ComPtr<IDXGIAdapter3> third;
        DXGI_QUERY_VIDEO_MEMORY_INFO own{}, shared{};
        if (SUCCEEDED(adapter.As(&third)) && SUCCEEDED(third->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &own))
            && SUCCEEDED(third->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_NON_LOCAL, &shared)))
            line += QStringLiteral("; the launcher uses %1 MB of it and %2 MB shared").arg(own.CurrentUsage >> 20).arg(shared.CurrentUsage >> 20);
        lines << line;
    }
    lines.removeDuplicates();  // one card can be listed for each way to the screen
    lines << QStringLiteral("started on discrete graphics by its own setting: ") + (GraphicsPreference::atStart() ? QStringLiteral("yes") : QStringLiteral("no"));
    return lines;
#else
    return HardwareInfo::gpuInfo();
#endif
}

QStringList system()
{
    QStringList lines{ BuildConfig.LAUNCHER_DISPLAYNAME + QLatin1Char(' ') + BuildConfig.printableVersionString() + QStringLiteral(", built ") + BuildConfig.BUILD_DATE,
                       QSysInfo::prettyProductName() + QStringLiteral(", ") + QSysInfo::kernelVersion() + QStringLiteral(", ") + QSysInfo::currentCpuArchitecture(),
                       QStringLiteral("processor: ") + HardwareInfo::cpuInfo().trimmed(),
                       QStringLiteral("memory: %1 MB, %2 MB free").arg(HardwareInfo::totalRamMiB()).arg(HardwareInfo::availableRamMiB()),
                       QStringLiteral("portable: ") + (QFile::exists(QCoreApplication::applicationDirPath() + QStringLiteral("/portable.txt")) ? QStringLiteral("yes") : QStringLiteral("no")),
                       QStringLiteral("last run ended: ") + (endedBadly ? QStringLiteral("without closing (crash, killed or power cut)") : QStringLiteral("normally")) };
#ifdef Q_OS_WIN
    PROCESS_MEMORY_COUNTERS_EX2 memory{};
    memory.cb = sizeof(memory);
    if (GetProcessMemoryInfo(GetCurrentProcess(), reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&memory), sizeof(memory)))
        lines << QStringLiteral("launcher memory: %1 MB (Task Manager), %2 MB private, %3 MB working set, %4 MB at most")
                     .arg(memory.PrivateWorkingSetSize >> 20).arg(memory.PrivateUsage >> 20).arg(memory.WorkingSetSize >> 20).arg(memory.PeakWorkingSetSize >> 20);
#endif
    qint64 bytes = 0;
    int files = 0;
    for (QDirIterator it(PictureStore::folder(), QDir::Files, QDirIterator::Subdirectories); it.hasNext(); ++files)
        bytes += it.nextFileInfo().size();
    lines << QStringLiteral("kept web pictures: %1, %2 MB").arg(files).arg(bytes >> 20);
    return lines + graphics();
}

// Where the user keeps files, and what they are called, is nobody else's business.
QJsonValue withoutPaths(const QJsonValue& value)
{
    if (value.isArray()) {
        auto list = value.toArray();
        for (auto item : list)
            item = withoutPaths(item);
        return list;
    }
    if (value.isObject()) {
        auto object = value.toObject();
        for (auto it = object.begin(); it != object.end(); ++it)
            it.value() = withoutPaths(it.value());
        return object;
    }
    const auto text = value.toString();
    // Some values are JSON themselves.
    if (text.startsWith(QLatin1Char('{')) || text.startsWith(QLatin1Char('[')))
        if (const auto inner = QJsonDocument::fromJson(text.toUtf8()); !inner.isNull())
            return QString::fromUtf8(inner.isArray() ? QJsonDocument(withoutPaths(inner.array()).toArray()).toJson(QJsonDocument::Compact)
                                                     : QJsonDocument(withoutPaths(inner.object()).toObject()).toJson(QJsonDocument::Compact));
    static const QRegularExpression path(QStringLiteral(R"(^(?:file:|[a-z]:[\\/]|[\\/]).*?(\.[a-z0-9]{1,4})?$)"), QRegularExpression::CaseInsensitiveOption | QRegularExpression::DotMatchesEverythingOption);
    const auto match = path.match(text);
    return match.hasMatch() ? QStringLiteral("<path>") + match.captured(1) : value;
}

// Empty if the file cannot be read as settings.
QByteArray settingsForReport(const QByteArray& file)
{
    auto root = QJsonDocument::fromJson(file).object();
    auto values = root.value(QStringLiteral("values")).toObject();
    if (values.isEmpty())
        return {};
    for (const auto* name : { "Slideshow/folder", "Slideshow/current", "Slideshow/shown", "ProjectGlassPrototype091/backgroundImage", "ProjectGlassPrototype091/pictureTintOf", "ProjectGlassPrototype091/cardMetadataJson", "ProjectGlassPrototype091/launchPinsJson" })
        values.remove(QLatin1String(name));
    // Places and sizes of pinned cards go by the world's folder or the server's address.
    for (const auto* name : { "ProjectGlassPrototype091/freeRectsJson", "ProjectGlassPrototype091/customCardSizesJson" })
        if (const auto cards = values.find(QLatin1String(name)); cards != values.end()) {
            auto kept = QJsonDocument::fromJson(cards->toString().toUtf8()).object();
            for (const QString& key : kept.keys())
                if (key.startsWith(QLatin1String("pin:")))
                    kept.remove(key);
            *cards = QString::fromUtf8(QJsonDocument(kept).toJson(QJsonDocument::Compact));
        }
    if (const auto files = values.find(QStringLiteral("Slideshow/files")); files != values.end())
        *files = QStringLiteral("<%1 files>").arg(files->toArray().size());
    root.insert(QStringLiteral("values"), withoutPaths(values));
    return QJsonDocument(root).toJson();
}
}  // namespace

Diagnostics::Diagnostics(std::function<QStringList()> names, std::function<QHash<QString, QStringList>()> sections, QObject* parent)
    : QObject(parent), m_names(std::move(names)), m_sections(std::move(sections))
{
}

void Diagnostics::begin()
{
    QDir().mkpath(QStringLiteral("logs"));
    endedBadly = QFile::exists(Running);
    if (endedBadly)
        qWarning() << "The last run did not close normally";
    QFile file(Running);
    if (file.open(QIODevice::WriteOnly))
        file.write(QDateTime::currentDateTime().toString(Qt::ISODate).toUtf8());
#ifdef Q_OS_WIN
    const auto name = QDir::toNativeSeparators(QDir::current().absoluteFilePath(QStringLiteral("logs/launcher-crash-") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss")) + QStringLiteral(".txt")));
    if (name.size() < MAX_PATH) {
        crashFile[name.toWCharArray(crashFile)] = 0;
        SetUnhandledExceptionFilter(crashed);
    }
#endif
}

void Diagnostics::end() { QFile::remove(Running); }

QString Diagnostics::cleaned(QString text, const QStringList& names)
{
    struct Rule {
        QRegularExpression what;
        QString by;
    };
    static constexpr char Private[] = "token|secret|passw|pwd|key|authorization|credential|displayname|username|searchtext";
    static const QList<Rule> rules{
        // The log of the Java search lists every environment variable.
        { QRegularExpression(QStringLiteral(R"re(QList\("[^"=]{1,80}=[^\r\n]*)re")), QStringLiteral("<environment>") },
        // Sign-in tokens and keys, also inside addresses.
        { QRegularExpression(QStringLiteral(R"(eyJ[\w-]{8,}\.[\w-]+\.[\w-]*)")), QStringLiteral("<token>") },
        { QRegularExpression(QStringLiteral(R"(\b(Bearer|Basic|XBL3\.0)\s+[^\s"',]+)"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1 <hidden>") },
        { QRegularExpression(QStringLiteral(R"re((\w*(?:%1)\w*\\?"\s*:\s*\\?")[^"\\]+)re").arg(QLatin1String(Private)), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1<hidden>") },
        { QRegularExpression(QStringLiteral(R"re((\w*(?:%1)\w*["']?\s*[:=]\s*["']?)[^\s"',;&]+)re").arg(QLatin1String(Private)), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1<hidden>") },
        { QRegularExpression(QStringLiteral(R"((\b(?:token|secret|password|api key) )[^\s"',;&]*\d[^\s"',;&]*)"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1<hidden>") },
        { QRegularExpression(QStringLiteral(R"(\b[0-9a-f]{8}-?[0-9a-f]{4}-?[0-9a-f]{4}-?[0-9a-f]{4}-?[0-9a-f]{12}\b)"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("<id>") },
        // Another computer and its shared folder: \\host\share, //host/share, file://host/share.
        { QRegularExpression(QStringLiteral(R"re((\bfile:(?://){1,2})(?!/)[^/\s"']+/[^/\r\n"']+)re"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1<share>") },
        { QRegularExpression(QStringLiteral(R"re((?<![\w:\\])(\\{2,4}(?:\?\\{1,2}UNC\\{1,2})?)(?![?.\\])[^\\/\s"']+\\{1,2}[^\\/\r\n"']+)re"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1<share>") },
        { QRegularExpression(QStringLiteral(R"re((?<![\w:/\\])//(?!/)[^\\/\s"']+/[^\\/\r\n"']+)re")), QStringLiteral("//<share>") },
        // What the launcher was started with: a server, or a world.
        { QRegularExpression(QStringLiteral(R"re(((?:Address of server|Name of the world) to join\s*:\s*|Launching with (?:server|world) )(?:"(?:[^"\\\r\n]|\\.)*"|[^\r\n]+))re")), QStringLiteral("\\1<hidden>") },
        // Servers: an address with a port, and any host that is not one of the services the launcher itself uses.
        { QRegularExpression(QStringLiteral(R"((?<![\w.-])(?!(?:[\w-]+\.)+(?:cpp|h|mm|qml|js|java|kt|py|frag):)(?!(?:[\d.]+):\d+\b)(?:[\w-]+\.)+[a-z][a-z-]+:\d{2,5}\b)"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("<server>") },
        { QRegularExpression(QStringLiteral(R"((?<![\w.@-])(?!(?:[\w-]+\.)*(?:(?:modrinth|curseforge|mojang|minecraftservices|microsoft|microsoftonline|live|xboxlive|windowsupdate|github|githubusercontent|azul|google|googleapis|gstatic|deepl|bangbang93|atlauncher|oracle|amazonaws|apple|digicert)\.com|(?:forgecdn|minecraft|minecraftforge|neoforged|fabricmc|adoptium|technicpack)\.net|(?:quiltmc|prismlauncher|multimc|w3|openjdk|weblate)\.org|(?:github|qt)\.io|mcimirror\.top|mclo\.gs|paste\.gg|launcher\.task\.net|[\w-]+\.app/)(?![\w-]|\.\w))(?:[\w-]+\.)+(?:com|net|org|gg|io|me|xyz|fun|club|pro|eu|de|fr|uk|us|ru|cn|top|cc|tv|co|nl|pl|br|jp|kr|tw|hk|au|ca|se|it|es|ch|at|be|dk|fi|cz|sk|hu|ro|gr|pt|tr|ua|kz|lt|lv|ee|ie|il|nz|za|sg|vn|th|mx|ar|cl|biz|info|online|games|host|server|world|land|network|site|space|live|tech|vip|dev|app|link|cloud|city|zone|lol|icu|example|local|lan|xn--[a-z0-9-]+|\x{4E2D}\x{56FD}|\x{0440}\x{0444})\b(?!\.\w|[\\(]))"), QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption), QStringLiteral("<server>") },
        { QRegularExpression(QStringLiteral(R"((?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?::\d+)?(?![\d.]))")), QStringLiteral("<ip>") },
        { QRegularExpression(QStringLiteral(R"((?<![\w:])(?=[0-9a-f:]*::|(?:[0-9a-f]*:){5})[0-9a-f]{1,4}:[0-9a-f:]*[0-9a-f](?![\w:]))"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("<ip>") },
        { QRegularExpression(QStringLiteral(R"((Connecting to |--server[ =]|--quickPlayMultiplayer[ =])[^\s,]+)")), QStringLiteral("\\1<server>") },
        { QRegularExpression(QStringLiteral(R"((Setting user: ).+)")), QStringLiteral("\\1<player>") },
        // Accounts that are not in the list any more.
        { QRegularExpression(QStringLiteral(R"re((RefreshSchedule: (?:Skipping|Processing) account |specified profile to be valid\.\s+)"[^"\r\n]*")re")), QStringLiteral("\\1<player>") },
        { QRegularExpression(QStringLiteral(R"((--(?:username|uuid|xuid|clientId|accessToken)[ =]"?)[^\s,"]+)")), QStringLiteral("\\1<hidden>") },
        // The code another computer is given to share an instance.
        { QRegularExpression(QStringLiteral(R"(\b\d{6}@\S+)")), QStringLiteral("<sharing code>") },
        { QRegularExpression(QStringLiteral(R"re(([A-Za-z]:[\\/]+Users[\\/]+)[^\\/\r\n"]+)re"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\\1<user>") },
        { QRegularExpression(QStringLiteral(R"(\b[A-Za-z0-9_-]{60,}\b)")), QStringLiteral("<long value>") },
    };
    static const QRegularExpression mail(QStringLiteral(R"([\w.+-]+(?:@|%40)[\w-]+\.[\w.-]+)"), QRegularExpression::UseUnicodePropertiesOption);
    text.replace(mail, QStringLiteral("<e-mail>"));
    auto sorted = names;
    // In a file's address letters beyond ASCII are written as %E5%BC%A0.
    for (const auto& name : names)
        if (const auto encoded = QString::fromLatin1(QUrl::toPercentEncoding(name)); encoded != name)
            sorted << encoded;
    std::sort(sorted.begin(), sorted.end(), [](const QString& a, const QString& b) { return a.size() > b.size(); });
    for (const auto& name : std::as_const(sorted)) {
        // Two letters of the Latin alphabet stand in every other word; two Chinese ones are a full name.
        const bool latin = std::all_of(name.cbegin(), name.cend(), [](QChar c) { return c.unicode() < 128; });
        if (name.size() >= (latin ? 3 : 2))
            text.replace(QRegularExpression(QStringLiteral("(?<![\\w])") + QRegularExpression::escape(name) + QStringLiteral("(?![\\w])"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("<name>"));
    }
    for (const auto& rule : rules)
        text.replace(rule.what, rule.by);
    return text;
}

QUrl Diagnostics::suggestedName() const
{
    return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DesktopLocation) + QStringLiteral("/Vitra-diagnostics-") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmm")) + QStringLiteral(".zip"));
}

void Diagnostics::exportReport(const QUrl& target)
{
    if (m_busy || !target.isLocalFile())
        return;
    m_busy = true;
    emit busyChanged();
    SettingsStore::instance().flush();
    auto name = target.toLocalFile();
    if (!name.endsWith(QLatin1String(".zip"), Qt::CaseInsensitive))
        name += QStringLiteral(".zip");
    auto names = m_names ? m_names() : QStringList();
    names << QDir::home().dirName() << qEnvironmentVariable("USERNAME") << QSysInfo::machineHostName()
          << SettingsStore::value(QStringLiteral("ProjectGlassPrototype091/accountDisplayName")).toString();
    names.removeAll(QStringLiteral("Player"));  // nobody's name: what the offline profile is called at first
    QString report = screens().join(QLatin1Char('\n')) + QLatin1Char('\n');
    const auto sections = m_sections ? m_sections() : QHash<QString, QStringList>();
    auto titles = sections.keys();
    titles.sort();
    for (const auto& title : std::as_const(titles))
        report += QStringLiteral("\n== ") + title + QLatin1Char('\n') + sections.value(title).join(QLatin1Char('\n')) + QLatin1Char('\n');

    auto* thread = QThread::create([this, name, names, report] {
        QString error;
        const auto part = name + QStringLiteral(".part");
        // The archive library's own reasons cannot be read when the path has letters beyond ASCII.
        if (QFile probe(part); !probe.open(QIODevice::WriteOnly))
            error = probe.errorString();
        if (error.isEmpty()) {
            MMCZip::ArchiveWriter zip(part);
            const auto check = [&error](const auto& result) {
                if (error.isEmpty() && !result)
                    error = result.error();
            };
            check(zip.open());
            if (error.isEmpty())
                check(zip.addFile(QStringLiteral("report.txt"), cleaned(QStringLiteral("== System\n") + system().join(QLatin1Char('\n')) + QLatin1Char('\n') + report, names).toUtf8()));
            auto files = QDir(QStringLiteral("logs")).entryInfoList({ QStringLiteral("*.log"), QStringLiteral("launcher-crash-*.txt") }, QDir::Files, QDir::Time);
            int crashes = 0;
            for (const auto& info : std::as_const(files)) {
                QFile file(info.filePath());
                if (info.suffix() == QLatin1String("txt") && ++crashes > 5)
                    continue;
                if (!error.isEmpty() || !file.open(QIODevice::ReadOnly))
                    continue;
                // The end of a very long log is what matters.
                constexpr qint64 most = 2 * 1024 * 1024;
                if (file.size() > most)
                    file.seek(file.size() - most);
                check(zip.addFile(info.fileName(), cleaned(QString::fromUtf8(file.readAll()), names).toUtf8()));
            }
            if (QFile file(QStringLiteral("vitra-settings.json")); error.isEmpty() && file.open(QIODevice::ReadOnly))
                if (const auto settings = settingsForReport(file.readAll()); !settings.isEmpty())
                    check(zip.addFile(QStringLiteral("vitra-settings.json"), cleaned(QString::fromUtf8(settings), names).toUtf8()));
            check(zip.close());
        }
        if (error.isEmpty()) {
            QFile old(name), made(part);
            if (old.exists() && !old.remove())
                error = old.errorString();
            else if (!made.rename(name))
                error = made.errorString();
        }
        if (!error.isEmpty()) {
            QFile::remove(part);
            qWarning().noquote() << "Diagnostic report:" << error;
        }
        QMetaObject::invokeMethod(this, [this, name, error] {
            m_busy = false;
            emit busyChanged();
            emit finished(QUrl::fromLocalFile(name), error);
        }, Qt::QueuedConnection);
    });
    connect(thread, &QThread::finished, thread, &QObject::deleteLater);
    connect(this, &QObject::destroyed, thread, [thread] { thread->wait(); }, Qt::DirectConnection);
    thread->start(QThread::LowPriority);
}
