// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QPointF>
#include <QThread>
#include <QTimer>

// Game controllers, as actions: the rest of the launcher knows no SDL.
//
// Without a controller there is nothing: no thread, no SDL, one look at Windows' list of devices
// after the start and whenever that changes. With one, a thread of its own reads it while the
// launcher is in front; behind another window (a game) the controller is let go entirely.
class PadInput final : public QObject, public QAbstractNativeEventFilter {
    Q_OBJECT
public:
    // By place on the controller, not by letter.
    enum Button { Up, Down, Left, Right, Accept, Back, Secondary, Search, Menu, View, PreviousPage, NextPage, PreviousPart, NextPart, LeftStick, RightStick, ButtonCount };
    Q_ENUM(Button)
    explicit PadInput(QObject *parent = nullptr);
    ~PadInput() override;
    void setEnabled(bool on);
    // Tests: a made-up controller of that kind, whose buttons then go the whole way through SDL.
    void attachVirtual(const QString &kind);
    void pressVirtual(int button, bool down);
    void moveVirtual(int axis, qreal value);
    bool nativeEventFilter(const QByteArray &type, void *message, qintptr *result) override;

signals:
    void buttonChanged(int button, bool down);
    void scrolled(QPointF speed);            // the right stick, -1…1 each way; once more with nothing when it rests
    // "xbox", "ps", "switch" or "other"; no names: none connected. unknown: some that no table describes.
    void padsChanged(const QStringList &names, const QString &kind, const QStringList &unknown);

private:
    void look();
    void follow();
    bool m_enabled = true;
    bool m_present = false;
    bool m_virtual = false;
    QTimer m_look;
    QTimer m_away;
    QThread *m_thread = nullptr;
    QThread *m_ending = nullptr;  // the one before, on its way out
    class PadReader *m_reader = nullptr;
};
