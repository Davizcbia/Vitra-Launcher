// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QCoreApplication>
#include <QDir>
#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QNetworkRequest>
#include <QQmlNetworkAccessManagerFactory>
#include <QThread>

// Project icons and pictures are kept on disk (cache/pictures in the data folder): without it
// every visit to the Download page loaded them all again, up to 15 s from CurseForge's server
// (2026-12-12). Their addresses change with the picture, so a kept one is used without asking.
// Only Qt Quick's picture loader gets it. It runs on its own thread; the interface thread's
// requests (catalogues, versions) always go to the server.
class PictureCache final : public QQmlNetworkAccessManagerFactory {
    class Manager final : public QNetworkAccessManager {
    public:
        explicit Manager(QObject *parent) : QNetworkAccessManager(parent) {
            auto *cache=new QNetworkDiskCache(this);
            cache->setCacheDirectory(QDir(QStringLiteral("cache/pictures")).absolutePath());
            cache->setMaximumCacheSize(128LL*1024*1024);
            setCache(cache);
        }
    protected:
        QNetworkReply *createRequest(Operation op,const QNetworkRequest &request,QIODevice *data) override {
            QNetworkRequest kept(request);
            kept.setAttribute(QNetworkRequest::CacheLoadControlAttribute,QNetworkRequest::PreferCache);
            return QNetworkAccessManager::createRequest(op,kept,data);
        }
    };
public:
    QNetworkAccessManager *create(QObject *parent) override {
        if(QThread::currentThread()==QCoreApplication::instance()->thread())return new QNetworkAccessManager(parent);
        return new Manager(parent);
    }
};
