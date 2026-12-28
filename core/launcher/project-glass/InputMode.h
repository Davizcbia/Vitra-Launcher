// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QElapsedTimer>
#include <QObject>
#include <QPointer>
#include <QPointF>
#include <QTimer>
#include <QQuickItem>

class QMouseEvent;
class QPointingDevice;
class QQuickWindow;
class QTouchEvent;

// What the interface is being used with right now, and what a finger can do beyond a tap.
//
// A long press opens what a right click opens (iPadOS): any MouseArea that answers the right
// button has it, without a word of its own. The finger can stay down, slide over the menu and
// choose by letting go. The right button itself does the same as it goes down (macOS): the menu is
// there at once, and the button can be let go on a row.
//
// Costs nothing with a mouse: one look at the kind of each event.
class InputMode final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool mouse READ mouse NOTIFY deviceChanged)
    Q_PROPERTY(bool touch READ touch NOTIFY deviceChanged)
    Q_PROPERTY(bool pad READ pad NOTIFY deviceChanged)
    // There is a touch screen: what only a finger needs can be made.
    Q_PROPERTY(bool touchScreen READ touchScreen NOTIFY touchScreenChanged)
    // The item under a resting finger: it sinks a little while its menu is on the way, and is
    // lifted while that is open.
    Q_PROPERTY(QQuickItem *resting READ resting NOTIFY restingChanged)
    Q_PROPERTY(bool lifted READ lifted NOTIFY restingChanged)
    // Tests (InputScript): nothing is started and nothing is downloaded.
    Q_PROPERTY(bool dry READ dry CONSTANT)
    // The upper edge of the keyboard on the screen, in the window; -1 without one.
    Q_PROPERTY(qreal keyboardTop READ keyboardTop NOTIFY keyboardChanged)
public:
    enum Device { Mouse, Touch, Pad };
    explicit InputMode(QObject *parent = nullptr);
    void attach(QQuickWindow *window);
    bool mouse() const { return m_device == Mouse; }
    bool touch() const { return m_device == Touch; }
    bool pad() const { return m_device == Pad; }
    bool touchScreen() const { return m_touchScreen; }
    QQuickItem *resting() const { return m_resting; }
    bool lifted() const { return m_lifted; }
    static bool dry();
    void use(Device device);
    qreal keyboardTop() const { return m_keyboardTop; }
    void setKeyboardTop(qreal top);
    // The controller presses with a finger of its own, which must not count as a touch.
    // The finger has not moved for a moment: letting go now throws nothing.
    Q_INVOKABLE bool rested() const { return !m_moved.isValid() || m_moved.elapsed() > 80; }
    // Where in the window something was last pressed, by whatever; (-1, -1) if that is a while ago.
    // A question comes out of there.
    Q_INVOKABLE QPointF pressed() const { return m_pressTime.isValid() && m_pressTime.elapsed() < 1500 ? m_press : QPointF(-1, -1); }
    void setPadFinger(const QPointingDevice *finger) { m_padFinger = finger; }

signals:
    void deviceChanged();
    void touchScreenChanged();
    void restingChanged();
    void keyboardChanged();
    // A first finger has come down there; before any item hears of it.
    void fingerCame(QPointF at);
    // A lifted item that says of itself that it `carries` is moved along with the finger.
    void carried(QQuickItem *item, QPointF at);
    void dropped(QQuickItem *item, QPointF at);

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    bool touched(QTouchEvent *event);
    void rest();              // The finger has rested long enough.
    bool rightButton(QMouseEvent *event);
    void rightClick(QPointF at);
    void slide(QPointF at);   // Over the menu it opened.
    void letGo(QPointF at);
    void expectKeyboard();
    void lookForKeyboard();
    void nothingUnder();
    void setResting(QQuickItem *item, bool lifted = false);
    QQuickItem *menuOwnerAt(QPointF at) const;

    QPointer<QQuickWindow> m_window;
    Device m_device = Mouse;
    bool m_touchScreen = false;
    const QPointingDevice *m_padFinger = nullptr;
    QPointer<QQuickItem> m_resting;
    bool m_lifted = false;
    QTimer m_sink;
    QTimer m_rest;
    QPointF m_press;
    QElapsedTimer m_pressTime;
    QPointF m_pressed;        // Where the finger came down, and where it is.
    QPointF m_finger;
    int m_fingerId = -1;
    QElapsedTimer m_moved;    // since the finger last moved
    bool m_down = false;      // One finger, which has not moved on yet.
    bool m_menu = false;      // Its menu is open: the touch belongs to that.
    bool m_slid = false;
    bool m_synthesizing = false;
    bool m_overMenu = false;  // the finger has been over the menu
    bool m_right = false;     // The right button is down on a menu.
    QElapsedTimer m_rightTime; // since it opened that
    QTimer m_leave;           // Off the row of an open submenu: on the way to that, or not?
    QPointF m_over;
    QPointer<QQuickItem> m_carried;
    QTimer m_keyboard;
    qreal m_keyboardTop = -1;
    QPointF m_mouseFrom;
    bool m_mouseSeen = false;
};
