// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include <QImage>
#include <QQuickRhiItem>

// A player in three dimensions, in the skin and the cape it is given: six boxes with their outer
// layer, drawn with the window's own graphics (Direct3D 11) into a texture of its own size.
// Everything belongs to the item: with the sheet it goes, and nothing is left.
class SkinView : public QQuickRhiItem {
    Q_OBJECT
    Q_PROPERTY(QImage skin READ skin WRITE setSkin NOTIFY changed)   // 64 x 64
    Q_PROPERTY(QImage cape READ cape WRITE setCape NOTIFY changed)   // 64 x 32, or none
    Q_PROPERTY(bool slim READ slim WRITE setSlim NOTIFY changed)
    Q_PROPERTY(qreal yaw READ yaw WRITE setYaw NOTIFY changed)       // degrees, 0 faces the viewer
    Q_PROPERTY(qreal pitch READ pitch WRITE setPitch NOTIFY changed)
    Q_PROPERTY(qreal time READ time WRITE setTime NOTIFY changed)    // seconds: it breathes and moves its arms a little
public:
    explicit SkinView(QQuickItem *parent = nullptr);
    QImage skin() const { return m_skin; }
    QImage cape() const { return m_cape; }
    bool slim() const { return m_slim; }
    qreal yaw() const { return m_yaw; }
    qreal pitch() const { return m_pitch; }
    qreal time() const { return m_time; }
    void setSkin(const QImage &image);
    void setCape(const QImage &image);
    void setSlim(bool slim) { set(m_slim, slim); }
    void setYaw(qreal yaw) { set(m_yaw, yaw); }
    void setPitch(qreal pitch) { set(m_pitch, pitch); }
    void setTime(qreal time) { set(m_time, time); }

signals:
    void changed();

protected:
    QQuickRhiItemRenderer *createRenderer() override;

private:
    template<typename T> void set(T &field, T value)
    {
        if (field == value) return;
        field = value;
        update();
        emit changed();
    }
    friend class SkinRenderer;
    QImage m_skin, m_cape;
    int m_pictures = 0;   // counts up as one of them changes
    bool m_slim = false;
    qreal m_yaw = 0, m_pitch = 0, m_time = 0;
};
