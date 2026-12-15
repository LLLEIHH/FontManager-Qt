#pragma once

#include <QColor>
#include <QImage>
#include <QMetaObject>
#include <QQuickItem>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <atomic>
#include <cstdint>
#include <memory>

#include "fontmanager-ffi/src/lib.rs.h"

namespace zfm {

/**
 * Crisp 1:1 physical-pixel font preview Scene Graph item backed by Rust `swash`.
 *
 * Bypasses QML `Image` / `QQuickTextureFactory` DPR rounding & bilinear blur by uploading
 * the exact physical-resolution RGBA8888 bitmap straight to a `QSGSimpleTextureNode`
 * with `QSGTexture::Nearest` filtering and physical-pixel origin snapping.
 */
class FontPreviewItem : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QString faceId READ faceId WRITE setFaceId NOTIFY paramsChanged)
    Q_PROPERTY(QString text READ text WRITE setText NOTIFY paramsChanged)
    Q_PROPERTY(qreal fontSize READ fontSize WRITE setFontSize NOTIFY paramsChanged)
    Q_PROPERTY(QColor color READ color WRITE setColor NOTIFY paramsChanged)
    Q_PROPERTY(QString variation READ variation WRITE setVariation NOTIFY paramsChanged)
    Q_PROPERTY(QString features READ features WRITE setFeatures NOTIFY paramsChanged)
    Q_PROPERTY(bool centerAlign READ centerAlign WRITE setCenterAlign NOTIFY paramsChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY statusChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY statusChanged)
    Q_PROPERTY(qreal contentWidth READ contentWidth NOTIFY statusChanged)
    Q_PROPERTY(qreal contentHeight READ contentHeight NOTIFY statusChanged)

public:
    explicit FontPreviewItem(QQuickItem *parent = nullptr);
    ~FontPreviewItem() override;

    static void setCore(const FontManagerCore *core);
    static void shutdownPool();

    QString faceId() const { return m_faceId; }
    void setFaceId(const QString &id);

    QString text() const { return m_text; }
    void setText(const QString &t);

    qreal fontSize() const { return m_fontSize; }
    void setFontSize(qreal px);

    QColor color() const { return m_color; }
    void setColor(const QColor &c);

    QString variation() const { return m_variation; }
    void setVariation(const QString &v);

    QString features() const { return m_features; }
    void setFeatures(const QString &f);

    bool centerAlign() const { return m_centerAlign; }
    void setCenterAlign(bool center);

    bool loading() const { return m_loading; }
    bool ready() const { return m_ready; }
    qreal contentWidth() const { return m_contentWidth; }
    qreal contentHeight() const { return m_contentHeight; }

    // Pre-warm the Rust preview cache in the background for a family's expanded styles
    // so hovering across weights hits the synchronous 0ms fast-path without flicker or lag.
    Q_INVOKABLE void prefetchFaces(const QStringList &faceIds);
    // Pre-warm arbitrary `{faceId, variation}` pairs (for VF built-in preset weights).
    Q_INVOKABLE void prefetchEntries(const QVariantList &entries);

signals:
    void paramsChanged();
    void statusChanged();

protected:
    void componentComplete() override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    void itemChange(ItemChange change, const ItemChangeData &value) override;
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;

private:
    bool tryApplyCachedSync();
    void scheduleRender();
    void dispatchRender();
    void applyRendered(uint64_t gen, QImage img, qreal dpr, int baselineY);

    QString m_faceId;
    QString m_text;
    qreal m_fontSize = 32.0;
    QColor m_color = QColor(232, 232, 232, 255);
    QString m_variation;
    QString m_features;
    bool m_centerAlign = false;

    std::shared_ptr<std::atomic<uint64_t>> m_gen;
    std::shared_ptr<std::atomic<uint64_t>> m_prefetchGen;
    std::atomic<bool> m_schedulePending{false};
    bool m_destroying = false;
    bool m_loading = false;
    uint32_t m_lastQuantW = 0;
    qreal m_lastRequestedDpr = 0.0;

    QImage m_image;
    int m_imageW = 0;
    int m_imageH = 0;
    bool m_ready = false;
    qreal m_imageDpr = 1.0;
    int m_baselineY = 0;
    bool m_imageDirty = false;
    qreal m_contentWidth = 0.0;
    qreal m_contentHeight = 0.0;

    QMetaObject::Connection m_screenConn;
    QMetaObject::Connection m_visibleConn;
};

} // namespace zfm
