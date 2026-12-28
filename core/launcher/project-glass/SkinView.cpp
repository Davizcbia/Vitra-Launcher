// SPDX-License-Identifier: GPL-3.0-only
#include "SkinView.h"
#include <QFile>
#include <QMatrix4x4>
#include <QPainter>
#include <cmath>
#include <memory>
#include <rhi/qrhi.h>

namespace {
struct Vertex { float x, y, z, u, v, light; };
constexpr int Boxes = 13, PerBox = 36; // six parts, twice, and the cape

// One box in pixels of the skin. (u, v) is where its picture begins; the layout is Minecraft's:
// above, below, then its right side, front, left side and back in a row.
struct Box {
    QVector3D centre, size;   // of the part
    float u, v;
    float grow;               // the outer layer is that much larger all round
};

QByteArray read(const QString &name)
{
    QFile file(name);
    return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray();
}

void add(QList<Vertex> &out, const Box &box, const QMatrix4x4 &place)
{
    const float w = box.size.x(), h = box.size.y(), d = box.size.z(), u = box.u, v = box.v;
    const QVector3D half = box.size / 2 + QVector3D(box.grow, box.grow, box.grow);
    // The corners as seen from outside: upper left, upper right, lower right, lower left.
    struct Side { QVector3D corner[4]; float u0, v0, u1, v1; QVector3D normal; };
    const float X = half.x(), Y = half.y(), Z = half.z();
    const Side sides[6]{
        {{{-X, Y, Z}, {X, Y, Z}, {X, -Y, Z}, {-X, -Y, Z}}, u + d, v + d, u + d + w, v + d + h, {0, 0, 1}},                          // front
        {{{X, Y, -Z}, {-X, Y, -Z}, {-X, -Y, -Z}, {X, -Y, -Z}}, u + 2 * d + w, v + d, u + 2 * d + 2 * w, v + d + h, {0, 0, -1}},     // back
        {{{-X, Y, -Z}, {-X, Y, Z}, {-X, -Y, Z}, {-X, -Y, -Z}}, u, v + d, u + d, v + d + h, {-1, 0, 0}},                             // its right
        {{{X, Y, Z}, {X, Y, -Z}, {X, -Y, -Z}, {X, -Y, Z}}, u + d + w, v + d, u + 2 * d + w, v + d + h, {1, 0, 0}},                  // its left
        {{{-X, Y, -Z}, {X, Y, -Z}, {X, Y, Z}, {-X, Y, Z}}, u + d, v, u + d + w, v + d, {0, 1, 0}},                                  // above
        {{{-X, -Y, Z}, {X, -Y, Z}, {X, -Y, -Z}, {-X, -Y, -Z}}, u + d + w, v + d, u + d + 2 * w, v, {0, -1, 0}},                     // below
    };
    // Light from the upper left, in front of it.
    static const QVector3D from = QVector3D(-0.45f, 0.75f, 0.9f).normalized();
    for (const Side &side : sides) {
        const QVector3D normal = place.mapVector(side.normal).normalized();
        const float light = 0.70f + 0.30f * std::max(0.0f, QVector3D::dotProduct(normal, from)) + 0.06f * normal.y();
        // A little inside the picture's edge, or the neighbour shows through at the seams.
        constexpr float in = 0.02f;
        const float du = side.u1 > side.u0 ? in : -in, dv = side.v1 > side.v0 ? in : -in;
        const float us[4]{side.u0 + du, side.u1 - du, side.u1 - du, side.u0 + du}, vs[4]{side.v0 + dv, side.v0 + dv, side.v1 - dv, side.v1 - dv};
        for (const int i : {0, 1, 2, 0, 2, 3}) {
            const QVector3D p = place.map(box.centre + side.corner[i]);
            out.append({p.x(), p.y(), p.z(), us[i] / 64, vs[i] / 96, light});
        }
    }
}
}

class SkinRenderer final : public QQuickRhiItemRenderer {
public:
    void initialize(QRhiCommandBuffer *) override
    {
        if (m_rhi != rhi()) {
            m_rhi = rhi();
            m_pipeline.reset();
            m_texture.reset();
        }
        if (m_pipeline && m_samples == renderTarget()->sampleCount())
            return;
        m_samples = renderTarget()->sampleCount();
        m_vertices.reset(m_rhi->newBuffer(QRhiBuffer::Dynamic, QRhiBuffer::VertexBuffer, Boxes * PerBox * sizeof(Vertex)));
        m_uniforms.reset(m_rhi->newBuffer(QRhiBuffer::Dynamic, QRhiBuffer::UniformBuffer, 64));
        m_texture.reset(m_rhi->newTexture(QRhiTexture::RGBA8, QSize(64, 96)));
        m_sampler.reset(m_rhi->newSampler(QRhiSampler::Nearest, QRhiSampler::Nearest, QRhiSampler::None, QRhiSampler::ClampToEdge, QRhiSampler::ClampToEdge));
        m_vertices->create();
        m_uniforms->create();
        m_texture->create();
        m_sampler->create();
        m_uploaded = -1;
        m_bindings.reset(m_rhi->newShaderResourceBindings());
        m_bindings->setBindings({QRhiShaderResourceBinding::uniformBuffer(0, QRhiShaderResourceBinding::VertexStage, m_uniforms.get()),
                                 QRhiShaderResourceBinding::sampledTexture(1, QRhiShaderResourceBinding::FragmentStage, m_texture.get(), m_sampler.get())});
        m_bindings->create();
        m_pipeline.reset(m_rhi->newGraphicsPipeline());
        QRhiVertexInputLayout layout;
        layout.setBindings({{sizeof(Vertex)}});
        layout.setAttributes({{0, 0, QRhiVertexInputAttribute::Float3, 0}, {0, 1, QRhiVertexInputAttribute::Float3, 3 * sizeof(float)}});
        m_pipeline->setVertexInputLayout(layout);
        m_pipeline->setShaderStages({{QRhiShaderStage::Vertex, QShader::fromSerialized(read(QStringLiteral(":/pgshaders/skin.vert.qsb")))},
                                     {QRhiShaderStage::Fragment, QShader::fromSerialized(read(QStringLiteral(":/pgshaders/skin.frag.qsb")))}});
        QRhiGraphicsPipeline::TargetBlend blend;
        blend.enable = true;
        m_pipeline->setTargetBlends({blend});
        m_pipeline->setDepthTest(true);
        m_pipeline->setDepthWrite(true);
        m_pipeline->setSampleCount(m_samples);
        m_pipeline->setShaderResourceBindings(m_bindings.get());
        m_pipeline->setRenderPassDescriptor(renderTarget()->renderPassDescriptor());
        if (!m_pipeline->create()) {
            qWarning("Skin preview: no pipeline");
            m_pipeline.reset();
        }
    }

    void synchronize(QQuickRhiItem *item) override
    {
        const auto *view = static_cast<SkinView *>(item);
        m_yaw = float(view->m_yaw);
        m_pitch = float(view->m_pitch);
        m_time = float(view->m_time);
        m_slim = view->m_slim;
        m_hasCape = !view->m_cape.isNull();
        if (m_pictures == view->m_pictures)
            return;
        m_pictures = view->m_pictures;
        m_picture = QImage(64, 96, QImage::Format_RGBA8888_Premultiplied); // the skin, and the cape under it
        m_picture.fill(Qt::transparent);
        QPainter painter(&m_picture);
        painter.drawImage(0, 0, view->m_skin);
        painter.drawImage(0, 64, view->m_cape);
    }

    void render(QRhiCommandBuffer *cb) override
    {
        QRhiResourceUpdateBatch *batch = m_rhi->nextResourceUpdateBatch();
        const QSize size = renderTarget()->pixelSize();
        int count = 0;
        if (m_pipeline && !m_picture.isNull() && m_pictures > 0) {
            if (m_uploaded != m_pictures) {
                batch->uploadTexture(m_texture.get(), m_picture);
                m_uploaded = m_pictures;
            }
            const QList<Vertex> vertices = figure();
            count = int(vertices.size());
            batch->updateDynamicBuffer(m_vertices.get(), 0, count * sizeof(Vertex), vertices.constData());
            QMatrix4x4 matrix = m_rhi->clipSpaceCorrMatrix();
            const float aspect = float(size.width()) / std::max(1, size.height());
            // As tall as the item allows, and never wider than it.
            const float away = 78 * std::max(1.0f, 0.60f / aspect);
            matrix.perspective(28, aspect, 10, 400);
            matrix.translate(0, 0, -away);
            matrix.rotate(m_pitch, 1, 0, 0);
            matrix.rotate(m_yaw, 0, 1, 0);
            matrix.translate(0, -16.4f, 0);
            batch->updateDynamicBuffer(m_uniforms.get(), 0, 64, matrix.constData());
        }
        cb->beginPass(renderTarget(), QColor(0, 0, 0, 0), {1.0f, 0}, batch);
        if (count) {
            cb->setGraphicsPipeline(m_pipeline.get());
            cb->setViewport({0, 0, float(size.width()), float(size.height())});
            cb->setShaderResources();
            const QRhiCommandBuffer::VertexInput input(m_vertices.get(), 0);
            cb->setVertexInput(0, 1, &input);
            cb->draw(count);
        }
        cb->endPass();
    }

private:
    QList<Vertex> figure() const
    {
        QList<Vertex> out;
        out.reserve(Boxes * PerBox);
        const float arm = m_slim ? 3 : 4, breath = std::sin(m_time * 1.7f), sway = std::sin(m_time * 1.1f);
        const auto turned = [](QVector3D about, float x, float z) {
            QMatrix4x4 m;
            m.translate(about);
            m.rotate(z, 0, 0, 1);
            m.rotate(x, 1, 0, 0);
            m.translate(-about);
            return m;
        };
        const QMatrix4x4 still;
        const QMatrix4x4 head = turned({0, 24, 0}, 1.2f * sway, 0), right = turned({-4 - arm / 2, 22, 0}, 2.4f * sway, -3.2f - 1.3f * breath), left = turned({4 + arm / 2, 22, 0}, -2.4f * sway, 3.2f + 1.3f * breath);
        struct Part { Box box; const QMatrix4x4 *place; };
        const Part parts[]{
            {{{0, 28, 0}, {8, 8, 8}, 0, 0, 0}, &head},
            {{{0, 18, 0}, {8, 12, 4}, 16, 16, 0}, &still},
            {{{-4 - arm / 2, 18, 0}, {arm, 12, 4}, 40, 16, 0}, &right},
            {{{4 + arm / 2, 18, 0}, {arm, 12, 4}, 32, 48, 0}, &left},
            {{{-2, 6, 0}, {4, 12, 4}, 0, 16, 0}, &still},
            {{{2, 6, 0}, {4, 12, 4}, 16, 48, 0}, &still},
        };
        for (const Part &part : parts)
            add(out, part.box, *part.place);
        if (m_hasCape) {
            // From the shoulders, its picture on the outside.
            QMatrix4x4 m;
            m.translate(0, 24, -2.1f);
            m.rotate(8 + 1.6f * breath, 1, 0, 0);
            m.rotate(180, 0, 1, 0);
            add(out, {{0, -8, 0.5f}, {10, 16, 1}, 0, 64, 0}, m);
        }
        // Afterwards what can be seen through.
        constexpr float outer[6][2]{{32, 0}, {16, 32}, {40, 32}, {48, 48}, {0, 32}, {0, 48}};
        for (int i = 0; i < 6; ++i) {
            Box box = parts[i].box;
            box.u = outer[i][0];
            box.v = outer[i][1];
            box.grow = i == 0 ? 0.5f : 0.27f;
            add(out, box, *parts[i].place);
        }
        return out;
    }

    QRhi *m_rhi = nullptr;
    int m_samples = 0;
    std::unique_ptr<QRhiBuffer> m_vertices, m_uniforms;
    std::unique_ptr<QRhiTexture> m_texture;
    std::unique_ptr<QRhiSampler> m_sampler;
    std::unique_ptr<QRhiShaderResourceBindings> m_bindings;
    std::unique_ptr<QRhiGraphicsPipeline> m_pipeline;
    QImage m_picture;
    int m_pictures = 0, m_uploaded = -1;
    bool m_slim = false, m_hasCape = false;
    float m_yaw = 0, m_pitch = 0, m_time = 0;
};

SkinView::SkinView(QQuickItem *parent) : QQuickRhiItem(parent)
{
    setSampleCount(4);
    setAlphaBlending(true);
}

void SkinView::setSkin(const QImage &image)
{
    if (image == m_skin) return;
    m_skin = image;
    ++m_pictures;
    update();
    emit changed();
}

void SkinView::setCape(const QImage &image)
{
    if (image == m_cape) return;
    m_cape = image;
    ++m_pictures;
    update();
    emit changed();
}

QQuickRhiItemRenderer *SkinView::createRenderer() { return new SkinRenderer; }
