// SPDX-License-Identifier: GPL-3.0-only
#include "PadNavigator.h"
#include "InputMode.h"
#include "ItemTree.h"
#include <QApplication>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QInputMethod>
#include <QJsonArray>
#include <QJsonObject>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSet>
#include <QWidget>
#include <cmath>
#include <functional>
#include <private/qhighdpiscaling_p.h>
#include <private/qquickabstractbutton_p.h>
#include <private/qquickcombobox_p.h>
#include <private/qquickflickable_p.h>
#include <private/qquickmenu_p.h>
#include <private/qquickmenuitem_p.h>
#include <private/qquickoverlay_p.h>
#include <private/qquickpopup_p.h>
#include <private/qquickscrollbar_p.h>
#include <private/qquickslider_p.h>
#include <private/qquicktextedit_p.h>
#include <private/qquicktextinput_p.h>
#include <private/qquicktooltip_p.h>
#include <qpa/qwindowsysteminterface.h>
#ifdef Q_OS_WIN
#include <windows.h>
#include <inputpaneinterop.h>
#include <windows.ui.viewmanagement.h>
#include <wrl.h>
#include <roapi.h>
#endif

namespace {
constexpr int RepeatDelay = 380, RepeatTime = 95, RepeatFast = 55; // ms
constexpr qreal RingOmega = 21;       // of the ring's spring: critically damped, there in ~0.25 s
constexpr qreal SlideOmega = 17;      // of the scrolling
constexpr qreal StickSpeed = 1900;    // px/s, the right stick pushed all the way
constexpr qreal Margin = 24;          // kept free around what is focused

qreal radiusOf(QQuickItem *item)
{
    const QVariant own = item->property("radius");
    return own.isValid() ? own.toReal() : 0;
}

QRectF mapped(QQuickItem *item) { return item->mapRectToScene(QRectF(0, 0, item->width(), item->height())); }

qreal gap(qreal aFrom, qreal aTo, qreal bFrom, qreal bTo) { return std::max({0.0, bFrom - aTo, aFrom - bTo}); }

bool within(QQuickItem *outer, QQuickItem *item) { return outer && item && (outer == item || outer->isAncestorOf(item)); }

// One step of a critically damped spring towards 0.
void spring(qreal &x, qreal &v, qreal omega, qreal dt)
{
    const qreal b = v + omega * x, decay = std::exp(-omega * dt);
    x = (x + b * dt) * decay;
    v = (v - omega * b * dt) * decay;
}

qreal lowest(QQuickFlickable *view, Qt::Axis axis) { return axis == Qt::YAxis ? view->originY() - view->topMargin() : view->originX() - view->leftMargin(); }
qreal highest(QQuickFlickable *view, Qt::Axis axis)
{
    const qreal end = axis == Qt::YAxis ? view->originY() + view->contentHeight() + view->bottomMargin() - view->height()
                                        : view->originX() + view->contentWidth() + view->rightMargin() - view->width();
    return std::max(lowest(view, axis), end);
}
bool scrolls(QQuickFlickable *view, Qt::Axis axis) { return view->isInteractive() && highest(view, axis) - lowest(view, axis) > 1; }

QQuickFlickable *viewOf(QQuickItem *item)
{
    for (item = item ? item->parentItem() : nullptr; item; item = item->parentItem())
        if (auto *view = qobject_cast<QQuickFlickable *>(item))
            return view;
    return nullptr;
}

QString described(QQuickItem *item)
{
    if (!item)
        return {};
    // The nearest text says best what it is.
    std::function<QString(QQuickItem *, int)> text = [&](QQuickItem *i, int depth) -> QString {
        const QString own = i->property("text").toString();
        if (!own.trimmed().isEmpty() && i->isVisible())
            return own;
        if (depth < 7)
            for (QQuickItem *child : i->childItems())
                if (const QString found = text(child, depth + 1); !found.isEmpty())
                    return found;
        return {};
    };
    QString found = text(item, 0);
    if (found.isEmpty() && item->parentItem())
        found = text(item->parentItem(), 4);
    QString type = QString::fromLatin1(item->metaObject()->className());
    type.remove(QRegularExpression(QStringLiteral("_QML(TYPE)?_\\d+(_QML_\\d+)?|QQuick")));
    return type + QStringLiteral(" \"") + found.left(40).replace(QLatin1Char('\n'), QLatin1Char(' ')) + QLatin1Char('"');
}

QJsonArray json(const QRectF &r) { return {std::round(r.x()), std::round(r.y()), std::round(r.width()), std::round(r.height())}; }
}

PadNavigator::PadNavigator(PadInput *input, InputMode *mode, QObject *parent) : QObject(parent), m_input(input), m_mode(mode)
{
    connect(input, &PadInput::buttonChanged, this, &PadNavigator::button);
    connect(input, &PadInput::scrolled, this, [this](QPointF speed) {
        m_scroll = speed;
        if (speed.isNull() || !m_window)
            return;
        m_mode->use(InputMode::Pad);
        m_window->update();
    });
    connect(input, &PadInput::padsChanged, this, [this](const QStringList &names, const QString &kind, const QStringList &unknown) {
        m_names = names;
        m_kind = kind;
        m_unknown = unknown;
        emit padsChanged();
        if (names.isEmpty() && m_mode->pad())
            m_mode->use(InputMode::Mouse);
    });
    connect(mode, &InputMode::deviceChanged, this, [this] {
        if (!m_mode->pad()) {
            m_pending = m_repeating = -1;
            m_repeat.stop();
            m_slides.clear();
            fingerUp();
            leave();
        }
        emit shownChanged();
    });
    m_repeat.setSingleShot(true);
    connect(&m_repeat, &QTimer::timeout, this, [this] {
        if (m_repeating < 0)
            return;
        ++m_repeats;
        move(m_repeating, true);
        m_repeat.start(m_repeats > 8 ? RepeatFast : RepeatTime);
    });
    m_clock.start();
}

void PadNavigator::attach(QQuickWindow *window)
{
    m_window = window;
    m_finger = new QPointingDevice(QStringLiteral("Vitra controller"), 0x7661, QInputDevice::DeviceType::TouchScreen, QPointingDevice::PointerType::Finger,
                                   QInputDevice::Capability::Position, 1, 1, QString(), QPointingDeviceUniqueId(), this);
    QWindowSystemInterface::registerInputDevice(m_finger);
    m_mode->setPadFinger(m_finger);
    connect(window, &QQuickWindow::afterAnimating, this, &PadNavigator::frame);
}

void PadNavigator::setEnabled(bool on)
{
    if (m_enabled == on)
        return;
    if (!on) { // The releases that follow are not heard any more.
        m_repeating = -1;
        m_repeat.stop();
        fingerUp();
    }
    m_enabled = on;
    m_input->setEnabled(on);
    if (!on && m_mode->pad())
        m_mode->use(InputMode::Mouse);
    emit settingsChanged();
}

void PadNavigator::setPage(const QString &page)
{
    if (m_page == page)
        return;
    if (m_item && m_scope && !m_scope->inherits("QQuickPopupItem"))
        m_places[m_page] = m_item;
    m_page = page;
    emit settingsChanged();
    if (m_mode->pad() && m_before.isEmpty()) {
        leave();
        if (m_window)
            m_window->update(); // check() finds a place on the new page.
    }
}

bool PadNavigator::ringShown() const
{
    if (!m_mode->pad() || !m_item || m_rows)
        return false;
    const Pad *pad = Pad::of(m_item);
    return !(pad && pad->quiet);
}

// ── Looking ──

// What is seen of a target and how round its corners are. The button is what is drawn around, or
// under, the area that takes the press.
void PadNavigator::outline(Target &t, QQuickItem *root) const
{
    QQuickItem *item = t.item;
    const QRectF rect = t.rect;
    // Of its size and at its place: the other rows of a menu are of its size as well.
    const auto alike = [&rect](const QRectF &other) {
        return std::abs(other.width() - rect.width()) <= 18 && std::abs(other.height() - rect.height()) <= 18
            && std::abs(other.center().x() - rect.center().x()) <= 12 && std::abs(other.center().y() - rect.center().y()) <= 12;
    };
    const auto take = [&t](QQuickItem *shape, const QRectF &place) {
        t.shape = shape;
        t.rect = place;
        t.radius = radiusOf(shape);
    };
    if (t.pad && t.pad->shape) {
        take(t.pad->shape, mapped(t.pad->shape));
    } else {
        QQuickItem *background = nullptr;
        if (auto *control = qobject_cast<QQuickControl *>(item))
            background = control->background();
        else if (t.kind == Text)
            background = item->property("background").value<QQuickItem *>(); // a TextField is no Control
        t.radius = radiusOf(background ? background : item);
        // A switch is its track; the mark of a check box is only a part of it.
        auto *button = qobject_cast<QQuickAbstractButton *>(item);
        if (QQuickItem *mark = button && t.radius <= 0 ? button->indicator() : nullptr; mark && mark->isVisible() && mark->width() > item->width() / 2) {
            take(mark, mapped(mark));
            t.radius = mark->height() / 2;
        }
    }
    for (QQuickItem *up = item->parentItem(), *from = item; up && t.radius <= 0 && up != root && t.shape == item; from = up, up = up->parentItem()) {
        // Beside it, or beside what it lies in: the plate under it.
        const auto beside = up->childItems();
        for (QQuickItem *plate : beside)
            if (plate != from && plate->isVisible() && radiusOf(plate) > 0 && alike(mapped(plate))) {
                take(plate, mapped(plate));
                break;
            }
        const QRectF outer = mapped(up);
        if (t.radius > 0 || !alike(outer))
            break;
        if (radiusOf(up) > 0)
            take(up, outer);
    }
    const qreal most = std::min(t.rect.width(), t.rect.height()) / 2, scale = t.shape->width() > 0 ? t.rect.width() / t.shape->width() : 1;
    if (t.radius > 0)
        t.radius = std::min(t.radius * scale, most);
    else if (t.kind == Slider || (t.kind == Text && t.rect.height() <= 44) || (std::abs(t.rect.width() - t.rect.height()) < 3 && most <= 32))
        t.radius = most; // a glyph or a line of text with nothing around it: as the round buttons and the fields
    else
        t.radius = std::min(10.0, t.rect.height() / 2);
}

void PadNavigator::walk(QQuickItem *item, const QTransform &parent, QRectF clip, QQuickFlickable *view, Scene &scene, int &order) const
{
    if (!ItemTree::shown(item) || !item->isEnabled())
        return;
    Pad *pad = Pad::of(item);
    if ((pad && pad->skip) || qobject_cast<QQuickScrollBar *>(item))
        return;
    const QTransform own = ItemTree::within(item, parent);
    const QRectF rect = own.mapRect(QRectF(0, 0, item->width(), item->height()));
    if (item->clip())
        clip = clip.intersected(rect);
    ++order;

    bool target = false, whole = false, covers = false; // whole: nothing in it is looked at
    Kind kind = Button;
    if (qobject_cast<QQuickComboBox *>(item)) {
        target = whole = true;
        kind = Select;
    } else if (qobject_cast<QQuickAbstractButton *>(item)) {
        target = whole = true;
    } else if (qobject_cast<QQuickSlider *>(item)) {
        target = whole = true;
        kind = Slider;
    } else if (auto *input = qobject_cast<QQuickTextInput *>(item)) {
        target = !input->isReadOnly();
        kind = Text;
    } else if (auto *edit = qobject_cast<QQuickTextEdit *>(item)) {
        target = !edit->isReadOnly();
        kind = Text;
    } else if (auto *area = qobject_cast<QQuickMouseArea *>(item)) {
        covers = area->acceptedButtons() & Qt::LeftButton;
        target = ItemTree::clicks(area, Qt::LeftButton);
    } else if (ItemTree::taps(item)) {
        target = true;
    }
    if (pad) {
        if (pad->none)
            target = false;
        else if (ItemTree::heard(pad, "activated()") || ItemTree::heard(pad, "stepped(int)"))
            target = true;
    }
    const QSizeF window = m_window->size();
    // What lies over the whole window only catches what goes past the rest.
    if (target && !(pad && pad->first) && rect.width() > window.width() * 0.9 && rect.height() > window.height() * 0.9)
        target = false;
    if (target && rect.width() >= 6 && rect.height() >= 6) {
        Target t;
        t.item = item;
        t.shape = item;
        t.rect = rect;
        t.kind = kind;
        t.view = view;
        t.pad = pad;
        t.order = order;
        outline(t, scene.root);
        t.seen = t.rect.intersected(clip);
        scene.targets.append(t);
        covers = true;
    }
    if (covers)
        scene.covers.append({item, rect.intersected(clip), order});
    if (whole)
        return;
    if (auto *flick = qobject_cast<QQuickFlickable *>(item))
        view = flick;
    const auto children = QQuickItemPrivate::get(item)->paintOrderChildItems();
    for (QQuickItem *child : children)
        walk(child, own, clip, view, scene, order);
}

QQuickPopup *PadNavigator::topPopup() const
{
    QQuickOverlay *overlay = m_window ? QQuickOverlay::overlay(m_window) : nullptr;
    if (!overlay)
        return nullptr;
    const auto children = QQuickItemPrivate::get(overlay)->paintOrderChildItems();
    for (auto it = children.crbegin(); it != children.crend(); ++it) {
        auto *popup = (*it)->isVisible() ? qobject_cast<QQuickPopup *>((*it)->parent()) : nullptr;
        if (popup && !qobject_cast<QQuickToolTip *>(popup))
            return popup;
    }
    return nullptr;
}

QQuickItem *PadNavigator::scope() const
{
    if (QQuickPopup *popup = topPopup())
        return popup->popupItem();
    if (m_panel && m_panel->isVisible())
        return m_panel;
    return m_window->contentItem();
}

PadNavigator::Scene PadNavigator::look() const
{
    Scene scene;
    scene.root = scope();
    int order = 0;
    QTransform parent;
    if (QQuickItem *up = scene.root->parentItem())
        parent = QQuickItemPrivate::get(up)->itemToWindowTransform();
    walk(scene.root, parent, QRectF(QPointF(), m_window->size()), nullptr, scene, order);
    // A button on a card belongs to the card: it is reached from there (Ⓧ), not on the way.
    for (Target &inner : scene.targets) {
        const qreal area = inner.rect.width() * inner.rect.height();
        for (int i = 0; i < scene.targets.size(); ++i) {
            const Target &outer = scene.targets[i];
            if (&outer == &inner || outer.rect.width() * outer.rect.height() * 0.7 < area || !outer.rect.adjusted(-2, -2, 2, 2).contains(inner.rect))
                continue;
            if (!within(outer.shape, inner.item) && !(outer.item->parentItem() && outer.item->parentItem()->isAncestorOf(inner.item)))
                continue;
            inner.outer = i;
            break;
        }
    }
    return scene;
}

int PadNavigator::find(const Scene &scene, QQuickItem *item) const
{
    for (int i = 0; item && i < scene.targets.size(); ++i)
        if (scene.targets[i].item == item)
            return i;
    return -1;
}

// A place where a tap reaches the item itself. free: whether there is one that nothing covers.
QPointF PadNavigator::pressPoint(const Scene &scene, int index, bool *free) const
{
    const Target &t = scene.targets[index];
    const QRectF r = (t.seen.isEmpty() ? t.rect : t.seen).intersected(mapped(t.item));
    static constexpr std::pair<qreal, qreal> places[]{{.5, .5}, {.3, .5}, {.7, .5}, {.15, .5}, {.5, .25}, {.5, .75}, {.12, .2}, {.88, .8}};
    for (const auto &[x, y] : places) {
        const QPointF p(r.x() + r.width() * x, r.y() + r.height() * y);
        const Cover *top = nullptr;
        for (const Cover &cover : scene.covers)
            if (cover.order >= t.order && cover.rect.contains(p) && (!top || cover.order > top->order))
                top = &cover;
        if (!top || top->item == t.item) {
            if (free)
                *free = true;
            return p;
        }
    }
    if (free)
        *free = false;
    return r.center();
}

int PadNavigator::best(const Scene &scene, int from, int direction) const
{
    const Target &here = scene.targets[from];
    const bool across = direction == PadInput::Left || direction == PadInput::Right;
    const int sign = direction == PadInput::Right || direction == PadInput::Down ? 1 : -1;
    const QRectF a = here.rect;
    int found = -1;
    qreal least = 0;
    for (int i = 0; i < scene.targets.size(); ++i) {
        const Target &t = scene.targets[i];
        if (i == from || t.outer != here.outer)
            continue;
        const QRectF b = t.rect;
        // Beyond this one, not just reaching further.
        const qreal ahead = across ? (sign > 0 ? b.center().x() - a.center().x() : a.center().x() - b.center().x())
                                   : (sign > 0 ? b.center().y() - a.center().y() : a.center().y() - b.center().y());
        if (ahead < 2)
            continue;
        const qreal way = std::max(0.0, across ? (sign > 0 ? b.left() - a.right() : a.left() - b.right())
                                               : (sign > 0 ? b.top() - a.bottom() : a.top() - b.bottom()));
        // An overlap by most of its own size is beside it, not beyond.
        const qreal overlap = across ? (sign > 0 ? a.right() - b.left() : b.right() - a.left()) : (sign > 0 ? a.bottom() - b.top() : b.bottom() - a.top());
        if (overlap > 0.5 * std::min(across ? a.width() : a.height(), across ? b.width() : b.height()))
            continue;
        const qreal side = across ? gap(a.top(), a.bottom(), b.top(), b.bottom()) : gap(a.left(), a.right(), b.left(), b.right());
        // Left and right stay in the row.
        if (across && side > 0.6 * way + 26)
            continue;
        const bool shared = t.view && (t.view == here.view || within(t.view, here.item) || (here.view && within(here.view, t.item)));
        const qreal seenX = t.seen.width() / b.width(), seenY = t.seen.height() / b.height();
        if (!shared && (seenX < 0.4 || seenY < 0.4))
            continue;
        if (shared && t.view != here.view && (across ? seenY : seenX) < 0.35)
            continue;
        if (!shared || t.view != here.view) {
            bool open = false;
            pressPoint(scene, i, &open);
            // Under a bar: only what can be scrolled out from there.
            if (!open && !shared)
                continue;
        }
        const qreal line = across ? std::abs(b.center().y() - m_anchor.y()) : std::max(0.0, std::max(b.left() - m_anchor.x(), m_anchor.x() - b.right()));
        qreal score = way + 0.35 * line + (side > 0 ? 2 * side + 60 : 0);
        // What moves with this one comes before the bars that lie over it.
        if (here.view && !shared)
            score += 400;
        if (found < 0 || score < least) {
            found = i;
            least = score;
        }
    }
    return found;
}

int PadNavigator::start(const Scene &scene, bool bars) const
{
    const auto usable = [&](int i) {
        const Target &t = scene.targets[i];
        return t.outer < 0 && t.seen.width() * t.seen.height() > 0.5 * t.rect.width() * t.rect.height();
    };
    for (int i = 0; i < scene.targets.size(); ++i)
        if (scene.targets[i].pad && scene.targets[i].pad->first && usable(i))
            return i;
    const bool page = scene.root == m_window->contentItem();
    if (page) {
        if (const int i = find(scene, m_places.value(m_page)); i >= 0 && usable(i))
            return i;
    } else {
        // A sheet begins with its answer; one that cannot be taken back, with the other.
        for (int i = 0; i < scene.targets.size(); ++i)
            if (scene.targets[i].item->property("primary").toBool() && usable(i))
                return i;
    }
    int found = -1;
    qreal least = 0;
    for (int i = 0; i < scene.targets.size(); ++i) {
        const Target &t = scene.targets[i];
        if (!usable(i) || t.item->property("destructive").toBool() || (page && m_content && !m_content->isAncestorOf(t.item)))
            continue;
        const QPointF p = t.rect.center();
        if (page && !m_clear.isEmpty() && !m_clear.contains(p))
            continue;
        const qreal score = p.y() * 3 + t.rect.left();
        if (found < 0 || score < least) {
            found = i;
            least = score;
        }
    }
    // Only the bars around an empty page: once it is clear that nothing more comes.
    for (int i = 0; bars && found < 0 && i < scene.targets.size(); ++i)
        if (usable(i))
            found = i;
    return found;
}

// ── The focus ──

void PadNavigator::enter(const Scene &scene, int index, bool jump)
{
    const Target &t = scene.targets[index];
    const bool same = m_item == t.item;
    if (!same)
        m_writing = false;
    const bool had = m_item && m_ring.isValid();
    m_scope = scene.root;
    m_item = t.item;
    m_shape = t.shape;
    m_itemKind = t.kind;
    m_lost = 0;
    if (scene.root == m_window->contentItem())
        m_places[m_page] = t.item;
    // The ring sets out from where it is; what is left of the way goes on a spring, with its speed.
    const QRectF from = m_ring;
    const qreal fromRadius = m_ringRadius;
    m_place = t.rect;
    m_placeRadius = t.radius;
    if (had && !jump && !m_calm) {
        m_off[0] = from.x() - t.rect.x();
        m_off[1] = from.y() - t.rect.y();
        m_off[2] = from.width() - t.rect.width();
        m_off[3] = from.height() - t.rect.height();
        m_off[4] = fromRadius - t.radius;
    } else {
        for (int i = 0; i < 5; ++i)
            m_off[i] = m_speed[i] = 0;
        if (!m_calm) { // It comes onto the item from a little outside.
            m_off[0] = m_off[1] = -9;
            m_off[2] = m_off[3] = 18;
        }
    }
    m_ring = QRectF(m_place.x() + m_off[0], m_place.y() + m_off[1], m_place.width() + m_off[2], m_place.height() + m_off[3]);
    m_ringRadius = m_placeRadius + m_off[4];
    emit ringChanged();
    emit shownChanged();
    reveal(t);
    if (!same)
        emit focusedChanged();
    if (t.pad && !same)
        emit t.pad->entered();
    updateHints(&scene);
    m_window->update();
}

void PadNavigator::leave()
{
    m_writing = false;
    if (!m_item && !m_scope)
        return;
    m_item = nullptr;
    m_shape = nullptr;
    m_scope = nullptr;
    m_lost = 0;
    m_before.clear();
    m_ring = QRectF();
    emit focusedChanged();
    emit ringChanged();
    emit shownChanged();
    updateHints();
}

void PadNavigator::focusItem(QQuickItem *item)
{
    if (!m_mode->pad() || !m_window)
        return;
    const Scene scene = look();
    int i = find(scene, item);
    for (int k = 0; i < 0 && k < scene.targets.size(); ++k)
        if (within(item, scene.targets[k].item))
            i = k;
    if (i >= 0)
        enter(scene, i);
}

void PadNavigator::restart(int after)
{
    QTimer::singleShot(after, this, [this] {
        if (!m_mode->pad() || !m_window || topPopup())
            return;
        m_places.remove(m_page);
        m_item = nullptr;
        m_lost = 0;
        m_slides.clear();
        check();
    });
}

// Each frame while a controller is used: is the item still there, and did a sheet open or close?
void PadNavigator::check()
{
    QQuickItem *now = scope();
    QQuickPopup *popup = topPopup();
    const bool rows = popup && (qobject_cast<QQuickMenu *>(popup) || qobject_cast<QQuickComboBox *>(popup->parentItem()));
    if (rows != m_rows) {
        m_rows = rows;
        emit shownChanged();
    }
    if (now != m_scope || !m_item) {
        if (m_scope && now != m_scope) {
            // Back from a sheet, or into one.
            int at = -1;
            for (int i = 0; i < m_before.size(); ++i)
                if (m_before[i].first == now)
                    at = i;
            if (at >= 0) {
                QQuickItem *item = m_before[at].second;
                m_before.resize(at);
                const Scene scene = look();
                if (const int i = find(scene, item); i >= 0) {
                    enter(scene, i);
                    return;
                }
            } else if (m_item) {
                m_before.append({m_scope, m_item});
            }
            m_scope = now;
            m_item = nullptr;
            m_lost = 0;
        }
        // What is to be focused may only be made in the next frames.
        if (!m_lost)
            m_lost = m_clock.elapsed();
        const qint64 waited = m_clock.elapsed() - m_lost;
        const Scene scene = look();
        if (const int i = start(scene, waited > 1500 || scene.root != m_window->contentItem()); i >= 0)
            enter(scene, i);
        else if (waited < 3000)
            m_window->update();
        return;
    }
    bool gone = !m_item->isVisible() || !m_item->isEnabled() || !m_item->window();
    for (QQuickItem *up = m_item; up && !gone; up = up->parentItem())
        gone = up->opacity() < 0.03;
    if (!gone)
        return;
    // The nearest of what is left.
    const Scene scene = look();
    if (const int found = nearest(scene, m_place.center()); found >= 0) {
        enter(scene, found);
    } else {
        m_item = nullptr;
        m_window->update();
    }
}

// Of what can be seen.
int PadNavigator::nearest(const Scene &scene, QPointF at) const
{
    int found = -1;
    qreal least = 0;
    for (int i = 0; i < scene.targets.size(); ++i) {
        const Target &t = scene.targets[i];
        if (t.outer >= 0 || t.seen.isEmpty())
            continue;
        const qreal score = QLineF(t.rect.center(), at).length();
        if (found < 0 || score < least) {
            found = i;
            least = score;
        }
    }
    return found;
}

bool PadNavigator::measure()
{
    if (!m_item || !m_shape)
        return false;
    const QRectF now = mapped(m_shape);
    // Grown with it: a pop-up that is still on its way out is small when its first button is chosen.
    const qreal before = std::min(m_place.width(), m_place.height()), after = std::min(now.width(), now.height());
    if (before > 0.5 && std::abs(after - before) > 0.05)
        m_placeRadius *= after / before;
    if (now == m_place)
        return false;
    m_place = now;
    return true;
}

void PadNavigator::frame()
{
    if (!m_mode->pad())
        return;
    const qint64 at = m_clock.nsecsElapsed();
    const qreal dt = std::clamp((at - m_last) / 1e9, 0.001, 0.05);
    m_last = at;
    bool moving = false;

    for (auto it = m_slides.begin(); it != m_slides.end();) {
        QQuickFlickable *view = it->view;
        bool alive = false;
        for (Qt::Axis axis : {Qt::XAxis, Qt::YAxis}) {
            if (!view)
                break;
            Slide &s = axis == Qt::XAxis ? it->x : it->y;
            const qreal value = axis == Qt::XAxis ? view->contentX() : view->contentY();
            const qreal target = std::clamp(s.target, lowest(view, axis), highest(view, axis));
            qreal off = value - target;
            if (std::abs(off) < 0.4 && std::abs(s.speed) < 8) {
                if (off != 0)
                    axis == Qt::XAxis ? view->setContentX(target) : view->setContentY(target);
                s.speed = 0;
                continue;
            }
            if (m_calm)
                off = s.speed = 0;
            else
                spring(off, s.speed, SlideOmega, dt);
            axis == Qt::XAxis ? view->setContentX(target + off) : view->setContentY(target + off);
            alive = true;
        }
        it = alive ? std::next(it) : m_slides.erase(it);
        moving |= alive;
    }
    if (!m_scroll.isNull()) {
        moving = true;
        QQuickFlickable *view = pageView();
        const QPointF way = m_scroll * StickSpeed * dt;
        if (view) {
            m_slides.remove(view);
            for (QQuickFlickable *v = view; v; v = viewOf(v)) {
                if (scrolls(v, Qt::YAxis) && way.y() != 0) {
                    v->setContentY(std::clamp(v->contentY() + way.y(), lowest(v, Qt::YAxis), highest(v, Qt::YAxis)));
                    break;
                }
            }
            for (QQuickFlickable *v = view; v; v = viewOf(v)) {
                if (scrolls(v, Qt::XAxis) && way.x() != 0) {
                    v->setContentX(std::clamp(v->contentX() + way.x(), lowest(v, Qt::XAxis), highest(v, Qt::XAxis)));
                    break;
                }
            }
        } else {
            emit panned(way.x(), way.y());
        }
    }

    check();
    if (m_pending >= 0 && --m_pendingFrames <= 0)
        m_pending = -1;
    else if (m_pending >= 0) {
        const Scene scene = look();
        const int from = find(scene, m_item);
        const int to = from >= 0 ? best(scene, from, m_pending) : -1;
        if (to >= 0) {
            m_pending = -1;
            enter(scene, to);
        }
        moving = true;
    }

    bool changed = measure();
    for (int i = 0; i < 5; ++i) {
        if (std::abs(m_off[i]) < 0.15 && std::abs(m_speed[i]) < 4) {
            changed |= m_off[i] != 0;
            m_off[i] = m_speed[i] = 0;
            continue;
        }
        spring(m_off[i], m_speed[i], RingOmega, dt);
        changed = moving = true;
    }
    if (changed && m_item) {
        m_ring = QRectF(m_place.x() + m_off[0], m_place.y() + m_off[1], std::max(4.0, m_place.width() + m_off[2]), std::max(4.0, m_place.height() + m_off[3]));
        m_ringRadius = std::max(0.0, m_placeRadius + m_off[4]);
        emit ringChanged();
    }
    if (moving)
        m_window->update();
}

// ── Scrolling ──

void PadNavigator::slide(QQuickFlickable *view, Qt::Axis axis, qreal to)
{
    view->cancelFlick();
    Slides &slides = m_slides[view];
    if (slides.view != view)
        slides = {view, {view->contentX(), 0}, {view->contentY(), 0}};
    (axis == Qt::XAxis ? slides.x : slides.y).target = std::clamp(to, lowest(view, axis), highest(view, axis));
    m_window->update();
}

void PadNavigator::reveal(const Target &target)
{
    const bool page = m_scope == m_window->contentItem();
    for (QQuickFlickable *view = target.view; view; view = viewOf(view)) {
        QRectF room = mapped(view);
        if (page && !m_clear.isEmpty())
            room = QRectF(QPointF(std::max(room.left(), m_clear.left()), std::max(room.top(), m_clear.top())),
                          QPointF(std::min(room.right(), m_clear.right()), std::min(room.bottom(), m_clear.bottom())));
        else
            room = room.intersected(QRectF(QPointF(), m_window->size()));
        for (Qt::Axis axis : {Qt::XAxis, Qt::YAxis}) {
            if (!scrolls(view, axis))
                continue;
            const bool x = axis == Qt::XAxis;
            const qreal value = x ? view->contentX() : view->contentY();
            // Where it will be once the scrolling under way is done.
            const auto it = m_slides.constFind(view);
            const qreal going = it == m_slides.cend() ? value : x ? it->x.target : it->y.target;
            const qreal from = (x ? target.rect.left() : target.rect.top()) - (going - value), to = (x ? target.rect.right() : target.rect.bottom()) - (going - value);
            const qreal start = (x ? room.left() : room.top()) + Margin, end = (x ? room.right() : room.bottom()) - Margin;
            qreal next = going;
            if (from < start || to - from > end - start)
                next = going - (start - from);
            else if (to > end)
                next = going + (to - end);
            // The heading above the first row comes along.
            if (next - lowest(view, axis) < 90)
                next = lowest(view, axis);
            if (std::abs(next - going) > 0.5)
                slide(view, axis, next);
        }
    }
}

// A long list only has the rows around those shown: one row on, and the next one is there.
bool PadNavigator::scrollOn(int direction, const Target &from)
{
    const Qt::Axis axis = direction == PadInput::Left || direction == PadInput::Right ? Qt::XAxis : Qt::YAxis;
    const int sign = direction == PadInput::Right || direction == PadInput::Down ? 1 : -1;
    for (QQuickFlickable *view = from.view; view; view = viewOf(view)) {
        if (!scrolls(view, axis))
            continue;
        const qreal value = axis == Qt::XAxis ? view->contentX() : view->contentY();
        const qreal left = sign > 0 ? highest(view, axis) - value : value - lowest(view, axis);
        if (left < 1)
            continue;
        const qreal row = (axis == Qt::XAxis ? from.rect.width() : from.rect.height()) + 20;
        slide(view, axis, value + sign * std::min(left, std::max(60.0, row)));
        m_pending = direction;
        m_pendingFrames = 40;
        return true;
    }
    return false;
}

QQuickFlickable *PadNavigator::pageView() const
{
    if (QQuickFlickable *view = m_item ? viewOf(m_item) : nullptr) {
        for (QQuickFlickable *v = view; v; v = viewOf(v))
            if (scrolls(v, Qt::YAxis) || scrolls(v, Qt::XAxis))
                return view;
    }
    // The largest one that can be seen: a log beside the buttons, the page under a bar.
    QQuickFlickable *found = nullptr;
    qreal most = 0;
    const std::function<void(QQuickItem *)> search = [&](QQuickItem *item) {
        if (!ItemTree::shown(item))
            return;
        if (auto *view = qobject_cast<QQuickFlickable *>(item); view && (scrolls(view, Qt::YAxis) || scrolls(view, Qt::XAxis)))
            if (const qreal area = view->width() * view->height(); area > most) {
                most = area;
                found = view;
            }
        for (QQuickItem *child : item->childItems())
            search(child);
    };
    if (QQuickItem *root = m_scope && m_scope != m_window->contentItem() ? m_scope.data() : m_content.data())
        search(root);
    return found;
}

QQuickItem *PadNavigator::view() const { return m_window ? pageView() : nullptr; }

// ── The buttons ──

void PadNavigator::button(int button, bool down)
{
    if (button < 0 || button >= PadInput::ButtonCount || m_held[button] == down)
        return;
    m_held[button] = down;
    if (!m_enabled || !m_window)
        return;
    if (m_swapped && (button == PadInput::Accept || button == PadInput::Back))
        button = button == PadInput::Accept ? PadInput::Back : PadInput::Accept;
    press(button, down);
}

void PadNavigator::press(int button, bool down)
{
    const bool direction = button <= PadInput::Right;
    if (!down) {
        if (button == m_repeating) {
            m_repeating = -1;
            m_repeat.stop();
        }
        if (button == PadInput::Accept)
            fingerUp();
        return;
    }
    // A dialog of the core lies over the window (sign-in, a modpack's options): it knows the keyboard.
    if (QWidget *dialog = QApplication::activeModalWidget()) {
        QObject *to = dialog->focusWidget() ? dialog->focusWidget() : dialog;
        if (direction)
            key(button == PadInput::Up || button == PadInput::Left ? Qt::Key_Backtab : Qt::Key_Tab, to);
        else if (button == PadInput::Accept || button == PadInput::Back)
            key(button == PadInput::Accept ? Qt::Key_Space : Qt::Key_Escape, to);
        return;
    }
    // The first press only shows where the focus is.
    if (!m_mode->pad()) {
        m_mode->use(InputMode::Pad);
        check();
        if (direction || button == PadInput::Accept)
            return;
    }
    if (!direction) {
        act(button);
        return;
    }
    m_repeating = button;
    m_repeats = 0;
    m_repeat.start(RepeatDelay);
    move(button, false);
}

void PadNavigator::move(int direction, bool again)
{
    static constexpr int keys[]{Qt::Key_Up, Qt::Key_Down, Qt::Key_Left, Qt::Key_Right};
    QQuickPopup *popup = topPopup();
    if (qobject_cast<QQuickMenu *>(popup)) {
        key(keys[direction]);
        return;
    }
    if (popup)
        if (auto *field = qobject_cast<QQuickComboBox *>(popup->parentItem())) {
            if (direction <= PadInput::Down)
                key(keys[direction], field);
            return;
        }
    // A field that is being written in keeps the arrows.
    if (m_writing) {
        if (direction >= PadInput::Left) {
            key(keys[direction]);
            return;
        }
        stopWriting();
    }
    check();
    if (!m_item)
        return;
    const bool across = direction == PadInput::Left || direction == PadInput::Right;
    if (across && (m_itemKind == Slider || (Pad::of(m_item) && ItemTree::heard(Pad::of(m_item), "stepped(int)")))) {
        // Held down, it stops at the end; pressed once more, the arrow goes on to what is beside it.
        if (step((direction == PadInput::Right ? 1 : -1) * (m_repeats > 12 ? 4 : m_repeats > 5 ? 2 : 1)) || again)
            return;
    }
    const Scene scene = look();
    const int from = find(scene, m_item);
    if (from < 0) {
        m_item = nullptr;
        check();
        return;
    }
    const QPointF centre = scene.targets[from].rect.center();
    // Scrolled out of the window (the right stick): on with what is there now, not back.
    if (m_slides.isEmpty() && scene.targets[from].seen.isEmpty()) {
        const QPointF edge(std::clamp(centre.x(), m_clear.left(), m_clear.right()), std::clamp(centre.y(), m_clear.top(), m_clear.bottom()));
        if (const int to = nearest(scene, edge); to >= 0) {
            enter(scene, to);
            return;
        }
    }
    // The line is kept while the moves go the same way.
    if (!again && (across != m_across || m_anchor.isNull() || (across ? !scene.targets[from].rect.adjusted(0, -4, 0, 4).contains(QPointF(centre.x(), m_anchor.y()))
                                                                        : !scene.targets[from].rect.adjusted(-4, 0, 4, 0).contains(QPointF(m_anchor.x(), centre.y())))))
        m_anchor = centre;
    if (across)
        m_anchor.setX(centre.x());
    else
        m_anchor.setY(centre.y());
    m_across = across;
    int to = best(scene, from, direction);
    // At the end of what lies on a card: out of it.
    if (to < 0 && scene.targets[from].outer >= 0) {
        enter(scene, scene.targets[from].outer);
        return;
    }
    // A bar is nearer than the next row, which is only not made yet.
    const bool leavesList = to >= 0 && scene.targets[from].view && !within(scene.targets[from].view, scene.targets[to].item)
                            && !(scene.targets[to].view && within(scene.targets[to].view, m_item));
    if ((to < 0 || leavesList) && m_pending < 0 && scrollOn(direction, scene.targets[from]))
        return;
    if (to >= 0) {
        m_pending = -1;
        enter(scene, to);
        return;
    }
    if (m_pending >= 0)
        return;
    emit nothingThere(direction);
    // Nothing there: the ring gives a little and comes back.
    if (!again && !m_calm) {
        const int sign = direction == PadInput::Right || direction == PadInput::Down ? 1 : -1;
        m_speed[across ? 0 : 1] += sign * 420;
        m_off[across ? 0 : 1] += sign * 0.2;
        m_window->update();
    }
}

bool PadNavigator::step(int steps)
{
    if (Pad *pad = Pad::of(m_item); pad && ItemTree::heard(pad, "stepped(int)")) {
        if (steps < 0 ? pad->atStart : pad->atEnd)
            return false;
        emit pad->stepped(steps);
        return true;
    }
    auto *slider = qobject_cast<QQuickSlider *>(m_item.data());
    if (!slider)
        return false;
    // By the slider's own steps, or fine ones; told as if it had been dragged, so that it is kept.
    const qreal range = slider->to() - slider->from();
    const qreal size = slider->stepSize() > 0 ? std::copysign(slider->stepSize(), range) * std::max(1.0, std::round(std::abs(range) / slider->stepSize() / 60)) : range / 50;
    const qreal low = std::min(slider->from(), slider->to()), high = std::max(slider->from(), slider->to());
    const qreal value = std::clamp(slider->value() + steps * size, low, high);
    if (qFuzzyCompare(1 + value, 1 + slider->value()))
        return false;
    slider->setValue(value);
    emit slider->moved();
    return true;
}

void PadNavigator::act(int button)
{
    QQuickPopup *popup = topPopup();
    auto *menu = qobject_cast<QQuickMenu *>(popup);
    auto *field = popup ? qobject_cast<QQuickComboBox *>(popup->parentItem()) : nullptr;
    switch (button) {
    case PadInput::Accept: {
        if (menu) {
            if (auto *row = menu->currentIndex() >= 0 ? qobject_cast<QQuickMenuItem *>(menu->itemAt(menu->currentIndex())) : nullptr) {
                if (row->subMenu())
                    key(Qt::Key_Right);
                else
                    row->click();
            } else {
                key(Qt::Key_Down);
            }
            return;
        }
        if (field) {
            key(Qt::Key_Return, field);
            return;
        }
        check();
        if (!m_item)
            return;
        if (Pad *pad = Pad::of(m_item); pad && ItemTree::heard(pad, "activated()")) {
            m_pressed = true;
            emit shownChanged();
            emit pad->activated();
            return;
        }
        if (m_itemKind == Text) {
            write();
            return;
        }
        if (m_itemKind == Slider)
            return;
        const Scene scene = look();
        const int i = find(scene, m_item);
        if (i < 0)
            return;
        bool free = false;
        const QPointF at = pressPoint(scene, i, &free);
        if (!free) { // Something lies over it: out from under that first.
            reveal(scene.targets[i]);
            return;
        }
        m_pressed = true;
        emit shownChanged();
        fingerDown(at);
        return;
    }
    case PadInput::Back:
        if (menu || field) {
            key(Qt::Key_Escape, field);
            return;
        }
        if (m_writing) {
            stopWriting();
            return;
        }
        // Out of a card's own buttons, back to the card.
        if (m_item) {
            const Scene scene = look();
            if (const int i = find(scene, m_item); i >= 0 && scene.targets[i].outer >= 0) {
                enter(scene, scene.targets[i].outer);
                return;
            }
        }
        if (popup) {
            // One that has a way of its own to go (AlbumViewer.qml).
            if (popup->metaObject()->indexOfMethod("leave()") >= 0)
                QMetaObject::invokeMethod(popup, "leave");
            else if (popup->closePolicy() & QQuickPopup::CloseOnEscape)
                popup->close();
            return;
        }
        emit backRequested();
        return;
    case PadInput::Secondary: {
        if (menu || field || !m_item)
            return;
        if (Pad *pad = Pad::of(m_item); pad && ItemTree::heard(pad, "secondary()")) {
            emit pad->secondary();
            return;
        }
        const Scene scene = look();
        const int here = find(scene, m_item);
        QList<int> inner;
        for (int i = 0; here >= 0 && i < scene.targets.size(); ++i)
            if (scene.targets[i].outer == here && !scene.targets[i].seen.isEmpty())
                inner << i;
        if (!inner.isEmpty())
            enter(scene, inner.first());
        return;
    }
    case PadInput::Menu: {
        if (menu) {
            key(Qt::Key_Escape);
            return;
        }
        if (field || !m_item)
            return;
        if (Pad *pad = Pad::of(m_item); pad && ItemTree::heard(pad, "menu()")) {
            emit pad->menu();
            return;
        }
        auto *area = qobject_cast<QQuickMouseArea *>(m_item.data());
        if (area && ItemTree::clicks(area, Qt::RightButton)) {
            const Scene scene = look();
            if (const int i = find(scene, m_item); i >= 0)
                rightClick(pressPoint(scene, i));
        }
        return;
    }
    default:
        break;
    }
    if (popup) {
        if (button == PadInput::PreviousPart || button == PadInput::NextPart)
            emit sheetPartRequested(button == PadInput::NextPart ? 1 : -1);
        return;
    }
    switch (button) {
    case PadInput::PreviousPage: emit pageRequested(-1); break;
    case PadInput::NextPage: emit pageRequested(1); break;
    case PadInput::PreviousPart: emit partRequested(-1); break;
    case PadInput::NextPart: emit partRequested(1); break;
    case PadInput::Search: emit searchRequested(); break;
    case PadInput::View: emit viewRequested(); break;
    case PadInput::RightStick: emit resetRequested(); break;
    case PadInput::LeftStick: emit barRequested(); break;
    default: break;
    }
}

void PadNavigator::fingerDown(QPointF at)
{
    fingerUp();
    m_fingerAt = at;
    m_fingerDown = true;
    QWindowSystemInterface::TouchPoint point;
    point.id = 1;
    point.state = QEventPoint::State::Pressed;
    point.pressure = 1;
    const QPointF native = QHighDpi::toNativeGlobalPosition(m_window->mapToGlobal(at), m_window.data());
    point.area = QRectF(native - QPointF(2, 2), QSizeF(4, 4));
    QWindowSystemInterface::handleTouchEvent(m_window, m_finger, {point});
}

void PadNavigator::fingerUp()
{
    if (m_pressed) {
        m_pressed = false;
        emit shownChanged();
    }
    if (!m_fingerDown)
        return;
    m_fingerDown = false;
    QWindowSystemInterface::TouchPoint point;
    point.id = 1;
    point.state = QEventPoint::State::Released;
    const QPointF native = QHighDpi::toNativeGlobalPosition(m_window->mapToGlobal(m_fingerAt), m_window.data());
    point.area = QRectF(native - QPointF(2, 2), QSizeF(4, 4));
    QWindowSystemInterface::handleTouchEvent(m_window, m_finger, {point});
}

void PadNavigator::rightClick(QPointF at)
{
    const QPointF global = m_window->mapToGlobal(at);
    for (const auto type : {QEvent::MouseButtonPress, QEvent::MouseButtonRelease}) {
        // From the finger's own device: it must not count as the mouse taking over.
        QMouseEvent event(type, at, at, global, Qt::RightButton, type == QEvent::MouseButtonPress ? Qt::RightButton : Qt::NoButton, Qt::NoModifier,
                          Qt::MouseEventSynthesizedByApplication, m_finger);
        QCoreApplication::sendEvent(m_window, &event);
    }
    // A menu begins on its first row.
    QMetaObject::invokeMethod(this, [this] {
        if (qobject_cast<QQuickMenu *>(topPopup()))
            key(Qt::Key_Down);
    }, Qt::QueuedConnection);
}

void PadNavigator::key(int key, QObject *to)
{
    if (!to)
        to = m_window;
    QKeyEvent press(QEvent::KeyPress, key, Qt::NoModifier), release(QEvent::KeyRelease, key, Qt::NoModifier);
    QCoreApplication::sendEvent(to, &press);
    QCoreApplication::sendEvent(to, &release);
    m_window->update();
}

void PadNavigator::write()
{
    if (!m_item || m_itemKind != Text)
        return;
    m_item->forceActiveFocus(Qt::OtherFocusReason);
    m_writing = true;
    updateHints();
    showKeyboard();
}

void PadNavigator::stopWriting()
{
    m_writing = false;
    QGuiApplication::inputMethod()->hide();
    if (m_item && m_itemKind == Text)
        m_item->setFocus(false, Qt::OtherFocusReason); // A field is saved as it is left.
    updateHints();
}

void PadNavigator::showKeyboard()
{
#ifdef Q_OS_WIN
    // Windows shows its keyboard by itself only for a touch.
    using namespace ABI::Windows::UI::ViewManagement;
    using Microsoft::WRL::ComPtr;
    HSTRING_HEADER header;
    HSTRING name;
    ComPtr<IInputPaneInterop> interop;
    if (FAILED(WindowsCreateStringReference(RuntimeClass_Windows_UI_ViewManagement_InputPane, UINT32(wcslen(RuntimeClass_Windows_UI_ViewManagement_InputPane)), &header, &name))
        || FAILED(RoGetActivationFactory(name, IID_PPV_ARGS(&interop))))
        return;
    ComPtr<IInputPane2> pane;
    if (FAILED(interop->GetForWindow(reinterpret_cast<HWND>(m_window->winId()), IID_PPV_ARGS(&pane))))
        return;
    boolean shown = false;
    if (!InputMode::dry())
        pane->TryShow(&shown);
#endif
}

// ── What the buttons do here ──

void PadNavigator::updateHints(const Scene *seen)
{
    QVariantMap hints;
    // What the triggers do in the sheet that is open; its own property, for it alone knows.
    if (QQuickPopup *popup = m_window ? topPopup() : nullptr)
        hints.insert(QStringLiteral("part"), popup->property("padPartHint").toString());
    if (m_item) {
        Pad *pad = Pad::of(m_item);
        const auto *area = qobject_cast<QQuickMouseArea *>(m_item.data());
        hints.insert(QStringLiteral("accept"), pad ? pad->hint : QString());
        hints.insert(QStringLiteral("text"), m_itemKind == Text && !m_writing);
        hints.insert(QStringLiteral("writing"), m_writing);
        hints.insert(QStringLiteral("slider"), m_itemKind == Slider || (pad && ItemTree::heard(pad, "stepped(int)")));
        hints.insert(QStringLiteral("menu"), (pad && ItemTree::heard(pad, "menu()")) || (area && ItemTree::clicks(const_cast<QQuickMouseArea *>(area), Qt::RightButton)));
        const Scene scene = seen ? *seen : look();
        const int here = find(scene, m_item);
        bool more = pad && ItemTree::heard(pad, "secondary()");
        for (const Target &t : scene.targets)
            more |= here >= 0 && t.outer == here;
        hints.insert(QStringLiteral("menuHint"), pad ? pad->menuHint : QString());
        hints.insert(QStringLiteral("secondary"), pad ? pad->secondaryHint : QString());
        hints.insert(QStringLiteral("more"), more);
        hints.insert(QStringLiteral("inner"), here >= 0 && scene.targets[here].outer >= 0);
        hints.insert(QStringLiteral("sheet"), m_scope && m_scope != m_window->contentItem());
    }
    if (hints == m_hints)
        return;
    m_hints = hints;
    emit hintsChanged();
}

// ── Tests ──

QJsonObject PadNavigator::state()
{
    QJsonObject out;
    out[QStringLiteral("pad")] = m_mode->pad();
    out[QStringLiteral("page")] = m_page;
    out[QStringLiteral("focus")] = described(m_item);
    out[QStringLiteral("rect")] = json(m_place);
    out[QStringLiteral("ring")] = json(m_ring);
    out[QStringLiteral("shown")] = ringShown();
    out[QStringLiteral("kind")] = m_kind;
    out[QStringLiteral("names")] = m_names.join(QStringLiteral(", "));
    out[QStringLiteral("hints")] = QJsonObject::fromVariantMap(m_hints);
    if (QQuickPopup *popup = topPopup()) {
        out[QStringLiteral("popup")] = QString::fromLatin1(popup->metaObject()->className());
        if (auto *menu = qobject_cast<QQuickMenu *>(popup))
            out[QStringLiteral("row")] = menu->currentIndex() >= 0 ? described(menu->itemAt(menu->currentIndex())) : QString();
    }
    QElapsedTimer t;
    t.start();
    const Scene scene = look();
    out[QStringLiteral("lookMs")] = t.nsecsElapsed() / 1e6;
    out[QStringLiteral("targets")] = scene.targets.size();
    return out;
}

QJsonArray PadNavigator::everything()
{
    const Scene scene = look();
    // Can the arrows get to it from here, one after the other? (Buttons on a card: through that.)
    QList<int> way{find(scene, m_item)};
    QSet<int> reached(way.begin(), way.end());
    const QPointF anchor = m_anchor;
    for (int at = 0; at < way.size() && way[at] >= 0; ++at) {
        const Target &t = scene.targets[way[at]];
        m_anchor = t.rect.center();
        QList<int> next;
        for (int direction = PadInput::Up; direction <= PadInput::Right; ++direction)
            next << best(scene, way[at], direction);
        for (int i = 0; i < scene.targets.size(); ++i)
            if (scene.targets[i].outer == way[at])
                next << i;
        if (t.outer >= 0)
            next << t.outer;
        for (int i : std::as_const(next))
            if (i >= 0 && !reached.contains(i)) {
                reached.insert(i);
                way << i;
            }
    }
    m_anchor = anchor;
    QJsonArray out;
    for (int i = 0; i < scene.targets.size(); ++i) {
        const Target &t = scene.targets[i];
        bool free = false;
        pressPoint(scene, i, &free);
        QJsonObject o;
        o[QStringLiteral("id")] = QString::number(quintptr(t.item.data()), 16);
        o[QStringLiteral("name")] = described(t.item);
        o[QStringLiteral("rect")] = json(t.rect);
        o[QStringLiteral("seen")] = json(t.seen);
        o[QStringLiteral("outer")] = t.outer;
        o[QStringLiteral("free")] = free;
        o[QStringLiteral("radius")] = t.radius;
        o[QStringLiteral("kind")] = int(t.kind);
        o[QStringLiteral("here")] = t.item == m_item;
        o[QStringLiteral("reached")] = reached.contains(i);
        out.append(o);
    }
    return out;
}
