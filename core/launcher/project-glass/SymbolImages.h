// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// The interface's symbols where there is no AppKit: image://symbol/<name>/<colour without #>, the
// bundled stand-ins in assets/symbols in one colour. Hundreds of them stand on a page, so a symbol
// is not kept as a picture beside the texture it became; it is drawn again if it is ever needed.
#include <QColor>
#include <QFile>
#include <QHash>
#include <QImageReader>
#include <QMutex>
#include <QPainter>
#include <QQuickImageProvider>
#include <QQuickWindow>

namespace SymbolImages {
inline QString file(const QString &name)
{
    static const QHash<QString, QString> aliases{
        { QStringLiteral("appkit.disclosure.open"), QStringLiteral("chevron.up") },
        { QStringLiteral("appkit.disclosure.closed"), QStringLiteral("chevron.right") },
        { QStringLiteral("appkit.selector"), QStringLiteral("chevron.up.chevron.down") } };
    return QStringLiteral(":/qt/qml/ProjectGlass/assets/symbols/%1.svg").arg(aliases.value(name, name));
}

// Empty for a name without a symbol: the callers show a character instead.
inline QString url(const QString &name, const QString &colour)
{
    static QHash<QString, bool> known;
    auto it = known.constFind(name);
    if (it == known.cend())
        it = known.insert(name, QFile::exists(file(name)));
    return *it && QColor(colour).isValid() ? QStringLiteral("image://symbol/%1/%2").arg(name, colour.mid(1)) : QString();
}

inline QImage draw(const QString &id, const QSize &size)
{
    const qsizetype cut = id.lastIndexOf(QLatin1Char('/'));
    QImageReader reader(file(id.left(cut)));
    reader.setScaledSize(QSize(64, 64));  // Sharp at 16-28 pt up to 2x scaling.
    QImage image = reader.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
    if (image.isNull())
        return image;
    QPainter painter(&image);
    painter.setCompositionMode(QPainter::CompositionMode_SourceIn);
    painter.fillRect(image.rect(), QColor(QLatin1Char('#') + id.mid(cut + 1)));
    painter.end();
    if (size.width() > 0 && size.height() > 0 && size != image.size())
        image = image.scaled(size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    return image;
}

class Texture final : public QQuickTextureFactory {
public:
    Texture(const QString &id, const QSize &requested) : m_id(id), m_requested(requested), m_image(draw(id, requested)), m_size(m_image.size()) {}
    bool isNull() const { return m_size.isEmpty(); }
    // On the render thread.
    QSGTexture *createTexture(QQuickWindow *window) const override
    {
        const QImage picture = image();
        QMutexLocker lock(&m_mutex);
        m_image = {};
        return window->createTextureFromImage(picture, QQuickWindow::TextureCanUseAtlas);
    }
    QSize textureSize() const override { return m_size; }
    int textureByteCount() const override { return m_size.width() * m_size.height() * 4; }
    QImage image() const override
    {
        QMutexLocker lock(&m_mutex);
        return m_image.isNull() ? draw(m_id, m_requested) : m_image;
    }

private:
    const QString m_id;
    const QSize m_requested;
    mutable QMutex m_mutex;
    mutable QImage m_image;
    const QSize m_size;
};

class Provider final : public QQuickImageProvider {
public:
    Provider() : QQuickImageProvider(Texture) {}
    QQuickTextureFactory *requestTexture(const QString &id, QSize *size, const QSize &requested) override
    {
        auto *texture = new SymbolImages::Texture(id, requested);
        if (size)
            *size = QSize(64, 64);
        if (!texture->isNull())
            return texture;
        delete texture;
        return nullptr;
    }
};
}  // namespace SymbolImages
