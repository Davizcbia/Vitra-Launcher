// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <private/qmetaobject_p.h>
#include <private/qobject_p.h>
#include <private/qquickitem_p.h>
#include <private/qquickmousearea_p.h>
#include <private/qquicktaphandler_p.h>
#include <QQuickItem>
#include <QTransform>

// What of the interface can be pressed, found by looking at it. Shared by the long press
// (InputMode) and the game controller (PadNavigator): neither needs the pages' help.
namespace ItemTree {
// Does anyone listen? A handler written in QML counts.
inline bool heard(QObject *object, const char *signal)
{
    const QMetaObject *meta = object->metaObject();
    const int index = meta->indexOfSignal(signal);
    return index >= 0 && QObjectPrivate::get(object)->isSignalConnected(uint(QMetaObjectPrivate::signalIndex(meta->method(index))));
}
inline bool clicks(QQuickMouseArea *area, Qt::MouseButton button)
{
    return area->isEnabled() && (area->acceptedButtons() & button) && heard(area, "clicked(QQuickMouseEvent*)");
}
// The first of the item's own handlers that answers a tap.
inline bool taps(QQuickItem *item)
{
    const auto *d = QQuickItemPrivate::get(item);
    if (!d->extra.isAllocated())
        return false;
    for (QQuickPointerHandler *handler : d->extra->pointerHandlers) {
        auto *tap = qobject_cast<QQuickTapHandler *>(handler);
        if (tap && tap->enabled() && (tap->acceptedButtons() & Qt::LeftButton)
            && (heard(tap, "tapped(QEventPoint,Qt::MouseButton)") || heard(tap, "singleTapped(QEventPoint,Qt::MouseButton)")))
            return true;
    }
    return false;
}
inline bool shown(QQuickItem *item) { return item->isVisible() && item->opacity() > 0.03; }
inline QTransform within(QQuickItem *item, QTransform parent)
{
    QQuickItemPrivate::get(item)->itemToParentTransform(&parent);
    return parent;
}
}
