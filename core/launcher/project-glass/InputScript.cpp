// SPDX-License-Identifier: GPL-3.0-only
#include "InputScript.h"
#include "PadInput.h"
#include "PadNavigator.h"
#include "Application.h"
#include "BaseInstance.h"
#include "InstanceList.h"
#include <QGuiApplication>
#include <QHash>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QPointingDevice>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickWindow>
#include <private/qhighdpiscaling_p.h>
#include <qpa/qwindowsysteminterface.h>

namespace {
QQuickWindow *mainWindow()
{
    for (QWindow *window : QGuiApplication::topLevelWindows())
        if (auto *quick = qobject_cast<QQuickWindow *>(window); quick && quick->isVisible() && quick->property("activePage").isValid())
            return quick;
    return nullptr;
}

void touch(QQuickWindow *window, int id, const QString &what, QPointF at)
{
    static QPointingDevice *screen = [] {
        auto *device = new QPointingDevice(QStringLiteral("Vitra test screen"), 0x7662, QInputDevice::DeviceType::TouchScreen, QPointingDevice::PointerType::Finger,
                                           QInputDevice::Capability::Position, 10, 1, QString(), QPointingDeviceUniqueId(), qApp);
        QWindowSystemInterface::registerInputDevice(device);
        return device;
    }();
    static QHash<int, QWindowSystemInterface::TouchPoint> fingers;
    auto &finger = fingers[id];
    finger.id = id;
    finger.pressure = 1;
    const QPointF native = QHighDpi::toNativeGlobalPosition(window->mapToGlobal(at), window);
    finger.area = QRectF(native - QPointF(4, 4), QSizeF(8, 8));
    finger.state = what == QLatin1String("down") ? QEventPoint::State::Pressed : what == QLatin1String("up") ? QEventPoint::State::Released : QEventPoint::State::Updated;
    QList<QWindowSystemInterface::TouchPoint> all;
    for (auto it = fingers.begin(); it != fingers.end(); ++it) {
        if (it.key() != id)
            it->state = QEventPoint::State::Stationary;
        all << *it;
    }
    QWindowSystemInterface::handleTouchEvent(window, screen, all);
    if (what == QLatin1String("up"))
        fingers.remove(id);
}
}

InputScript::InputScript(PadInput *input, PadNavigator *pad, QObject *parent)
    : QObject(parent), m_input(input), m_pad(pad), m_server(new QLocalServer(this))
{
    m_server->setSocketOptions(QLocalServer::UserAccessOption);
    connect(m_server, &QLocalServer::newConnection, this, [this] {
        while (QLocalSocket *socket = m_server->nextPendingConnection()) {
            connect(socket, &QLocalSocket::disconnected, socket, &QObject::deleteLater);
            connect(socket, &QLocalSocket::readyRead, this, [this, socket] {
                while (socket->canReadLine()) {
                    socket->write(run(QString::fromUtf8(socket->readLine()).split(QLatin1Char(' '), Qt::SkipEmptyParts)) + '\n');
                    socket->flush();
                }
            });
        }
    });
    if (!m_server->listen(qEnvironmentVariable("VITRA_INPUT_SCRIPT")))
        qWarning("Input script: %s", qPrintable(m_server->errorString()));
}

QByteArray InputScript::run(const QStringList &given)
{
    QStringList words;
    for (const QString &word : given)
        words << word.trimmed();
    words.removeAll(QString());
    QQuickWindow *window = mainWindow();
    const QString verb = words.value(0);
    if (verb == QLatin1String("touch") && window && words.size() == 5) {
        touch(window, words[1].toInt(), words[2], QPointF(words[3].toDouble(), words[4].toDouble()));
        return "ok";
    }
    if (verb == QLatin1String("pad") && words.size() == 3) {
        m_pad->button(words[1].toInt(), words[2] == QLatin1String("down"));
        return "ok";
    }
    if (verb == QLatin1String("controller")) {
        m_input->attachVirtual(words.value(1));
        return "ok";
    }
    if (verb == QLatin1String("sdl") && words.size() == 4) {
        if (words[1] == QLatin1String("button"))
            m_input->pressVirtual(words[2].toInt(), words[3] == QLatin1String("down"));
        else
            m_input->moveVirtual(words[2].toInt(), words[3].toDouble());
        return "ok";
    }
    // The core's own word that a game runs, or no longer does.
    if (verb == QLatin1String("play") && words.size() >= 3) {
        auto *instance = APPLICATION->instances()->getInstanceById(words.mid(2).join(QLatin1Char(' ')));
        if (!instance)
            return "no instance";
        instance->setMinecraftRunning(words[1] == QLatin1String("begin"));
        return "ok";
    }
    if (verb == QLatin1String("state") && window)
        return QJsonDocument(m_pad->state()).toJson(QJsonDocument::Compact);
    if (verb == QLatin1String("targets") && window)
        return QJsonDocument(m_pad->everything()).toJson(QJsonDocument::Compact);
    if (verb == QLatin1String("js") && window) {
        QQmlExpression code(qmlContext(window), window, given.mid(1).join(QLatin1Char(' ')).trimmed());
        QVariant answer = code.evaluate();
        if (answer.canConvert<QJSValue>())
            answer = answer.value<QJSValue>().toVariant();
        return code.hasError() ? "error " + code.error().toString().toUtf8().simplified()
                               : QJsonDocument(QJsonArray{QJsonValue::fromVariant(answer)}).toJson(QJsonDocument::Compact);
    }
    return "?";
}
