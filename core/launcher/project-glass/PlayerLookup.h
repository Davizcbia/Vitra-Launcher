// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QObject>
#include <QPointer>
#include <QVariantMap>
#include <functional>

class QNetworkAccessManager;
class QNetworkReply;

// Who a Minecraft name belongs to: asked of Mojang, once for each find(). One question at a
// time; a new one puts the one before it aside.
class PlayerLookup final : public QObject {
    Q_OBJECT
public:
    explicit PlayerLookup(std::function<QNetworkAccessManager *()> network, QObject *parent = nullptr) : QObject(parent), m_network(std::move(network)) {}
    Q_INVOKABLE void find(const QString &name);
    Q_INVOKABLE void stop();

signals:
    // player: id (as Minecraft writes it, with dashes), name (as the player writes it), face (an
    // address for an Image, or ""). With a problem it is empty.
    void found(const QString &asked, const QVariantMap &player, const QString &problem);

private:
    void get(const QUrl &url, std::function<void(int status, const QByteArray &)> answer);
    std::function<QNetworkAccessManager *()> m_network;
    QPointer<QNetworkReply> m_reply;
    int m_run = 0;
};
