// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QColor>
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QPointer>
#include <QQmlParserStatus>
#include <QQuickAsyncImageProvider>
#include <QSet>
#include <QSize>
#include <QThreadPool>
#include <QUrl>
#include <QVariantList>

// Every picture the interface shows that is not built in: project icons and screenshots from
// the web, the cards' own pictures, the wallpaper. As image://picture/<edge>/<address>.
//
// Qt's own loader gave a picture one try: after a lost connection the card kept saying "MOD"
// on a plain background. It also kept every picture decoded at its full size. Here
//  - a download is tried again a few times before it counts as failed (NetPicture.qml goes on
//    trying after that, more and more rarely), and answers that will not change (404, not a
//    picture) are told apart from those that may;
//  - only what could really be decoded is kept on the disk (cache/pictures.v2), scaled down to
//    the size asked for, so a damaged file cannot stay;
//  - the decoded picture is let go once the graphics card has it, and read again from the disk
//    in the rare case that it is needed once more (the graphics device was lost, the window was
//    rebuilt for HDR);
//  - only common kinds of picture are read, and drawings (SVG) only if they name nothing else.
// Pictures are read, scaled and analysed on threads of their own.

// What a download card takes from its icon: the plate behind an icon that is no full square,
// and the colour pools of the card. Once for each appearance.
struct IconColours {
    bool square = true;
    QColor meanTop, meanBottom;
    qreal cornerLuma[2] = {};     // [dark]
    QVariantList palette[2];      // [dark], of QVector4D
};

class PictureStore final : public QObject {
    Q_OBJECT
public:
    static PictureStore& instance();

    // edge: the longest side to keep, in pixels; 0: as it is. attempt: another number asks again.
    Q_INVOKABLE QString url(const QString& address, int edge = 512, int attempt = 0) const;
    // A local picture as large as the window's background needs it on a screen of `room` pixels:
    // filling it, or (whole) fitting into it.
    Q_INVOKABLE QString wallpaper(const QString& address, const QSize& room, bool whole, int attempt = 0) const;
    // No picture will ever come from there: a card shows its letters instead of waiting.
    Q_INVOKABLE bool hopeless(const QString& address) const;

    // A local picture's size in its file; reads only the beginning of it, once.
    Q_INVOKABLE QSize naturalSize(const QString& address) const;

    // A file decoded as it would be shown, for any thread; null if it cannot be.
    static QImage read(const QString& file, int edge);

    // For the diagnostic report.
    QStringList report() const;

    // Called from the picture threads.
    void failed(const QString& address, const QString& reason, bool forGood);
    void succeeded(const QString& address);
    void analysed(const QString& address, const IconColours& colours);

    bool colours(const QString& address, IconColours* out) const;
    // Built-in pictures are not loaded through here, but their colours are wanted too.
    void analyse(const QString& address);

    static QString folder();

signals:
    void hopelessChanged();
    void coloursReady(const QString& address);

private:
    PictureStore();
    void tidy();

    mutable QMutex m_mutex;
    QHash<QString, IconColours> m_colours;
    mutable QHash<QString, QSize> m_sizes;
    QSet<QString> m_hopeless;
    QStringList m_failures;  // the last ones, for the report
    QHash<QString, QString> m_failing;  // address -> why, the last time: told once, not at every try
    qint64 m_failed = 0, m_loaded = 0;
};

// The colours of one icon, for a card. `ready` turns true once they are known.
class PictureColours : public QObject, public QQmlParserStatus {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    Q_PROPERTY(QString address MEMBER m_address WRITE setAddress NOTIFY addressChanged)
    Q_PROPERTY(bool dark MEMBER m_dark WRITE setDark NOTIFY darkChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY changed)
    Q_PROPERTY(bool square READ square NOTIFY changed)
    Q_PROPERTY(QColor meanTop READ meanTop NOTIFY changed)
    Q_PROPERTY(QColor meanBottom READ meanBottom NOTIFY changed)
    Q_PROPERTY(qreal cornerLuma READ cornerLuma NOTIFY changed)
    Q_PROPERTY(QVariantList palette READ palette NOTIFY changed)
public:
    using QObject::QObject;
    void classBegin() override {}
    void componentComplete() override;
    void setAddress(const QString& address);
    void setDark(bool dark);
    bool ready() const { return m_ready; }
    bool square() const { return m_colours.square; }
    QColor meanTop() const { return m_colours.meanTop; }
    QColor meanBottom() const { return m_colours.meanBottom; }
    qreal cornerLuma() const { return m_colours.cornerLuma[m_dark]; }
    QVariantList palette() const { return m_colours.palette[m_dark]; }
signals:
    void addressChanged();
    void darkChanged();
    void changed();

private:
    void look();
    QString m_address;
    IconColours m_colours;
    bool m_dark = true, m_ready = false, m_complete = false;
};

class PictureProvider final : public QQuickAsyncImageProvider {
public:
    QQuickImageResponse* requestImageResponse(const QString& id, const QSize& requestedSize) override;
};
