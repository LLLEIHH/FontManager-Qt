#pragma once

#include <QImage>
#include <QQuickImageProvider>
#include <QString>

namespace zfm {

/**
 * High-performance C++ SVG icon provider for Lucide + custom Titlebar glyphs.
 *
 * Replaces dynamic QML `data:image/svg+xml` string concatenation & URL encoding
 * with compact `image://lucide/<name>/<fg>/<bg>/<filled>/<sw10>` URIs backed by
 * a thread-safe, strictly byte-bounded QCache (4 MB cap) rendered via QtSvg.
 */
class IconImageProvider final : public QQuickImageProvider {
public:
    IconImageProvider();
    ~IconImageProvider() override = default;

    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

    static void clearCache();
};

} // namespace zfm
