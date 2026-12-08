#include "FontPreviewItem.h"

#include <QMetaObject>
#include <QPointer>
#include <QQuickWindow>
#include <QRunnable>
#include <QSGSimpleTextureNode>
#include <QSGTexture>
#include <QThread>
#include <QThreadPool>
#include <cmath>
#include <cstring>

namespace zfm {

namespace {

const FontManagerCore *g_core = nullptr;

QThreadPool &previewPool() {
    static QThreadPool pool;
    static const bool inited = []() {
        const int threads = qBound(2, QThread::idealThreadCount() / 4, 3);
        pool.setMaxThreadCount(threads);
        return true;
    }();
    Q_UNUSED(inited);
    return pool;
}

struct PreviewItemJob {
    const FontManagerCore *core = nullptr;
    uint64_t gen = 0;
    std::shared_ptr<std::atomic<uint64_t>> liveGen;
    QString faceId;
    QString text;
    float sizePx = 32.0f;
    float dpr = 1.0f;
    uint32_t maxWidthPx = 480;
    uint32_t colorRgba = 0xe8e8e8ffu;
    QString variation;
    QString features;
};

class PreviewItemTask : public QRunnable {
public:
    PreviewItemTask(QPointer<FontPreviewItem> target,
                    PreviewItemJob job,
                    std::function<void(uint64_t, QImage, qreal)> deliver)
        : m_target(std::move(target)),
          m_job(std::move(job)),
          m_deliver(std::move(deliver)) {
        setAutoDelete(true);
    }

    void run() override {
        if (!m_job.core || !m_job.liveGen ||
            m_job.liveGen->load(std::memory_order_acquire) != m_job.gen) {
            return;
        }

        const std::string faceUtf8 = m_job.faceId.toStdString();
        const std::string textUtf8 = m_job.text.toStdString();
        const std::string varUtf8 = m_job.variation.toStdString();
        const std::string featUtf8 = m_job.features.toStdString();

        RasterImageDto dto = render_preview_rgba(
            *m_job.core,
            rust::Str(faceUtf8.data(), faceUtf8.size()),
            rust::Str(textUtf8.data(), textUtf8.size()),
            m_job.sizePx,
            m_job.dpr,
            m_job.maxWidthPx,
            m_job.colorRgba,
            rust::Str(varUtf8.data(), varUtf8.size()),
            rust::Str(featUtf8.data(), featUtf8.size()));

        if (m_job.liveGen->load(std::memory_order_acquire) != m_job.gen) {
            return;
        }

        QImage img;
        if (dto.ok && dto.width > 0 && dto.height > 0 &&
            dto.rgba.size() == static_cast<size_t>(dto.width) * dto.height * 4) {
            QImage rendered(static_cast<int>(dto.width),
                            static_cast<int>(dto.height),
                            QImage::Format_RGBA8888_Premultiplied);
            std::memcpy(rendered.bits(), dto.rgba.data(), dto.rgba.size());
            img = std::move(rendered);
        }

        QPointer<FontPreviewItem> tgt = m_target;
        if (!tgt) {
            return;
        }
        auto deliver = std::move(m_deliver);
        const uint64_t gen = m_job.gen;
        const qreal dpr = static_cast<qreal>(m_job.dpr);
        QMetaObject::invokeMethod(
            tgt.data(),
            [tgt, deliver = std::move(deliver), gen, img = std::move(img), dpr]() mutable {
                if (tgt) {
                    deliver(gen, std::move(img), dpr);
                }
            },
            Qt::QueuedConnection);
    }

private:
    QPointer<FontPreviewItem> m_target;
    PreviewItemJob m_job;
    std::function<void(uint64_t, QImage, qreal)> m_deliver;
};

uint32_t colorToRgbaU32(const QColor &c) {
    const QColor valid = c.isValid() ? c : QColor(232, 232, 232, 255);
    return (static_cast<uint32_t>(valid.red()) << 24) |
           (static_cast<uint32_t>(valid.green()) << 16) |
           (static_cast<uint32_t>(valid.blue()) << 8) |
           static_cast<uint32_t>(valid.alpha());
}

} // namespace

void FontPreviewItem::setCore(const FontManagerCore *core) {
    g_core = core;
}

void FontPreviewItem::shutdownPool() {
    previewPool().clear();
    previewPool().waitForDone();
}

FontPreviewItem::FontPreviewItem(QQuickItem *parent)
    : QQuickItem(parent),
      m_gen(std::make_shared<std::atomic<uint64_t>>(0)) {
    setFlag(ItemHasContents, true);
    setClip(true);
}

FontPreviewItem::~FontPreviewItem() {
    if (m_gen) {
        m_gen->fetch_add(1, std::memory_order_acq_rel);
    }
    if (m_screenConn) {
        QObject::disconnect(m_screenConn);
    }
}

void FontPreviewItem::setFaceId(const QString &id) {
    if (m_faceId == id) return;
    m_faceId = id;
    emit paramsChanged();
    scheduleRender();
}

void FontPreviewItem::setText(const QString &t) {
    if (m_text == t) return;
    m_text = t;
    emit paramsChanged();
    scheduleRender();
}

void FontPreviewItem::setFontSize(qreal px) {
    const qreal clamped = qBound(8.0, px, 144.0);
    if (qFuzzyCompare(m_fontSize, clamped)) return;
    m_fontSize = clamped;
    emit paramsChanged();
    scheduleRender();
}

void FontPreviewItem::setColor(const QColor &c) {
    if (m_color == c) return;
    m_color = c;
    emit paramsChanged();
    scheduleRender();
}

void FontPreviewItem::setVariation(const QString &v) {
    if (m_variation == v) return;
    m_variation = v;
    emit paramsChanged();
    scheduleRender();
}

void FontPreviewItem::setFeatures(const QString &f) {
    if (m_features == f) return;
    m_features = f;
    emit paramsChanged();
    scheduleRender();
}

void FontPreviewItem::setCenterAlign(bool center) {
    if (m_centerAlign == center) return;
    m_centerAlign = center;
    emit paramsChanged();
    update();
}

void FontPreviewItem::componentComplete() {
    QQuickItem::componentComplete();
    scheduleRender();
}

void FontPreviewItem::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) {
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    const uint32_t qW = m_centerAlign
        ? static_cast<uint32_t>(qMax(24.0, std::ceil(newGeometry.width())))
        : static_cast<uint32_t>(qMax(64.0, std::ceil(newGeometry.width() / 16.0) * 16.0));
    if (newGeometry.width() >= 12.0 && qW != m_lastQuantW) {
        scheduleRender();
    } else if (newGeometry.size() != oldGeometry.size()) {
        update();
    }
}

void FontPreviewItem::itemChange(ItemChange change, const ItemChangeData &value) {
    QQuickItem::itemChange(change, value);
    if (change == ItemSceneChange) {
        if (m_screenConn) {
            QObject::disconnect(m_screenConn);
            m_screenConn = {};
        }
        if (value.window) {
            m_screenConn = QObject::connect(
                value.window,
                &QQuickWindow::screenChanged,
                this,
                [this]() { scheduleRender(); });
            scheduleRender();
        }
    } else if (change == ItemVisibleHasChanged) {
        if (value.boolValue && m_image.isNull() && !m_faceId.isEmpty()) {
            scheduleRender();
        }
    }
}

void FontPreviewItem::scheduleRender() {
    if (!isComponentComplete()) {
        return;
    }
    if (m_schedulePending.exchange(true, std::memory_order_acq_rel)) {
        return;
    }
    QPointer<FontPreviewItem> self(this);
    QMetaObject::invokeMethod(
        this,
        [self]() {
            if (self) {
                self->dispatchRender();
            }
        },
        Qt::QueuedConnection);
}

void FontPreviewItem::dispatchRender() {
    m_schedulePending.store(false, std::memory_order_release);
    if (!g_core || m_faceId.isEmpty() || width() < 12.0 || height() < 8.0 || !window()) {
        if (!m_image.isNull() || m_loading) {
            m_gen->fetch_add(1, std::memory_order_acq_rel);
            m_image = QImage();
            m_imageDirty = true;
            m_loading = false;
            m_contentWidth = 0.0;
            m_contentHeight = 0.0;
            emit statusChanged();
            update();
        }
        return;
    }

    const qreal dpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    const uint32_t quantW = m_centerAlign
        ? static_cast<uint32_t>(qMax(24.0, std::ceil(width())))
        : static_cast<uint32_t>(qMax(64.0, std::ceil(width() / 16.0) * 16.0));
    m_lastQuantW = quantW;
    m_lastRequestedDpr = dpr;

    const uint64_t gen = m_gen->fetch_add(1, std::memory_order_acq_rel) + 1;

    if (!m_loading) {
        m_loading = true;
        emit statusChanged();
    }

    PreviewItemJob job;
    job.core = g_core;
    job.gen = gen;
    job.liveGen = m_gen;
    job.faceId = m_faceId;
    job.text = m_text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : m_text;
    job.sizePx = static_cast<float>(m_fontSize);
    job.dpr = static_cast<float>(dpr);
    job.maxWidthPx = quantW;
    job.colorRgba = colorToRgbaU32(m_color);
    job.variation = m_variation;
    job.features = m_features;

    previewPool().start(new PreviewItemTask(
        QPointer<FontPreviewItem>(this),
        std::move(job),
        [this](uint64_t doneGen, QImage img, qreal usedDpr) {
            applyRendered(doneGen, std::move(img), usedDpr);
        }));
}

void FontPreviewItem::applyRendered(uint64_t gen, QImage img, qreal dpr) {
    if (!m_gen || m_gen->load(std::memory_order_acquire) != gen) {
        return;
    }
    m_loading = false;
    m_image = std::move(img);
    m_imageDpr = dpr > 0.0 ? dpr : 1.0;
    m_imageDirty = true;
    m_contentWidth = m_image.isNull() ? 0.0 : (static_cast<qreal>(m_image.width()) / m_imageDpr);
    m_contentHeight = m_image.isNull() ? 0.0 : (static_cast<qreal>(m_image.height()) / m_imageDpr);
    emit statusChanged();
    update();
}

QSGNode *FontPreviewItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) {
    auto *node = static_cast<QSGSimpleTextureNode *>(oldNode);
    if (!window() || m_image.isNull() || width() <= 0.0 || height() <= 0.0) {
        delete node;
        return nullptr;
    }

    const qreal winDpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    if (std::abs(winDpr - m_lastRequestedDpr) > 0.01 &&
        !m_schedulePending.load(std::memory_order_acquire)) {
        scheduleRender();
    }

    if (!node) {
        node = new QSGSimpleTextureNode();
        node->setOwnsTexture(true);
        node->setFiltering(QSGTexture::Nearest);
        m_imageDirty = true;
    }

    if (m_imageDirty || !node->texture()) {
        QSGTexture *tex = window()->createTextureFromImage(
            m_image, QQuickWindow::TextureHasAlphaChannel);
        if (!tex) {
            delete node;
            return nullptr;
        }
        node->setTexture(tex);
        node->setFiltering(QSGTexture::Nearest);
        m_imageDirty = false;
    }

    // Exact 1:1 physical-pixel mapping: destination quad physical dimensions equal
    // source texture pixel dimensions, and origin is snapped to an integer physical pixel.
    const qreal texDpr = (m_imageDpr > 0.0) ? m_imageDpr : winDpr;
    const qreal availPhysW = std::floor(width() * winDpr);
    const qreal availPhysH = std::floor(height() * winDpr);
    const qreal srcPhysW = qMin(static_cast<qreal>(m_image.width()), availPhysW);
    const qreal srcPhysH = qMin(static_cast<qreal>(m_image.height()), availPhysH);
    if (srcPhysW <= 0.0 || srcPhysH <= 0.0) {
        delete node;
        return nullptr;
    }

    const qreal exactLogW = srcPhysW / winDpr;
    const qreal exactLogH = srcPhysH / winDpr;

    const qreal srcX = (m_centerAlign && m_image.width() > srcPhysW)
        ? std::floor((m_image.width() - srcPhysW) * 0.5)
        : 0.0;
    const qreal srcY = (m_image.height() > srcPhysH)
        ? std::floor((m_image.height() - srcPhysH) * 0.5)
        : 0.0;

    const QPointF sceneOrigin = mapToScene(QPointF(0.0, 0.0));
    const qreal targetLocalX = m_centerAlign ? (width() - exactLogW) * 0.5 : 0.0;
    const qreal targetLocalY = (height() - exactLogH) * 0.5;

    const qreal snappedX =
        std::round((sceneOrigin.x() + targetLocalX) * winDpr) / winDpr - sceneOrigin.x();
    const qreal snappedY =
        std::round((sceneOrigin.y() + targetLocalY) * winDpr) / winDpr - sceneOrigin.y();

    Q_UNUSED(texDpr);
    node->setRect(QRectF(snappedX, snappedY, exactLogW, exactLogH));
    node->setSourceRect(QRectF(srcX, srcY, srcPhysW, srcPhysH));
    return node;
}

} // namespace zfm
