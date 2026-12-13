// SPDX-License-Identifier: GPL-3.0-only
#pragma once
// Where a glass surface sits in its viewport (the captured scene it samples),
// for LiquidGlass.qml. A QML binding cannot see an ancestor move through
// mapToItem(), so the old binding read x, y, width, height, scale and rotation
// of every ancestor: each change anywhere above re-ran it (several times a
// frame during scrolling and the sidebar animation, in JavaScript, for every
// glass surface). This item listens to the same ancestor changes in C++ and
// maps the rectangle once per frame, in the polish phase that runs before the
// frame is synchronised, so the glass never lags the content it covers.
#include <QList>
#include <QPointer>
#include <QQuickItem>
#include <QVector4D>
#include <QtQuick/private/qquickitem_p.h>
#include <QtQuick/private/qquickitemchangelistener_p.h>
#include <cmath>

class PgSceneRect : public QQuickItem, public QQuickItemChangeListener {
    Q_OBJECT
    Q_PROPERTY(QQuickItem* surface READ surface WRITE setSurface NOTIFY surfaceChanged)
    Q_PROPERTY(QQuickItem* viewport READ viewport WRITE setViewport NOTIFY viewportChanged)
    Q_PROPERTY(QVector4D rect READ rect NOTIFY rectChanged)
public:
    explicit PgSceneRect(QQuickItem* parent = nullptr) : QQuickItem(parent) {}
    ~PgSceneRect() override { detach(); }

    QQuickItem* surface() const { return m_surface; }
    QQuickItem* viewport() const { return m_viewport; }
    QVector4D rect() const { return m_rect; }
    void setSurface(QQuickItem* item)
    {
        if (m_surface == item)
            return;
        m_surface = item;
        rewire();
        emit surfaceChanged();
    }
    void setViewport(QQuickItem* item)
    {
        if (m_viewport == item)
            return;
        m_viewport = item;
        rewire();
        emit viewportChanged();
    }

signals:
    void surfaceChanged();
    void viewportChanged();
    void rectChanged();

protected:
    void componentComplete() override
    {
        QQuickItem::componentComplete();
        rewire();
        compute();  // a value before the first frame
    }
    void itemChange(ItemChange change, const ItemChangeData& data) override
    {
        QQuickItem::itemChange(change, data);
        if (change == ItemSceneChange)
            schedule();
    }
    void updatePolish() override
    {
        if (m_rewire) {
            m_rewire = false;
            detach();
            attach();
        }
        compute();
    }
    // Ancestor changes, from QQuickItemChangeListener.
    void itemGeometryChanged(QQuickItem*, QQuickGeometryChange, const QRectF&) override { schedule(); }
    void itemRotationChanged(QQuickItem*) override { schedule(); }
    void itemScaleChanged(QQuickItem*) override { schedule(); }
    void itemParentChanged(QQuickItem*, QQuickItem*) override { rewire(); }
    void itemDestroyed(QQuickItem* item) override
    {
        // Its listener list goes with it: only forget it.
        m_watched.removeAll(item);
        m_watched.removeAll(nullptr);
        rewire();
    }

private:
    static constexpr QQuickItemPrivate::ChangeTypes Watched =
        QQuickItemPrivate::Geometry | QQuickItemPrivate::Parent | QQuickItemPrivate::Rotation | QQuickItemPrivate::Scale |
        QQuickItemPrivate::Destroyed;

    void schedule()
    {
        if (window())
            polish();
        else if (isComponentComplete())
            compute();
    }
    void rewire()
    {
        m_rewire = true;
        schedule();
    }
    void attach()
    {
        auto watch = [this](QQuickItem* item) {
            for (; item; item = item->parentItem()) {
                if (m_watched.contains(item))
                    continue;  // the two chains share their upper part
                QQuickItemPrivate::get(item)->addItemChangeListener(this, Watched);
                m_watched.append(item);
            }
        };
        watch(m_surface);
        watch(m_viewport);
    }
    void detach()
    {
        for (const auto& item : std::as_const(m_watched))
            if (item)
                QQuickItemPrivate::get(item)->removeItemChangeListener(this, Watched);
        m_watched.clear();
    }
    void compute()
    {
        QVector4D next(0, 0, 1, 1);
        if (m_surface && m_viewport) {
            const QPointF p = m_surface->mapToItem(m_viewport, QPointF(0, 0));
            const QPointF q = m_surface->mapToItem(m_viewport, QPointF(m_surface->width(), m_surface->height()));
            if (std::isfinite(p.x()) && std::isfinite(p.y()) && std::isfinite(q.x()) && std::isfinite(q.y()))
                next = QVector4D(float(p.x()), float(p.y()), float(q.x() - p.x()), float(q.y() - p.y()));
        }
        if (next != m_rect) {
            m_rect = next;
            emit rectChanged();
        }
    }

    QPointer<QQuickItem> m_surface;
    QPointer<QQuickItem> m_viewport;
    QList<QPointer<QQuickItem>> m_watched;
    QVector4D m_rect{ 0, 0, 1, 1 };
    bool m_rewire = true;
};
