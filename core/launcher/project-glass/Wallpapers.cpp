// SPDX-License-Identifier: GPL-3.0-only
#include "Wallpapers.h"
#include <QCollator>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDeadlineTimer>
#include <QDebug>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QtEndian>
#include <algorithm>
#include <array>
#include <vector>
#include "LateAnswer.h"
#include "MacWindowMetrics.h"
#include "PictureStore.h"
#include "SettingsStore.h"
#ifdef Q_OS_WIN
#include <windows.h>
#endif

namespace {
constexpr int MostFiles = 20000;
constexpr int KeptCopies = 12;
constexpr qint64 LargestSlide = 64LL * 1024 * 1024;  // larger files are shown from where they are
constexpr int SampleEdge = 512;                      // enough to see whether it can be read, and for its colour
constexpr int Quiet = 1000;                          // ms after the last movement; a flick runs out in that time

QString folderOfCopies()
{
    static const auto name = QDir::current().absoluteFilePath(QStringLiteral("wallpapers"));
    return name;
}
// Windows does not tell capitals apart, and a shortcut may start the launcher from "z:/vitra" as well as from "Z:/Vitra".
bool samePath(const QString& one, const QString& other)
{
#ifdef Q_OS_LINUX
    return one == other;
#else
    return one.compare(other, Qt::CaseInsensitive) == 0;
#endif
}
qint64 now() { return QDateTime::currentMSecsSinceEpoch(); }
QString addressOf(const QString& file) { return QString::fromLatin1(QUrl::fromLocalFile(file).toEncoded()); }

bool onBattery()
{
#ifdef Q_OS_WIN
    SYSTEM_POWER_STATUS power;
    return GetSystemPowerStatus(&power) && power.ACLineStatus == 0;
#else
    return false;
#endif
}

// A chosen picture does not wait until a large folder has been looked through.
QThreadPool& slides()
{
    static auto* pool = newLatePool();
    return *pool;
}
QThreadPool& copies()
{
    static auto* pool = newLatePool();
    return *pool;
}

// Everything from here on runs away from the interface: any disk may be slow or asleep.
bool copyTo(QFile& from, const QString& target)
{
    if (QFileInfo(target).size() == from.size() && from.size() > 0)
        return true;
    QSaveFile out(target);
    if (!from.seek(0) || !QDir().mkpath(folderOfCopies()) || !out.open(QIODevice::WriteOnly))
        return false;
    while (!from.atEnd())
        if (const auto block = from.read(1 << 20); block.isEmpty() || out.write(block) != block.size())
            return false;
    return out.commit();
}

// times: only for an order that needs them. The listing brings them along; asking for each file
// again takes long on a network place.
using Times = QHash<QString, qint64>;
template <typename Cancelled>
QStringList picturesIn(const QString& folder, bool deep, const QStringList& chosen, Times* times, const Cancelled& cancelled)
{
    const auto note = [times](const QString& name, const QFileInfo& info) {
        if (times)
            times->insert(name, info.lastModified().toMSecsSinceEpoch());
    };
    if (folder.isEmpty()) {
        for (qsizetype i = 0; times && i < chosen.size() && !cancelled(); ++i)
            note(chosen.at(i), QFileInfo(chosen.at(i)));
        return chosen;
    }
    static const QStringList kinds{ QStringLiteral("png"), QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("webp"), QStringLiteral("bmp") };
    QStringList files;
    // Everything, not only pictures: the iterator would pass over all the rest by itself, and could not be stopped.
    QDirIterator it(folder, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable, deep ? QDirIterator::Subdirectories : QDirIterator::NoIteratorFlags);
    while (files.size() < MostFiles && !cancelled() && it.hasNext()) {
        const auto info = it.nextFileInfo();
        if (!kinds.contains(info.suffix().toLower()) || info.isDir())
            continue;
        files << info.filePath();
        note(files.last(), info);
    }
    return files;
}

template <typename Key, typename Less>
QStringList sortedBy(const QStringList& files, Key key, Less less)
{
    std::vector<std::pair<decltype(key(QString())), QString>> rows;
    rows.reserve(size_t(files.size()));
    for (const auto& file : files)
        rows.emplace_back(key(file), file);
    std::stable_sort(rows.begin(), rows.end(), [&less](const auto& a, const auto& b) { return less(a.first, b.first); });
    QStringList out;
    out.reserve(files.size());
    for (const auto& row : rows)
        out << row.second;
    return out;
}

bool byTime(const QString& order) { return order == QLatin1String("Newest") || order == QLatin1String("Oldest"); }
QStringList arranged(const QStringList& files, const QString& order, quint32 seed, const Times& times)
{
    if (order == QLatin1String("Chosen"))
        return files;
    if (order == QLatin1String("Random"))
        return sortedBy(files, [seed](const QString& file) {
            return qFromBigEndian<quint64>(QCryptographicHash::hash(file.toUtf8() + QByteArray::number(seed), QCryptographicHash::Md5).constData());
        }, std::less<quint64>());
    QCollator collator;
    collator.setNumericMode(true);  // 2 before 10
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    const auto byName = sortedBy(files, [&collator](const QString& file) { return collator.sortKey(file); }, [](const QCollatorSortKey& a, const QCollatorSortKey& b) { return a < b; });
    if (!byTime(order))
        return byName;
    return sortedBy(byName, [&times](const QString& file) { return times.value(file); }, [newest = order == QLatin1String("Newest")](qint64 a, qint64 b) { return newest ? a > b : a < b; });
}

// The file to show a picture of the slideshow from; empty if it is none that can be read.
QString slide(const QString& name, const QString& shownBefore)
{
    QFile file(name);
    if (!file.open(QIODevice::ReadOnly) || PictureStore::read(name, SampleEdge).isNull())
        return {};
    const QFileInfo info(name);
    const auto id = QCryptographicHash::hash((name + QString::number(info.lastModified().toMSecsSinceEpoch()) + QLatin1Char('/') + QString::number(info.size())).toUtf8(), QCryptographicHash::Sha1).toHex();
    const auto target = folderOfCopies() + QStringLiteral("/slide-") + QString::fromLatin1(id) + QLatin1Char('.') + info.suffix().toLower();
    if (file.size() > LargestSlide || !copyTo(file, target))
        return name;
    // The one before is still on the screen.
    for (const auto& old : QDir(folderOfCopies()).entryInfoList({ QStringLiteral("slide-*") }, QDir::Files))
        if (!samePath(old.absoluteFilePath(), target) && !samePath(old.absoluteFilePath(), shownBefore))
            QFile::remove(old.absoluteFilePath());
    return target;
}

QString copyOf(const QString& name)
{
    QFile file(name);
    if (!file.exists()) {
        // The data folder was moved, with the copy in it: the same file name in the new place.
        const auto same = QFileInfo(name).fileName();
        for (const auto* folder : { "wallpapers/", "themes/wallpapers/" })
            if (const auto here = QDir::current().absoluteFilePath(QLatin1String(folder) + same); !same.isEmpty() && QFile::exists(here))
                return here;
        return {};
    }
    if (!file.open(QIODevice::ReadOnly) || PictureStore::read(name, SampleEdge).isNull())
        return {};
    // A copy already, chosen by hand: not a copy of the copy.
    if (const QFileInfo info(name); samePath(info.absolutePath(), folderOfCopies()) && !info.fileName().startsWith(QLatin1String("slide-")))
        return info.absoluteFilePath();
    QCryptographicHash hash(QCryptographicHash::Sha256);
    hash.addData(&file);
    // Its own name stays readable in the settings (SettingsAppearance.qml).
    const auto target = folderOfCopies() + QLatin1Char('/') + QString::fromLatin1(hash.result().toHex().left(12)) + QLatin1Char('-') + QFileInfo(name).fileName().right(100);
    if (!copyTo(file, target))
        return {};
    int others = 0;
    for (const auto& old : QDir(folderOfCopies()).entryInfoList(QDir::Files, QDir::Time))
        if (!old.fileName().startsWith(QLatin1String("slide-")) && !samePath(old.absoluteFilePath(), target) && ++others >= KeptCopies)
            QFile::remove(old.absoluteFilePath());
    return target;
}
}  // namespace

struct Wallpapers::Request {
    int run, by, at;
    bool fresh, deep;
    QString folder, order, current, shown;
    QStringList chosen;
    quint32 seed;
    std::shared_ptr<const std::atomic_int> newest;
};
struct Wallpapers::Answer {
    int run = 0, at = -1, count = 0;  // at -1: the one shown is not among them any more
    QString file, shown;              // empty: no change
    quint32 seed = 1;
};

Wallpapers::Wallpapers(QObject* parent)
    : QObject(parent), m_run(std::make_shared<std::atomic_int>(0)), m_answers(std::make_shared<LateAnswer<Wallpapers>>(this))
{
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, &Wallpapers::due);
    const auto value = [](const char* name, const QVariant& fallback) { return SettingsStore::value(QStringLiteral("Slideshow/") + QLatin1String(name), fallback); };
    m_folder = value("folder", QString()).toString();
    m_chosen = value("files", QStringList()).toStringList();
    m_subfolders = value("subfolders", false).toBool();
    m_interval = qMax(0, value("interval", 1800).toInt());
    m_order = value("order", QStringLiteral("Name")).toString();
    m_batteryPause = value("batteryPause", false).toBool();
    m_seed = value("seed", 1).toUInt();
    m_next = value("next", 0).toLongLong();
    m_at = qMax(0, value("at", 0).toInt());
    m_current = value("current", QString()).toString();
    // By its name only: the data folder may have been moved.
    const auto shown = value("shown", QString()).toString();
    m_shown = shown.isEmpty() || QDir::isAbsolutePath(shown) ? shown : folderOfCopies() + QLatin1Char('/') + shown;
    m_due = m_interval == 0;
}

Wallpapers::~Wallpapers()
{
    ++*m_run;
    m_answers->gone();
    slides().clear();
    copies().clear();
    // What does not react by then is left behind (LateAnswer.h).
    const QDeadlineTimer second(1000);
    slides().waitForDone(second);
    copies().waitForDone(second);
}

void Wallpapers::store(const char* name, const QVariant& value) { SettingsStore::instance().write(QStringLiteral("Slideshow/") + QLatin1String(name), value); }

QString Wallpapers::current() const { return m_shown.isEmpty() ? QString() : addressOf(m_shown); }
QString Wallpapers::currentName() const { return QFileInfo(m_current).fileName(); }

QString Wallpapers::source() const
{
    return !m_folder.isEmpty() ? QDir::toNativeSeparators(m_folder) : m_chosen.size() == 1 ? QFileInfo(m_chosen.first()).fileName() : QString();
}

void Wallpapers::setActive(bool active)
{
    if (active == m_active)
        return;
    m_active = active;
    emit settingsChanged();
    if (!active) {
        m_timer.stop();
        ++*m_run;
        m_looking = false;
        m_by = 0;
        return;
    }
    // Usually there is one from the last time: the folder is not needed before the next change.
    if (m_shown.isEmpty() || m_fresh)
        look(0);
    else if (m_due)
        due();
    else
        plan();
}

void Wallpapers::setHeld(bool held)
{
    if (held == m_held)
        return;
    m_held = held;
    emit settingsChanged();
    // One picture for all the time that has passed, not one for each.
    if (!held && m_due)
        due();
}

void Wallpapers::setSubfolders(bool on)
{
    if (on == m_subfolders)
        return;
    m_subfolders = on;
    store("subfolders", on);
    emit settingsChanged();
    look(0);
}

void Wallpapers::setInterval(int seconds)
{
    if (seconds == m_interval)
        return;
    m_interval = qMax(0, seconds);
    m_due = false;
    store("interval", m_interval);
    m_next = now() + m_interval * 1000LL;
    emit settingsChanged();
    plan();
}

void Wallpapers::setOrder(const QString& order)
{
    if (order == m_order)
        return;
    m_order = order;
    store("order", order);
    emit settingsChanged();
    look(0);
}

void Wallpapers::setBatteryPause(bool on)
{
    if (on == m_batteryPause)
        return;
    m_batteryPause = on;
    store("batteryPause", on);
    emit settingsChanged();
    if (!on && m_due)
        due();
}

void Wallpapers::chooseFiles(const QList<QUrl>& files)
{
    QStringList paths;
    for (const auto& file : files)
        if (file.isLocalFile())
            paths << file.toLocalFile();
    if (paths.isEmpty())
        return;
    m_chosen = paths;
    m_folder.clear();
    store("files", m_chosen);
    store("folder", m_folder);
    m_fresh = true;
    m_next = now() + m_interval * 1000LL;
    emit settingsChanged();
    look(0, true);
}

void Wallpapers::chooseFolder(const QUrl& folder)
{
    if (!folder.isLocalFile())
        return;
    m_folder = folder.toLocalFile();
    m_chosen.clear();
    if (m_order == QLatin1String("Chosen"))
        store("order", m_order = QStringLiteral("Name"));
    store("folder", m_folder);
    store("files", m_chosen);
    m_fresh = true;
    m_next = now() + m_interval * 1000LL;
    emit settingsChanged();
    look(0, true);
}

void Wallpapers::next()
{
    m_next = now() + m_interval * 1000LL;
    look(1, true);
}

void Wallpapers::previous()
{
    m_next = now() + m_interval * 1000LL;
    look(-1, true);
}

void Wallpapers::look(int by, bool byHand)
{
    if (!m_active || !chosen())
        return;
    // Next, next, next: the steps still on their way count.
    m_by = m_looking ? m_by + by : by;
    m_byHand = byHand || (m_byHand && (m_looking || by == 0));
    m_looking = true;
    const Request request{ ++*m_run, m_by, m_at, m_fresh, m_subfolders, m_folder, m_order, m_current, m_shown, m_chosen, m_seed, m_run };
    slides().start([answers = m_answers, request] {
        answers->post([answer = find(request)](Wallpapers* wallpapers) { wallpapers->found(answer); });
    });
}

Wallpapers::Answer Wallpapers::find(const Request& request)
{
    const auto cancelled = [&request] { return request.run != *request.newest; };
    Answer answer;
    answer.run = request.run;
    answer.seed = request.seed;
    Times times;
    const auto listed = picturesIn(request.folder, request.deep, request.chosen, byTime(request.order) ? &times : nullptr, cancelled);
    if (cancelled())
        return answer;
    auto files = arranged(listed, request.order, answer.seed, times);
    const int size = int(files.size()), here = int(files.indexOf(request.current));
    answer.count = size;
    answer.at = here;
    const bool shown = !request.shown.isEmpty() && QFile::exists(request.shown);
    if (size == 0 || (request.by == 0 && !request.fresh && shown))
        return answer;
    // One that is gone has left its place to the one after it.
    int from = request.fresh ? 0 : here >= 0 ? here + request.by : request.at + (request.by > 0 ? request.by - 1 : request.by);
    if (from >= size && request.order == QLatin1String("Random")) {
        answer.seed = QRandomGenerator::global()->generate();
        files = arranged(files, request.order, answer.seed, times);
        // The one just seen does not open the next round.
        if (size > 1 && files.first() == request.current)
            files.append(files.takeFirst());
        from = 0;
    }
    for (int i = 0, step = request.by < 0 ? -1 : 1; i < size && !cancelled(); ++i) {
        const int at = ((from + i * step) % size + size) % size;
        const auto& file = files.at(at);
        const bool same = file == request.current && shown;
        if (const auto copy = same ? request.shown : slide(file, request.shown); !copy.isEmpty()) {
            answer.at = at;
            answer.file = file;
            answer.shown = copy;
            return answer;
        }
        qInfo().noquote() << "Slideshow: passed over a picture that cannot be read," << QFileInfo(file).suffix();
    }
    return answer;
}

void Wallpapers::found(const Answer& answer)
{
    if (answer.run != *m_run)
        return;
    m_looking = false;
    m_by = 0;
    m_count = answer.count;
    if (answer.count == 0 && !m_empty)
        qInfo() << "Slideshow: no pictures found";
    m_empty = answer.count == 0;
    m_listed = answer.at >= 0;
    if (m_listed)
        store("at", m_at = answer.at);
    if (answer.seed != m_seed)
        store("seed", m_seed = answer.seed);
    if (!answer.file.isEmpty()) {
        m_fresh = false;
        m_current = answer.file;
        m_shown = answer.shown;
        store("current", m_current);
        const QFileInfo info(m_shown);
        store("shown", samePath(info.absolutePath(), folderOfCopies()) ? info.fileName() : m_shown);
    }
    emit currentChanged();
    plan();
}

void Wallpapers::plan()
{
    m_timer.stop();
    if (!m_active || m_interval <= 0)
        return;
    const auto time = now();
    if (m_next <= 0 || m_next > time + m_interval * 1000LL)  // never set, or the clock was changed
        m_next = time + m_interval * 1000LL;
    store("next", m_next);
    // The timer stands still while the computer sleeps: it looks at the clock every few minutes.
    m_timer.start(int(std::clamp<qint64>(m_next - time, 200, 300 * 1000)));
}

void Wallpapers::due()
{
    if (!m_active)
        return;
    if (!m_due && now() < m_next)
        return plan();
    m_due = true;
    if (m_held)
        return;  // setHeld() goes on
    if (const bool battery = m_batteryPause && onBattery(); battery || moving()) {
        m_timer.start(battery ? 60000 : 300);
        return;
    }
    m_due = false;
    m_next = now() + m_interval * 1000LL;
    m_byHand = false;
    look(1);
    plan();
}

bool Wallpapers::moving() const { return QGuiApplication::mouseButtons() != Qt::NoButton || (m_moved.isValid() && m_moved.elapsed() < Quiet); }

bool Wallpapers::isKept(const QString& address) const
{
    const auto folder = QFileInfo(QUrl(address).toLocalFile()).absolutePath();
    return samePath(folder, folderOfCopies()) || samePath(folder, QDir::current().absoluteFilePath(QStringLiteral("themes/wallpapers")));
}

void Wallpapers::keep(const QString& source)
{
    if (source.isEmpty() || m_keeping.contains(source))
        return;
    m_keeping.insert(source);
    copies().start([answers = m_answers, source] {
        const auto copy = copyOf(QUrl(source).toLocalFile());
        if (copy.isEmpty())
            qWarning() << "Background: the picture could not be kept";
        answers->post([source, copy](Wallpapers* wallpapers) {
            wallpapers->m_keeping.remove(source);
            emit wallpapers->kept(source, copy.isEmpty() ? QString() : addressOf(copy));
        });
    });
}

// Lively and bright enough to stand out from the picture it is from, in the picture's own hue.
static QString lively(const QColor& colour)
{
    return QColor::fromHsvF(std::max(0.f, colour.hsvHueF()), std::max(0.55f, colour.hsvSaturationF()), std::max(0.88f, colour.valueF()), 0.5f).name(QColor::HexArgb);
}

// The mean of a picture of many colours is a grey, which marks nothing: then its liveliest colour is
// taken. Empty for a picture without colour.
static QString accentOf(const QImage& picture)
{
    constexpr double Enough = 0.14;  // between the largest and the smallest channel
    const QColor colour(MacWindowMetrics::measureTint(picture));
    if (std::max({ colour.redF(), colour.greenF(), colour.blueF() }) - std::min({ colour.redF(), colour.greenF(), colour.blueF() }) >= Enough)
        return lively(colour);
    struct Sum { double red = 0, green = 0, blue = 0, weight = 0; };
    std::array<Sum, 12> hues;
    const QImage sample = picture.scaled(64, 64, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    for (int y = 0; y < sample.height(); ++y)
        for (int x = 0; x < sample.width(); ++x) {
            const QColor c = sample.pixelColor(x, y);
            const double chroma = std::max({ c.redF(), c.greenF(), c.blueF() }) - std::min({ c.redF(), c.greenF(), c.blueF() });
            if (chroma < Enough || c.hueF() < 0)
                continue;
            auto& sum = hues[size_t(c.hueF() * 12 + 0.5) % 12];
            const double weight = chroma * chroma;
            sum.red += c.redF() * weight;
            sum.green += c.greenF() * weight;
            sum.blue += c.blueF() * weight;
            sum.weight += weight;
        }
    const auto best = std::max_element(hues.begin(), hues.end(), [](const Sum& a, const Sum& b) { return a.weight < b.weight; });
    // A few coloured dots do not make a coloured picture.
    if (best->weight < sample.width() * sample.height() * 0.002)
        return {};
    return lively(QColor::fromRgbF(float(best->red / best->weight), float(best->green / best->weight), float(best->blue / best->weight)));
}

void Wallpapers::measure(const QString& address)
{
    copies().start([answers = m_answers, address] {
        const auto picture = PictureStore::read(QUrl(address).toLocalFile(), SampleEdge);
        if (picture.isNull())
            return;
        const auto colour = accentOf(picture);
        answers->post([address, colour](Wallpapers* wallpapers) { emit wallpapers->measured(address, colour); });
    });
}
