#include "FontPreviewItem.h"

#include <QCoreApplication>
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
    static const bool inited = [&]() { pool.setMaxThreadCount(qBound(3, QThread::idealThreadCount() / 2, 6)); return true; }();
    Q_UNUSED(inited);
    return pool;
}

struct PreviewItemJob {
    const FontManagerCore *core = nullptr;
    uint64_t gen = 0;
    std::shared_ptr<std::atomic<uint64_t>> liveGen;
    QString faceId, text, variation, features;
    float sizePx = 32.0f, dpr = 1.0f;
    uint32_t maxWidthPx = 480, colorRgba = 0xe8e8e8ffu;
};

RasterImageDto callRender(const PreviewItemJob &j, bool cachedOnly) {
    const std::string f = j.faceId.toStdString(), t = j.text.toStdString(), v = j.variation.toStdString(), ft = j.features.toStdString();
    auto fn = cachedOnly ? try_cached_preview_rgba : render_preview_rgba;
    return fn(*j.core, rust::Str(f.data(), f.size()), rust::Str(t.data(), t.size()),
              j.sizePx, j.dpr, j.maxWidthPx, j.colorRgba, rust::Str(v.data(), v.size()), rust::Str(ft.data(), ft.size()));
}

QImage dtoToImage(const RasterImageDto &dto) {
    if (!dto.ok || dto.width == 0 || dto.height == 0 || dto.rgba.size() != static_cast<size_t>(dto.width) * dto.height * 4) return {};
    QImage img(static_cast<int>(dto.width), static_cast<int>(dto.height), QImage::Format_RGBA8888_Premultiplied);
    std::memcpy(img.bits(), dto.rgba.data(), dto.rgba.size());
    return img;
}

class PreviewTask : public QRunnable {
public:
    PreviewTask(PreviewItemJob job, QPointer<FontPreviewItem> target = {},
                std::function<void(uint64_t, QImage, qreal, int)> deliver = {})
        : m_job(std::move(job)), m_target(std::move(target)), m_deliver(std::move(deliver)) { setAutoDelete(true); }

    void run() override {
        if (!m_job.core || !m_job.liveGen || m_job.liveGen->load(std::memory_order_acquire) != m_job.gen) return;
        RasterImageDto dto = callRender(m_job, false);
        if (!m_deliver || m_job.liveGen->load(std::memory_order_acquire) != m_job.gen) return;
        QImage img = dtoToImage(dto);
        const int baselineY = img.isNull() ? 0 : static_cast<int>(dto.baseline_y);
        QCoreApplication *app = QCoreApplication::instance();
        if (!app) return;
        // Post via QCoreApplication (which outlives previewPool()) and inspect QPointer strictly on the GUI thread.
        QPointer<FontPreviewItem> tgt = m_target;
        QMetaObject::invokeMethod(
            app,
            [tgt, deliver = std::move(m_deliver), gen = m_job.gen, img = std::move(img), dpr = static_cast<qreal>(m_job.dpr), baselineY]() mutable {
                if (tgt) deliver(gen, std::move(img), dpr, baselineY);
            },
            Qt::QueuedConnection);
    }

private:
    PreviewItemJob m_job;
    QPointer<FontPreviewItem> m_target;
    std::function<void(uint64_t, QImage, qreal, int)> m_deliver;
};

uint32_t colorToRgbaU32(const QColor &c) {
    const QColor v = c.isValid() ? c : QColor(232, 232, 232, 255);
    return (uint32_t(v.red()) << 24) | (uint32_t(v.green()) << 16) | (uint32_t(v.blue()) << 8) | uint32_t(v.alpha());
}

uint32_t quantizeW(qreal w, bool centerAlign) {
    return centerAlign ? static_cast<uint32_t>(qMax(24.0, std::ceil(w)))
                       : static_cast<uint32_t>(qMax(64.0, std::ceil(w / 16.0) * 16.0));
}

} // namespace

void FontPreviewItem::setCore(const FontManagerCore *core) { g_core = core; }
void FontPreviewItem::shutdownPool() { previewPool().clear(); previewPool().waitForDone(); }

FontPreviewItem::FontPreviewItem(QQuickItem *parent)
    : QQuickItem(parent), m_gen(std::make_shared<std::atomic<uint64_t>>(0)),
      m_prefetchGen(std::make_shared<std::atomic<uint64_t>>(0)) {
    setFlag(ItemHasContents, true);
    setClip(true);
}

FontPreviewItem::~FontPreviewItem() {
    m_destroying = true;
    if (m_gen) m_gen->fetch_add(1, std::memory_order_acq_rel);
    if (m_prefetchGen) m_prefetchGen->fetch_add(1, std::memory_order_acq_rel);
    if (m_screenConn) QObject::disconnect(m_screenConn);
    if (m_visibleConn) QObject::disconnect(m_visibleConn);
}

void FontPreviewItem::setFaceId(const QString &id) {
    if (m_destroying || m_faceId == id) return;
    m_faceId = id; emit paramsChanged();
    if (!tryApplyCachedSync()) scheduleRender();
}
void FontPreviewItem::setText(const QString &t) { if (m_text == t) return; m_text = t; emit paramsChanged(); scheduleRender(); }
void FontPreviewItem::setFontSize(qreal px) {
    const qreal clamped = qBound(8.0, px, 144.0);
    if (qFuzzyCompare(m_fontSize, clamped)) return;
    m_fontSize = clamped; emit paramsChanged(); scheduleRender();
}
void FontPreviewItem::setColor(const QColor &c) { if (m_color == c) return; m_color = c; emit paramsChanged(); scheduleRender(); }
void FontPreviewItem::setVariation(const QString &v) {
    if (m_destroying || m_variation == v) return;
    m_variation = v; emit paramsChanged();
    if (!tryApplyCachedSync()) scheduleRender();
}
void FontPreviewItem::setFeatures(const QString &f) { if (m_features == f) return; m_features = f; emit paramsChanged(); scheduleRender(); }
void FontPreviewItem::setCenterAlign(bool center) { if (m_centerAlign == center) return; m_centerAlign = center; emit paramsChanged(); update(); }

void FontPreviewItem::componentComplete() { QQuickItem::componentComplete(); scheduleRender(); }

void FontPreviewItem::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) {
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (m_destroying || !window()) return;
    if (newGeometry.width() >= 12.0 && quantizeW(newGeometry.width(), m_centerAlign) != m_lastQuantW) scheduleRender();
    else if (newGeometry.size() != oldGeometry.size()) update();
}

void FontPreviewItem::itemChange(ItemChange change, const ItemChangeData &value) {
    QQuickItem::itemChange(change, value);
    if (m_destroying) return;
    if (change == ItemSceneChange) {
        if (m_screenConn) { QObject::disconnect(m_screenConn); m_screenConn = {}; }
        if (m_visibleConn) { QObject::disconnect(m_visibleConn); m_visibleConn = {}; }
        if (value.window) {
            m_screenConn = QObject::connect(value.window, &QQuickWindow::screenChanged, this, [this]() { scheduleRender(); });
            m_visibleConn = QObject::connect(value.window, &QWindow::visibleChanged, this, [this](bool vis) {
                if (m_destroying) return;
                if (vis) {
                    if (!m_faceId.isEmpty() && (!m_ready || m_imageDirty)) scheduleRender();
                } else {
                    m_gen->fetch_add(1, std::memory_order_acq_rel);
                    m_image = QImage();
                    if (m_loading) { m_loading = false; emit statusChanged(); }
                }
            });
            scheduleRender();
        } else {
            m_gen->fetch_add(1, std::memory_order_acq_rel);
            m_image = QImage();
            m_loading = false;
        }
    } else if (change == ItemVisibleHasChanged && value.boolValue && !m_ready && !m_faceId.isEmpty()) {
        scheduleRender();
    }
}

bool FontPreviewItem::tryApplyCachedSync() {
    if (m_destroying || !isComponentComplete() || !g_core || m_faceId.isEmpty() ||
        width() < 12.0 || height() < 8.0 || !window() || !window()->isVisible()) return false;
    const qreal dpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    const uint32_t quantW = quantizeW(width(), m_centerAlign);
    PreviewItemJob job{g_core, 0, nullptr, m_faceId, m_text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : m_text,
                       m_variation, m_features, static_cast<float>(m_fontSize), static_cast<float>(dpr), quantW, colorToRgbaU32(m_color)};
    RasterImageDto dto = callRender(job, true);
    QImage rendered = dtoToImage(dto);
    if (rendered.isNull()) return false;

    m_gen->fetch_add(1, std::memory_order_acq_rel);
    m_lastQuantW = quantW; m_lastRequestedDpr = dpr;
    const bool changed = m_loading || !m_ready;
    const qreal oldW = m_contentWidth, oldH = m_contentHeight;
    m_loading = false; m_ready = true;
    m_imageW = rendered.width(); m_imageH = rendered.height();
    m_image = std::move(rendered); m_imageDpr = dpr > 0.0 ? dpr : 1.0;
    m_baselineY = static_cast<int>(dto.baseline_y); m_imageDirty = true;
    m_contentWidth = static_cast<qreal>(m_imageW) / m_imageDpr;
    m_contentHeight = static_cast<qreal>(m_imageH) / m_imageDpr;
    update();
    if (changed || !qFuzzyCompare(oldW, m_contentWidth) || !qFuzzyCompare(oldH, m_contentHeight)) {
        QPointer<FontPreviewItem> self(this);
        QMetaObject::invokeMethod(this, [self]() { if (self && !self->m_destroying && self->window()) emit self->statusChanged(); }, Qt::QueuedConnection);
    }
    return true;
}

void FontPreviewItem::prefetchFaces(const QStringList &faceIds) {
    if (m_destroying || !g_core || faceIds.isEmpty() || width() < 12.0 || height() < 8.0 || !window()) return;
    const qreal dpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    const uint32_t quantW = quantizeW(width(), m_centerAlign), rgba = colorToRgbaU32(m_color);
    const QString text = m_text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : m_text;
    const uint64_t pGen = m_prefetchGen->fetch_add(1, std::memory_order_acq_rel) + 1;
    const int limit = qMin(faceIds.size(), 24);
    for (int i = 0; i < limit; ++i) {
        const QString &fid = faceIds.at(i);
        if (fid.isEmpty() || fid == m_faceId) continue;
        PreviewItemJob job{g_core, pGen, m_prefetchGen, fid, text, m_variation, m_features,
                           static_cast<float>(m_fontSize), static_cast<float>(dpr), quantW, rgba};
        previewPool().start(new PreviewTask(std::move(job)), -1);
    }
}

void FontPreviewItem::prefetchEntries(const QVariantList &entries) {
    if (m_destroying || !g_core || entries.isEmpty() || width() < 12.0 || height() < 8.0 || !window()) return;
    const qreal dpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    const uint32_t quantW = quantizeW(width(), m_centerAlign), rgba = colorToRgbaU32(m_color);
    const QString text = m_text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : m_text;
    const uint64_t pGen = m_prefetchGen->fetch_add(1, std::memory_order_acq_rel) + 1;
    const int limit = qMin(entries.size(), 24);
    for (int i = 0; i < limit; ++i) {
        const QVariantMap m = entries.at(i).toMap();
        const QString fid = m.value(QStringLiteral("faceId")).toString();
        const QString var = m.value(QStringLiteral("variation")).toString();
        if (fid.isEmpty() || (fid == m_faceId && var == m_variation)) continue;
        PreviewItemJob job{g_core, pGen, m_prefetchGen, fid, text, var, m_features,
                           static_cast<float>(m_fontSize), static_cast<float>(dpr), quantW, rgba};
        previewPool().start(new PreviewTask(std::move(job)), -1);
    }
}

void FontPreviewItem::scheduleRender() {
    if (m_destroying || !isComponentComplete() || m_schedulePending.exchange(true, std::memory_order_acq_rel)) return;
    QPointer<FontPreviewItem> self(this);
    QMetaObject::invokeMethod(this, [self]() { if (self && !self->m_destroying) self->dispatchRender(); }, Qt::QueuedConnection);
}

void FontPreviewItem::dispatchRender() {
    m_schedulePending.store(false, std::memory_order_release);
    if (m_destroying) return;
    if (!g_core || m_faceId.isEmpty() || width() < 12.0 || height() < 8.0 || !window()) {
        if (m_ready || !m_image.isNull() || m_loading) {
            m_gen->fetch_add(1, std::memory_order_acq_rel);
            m_image = QImage(); m_imageW = 0; m_imageH = 0; m_ready = false;
            m_baselineY = 0; m_imageDirty = true; m_loading = false;
            m_contentWidth = m_contentHeight = 0.0;
            if (window()) { emit statusChanged(); update(); }
        }
        return;
    }
    if (!window()->isVisible()) {
        // Hidden to tray: skip raster work & avoid retaining un-uploaded 4K CPU bitmaps.
        m_gen->fetch_add(1, std::memory_order_acq_rel);
        m_image = QImage();
        m_imageDirty = true;
        if (m_loading) { m_loading = false; emit statusChanged(); }
        return;
    }
    if (tryApplyCachedSync()) return;

    const qreal dpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    const uint32_t quantW = quantizeW(width(), m_centerAlign);
    m_lastQuantW = quantW; m_lastRequestedDpr = dpr;
    const uint64_t gen = m_gen->fetch_add(1, std::memory_order_acq_rel) + 1;
    if (!m_loading) { m_loading = true; emit statusChanged(); }

    PreviewItemJob job{g_core, gen, m_gen, m_faceId, m_text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : m_text,
                       m_variation, m_features, static_cast<float>(m_fontSize), static_cast<float>(dpr), quantW, colorToRgbaU32(m_color)};
    previewPool().start(new PreviewTask(std::move(job), QPointer<FontPreviewItem>(this),
        [this](uint64_t doneGen, QImage img, qreal usedDpr, int baselineY) { applyRendered(doneGen, std::move(img), usedDpr, baselineY); }));
}

void FontPreviewItem::applyRendered(uint64_t gen, QImage img, qreal dpr, int baselineY) {
    if (m_destroying || !window() || !m_gen || m_gen->load(std::memory_order_acquire) != gen) return;
    m_loading = false;
    if (!img.isNull() && window()->isVisible()) {
        m_ready = true; m_imageW = img.width(); m_imageH = img.height();
        m_image = std::move(img); m_imageDpr = dpr > 0.0 ? dpr : 1.0; m_baselineY = baselineY; m_imageDirty = true;
        m_contentWidth = static_cast<qreal>(m_imageW) / m_imageDpr;
        m_contentHeight = static_cast<qreal>(m_imageH) / m_imageDpr;
    } else if (img.isNull()) {
        // Clear any stale texture from a previously displayed (recycled) font face.
        m_ready = false; m_image = QImage(); m_imageW = 0; m_imageH = 0;
        m_baselineY = 0; m_imageDirty = true; m_contentWidth = 0.0; m_contentHeight = 0.0;
    }
    emit statusChanged(); update();
}

QSGNode *FontPreviewItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) {
    auto *node = static_cast<QSGSimpleTextureNode *>(oldNode);
    if (!window() || !m_ready || width() <= 0.0 || height() <= 0.0) { delete node; return nullptr; }
    const qreal winDpr = qBound(1.0, window()->effectiveDevicePixelRatio(), 4.0);
    if (std::abs(winDpr - m_lastRequestedDpr) > 0.01 && !m_schedulePending.load(std::memory_order_acquire)) scheduleRender();
    const bool needUpload = m_imageDirty || !node || !node->texture();
    if (needUpload) {
        if (m_image.isNull()) {
            // Scene graph texture was released (e.g. tray hide / context reset): re-fetch from cache or re-render.
            delete node;
            if (!m_schedulePending.load(std::memory_order_acquire)) scheduleRender();
            return nullptr;
        }
        if (!node) {
            node = new QSGSimpleTextureNode();
            node->setOwnsTexture(true); node->setFiltering(QSGTexture::Nearest);
        }
        QSGTexture *tex = window()->createTextureFromImage(m_image, QQuickWindow::TextureHasAlphaChannel);
        if (!tex) { delete node; return nullptr; }
        node->setTexture(tex); node->setFiltering(QSGTexture::Nearest);
        m_imageW = m_image.width(); m_imageH = m_image.height();
        m_imageDirty = false;
        m_image = QImage(); // Drop CPU pixel copy immediately after GPU texture upload.
    }

    const qreal srcPhysW = qMin(static_cast<qreal>(m_imageW), std::floor(width() * winDpr));
    const qreal srcPhysH = qMin(static_cast<qreal>(m_imageH), std::floor(height() * winDpr));
    if (srcPhysW <= 0.0 || srcPhysH <= 0.0) { delete node; return nullptr; }
    const qreal exactLogW = srcPhysW / winDpr, exactLogH = srcPhysH / winDpr;
    const qreal srcX = (m_centerAlign && m_imageW > srcPhysW) ? std::floor((m_imageW - srcPhysW) * 0.5) : 0.0;
    const qreal srcY = (m_imageH > srcPhysH) ? std::floor((m_imageH - srcPhysH) * 0.5) : 0.0;
    const QPointF sceneOrigin = mapToScene(QPointF(0.0, 0.0));
    const qreal targetLocalX = m_centerAlign ? (width() - exactLogW) * 0.5 : 0.0;
    qreal targetLocalY = (height() - exactLogH) * 0.5;
    if (m_baselineY > 0 && !m_centerAlign) {
        const qreal effBaselineLogY = (static_cast<qreal>(m_baselineY) - srcY) / winDpr;
        targetLocalY = qBound(0.0, height() * 0.5 + m_fontSize * 0.34 - effBaselineLogY, qMax(0.0, height() - exactLogH));
    }
    const qreal snappedX = std::round((sceneOrigin.x() + targetLocalX) * winDpr) / winDpr - sceneOrigin.x();
    const qreal snappedY = std::round((sceneOrigin.y() + targetLocalY) * winDpr) / winDpr - sceneOrigin.y();
    node->setRect(QRectF(snappedX, snappedY, exactLogW, exactLogH));
    node->setSourceRect(QRectF(srcX, srcY, srcPhysW, srcPhysH));
    return node;
}

} // namespace zfm
