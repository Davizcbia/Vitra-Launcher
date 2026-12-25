// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QHash>
#include <QJsonValue>
#include <QObject>
#include <QQmlParserStatus>
#include <QTimer>

// In QML in place of QtCore's Settings, used the same way: a category and property aliases.
class PersistentSettings : public QObject, public QQmlParserStatus {
    Q_OBJECT
    Q_INTERFACES(QQmlParserStatus)
    Q_PROPERTY(QString category MEMBER m_category)
public:
    using QObject::QObject;
    void classBegin() override {}
    void componentComplete() override;

private slots:
    void changed();
    void store();

private:
    QString m_category;
    QTimer m_delay;
    QHash<int, QJsonValue> m_seen;  // each property's value as last read or written
    bool m_ready = false;
};
