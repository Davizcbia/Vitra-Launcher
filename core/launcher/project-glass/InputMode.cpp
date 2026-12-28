// SPDX-License-Identifier: GPL-3.0-only
#include "InputMode.h"
#include "ItemTree.h"
#include <QCoreApplication>
#include <QGuiApplication>
#include <QInputDevice>
#include <QMouseEvent>
#include <QPointingDevice>
#include <QQuickWindow>
#include <QStyleHints>
#include <private/qquickabstractbutton_p.h>
#include <private/qquickflickable_p.h>
#include <private/qquickmenu_p.h>
#include <private/qquickmenu_p_p.h>
#include <private/qquickmenuitem_p.h>
#include <private/qquickoverlay_p.h>
#ifdef Q_OS_WIN
#include <windows.h>
#include <shobjidl.h>
#endif

namespace {
constexpr int SinkTime = 130;       // ms until a resting finger shows (a scroll has begun by then)
constexpr int RestTime = 430;       // and until it opens the menu
constexpr qreal RestReach = 9;      // how far it may stray meanwhile
constexpr qreal MouseReach = 6;     // a mouse that was really moved: windows that change send moves without one
constexpr int ClickTime = 250;      // a right button let go sooner has only opened its menu
constexpr int LeaveTime = 300;      // a submenu stays that long for a pointer that crosses other rows

bool hasTouchScreen()
{
    const auto devices = QInputDevice::devices();
    return std::any_of(devices.begin(), devices.end(), [](const QInputDevice *d) { return d->type() == QInputDevice::DeviceType::TouchScreen; });
}

// The topmost item at a place that takes a press there, whatever it does with it.
QQuickItem *pressedAt(QQuickItem *item, const QTransform &parent, QPointF at)
{
    if (!ItemTree::shown(item) || !item->isEnabled())
        return nullptr;
    const QTransform own = ItemTree::within(item, parent);
    const bool inside = own.mapRect(QRectF(0, 0, item->width(), item->height())).contains(at);
    if (item->clip() && !inside)
        return nullptr;
    const auto children = QQuickItemPrivate::get(item)->paintOrderChildItems();
    for (auto it = children.crbegin(); it != children.crend(); ++it)
        if (QQuickItem *hit = pressedAt(*it, own, at))
            return hit;
    if (!inside)
        return nullptr;
    if (auto *area = qobject_cast<QQuickMouseArea *>(item))
        return area->acceptedButtons() & (Qt::LeftButton | Qt::RightButton) ? item : nullptr;
    return qobject_cast<QQuickAbstractButton *>(item) || ItemTree::taps(item) ? item : nullptr;
}

// The menu under a place, or, without one, the last that opened. One on its way out is none.
QQuickMenu *openMenu(QQuickWindow *window, const QPointF *at = nullptr)
{
    QQuickOverlay *overlay = window ? QQuickOverlay::overlay(window) : nullptr;
    if (!overlay)
        return nullptr;
    const auto children = QQuickItemPrivate::get(overlay)->paintOrderChildItems();
    for (auto it = children.crbegin(); it != children.crend(); ++it) {
        if (!(*it)->isVisible())
            continue;
        auto *menu = qobject_cast<QQuickMenu *>((*it)->parent());
        if (menu && !menu->property("going").toBool() && (!at || (*it)->contains((*it)->mapFromScene(*at))))
            return menu;
    }
    return nullptr;
}
// Its row there that can be chosen, or -1.
int rowAt(QQuickMenu *menu, QPointF at)
{
    for (int i = 0; i < menu->count(); ++i) {
        QQuickItem *item = menu->itemAt(i);
        if (item && item->isVisible() && item->contains(item->mapFromScene(at)))
            return qobject_cast<QQuickMenuItem *>(item) && item->isEnabled() ? i : -1;
    }
    return -1;
}
QQuickMenu *openSubmenu(QQuickMenu *menu)
{
    QQuickMenu *sub = QQuickMenuPrivate::get(menu)->currentSubMenu();
    return sub && sub->isVisible() && !sub->property("going").toBool() ? sub : nullptr;
}
// As when the mouse comes over it: a submenu opens after a moment.
void lightRow(QQuickMenu *menu, int row)
{
    if (menu->currentIndex() == row)
        return;
    if (QQuickMenu *sub = openSubmenu(menu))
        sub->close();
    menu->setCurrentIndex(row);
    auto *item = row >= 0 ? qobject_cast<QQuickMenuItem *>(menu->itemAt(row)) : nullptr;
    auto *d = QQuickMenuPrivate::get(menu);
    item && item->subMenu() ? d->startHoverTimer() : d->stopHoverTimer();
}
// The lists under a place in the window that are still moving.
void stopLists(QQuickItem *item, QPointF at)
{
    const auto children = item->childItems();
    for (QQuickItem *child : children) {
        if (!child->isVisible() || (child->clip() && !child->contains(child->mapFromScene(at))))
            continue;
        if (auto *list = qobject_cast<QQuickFlickable *>(child); list && list->isMoving() && list->contains(list->mapFromScene(at)))
            list->cancelFlick();
        stopLists(child, at);
    }
}
}

InputMode::InputMode(QObject *parent) : QObject(parent)
{
    m_touchScreen = hasTouchScreen();
    m_rest.setSingleShot(true);
    m_rest.setInterval(RestTime);
    connect(&m_rest, &QTimer::timeout, this, &InputMode::rest);
    m_sink.setSingleShot(true);
    m_sink.setInterval(SinkTime);
    connect(&m_sink, &QTimer::timeout, this, [this] { if (m_down) setResting(menuOwnerAt(m_pressed)); });
    m_leave.setSingleShot(true);
    m_leave.setInterval(LeaveTime);
    connect(&m_leave, &QTimer::timeout, this, [this] {
        if (QQuickMenu *menu = m_right || m_menu ? openMenu(m_window, &m_over) : nullptr)
            lightRow(menu, rowAt(menu, m_over));
    });
}

bool InputMode::dry()
{
    static const bool on = qEnvironmentVariableIsSet("VITRA_INPUT_SCRIPT");
    return on;
}

void InputMode::attach(QQuickWindow *window)
{
    m_window = window;
    window->installEventFilter(this);
    // Windows says nothing as its keyboard comes and goes: looked for while there is something to write in.
    m_keyboard.setInterval(200);
    connect(&m_keyboard, &QTimer::timeout, this, &InputMode::lookForKeyboard);
    connect(window, &QQuickWindow::activeFocusItemChanged, this, &InputMode::expectKeyboard);
    // A dialog of the core opened over the window: it does not tell of the mouse there.
    connect(qGuiApp, &QGuiApplication::focusWindowChanged, this, [this](QWindow *now) {
        if (m_device == Pad && now && now != m_window && now->modality() != Qt::NonModal)
            use(Mouse);
    });
}

void InputMode::expectKeyboard()
{
    const QQuickItem *item = m_window ? m_window->activeFocusItem() : nullptr;
    const bool writes = m_device != Mouse && item && (item->flags() & QQuickItem::ItemAcceptsInputMethod);
    if (writes == m_keyboard.isActive())
        return;
    writes ? m_keyboard.start() : m_keyboard.stop();
    if (!writes)
        setKeyboardTop(-1);
}

void InputMode::setKeyboardTop(qreal top)
{
    if (qFuzzyCompare(top + 2, m_keyboardTop + 2))
        return;
    m_keyboardTop = top;
    emit keyboardChanged();
}

void InputMode::lookForKeyboard()
{
#ifdef Q_OS_WIN
    if (!m_window || dry())
        return;
    // Kept to the end and never let go: COM is over by the time it could be.
    static IFrameworkInputPane *const pane = [] {
        IFrameworkInputPane *made = nullptr;
        CoCreateInstance(CLSID_FrameworkInputPane, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&made));
        return made;
    }();
    RECT r{};
    if (!pane || FAILED(pane->Location(&r)) || IsRectEmpty(&r)) {
        setKeyboardTop(-1);
        return;
    }
    POINT top{r.left, r.top};
    ScreenToClient(reinterpret_cast<HWND>(m_window->winId()), &top);
    setKeyboardTop(top.y / m_window->devicePixelRatio());
#endif
}

void InputMode::use(Device device)
{
    if (m_device == device)
        return;
    // The pointer is out of the way while a controller is used, and back with the first real move.
    if (device == Pad)
        QGuiApplication::setOverrideCursor(Qt::BlankCursor);
    else if (m_device == Pad)
        QGuiApplication::restoreOverrideCursor();
    m_device = device;
    m_mouseSeen = false;
    if (device == Touch && !m_touchScreen) {
        m_touchScreen = true;
        emit touchScreenChanged();
    }
    expectKeyboard();
    emit deviceChanged();
}

bool InputMode::eventFilter(QObject *, QEvent *event)
{
    if (event->type() == QEvent::MouseButtonPress || event->type() == QEvent::TouchBegin) {
        if (const auto *at = static_cast<QPointerEvent *>(event); at->pointCount() > 0) {
            m_press = at->points().first().position();
            m_pressTime.start();
        }
    }
    // A list that still glides from the wheel takes the next press for itself, only to stop: the
    // click was lost. With a mouse it stops, and what is under the pointer gets the click. (A
    // finger stops a list by touching it, as everywhere.)
    if (event->type() == QEvent::MouseButtonPress && !m_synthesizing) {
        const auto *press = static_cast<QMouseEvent *>(event);
        if (press->pointingDevice()->type() != QInputDevice::DeviceType::TouchScreen)
            stopLists(m_window->contentItem(), press->position());
    }
    switch (event->type()) {
    case QEvent::MouseButtonDblClick:
    case QEvent::MouseButtonRelease:
        return rightButton(static_cast<QMouseEvent *>(event));
    case QEvent::TouchBegin:
    case QEvent::TouchUpdate:
    case QEvent::TouchEnd:
    case QEvent::TouchCancel:
        return touched(static_cast<QTouchEvent *>(event));
    case QEvent::MouseMove:
    case QEvent::MouseButtonPress:
    case QEvent::Wheel: {
        if (m_synthesizing)
            return false;
        if (m_device == Mouse)
            return event->type() != QEvent::Wheel && rightButton(static_cast<QMouseEvent *>(event));
        auto *pointer = static_cast<QSinglePointEvent *>(event);
        if (pointer->pointingDevice()->type() == QInputDevice::DeviceType::TouchScreen)
            return false;
        if (event->type() == QEvent::MouseMove) {
            if (!m_mouseSeen) {
                m_mouseSeen = true;
                m_mouseFrom = pointer->position();
                return false;
            }
            if ((pointer->position() - m_mouseFrom).manhattanLength() < MouseReach)
                return false;
        }
        use(Mouse);
        return event->type() == QEvent::MouseButtonPress && rightButton(static_cast<QMouseEvent *>(event));
    }
    default:
        return false;
    }
}

// What answers a right click has it as the button goes down. The rest of that press belongs to the menu.
bool InputMode::rightButton(QMouseEvent *event)
{
#ifndef Q_OS_MACOS // There the menu is the system's own.
    if (m_synthesizing || event->pointingDevice()->type() == QInputDevice::DeviceType::TouchScreen)
        return false;
    const QPointF at = event->position();
    const bool right = event->button() == Qt::RightButton;
    if (event->type() == QEvent::MouseButtonPress && right) {
        const bool onMenu = openMenu(m_window, &at);
        m_right = onMenu || menuOwnerAt(at);
        if (!m_right)
            return false;
        m_pressed = at;
        m_slid = onMenu;
        m_overMenu = false;
        m_rightTime.invalidate();
        if (onMenu)
            return true;
        rightClick(at);
        m_rightTime.start();
        return true;
    }
    if (!m_right)
        return false;
    if (event->type() == QEvent::MouseMove) {
        m_right = event->buttons() & Qt::RightButton;
        if (!m_right || !openMenu(m_window))
            return false;
        slide(at);
        return true;
    }
    if (event->type() == QEvent::MouseButtonRelease && right) {
        letGo(at);
        m_right = false;
        m_leave.stop();
    }
    return right;
#else
    Q_UNUSED(event)
    return false;
#endif
}

void InputMode::rightClick(QPointF at)
{
    const QPointF global = m_window->mapToGlobal(at);
    const QPointingDevice *mouse = QPointingDevice::primaryPointingDevice();
    QMouseEvent press(QEvent::MouseButtonPress, at, at, global, Qt::RightButton, Qt::RightButton, Qt::NoModifier, Qt::MouseEventSynthesizedByApplication, mouse);
    QMouseEvent release(QEvent::MouseButtonRelease, at, at, global, Qt::RightButton, Qt::NoButton, Qt::NoModifier, Qt::MouseEventSynthesizedByApplication, mouse);
    m_synthesizing = true; // Not the mouse taking over, and not that button again.
    QCoreApplication::sendEvent(m_window, &press);
    QCoreApplication::sendEvent(m_window, &release);
    m_synthesizing = false;
}

bool InputMode::touched(QTouchEvent *event)
{
    if (event->pointingDevice() == m_padFinger)
        return false;
    const auto &points = event->points();
    if (event->type() == QEvent::TouchCancel || points.isEmpty()) {
        m_rest.stop();
        m_sink.stop();
        m_down = m_menu = false;
        setResting(nullptr);
        if (m_carried)
            emit dropped(m_carried, QPointF(-1, -1));
        m_carried = nullptr;
        return false;
    }
    if (event->type() == QEvent::TouchBegin)
        m_fingerId = points.first().id();
    // The finger that opened a menu, whatever others come down meanwhile.
    const auto mine = std::find_if(points.begin(), points.end(), [this](const QEventPoint &p) { return p.id() == m_fingerId; });
    const bool gone = event->type() == QEvent::TouchEnd || (mine != points.end() && mine->state() == QEventPoint::Released);
    if (mine != points.end() && (m_finger != mine->position() || event->type() == QEvent::TouchBegin)) {
        m_finger = mine->position();
        if (!gone)
            m_moved.start();
    }
    if (event->type() == QEvent::TouchBegin) {
        use(Touch);
        m_menu = m_slid = m_overMenu = false;
        m_pressed = m_finger;
        m_down = points.size() == 1;
        emit fingerCame(m_pressed);
        if (m_down && menuOwnerAt(m_pressed)) {
            m_sink.start();
            m_rest.start();
        }
        return false;
    }
    // The touch that opened a menu goes on in it; nothing below sees it any more.
    if (m_menu) {
        if (!gone)
            slide(m_finger);
        else if (m_fingerId >= 0) {
            m_fingerId = -1;
            letGo(m_finger);
        }
        if (event->type() == QEvent::TouchEnd) {
            m_menu = false;
            nothingUnder();
        }
        event->accept();
        return true;
    }
    if (m_down && (points.size() > 1 || (m_finger - m_pressed).manhattanLength() > RestReach || event->type() == QEvent::TouchEnd)) {
        m_down = false;
        m_rest.stop();
        m_sink.stop();
        setResting(nullptr);
    }
    // Nothing is under a finger that has gone: what lit up as the pointer came over it goes out.
    if (event->type() == QEvent::TouchEnd)
        nothingUnder();
    return false;
}

void InputMode::nothingUnder()
{
    QMetaObject::invokeMethod(this, [this] {
        if (m_window && m_device == Touch) {
            QEvent leave(QEvent::Leave);
            QCoreApplication::sendEvent(m_window, &leave);
        }
    }, Qt::QueuedConnection);
}

QQuickItem *InputMode::menuOwnerAt(QPointF at) const
{
    if (!m_window)
        return nullptr;
    auto *area = qobject_cast<QQuickMouseArea *>(pressedAt(m_window->contentItem(), QTransform(), at));
    return area && ItemTree::clicks(area, Qt::RightButton) ? area : nullptr;
}

void InputMode::rest()
{
    QQuickItem *owner = m_down ? menuOwnerAt(m_pressed) : nullptr;
    m_down = false;
    if (!owner)
        return;
    // The press is taken back, or letting go would be a tap as well; the menu comes from the right click.
    const auto touch = QPointingDevice::devices();
    for (const QInputDevice *device : touch) {
        const auto *screen = qobject_cast<const QPointingDevice *>(device);
        if (!screen || screen->type() != QInputDevice::DeviceType::TouchScreen || screen == m_padFinger)
            continue;
        QTouchEvent cancel(QEvent::TouchCancel, screen);
        QCoreApplication::sendEvent(m_window, &cancel);
    }
    m_menu = true; // After the cancel, which also comes through here.
    rightClick(m_pressed);
    if (QQuickMenu *menu = openMenu(m_window)) {
        setResting(owner, true);
        connect(menu, &QQuickPopup::aboutToHide, this, [this] { setResting(nullptr); }, Qt::SingleShotConnection);
    }
}

void InputMode::slide(QPointF at)
{
    if (!m_slid && (at - m_pressed).manhattanLength() <= (m_right ? MouseReach : RestReach))
        return;
    m_slid = true;
    if (m_carried) {
        emit carried(m_carried, at);
        return;
    }
    QQuickMenu *menu = openMenu(m_window);
    if (!menu)
        return;
    // Away from the menu before it was over it: the item itself is meant.
    QQuickMenu *under = openMenu(m_window, &at);
    m_overMenu |= under != nullptr;
    if (!m_overMenu && m_resting && m_resting->property("carries").toBool() && (at - m_pressed).manhattanLength() > 22) {
        m_carried = m_resting;
        menu->close();
        emit carried(m_carried, at);
        return;
    }
    m_over = at;
    const int row = under ? rowAt(under, at) : -1;
    QQuickMenu *sub = under ? openSubmenu(under) : nullptr;
    if (sub && row != under->currentIndex()) {
        if (!m_leave.isActive())
            m_leave.start();
        return;
    }
    m_leave.stop();
    if (sub)
        sub->setCurrentIndex(-1);
    else
        lightRow(under ? under : menu, row);
}

void InputMode::letGo(QPointF at)
{
    if (m_carried) {
        QQuickItem *item = m_carried;
        m_carried = nullptr;
        emit dropped(item, at);
        return;
    }
    if (m_slid)
        slide(at);
    if (!m_slid || (m_right && m_rightTime.isValid() && m_rightTime.elapsed() < ClickTime))
        return;
    QQuickMenu *menu = openMenu(m_window, &at);
    const int row = menu ? rowAt(menu, at) : -1;
    if (auto *item = row >= 0 ? qobject_cast<QQuickMenuItem *>(menu->itemAt(row)) : nullptr) {
        lightRow(menu, row);
        if (item->subMenu() && openSubmenu(menu))
            return;
        m_press = at; // A question comes out of the row.
        m_pressTime.start();
        item->click();
    } else if (QQuickMenu *last = menu || !m_right ? nullptr : openMenu(m_window)) {
        last->dismiss();
    }
}

void InputMode::setResting(QQuickItem *item, bool lifted)
{
    if (m_resting == item && m_lifted == lifted)
        return;
    m_resting = item;
    m_lifted = lifted;
    emit restingChanged();
}
