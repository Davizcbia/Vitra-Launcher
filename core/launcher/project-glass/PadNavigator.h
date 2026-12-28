// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "PadInput.h"
#include <QElapsedTimer>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QPointer>
#include <QPointingDevice>
#include <QQuickItem>
#include <QRectF>
#include <QTimer>
#include <qqml.h>

class InputMode;
class QQuickFlickable;
class QQuickPopup;
class QQuickWindow;

// A word of its own from an item to the controller, where looking at it is not enough:
//     Pad.skip: true                 nothing in it can be reached
//     Pad.none: true                 it is nothing to reach itself, what is in it can be
//     Pad.first: true                where a page or a sheet begins
//     Pad.quiet: true                it shows by itself that it is chosen: no ring
//     Pad.shape: item                the ring goes around this instead: a glyph in a larger area
//     Pad.hint, .secondaryHint, .menuHint    what Ⓐ, Ⓧ and ≡ do here, for the bar with the buttons
//     Pad.onEntered / onActivated / onSecondary / onMenu / onStepped(steps)
//     Pad.atStart, Pad.atEnd         it takes no further step that way: the arrow leaves it then
class Pad final : public QObject {
    Q_OBJECT
    QML_ANONYMOUS
    Q_PROPERTY(bool skip MEMBER skip NOTIFY changed)
    Q_PROPERTY(bool none MEMBER none NOTIFY changed)
    Q_PROPERTY(bool first MEMBER first NOTIFY changed)
    Q_PROPERTY(bool quiet MEMBER quiet NOTIFY changed)
    Q_PROPERTY(bool atStart MEMBER atStart NOTIFY changed)
    Q_PROPERTY(bool atEnd MEMBER atEnd NOTIFY changed)
    Q_PROPERTY(QQuickItem *shape MEMBER shape NOTIFY changed)
    Q_PROPERTY(QString hint MEMBER hint NOTIFY changed)
    Q_PROPERTY(QString secondaryHint MEMBER secondaryHint NOTIFY changed)
    Q_PROPERTY(QString menuHint MEMBER menuHint NOTIFY changed)
public:
    using QObject::QObject;
    static Pad *qmlAttachedProperties(QObject *object) { return new Pad(object); }
    static Pad *of(QQuickItem *item) { return qobject_cast<Pad *>(qmlAttachedPropertiesObject<Pad>(item, false)); }
    bool skip = false, none = false, first = false, quiet = false, atStart = false, atEnd = false;
    QString hint, secondaryHint, menuHint;
    QQuickItem *shape = nullptr;
signals:
    void changed();
    void entered();
    void activated();
    void secondary();
    void menu();
    void stepped(int steps);
};
QML_DECLARE_TYPEINFO(Pad, QML_HAS_ATTACHED_PROPERTIES)

// Moves a focus over the interface with a controller. What can be reached is found by looking at
// what is on the screen each time a direction is pressed (ItemTree.h), so a page needs to declare
// nothing, and nothing is kept while no controller is used. Pressing is a finger's tap on the
// item: it answers as it always does.
class PadNavigator final : public QObject {
    Q_OBJECT
    // The focus ring, in the window. It is on its way to the item on a spring, and moves with it.
    Q_PROPERTY(QRectF ring READ ring NOTIFY ringChanged)
    Q_PROPERTY(qreal ringRadius READ ringRadius NOTIFY ringChanged)
    Q_PROPERTY(bool ringShown READ ringShown NOTIFY shownChanged)
    Q_PROPERTY(bool pressing READ pressing NOTIFY shownChanged)
    Q_PROPERTY(QQuickItem *focused READ focused NOTIFY focusedChanged)
    // For the bar that says what the buttons do.
    Q_PROPERTY(QString kind READ kind NOTIFY padsChanged)
    Q_PROPERTY(QStringList names READ names NOTIFY padsChanged)
    Q_PROPERTY(QStringList unknown READ unknown NOTIFY padsChanged)
    Q_PROPERTY(QVariantMap hints READ hints NOTIFY hintsChanged)
    // Set by the interface.
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool swapped MEMBER m_swapped NOTIFY settingsChanged)   // Ⓑ confirms, Ⓐ goes back
    Q_PROPERTY(bool calm MEMBER m_calm NOTIFY settingsChanged)
    Q_PROPERTY(QString page READ page WRITE setPage NOTIFY settingsChanged)
    Q_PROPERTY(QRectF clearArea MEMBER m_clear NOTIFY settingsChanged)  // of the window: free of bars
    Q_PROPERTY(QQuickItem *content MEMBER m_content NOTIFY settingsChanged) // the pages; the rest is bars around them
    Q_PROPERTY(QQuickItem *panel MEMBER m_panel NOTIFY settingsChanged)     // one that lies over the page and is no Popup
public:
    PadNavigator(PadInput *input, InputMode *mode, QObject *parent = nullptr);
    void attach(QQuickWindow *window);

    QRectF ring() const { return m_ring; }
    qreal ringRadius() const { return m_ringRadius; }
    bool ringShown() const;
    bool pressing() const { return m_pressed; }
    QString kind() const { return m_kind; }
    QStringList names() const { return m_names; }
    QStringList unknown() const { return m_unknown; }
    QVariantMap hints() const { return m_hints; }
    bool enabled() const { return m_enabled; }
    void setEnabled(bool on);
    QString page() const { return m_page; }
    void setPage(const QString &page);
    QQuickItem *focused() const { return m_item; }
    Q_INVOKABLE void focusItem(QQuickItem *item);
    // The page has other contents: begins on them anew, once they are there.
    Q_INVOKABLE void restart(int after = 0);
    // What scrolls here: the list around the focus, or the page's.
    Q_INVOKABLE QQuickItem *view() const;
    Q_INVOKABLE void write();            // in the field that is focused
    // Tests.
    void button(int button, bool down);
    QJsonObject state();
    QJsonArray everything();
    const QPointingDevice *finger() const { return m_finger; }

signals:
    void ringChanged();
    void shownChanged();
    void padsChanged();
    void hintsChanged();
    void focusedChanged();
    void settingsChanged();
    // For the interface to do.
    void backRequested();
    void pageRequested(int step);
    void partRequested(int step);
    void sheetPartRequested(int step);               // the same while a sheet is open: that knows what to turn, and names it (padPartHint)
    void searchRequested();
    void viewRequested();
    void resetRequested();
    void barRequested();
    void panned(qreal dx, qreal dy);
    void nothingThere(int direction);    // no further item that way

private:
    enum Kind { Button, Slider, Select, Text };
    struct Target {
        QPointer<QQuickItem> item;       // takes the press
        QPointer<QQuickItem> shape;      // what is seen of it
        QRectF rect;                     // of the shape, in the window, as if nothing cut it off
        QRectF seen;                     // what is left of that
        qreal radius = 0;
        Kind kind = Button;
        QQuickFlickable *view = nullptr; // the innermost that scrolls it
        int outer = -1;                  // the target it lies in
        int order = 0;
        Pad *pad = nullptr;
    };
    struct Cover { QQuickItem *item; QRectF rect; int order; };
    struct Scene { QList<Target> targets; QList<Cover> covers; QQuickItem *root = nullptr; };
    struct Slide { qreal target = 0, speed = 0; };

    void press(int button, bool down);
    void act(int button);
    void move(int direction, bool again);
    bool step(int steps);                             // false: it is at its end
    Scene look() const;
    void outline(Target &target, QQuickItem *root) const;
    void walk(QQuickItem *item, const QTransform &parent, QRectF clip, QQuickFlickable *view, Scene &scene, int &order) const;
    QQuickPopup *topPopup() const;
    QQuickItem *scope() const;
    int find(const Scene &scene, QQuickItem *item) const;
    int nearest(const Scene &scene, QPointF at) const;
    int best(const Scene &scene, int from, int direction) const;
    int start(const Scene &scene, bool bars) const;
    QPointF pressPoint(const Scene &scene, int index, bool *free = nullptr) const;
    void enter(const Scene &scene, int index, bool jump = false);
    void leave();
    void reveal(const Target &target);
    bool scrollOn(int direction, const Target &from);
    void frame();
    void check();
    bool measure();
    void slide(QQuickFlickable *view, Qt::Axis axis, qreal to);
    void fingerDown(QPointF at);
    void fingerUp();
    void rightClick(QPointF at);
    void key(int key, QObject *to = nullptr);
    void stopWriting();
    void showKeyboard();
    void updateHints(const Scene *seen = nullptr);
    QQuickFlickable *pageView() const;

    PadInput *m_input;
    InputMode *m_mode;
    QPointer<QQuickWindow> m_window;
    QPointingDevice *m_finger = nullptr;
    bool m_enabled = true, m_swapped = false, m_calm = false;
    QString m_page;
    QRectF m_clear;
    QPointer<QQuickItem> m_content, m_panel;

    // What is focused.
    QPointer<QQuickItem> m_item, m_shape;
    Kind m_itemKind = Button;
    QPointer<QQuickItem> m_scope;                    // where; the focus stays in it
    QList<std::pair<QPointer<QQuickItem>, QPointer<QQuickItem>>> m_before; // scope, item: to go back to as a sheet closes
    QHash<QString, QPointer<QQuickItem>> m_places;   // the last item of each page
    QPointF m_anchor;                                // the line a row of moves keeps to
    bool m_across = false;
    bool m_rows = false;                             // a menu is open, which lights its rows itself
    bool m_writing = false;                          // in a field; one that a sheet opened with is not that yet
    int m_pending = -1, m_pendingFrames = 0;         // a direction whose next item has yet to be scrolled in
    qint64 m_lost = 0;                               // ms, since when nothing is focused

    // The ring: where the item is plus what is left of the way there.
    QRectF m_ring, m_place;
    qreal m_ringRadius = 0, m_placeRadius = 0;
    qreal m_off[5]{}, m_speed[5]{};
    bool m_pressed = false;
    QPointF m_fingerAt;
    bool m_fingerDown = false;

    struct Slides { QPointer<QQuickFlickable> view; Slide x, y; };
    QHash<QQuickFlickable *, Slides> m_slides;       // by address: only the pointer in it is followed
    QPointF m_scroll;                                // the right stick
    QElapsedTimer m_clock;
    qint64 m_last = 0;
    bool m_held[PadInput::ButtonCount]{};
    QTimer m_repeat;
    int m_repeating = -1;
    int m_repeats = 0;

    QString m_kind;
    QStringList m_names, m_unknown;
    QVariantMap m_hints;
};
