// SPDX-License-Identifier: GPL-3.0-only
#include "PictureStore.h"
#include <QBuffer>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QPainter>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSGTexture>
#include <QSaveFile>
#include <QThread>
#include <QTimer>
#include <QVector4D>
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <functional>
#include <list>
#include <memory>
#include <vector>

namespace {
constexpr qint64 DiskLimit = 160LL * 1024 * 1024;
constexpr qint64 LargestDownload = 32LL * 1024 * 1024;
constexpr int LargestSide = 16384;  // no graphics card takes more
constexpr qint64 WaitingLimit = 16LL * 1024 * 1024;  // decoded pictures the graphics card has not taken yet
constexpr int DrawTime = 10000;                      // ms they are given to be drawn, whatever the limit says
constexpr qint64 LargestDrawing = 512 * 1024;        // SVG that is not built in
constexpr int AtOnce = 10;                           // downloads
constexpr int Patience = 20000;                      // ms without a byte

QThreadPool& readers()
{
    static auto* pool = [] {
        auto* threads = new QThreadPool;
        threads->setMaxThreadCount(qBound(1, QThread::idealThreadCount() / 2, 4));
        threads->setThreadPriority(QThread::LowPriority);
        return threads;
    }();
    return *pool;
}

// ---- Colours of an icon ------------------------------------------------------
// The arithmetic of the card's former JavaScript (dockover's Dock icon mask and its music
// palette), on the icon drawn into 32 x 32.
constexpr int Side = 32;
using Rgb = std::array<double, 3>;

Rgb maskTone(const Rgb& c, bool dark)
{
    Rgb out;
    for (int i = 0; i < 3; ++i)
        out[i] = dark ? c[i] * 0.37 : 1 - (1 - c[i]) * 0.37;
    return out;
}

QVariantList paletteOf(const QImage& icon, const Rgb* plate)
{
    // k-means (k = 6, 10 rounds, seeds spread over brightness) on the icon over its plate, or
    // over black; ranked by size x (.55 + saturation) x (.35 + max). w is the share of pixels.
    constexpr int K = 6;
    std::vector<Rgb> pixels;
    pixels.reserve(Side * Side);
    for (int y = 0; y < Side; ++y)
        for (int x = 0; x < Side; ++x) {
            const auto pixel = icon.pixel(x, y);
            const double alpha = qAlpha(pixel) / 255.0;
            const Rgb under = plate ? plate[y < Side / 2 ? 0 : 1] : Rgb{ 0, 0, 0 };
            pixels.push_back({ qRed(pixel) / 255.0 * alpha + under[0] * (1 - alpha), qGreen(pixel) / 255.0 * alpha + under[1] * (1 - alpha),
                               qBlue(pixel) / 255.0 * alpha + under[2] * (1 - alpha) });
        }
    auto sorted = pixels;
    std::stable_sort(sorted.begin(), sorted.end(), [](const Rgb& a, const Rgb& b) { return a[0] + a[1] + a[2] < b[0] + b[1] + b[2]; });
    std::array<Rgb, K> centre;
    std::array<int, K> count{};
    for (int k = 0; k < K; ++k)
        centre[k] = sorted[(sorted.size() - 1) * (2 * k + 1) / (2 * K)];
    for (int round = 0; round < 10; ++round) {
        std::array<Rgb, K> sum{};
        count.fill(0);
        for (const auto& p : pixels) {
            int best = 0;
            double nearest = 1e9;
            for (int k = 0; k < K; ++k) {
                const double r = p[0] - centre[k][0], g = p[1] - centre[k][1], b = p[2] - centre[k][2], d = r * r + g * g + b * b;
                if (d < nearest) {
                    nearest = d;
                    best = k;
                }
            }
            for (int i = 0; i < 3; ++i)
                sum[best][i] += p[i];
            ++count[best];
        }
        for (int k = 0; k < K; ++k)
            if (count[k])
                for (int i = 0; i < 3; ++i)
                    centre[k][i] = sum[k][i] / count[k];
    }
    struct Pool {
        double weight;
        QVector4D value;
    };
    std::vector<Pool> pools;
    for (int k = 0; k < K; ++k) {
        if (!count[k])
            continue;
        const double high = std::max({ centre[k][0], centre[k][1], centre[k][2] }), low = std::min({ centre[k][0], centre[k][1], centre[k][2] });
        pools.push_back({ count[k] * (0.55 + (high > 0 ? (high - low) / high : 0)) * (0.35 + high),
                          QVector4D(float(centre[k][0]), float(centre[k][1]), float(centre[k][2]), float(double(count[k]) / double(pixels.size()))) });
    }
    std::stable_sort(pools.begin(), pools.end(), [](const Pool& a, const Pool& b) { return a.weight > b.weight; });
    QVariantList list;
    for (const auto& pool : pools)
        list.append(pool.value);
    return list;
}

IconColours coloursOf(const QImage& picture)
{
    QImage small(Side, Side, QImage::Format_ARGB32_Premultiplied);
    small.fill(Qt::transparent);
    {
        QPainter painter(&small);
        painter.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        painter.drawImage(QRectF(0, 0, Side, Side), picture, QRectF(picture.rect()));
    }
    const auto alpha = [&small](int x, int y) { return qAlpha(small.pixel(x, y)); };
    const int lo = int(Side * 0.13), hi = Side - 1 - lo, e = int(Side * 0.02), ef = Side - 1 - e, m = Side / 2;
    const int inset = (alpha(lo, lo) >= 220) + (alpha(hi, lo) >= 220) + (alpha(lo, hi) >= 220) + (alpha(hi, hi) >= 220);
    const int edges = (alpha(m, e) >= 220) + (alpha(m, ef) >= 220) + (alpha(e, m) >= 220) + (alpha(ef, m) >= 220);
    double half[2][4] = {};
    for (int y = 0; y < Side; ++y)
        for (int x = 0; x < Side; ++x) {
            const auto pixel = small.pixel(x, y);
            const int a = qAlpha(pixel);
            if (a < 8)
                continue;
            auto* sum = half[y < Side / 2 ? 0 : 1];
            sum[0] += qRed(pixel) * a;
            sum[1] += qGreen(pixel) * a;
            sum[2] += qBlue(pixel) * a;
            sum[3] += a;
        }
    double total[4];
    for (int i = 0; i < 4; ++i)
        total[i] = half[0][i] + half[1][i];
    Rgb mean[2];
    for (int h = 0; h < 2; ++h)
        for (int i = 0; i < 3; ++i)
            mean[h][i] = total[3] <= 0 ? 0.42 : (half[h][3] > 0 ? 0.5 * half[h][i] / half[h][3] + 0.5 * total[i] / total[3] : total[i] / total[3]) / 255;

    IconColours result;
    result.square = inset >= 3 && edges >= 3;
    result.meanTop = QColor::fromRgbF(float(mean[0][0]), float(mean[0][1]), float(mean[0][2]));
    result.meanBottom = QColor::fromRgbF(float(mean[1][0]), float(mean[1][1]), float(mean[1][2]));
    for (int dark = 0; dark < 2; ++dark) {
        const Rgb plate[2] = { maskTone(mean[0], dark), maskTone(mean[1], dark) };
        result.palette[dark] = paletteOf(small, result.square ? nullptr : plate);
        const Rgb under = result.square ? Rgb{ 0, 0, 0 } : plate[1];
        const double underLuma = 0.2126 * under[0] + 0.7152 * under[1] + 0.0722 * under[2];
        double luma = 0;
        int count = 0;
        for (int y = int(Side * 0.7); y < Side; ++y)
            for (int x = int(Side * 0.75); x < Side; ++x, ++count) {
                const auto pixel = small.pixel(x, y);
                const double a = qAlpha(pixel) / 255.0;
                luma += (0.2126 * qRed(pixel) + 0.7152 * qGreen(pixel) + 0.0722 * qBlue(pixel)) / 255 * a + underLuma * (1 - a);
            }
        result.cornerLuma[dark] = luma / count;
    }
    return result;
}

// ---- Reading and keeping pictures ----------------------------------------------
QString cacheFile(const QString& address, int edge)
{
    const auto hash = QCryptographicHash::hash(address.toUtf8() + '#' + QByteArray::number(edge), QCryptographicHash::Sha1).toHex();
    return PictureStore::folder() + QLatin1Char('/') + QString::fromLatin1(hash.left(2)) + QLatin1Char('/') + QString::fromLatin1(hash.mid(2));
}

// Whether the picture may be read at all; to be asked before anything else of it, since even the
// size of a drawing (SVG) takes reading it whole. Pictures come from strangers (the web, a shared
// instance), and a drawing can name other files, also on other computers, that would be opened.
bool allowed(const QImageReader& reader, QIODevice* device, bool builtIn)
{
    static const QList<QByteArray> kinds{ "png", "jpeg", "jpg", "webp", "bmp", "gif", "ico" };
    const auto kind = reader.format();
    if (kinds.contains(kind))
        return true;
    if (builtIn || kind != "svg")
        return builtIn;
    const auto text = device->peek(LargestDrawing + 1);
    static const QRegularExpression naming(QStringLiteral(R"re(<\?xml-stylesheet|<!ENTITY|@import|<(?:[^\s<>/:]+:)?(?:fe)?image\b|encoding\s*=\s*["'](?!utf-8|us-ascii|iso-8859-1))re"),
                                           QRegularExpression::CaseInsensitiveOption);
    return text.size() <= LargestDrawing && !text.startsWith("\x1f\x8b") && !text.contains('\0') && !naming.match(QString::fromLatin1(text)).hasMatch();
}

// Decoded, no larger than edge on its longest side.
QImage decode(QIODevice* device, int edge, bool builtIn, bool* scaled = nullptr)
{
    QImageReader reader(device);
    reader.setDecideFormatFromContent(true);
    if (!allowed(reader, device, builtIn))
        return {};
    reader.setAutoTransform(true);
    auto size = reader.size();
    const bool larger = edge > 0 && qMax(size.width(), size.height()) > edge;
    // JPEG can leave out detail while it decodes: far quicker for a large photo. Twice the size
    // is kept for the smooth step below.
    if (larger && reader.format() == "jpeg" && qMax(size.width(), size.height()) > 2 * edge)
        reader.setScaledSize(size = size.scaled(2 * edge, 2 * edge, Qt::KeepAspectRatio));
    if (size.width() > LargestSide || size.height() > LargestSide)
        return {};
    QImage image = reader.read();
    if (image.isNull())
        return {};
    if (edge > 0 && qMax(image.width(), image.height()) > edge)
        image = image.scaled(edge, edge, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    if (scaled)
        *scaled = larger;
    return image;
}

bool isBuiltIn(const QString& name) { return name.startsWith(QLatin1String(":/")); }
QImage decodeFile(const QString& name, int edge)
{
    QFile file(name);
    return file.open(QIODevice::ReadOnly) ? decode(&file, edge, isBuiltIn(name)) : QImage();
}

bool keep(const QString& name, const QByteArray& bytes)
{
    QSaveFile file(name);
    const auto folder = QFileInfo(name).absolutePath();
    // Twice: of two readers that make the same new folder at once, one is told that it failed.
    return (QDir().mkpath(folder) || QDir().mkpath(folder)) && file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
}

QString localName(const QString& address)
{
    if (address.startsWith(QLatin1String("qrc:")))
        return address.mid(3);
    const QUrl url(address);
    return url.isLocalFile() ? url.toLocalFile() : QString();
}

// As it is seen: turned, if the camera says so. Reads only the beginning of the file.
QSize sizeOf(const QString& name)
{
    QFile file(name);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    QImageReader reader(&file);
    reader.setDecideFormatFromContent(true);
    if (!allowed(reader, &file, isBuiltIn(name)))
        return {};
    const auto size = reader.size();
    return reader.transformation() & QImageIOHandler::TransformationRotate90 ? size.transposed() : size;
}

// "2560x1440c", "2560x1440f" (wallpaper()): the longest side of a picture that covers those pixels,
// or fits into them; 0 if it has no more than that.
int edgeIn(const QString& file, const QString& room)
{
    const auto size = sizeOf(file);
    const auto sides = room.chopped(1).split(QLatin1Char('x'));
    if (size.isEmpty())
        return 0;
    const double across = sides.value(0).toInt() / double(size.width()), down = sides.value(1).toInt() / double(size.height());
    const double part = room.endsWith(QLatin1Char('f')) ? qMin(across, down) : qMax(across, down);
    return part > 0 && part < 1 ? int(std::ceil(qMax(size.width(), size.height()) * part)) : 0;
}

// ---- Handing it to Qt Quick ----------------------------------------------------
class PictureTexture;
// Pictures the graphics card has not taken yet, oldest first; beyond the limit those that were not
// drawn for a while are let go, and read again when their turn comes. Not at once: while the
// interface is built no picture can be drawn, and all would have to be read twice, the second time
// with the frame waiting for them.
struct Waiting {
    QMutex mutex;
    std::list<PictureTexture*> list;
    qint64 bytes = 0;
    bool planned = false;
};
Waiting& waiting()
{
    static auto* pictures = new Waiting;
    return *pictures;
}

class PictureTexture final : public QQuickTextureFactory {
public:
    PictureTexture(QImage image, QString file, int edge) : m_image(std::move(image)), m_sample(m_image.copy(0, 0, 1, 1)), m_file(std::move(file)), m_edge(edge), m_size(m_image.size())
    {
        // Without a file it could not be read again: it stays.
        if (m_file.isEmpty())
            return;
        m_since.start();
        auto& all = waiting();
        QMutexLocker lock(&all.mutex);
        all.list.push_back(this);
        all.bytes += m_image.sizeInBytes();
        letGo(all);
    }
    ~PictureTexture() override
    {
        auto& all = waiting();
        QMutexLocker lock(&all.mutex);
        release(all);
    }
    QSGTexture* createTexture(QQuickWindow* window) const override
    {
        auto* self = const_cast<PictureTexture*>(this);
        const auto picture = self->pixels();
        auto* texture = picture.isNull() ? nullptr : window->createTextureFromImage(picture, picture.hasAlphaChannel() ? QQuickWindow::TextureHasAlphaChannel : QQuickWindow::TextureIsOpaque);
        auto& all = waiting();
        QMutexLocker lock(&all.mutex);
        self->release(all);
        return texture;
    }
    QSize textureSize() const override { return m_size; }
    int textureByteCount() const override { return m_size.width() * m_size.height() * 4; }
    // Image asks for it each time it takes a picture, also a kept one, only to read the colour
    // space, on the interface thread: the whole picture is not decoded again for that.
    QImage image() const override
    {
        QMutexLocker lock(&waiting().mutex);
        return m_image.isNull() ? m_sample : m_image;
    }

private:
    QImage pixels() const
    {
        {
            QMutexLocker lock(&waiting().mutex);
            if (!m_image.isNull())
                return m_image;
        }
        return decodeFile(m_file, m_edge);
    }
    // The mutex is held.
    static void letGo(Waiting& all)
    {
        while (all.bytes > WaitingLimit && all.list.front()->m_since.hasExpired(DrawTime))
            all.list.front()->release(all);
        if (all.bytes <= WaitingLimit || all.planned)
            return;
        all.planned = true;
        QTimer::singleShot(DrawTime, &PictureStore::instance(), [] {
            auto& all = waiting();
            QMutexLocker lock(&all.mutex);
            all.planned = false;
            letGo(all);
        });
    }
    void release(Waiting& all)
    {
        if (m_image.isNull() || m_file.isEmpty())
            return;
        all.bytes -= m_image.sizeInBytes();
        all.list.remove(this);
        m_image = QImage();
    }
    QImage m_image;
    const QImage m_sample;  // one pixel of it, with its colour space
    const QString m_file;
    const int m_edge;
    const QSize m_size;
    QElapsedTimer m_since;
};

class PictureResponse final : public QQuickImageResponse {
public:
    // Shared with the threads working for it; `response` is taken away when it is deleted.
    struct Link {
        QMutex mutex;
        PictureResponse* response = nullptr;
        std::atomic_bool cancelled{ false };
    };
    PictureResponse() : link(std::make_shared<Link>()) { link->response = this; }
    ~PictureResponse() override
    {
        QMutexLocker lock(&link->mutex);
        link->response = nullptr;
    }
    QQuickTextureFactory* textureFactory() const override { return m_factory; }
    QString errorString() const override { return m_error; }
    void cancel() override { link->cancelled = true; }

    static void finish(const std::shared_ptr<Link>& link, QQuickTextureFactory* factory, const QString& error)
    {
        QMutexLocker lock(&link->mutex);
        if (!link->response) {
            delete factory;
            return;
        }
        link->response->m_factory = factory;
        link->response->m_error = error;
        emit link->response->finished();
    }
    const std::shared_ptr<Link> link;

private:
    QQuickTextureFactory* m_factory = nullptr;
    QString m_error;
};
using Link = std::shared_ptr<PictureResponse::Link>;

// ---- Downloads -----------------------------------------------------------------
// On a thread of its own. Requests for the same address are one download.
class Downloads final : public QObject {
public:
    using Done = std::function<void(const QByteArray& bytes, const QString& error, bool forGood)>;
    static Downloads& instance()
    {
        static auto* downloads = [] {
            auto* thread = new QThread;
            thread->setObjectName(QStringLiteral("Pictures"));
            auto* object = new Downloads;
            object->moveToThread(thread);
            thread->start();
            QObject::connect(qApp, &QCoreApplication::aboutToQuit, thread, [thread, object] {
                QMetaObject::invokeMethod(object, [object] { object->stop(); }, Qt::BlockingQueuedConnection);
                thread->quit();
                thread->wait();
                readers().clear();
                readers().waitForDone(1000);  // not longer: one may be reading from a disk that does not react
            }, Qt::DirectConnection);  // `thread` belongs to a reader's thread, which has no event loop
            return object;
        }();
        return *downloads;
    }
    void get(const QString& address, const Link& link, Done done)
    {
        QMetaObject::invokeMethod(this, [this, address, link, done = std::move(done)] {
            if (m_stopped)
                return;
            auto& job = m_jobs[address];
            job.wanted.append({ link, done });
            if (job.wanted.size() == 1) {
                m_queue.append(address);
                next();
            }
        }, Qt::QueuedConnection);
    }

private:
    struct Wanted {
        Link link;
        Done done;
    };
    struct Job {
        QList<Wanted> wanted;
        int tries = 0;
    };
    void stop()
    {
        m_stopped = true;
        m_queue.clear();
        m_jobs.clear();
        delete m_network;
        m_network = nullptr;
    }
    void next()
    {
        while (m_running < AtOnce && !m_queue.isEmpty()) {
            const auto address = m_queue.takeFirst();
            const auto job = m_jobs.constFind(address);
            if (job == m_jobs.constEnd())
                continue;
            // Scrolled past before its turn came.
            if (std::all_of(job->wanted.begin(), job->wanted.end(), [](const Wanted& w) { return w.link->cancelled.load(); })) {
                end(address, {}, QStringLiteral("not wanted any more"), false);
                continue;
            }
            start(address);
        }
    }
    void start(const QString& address)
    {
        if (!m_network)
            m_network = new QNetworkAccessManager(this);
        QNetworkRequest request{ QUrl(address) };
        request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy);
        request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("VitraLauncher"));
        request.setTransferTimeout(Patience);
        ++m_running;
        ++m_jobs[address].tries;
        auto* reply = m_network->get(request);
        connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64) {
            if (received > LargestDownload)
                reply->abort();
        });
        connect(reply, &QNetworkReply::finished, this, [this, reply, address] {
            reply->deleteLater();
            --m_running;
            answered(address, reply);
            next();
        });
    }
    void answered(const QString& address, QNetworkReply* reply)
    {
        if (m_stopped || !m_jobs.contains(address))
            return;
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() == QNetworkReply::NoError)
            return end(address, reply->readAll(), {}, false);
        const bool tooLarge = reply->bytesAvailable() > LargestDownload;
        const bool forGood = tooLarge || status == 404 || status == 410 || status == 400 || status == 415 || reply->error() == QNetworkReply::ProtocolUnknownError;
        const int tries = m_jobs[address].tries;
        if (!forGood && tries < 3) {
            bool number = false;
            int wait = reply->rawHeader("Retry-After").toInt(&number) * 1000;
            if (!number || wait <= 0 || wait > 60000)
                wait = tries == 1 ? 1500 : 6000;
            QTimer::singleShot(wait, this, [this, address] {
                m_queue.append(address);
                next();
            });
            return;
        }
        end(address, {}, status ? QStringLiteral("HTTP %1").arg(status) : reply->errorString(), forGood);
    }
    void end(const QString& address, const QByteArray& bytes, const QString& error, bool forGood)
    {
        const auto job = m_jobs.take(address);
        for (const auto& wanted : job.wanted)
            wanted.done(bytes, error, forGood);
    }
    QNetworkAccessManager* m_network = nullptr;
    QHash<QString, Job> m_jobs;
    QStringList m_queue;
    int m_running = 0;
    bool m_stopped = false;
};

// ---- One request ---------------------------------------------------------------
void deliver(const Link& link, const QString& address, const QImage& image, const QString& file, int edge)
{
    IconColours known;
    if (!PictureStore::instance().colours(address, &known))
        PictureStore::instance().analysed(address, coloursOf(image));
    PictureStore::instance().succeeded(address);
    PictureResponse::finish(link, new PictureTexture(image, file, edge), {});
}

void received(const Link& link, const QString& address, int edge, const QByteArray& bytes)
{
    QBuffer buffer;
    buffer.setData(bytes);
    buffer.open(QIODevice::ReadOnly);
    bool scaled = false;
    const auto image = decode(&buffer, edge, false, &scaled);
    if (image.isNull()) {
        // An error page in place of the picture, or a kind Qt does not read.
        const bool cut = bytes.isEmpty();
        PictureStore::instance().failed(address, cut ? QStringLiteral("empty answer") : QStringLiteral("not a readable picture (%1 KB)").arg(bytes.size() / 1024), !cut);
        return PictureResponse::finish(link, nullptr, QStringLiteral("not a readable picture"));
    }
    auto name = cacheFile(address, edge);
    QByteArray kept = bytes;
    if (scaled) {
        kept.clear();
        QBuffer out(&kept);
        out.open(QIODevice::WriteOnly);
        image.save(&out, "PNG", 60);
    }
    // Without the file (disk full, folder read only) the picture is still shown, and stays in
    // memory should it be needed again.
    if (!keep(name, kept)) {
        name.clear();
        static std::atomic_bool told{ false };
        if (!told.exchange(true))
            qWarning().noquote() << "Pictures: cannot write to" << PictureStore::folder();
    }
    deliver(link, address, image, name, edge);
}

void load(const Link& link, const QString& address, int edge)
{
    if (const auto local = localName(address); !local.isEmpty()) {
        const auto image = decodeFile(local, edge);
        if (!image.isNull())
            return deliver(link, address, image, local, edge);
        const bool there = QFileInfo::exists(local);
        PictureStore::instance().failed(address, there ? QStringLiteral("cannot be read") : QStringLiteral("file missing"), false);
        return PictureResponse::finish(link, nullptr, QStringLiteral("cannot be read"));
    }
    const auto name = cacheFile(address, edge);
    if (QFileInfo::exists(name)) {
        const auto image = decodeFile(name, 0);
        if (!image.isNull()) {
            // The time says when it was last used: tidy() leaves alone what was used within the hour.
            QFile file(name);
            if (QFileInfo(name).lastModified().secsTo(QDateTime::currentDateTime()) > 1800 && file.open(QIODevice::ReadWrite))
                file.setFileTime(QDateTime::currentDateTime(), QFileDevice::FileModificationTime);
            return deliver(link, address, image, name, 0);
        }
        QFile::remove(name);
    }
    if (!address.startsWith(QLatin1String("http"))) {
        PictureStore::instance().failed(address, QStringLiteral("not an address"), true);
        return PictureResponse::finish(link, nullptr, QStringLiteral("not an address"));
    }
    Downloads::instance().get(address, link, [link, address, edge](const QByteArray& bytes, const QString& error, bool forGood) {
        if (!error.isEmpty()) {
            if (!link->cancelled)
                PictureStore::instance().failed(address, error, forGood);
            return PictureResponse::finish(link, nullptr, error);
        }
        readers().start([link, address, edge, bytes] { received(link, address, edge, bytes); });
    });
}
}  // namespace

QQuickImageResponse* PictureProvider::requestImageResponse(const QString& id, const QSize& requestedSize)
{
    auto* response = new PictureResponse;
    const auto parts = id.split(QLatin1Char('/'));
    const auto room = parts.value(0).contains(QLatin1Char('x')) ? parts.value(0) : QString();
    const auto address = QString::fromUtf8(QByteArray::fromBase64(parts.value(1).toLatin1(), QByteArray::Base64UrlEncoding));
    int edge = parts.value(0).toInt();
    if (const int asked = qMax(requestedSize.width(), requestedSize.height()); asked > 0 && (edge == 0 || asked < edge))
        edge = asked;
    readers().start([link = response->link, address, edge, room] {
        if (link->cancelled)
            return PictureResponse::finish(link, nullptr, QStringLiteral("cancelled"));
        load(link, address, room.isEmpty() ? edge : edgeIn(localName(address), room));
    });
    return response;
}

// ---- PictureStore --------------------------------------------------------------
PictureStore& PictureStore::instance()
{
    static auto* store = new PictureStore;
    return *store;
}

PictureStore::PictureStore()
{
    moveToThread(qApp->thread());
    QTimer::singleShot(20000, this, [this] { readers().start([this] { tidy(); }); });
}

QString PictureStore::folder()
{
    static const auto name = QDir::current().absoluteFilePath(QStringLiteral("cache/pictures.v2"));
    return name;
}

QString PictureStore::url(const QString& address, int edge, int attempt) const
{
    if (address.isEmpty())
        return {};
    // A small one that is its own address, as mods' icons from their files are.
    if (address.startsWith("data:"))
        return address;
    return QStringLiteral("image://picture/%1/%2/%3").arg(edge).arg(QString::fromLatin1(address.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals))).arg(attempt);
}

bool PictureStore::hopeless(const QString& address) const
{
    QMutexLocker lock(&m_mutex);
    return address.isEmpty() || m_hopeless.contains(address);
}

QString PictureStore::wallpaper(const QString& address, const QSize& room, bool whole, int attempt) const
{
    if (address.isEmpty() || room.isEmpty())
        return {};
    return url(address, 0, attempt).replace(QLatin1String("picture/0/"), QStringLiteral("picture/%1x%2%3/").arg(room.width()).arg(room.height()).arg(whole ? QLatin1Char('f') : QLatin1Char('c')));
}

QSize PictureStore::naturalSize(const QString& address) const
{
    {
        QMutexLocker lock(&m_mutex);
        if (const auto it = m_sizes.constFind(address); it != m_sizes.constEnd())
            return *it;
    }
    const auto name = localName(address);
    const auto size = name.isEmpty() ? QSize() : sizeOf(name); // One that is its own address is no file.
    if (size.isValid()) {
        QMutexLocker lock(&m_mutex);
        m_sizes.insert(address, size);
    }
    return size;
}

QImage PictureStore::read(const QString& file, int edge) { return decodeFile(file, edge); }

void PictureStore::failed(const QString& address, const QString& reason, bool forGood)
{
    const auto host = QUrl(address).isLocalFile() ? QStringLiteral("local file") : address;
    bool added = false;
    {
        QMutexLocker lock(&m_mutex);
        ++m_failed;
        if (auto& why = m_failing[address]; why != reason) {
            why = reason;
            qWarning().noquote() << "Pictures:" << reason << "-" << host;
            m_failures.append(QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss ")) + reason + QStringLiteral(" - ") + host);
            if (m_failures.size() > 60)
                m_failures.removeFirst();
        }
        if (forGood && !m_hopeless.contains(address)) {
            m_hopeless.insert(address);
            added = true;
        }
    }
    if (added)
        emit hopelessChanged();
}

void PictureStore::succeeded(const QString& address)
{
    QMutexLocker lock(&m_mutex);
    ++m_loaded;
    m_hopeless.remove(address);
    m_failing.remove(address);
}

void PictureStore::analysed(const QString& address, const IconColours& colours)
{
    {
        QMutexLocker lock(&m_mutex);
        m_colours.insert(address, colours);
    }
    emit coloursReady(address);
}

bool PictureStore::colours(const QString& address, IconColours* out) const
{
    QMutexLocker lock(&m_mutex);
    const auto it = m_colours.constFind(address);
    if (it == m_colours.constEnd())
        return false;
    *out = *it;
    return true;
}

void PictureStore::analyse(const QString& address)
{
    if (const auto local = localName(address); isBuiltIn(local))
        readers().start([this, address, local] {
            if (const auto image = decodeFile(local, 0); !image.isNull())
                analysed(address, coloursOf(image));
        });
}

QStringList PictureStore::report() const
{
    QMutexLocker lock(&m_mutex);
    return QStringList{ QStringLiteral("loaded %1, failed %2, given up on %3 addresses").arg(m_loaded).arg(m_failed).arg(m_hopeless.size()) } + m_failures;
}

// Once a session, away from the start: the least recently used go when there is too much.
void PictureStore::tidy()
{
    // Qt's cache of the versions before.
    QDir(QDir::current().absoluteFilePath(QStringLiteral("cache/pictures"))).removeRecursively();
    QFileInfoList files;
    for (const auto& part : QDir(folder()).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot))
        files += QDir(part.filePath()).entryInfoList(QDir::Files);
    std::sort(files.begin(), files.end(), [](const QFileInfo& a, const QFileInfo& b) { return a.lastModified() > b.lastModified(); });
    const auto lately = QDateTime::currentDateTime().addSecs(-3600);
    qint64 total = 0;
    for (const auto& file : files) {
        total += file.size();
        if (total > DiskLimit && file.lastModified() < lately)
            QFile::remove(file.filePath());
    }
}

// ---- PictureColours ------------------------------------------------------------
void PictureColours::componentComplete()
{
    m_complete = true;
    connect(&PictureStore::instance(), &PictureStore::coloursReady, this, [this](const QString& address) {
        if (address == m_address && !m_ready)
            look();
    });
    look();
}

void PictureColours::setAddress(const QString& address)
{
    if (address == m_address)
        return;
    m_address = address;
    emit addressChanged();
    if (m_complete)
        look();
}

void PictureColours::setDark(bool dark)
{
    if (dark == m_dark)
        return;
    m_dark = dark;
    emit darkChanged();
    if (m_ready)
        emit changed();
}

void PictureColours::look()
{
    const bool before = m_ready;
    m_ready = !m_address.isEmpty() && PictureStore::instance().colours(m_address, &m_colours);
    if (!m_ready && m_address.startsWith(QLatin1String("qrc:")))
        PictureStore::instance().analyse(m_address);
    if (m_ready || before)
        emit changed();
}
