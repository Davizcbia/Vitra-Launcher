// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QHash>
#include <QImage>
#include <QObject>
#include <QPointer>
#include <QSet>
#include <QVariantList>
#include <functional>
#include <memory>
#include "minecraft/auth/MinecraftAccount.h"

class Application;
class QNetworkReply;
class SkinList;

// The skins on this computer and the one that is worn (SkinSheet.qml): the core's own library
// (minecraft/skins), without its window. The library is read when the sheet opens and let go as
// it closes; what remains is the player's face.
//
// Changing the skin asks Mojang for exactly what was asked for here: one request for the skin,
// one for the cape if that is another, and never again by itself. The answer is the profile as it
// is now, so nothing has to be asked for afterwards.
class SkinLibrary final : public QObject {
    Q_OBJECT
    // The face of the account in use, as an address for an Image; empty without one.
    Q_PROPERTY(QString face READ face NOTIFY faceChanged)
    Q_PROPERTY(bool signedIn READ signedIn NOTIFY changed)
    // [{key, picture, slim, cape, worn}], by name. key is the file's name without its ending.
    Q_PROPERTY(QVariantList skins READ skins NOTIFY changed)
    // [{id, name, picture}] of this account
    Q_PROPERTY(QVariantList capes READ capes NOTIFY changed)
    Q_PROPERTY(QString wornCape READ wornCape NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit SkinLibrary(Application *app, QObject *parent = nullptr);
    ~SkinLibrary() override;
    QString face() const { return m_face; }
    bool signedIn() const { return account() != nullptr; }
    QVariantList skins() const { return m_rows; }
    QVariantList capes() const { return m_capes; }
    QString wornCape() const;
    bool busy() const { return m_busy; }

    Q_INVOKABLE void open();
    Q_INVOKABLE void close();
    Q_INVOKABLE QImage texture(const QString &key) const;     // 64 x 64
    Q_INVOKABLE QImage capeTexture(const QString &id) const;
    // Each of these returns what went wrong, or nothing.
    Q_INVOKABLE QString add(const QList<QUrl> &files);
    Q_INVOKABLE QString rename(const QString &key, const QString &name);
    Q_INVOKABLE QString remove(const QString &key);           // to the Recycle Bin
    Q_INVOKABLE void setSlim(const QString &key, bool slim);
    Q_INVOKABLE void setCape(const QString &key, const QString &id);
    Q_INVOKABLE void showFolder();
    // Both answer with finished().
    Q_INVOKABLE void wear(const QString &key);
    Q_INVOKABLE void wearDefault();

signals:
    void changed();
    void faceChanged();
    void busyChanged();
    void added(const QString &key);
    void finished(const QString &error);                      // empty: it is done

private:
    using Next = std::function<void()>;
    MinecraftAccountPtr account() const;
    void read();
    void readCapes();
    void updateFace();
    void setBusy(bool busy);
    void keep(const MinecraftAccountPtr &account);  // what Mojang has just said
    void fail(const QString &reason);
    void ready(const MinecraftAccountPtr &account, Next next);       // with a sign-in that is valid
    void send(const MinecraftAccountPtr &account, const QString &path, const std::function<QNetworkReply *(QNetworkRequest)> &how, Next next);
    void takeProfile(const MinecraftAccountPtr &account, const QByteArray &answer);

    Application *m_app;
    std::unique_ptr<SkinList> m_list;
    QVariantList m_rows, m_capes;
    QHash<QString, QImage> m_capeImages;
    QString m_face, m_faceOf;
    QSet<QString> m_capesAsked;   // each once, while the sheet is open
    bool m_busy = false;
    bool m_closeLater = false;    // closed with a request under way: the library waits for its answer
    bool m_skinDone = false;      // the skin is on, only the cape is missing
    int m_run = 0;
};
