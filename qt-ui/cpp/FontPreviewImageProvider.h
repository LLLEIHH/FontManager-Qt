#pragma once

#include <QQuickAsyncImageProvider>
#include <QQuickImageResponse>
#include <QRunnable>
#include <QThreadPool>

#include "fontmanager-ffi/src/lib.rs.h"

namespace zfm {

/**
 * Asynchronous 4K-aware font preview image provider backed by Rust `swash` rasterization.
 *
 * URL format:
 *   image://fontpreview/<faceId>?text=<utf8>&size=<px>&dpr=<f32>&w=<maxW>&color=<hex>&var=<axes>
 *
 * Renders on a bounded worker pool and reads from Rust's strictly byte-capped LRU cache,
 * guaranteeing instant memory reclamation when cards scroll out of view.
 */
class FontPreviewImageProvider : public QQuickAsyncImageProvider {
public:
    explicit FontPreviewImageProvider(const FontManagerCore *core);
    ~FontPreviewImageProvider() override;

    QQuickImageResponse *requestImageResponse(const QString &id,
                                              const QSize &requestedSize) override;

private:
    const FontManagerCore *m_core;
    QThreadPool m_pool;
};

} // namespace zfm
