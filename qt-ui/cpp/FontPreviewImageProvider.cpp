#include "FontPreviewImageProvider.h"

#include <QColor>
#include <QImage>
#include <QUrl>
#include <QUrlQuery>
#include <cstring>

namespace zfm {

namespace {

class PreviewResponse : public QQuickImageResponse {
public:
    PreviewResponse(const FontManagerCore *core,
                    QString faceId,
                    QString text,
                    float sizePx,
                    float dpr,
                    uint32_t maxWidthPx,
                    uint32_t colorRgba,
                    QString varSpec)
        : m_core(core),
          m_faceId(std::move(faceId)),
          m_text(std::move(text)),
          m_sizePx(sizePx),
          m_dpr(dpr),
          m_maxWidthPx(maxWidthPx),
          m_colorRgba(colorRgba),
          m_varSpec(std::move(varSpec)) {}

    void renderNow() {
        if (!m_core) {
            emit finished();
            return;
        }
        const std::string faceUtf8 = m_faceId.toStdString();
        const std::string textUtf8 = m_text.toStdString();
        const std::string varUtf8 = m_varSpec.toStdString();

        RasterImageDto dto = render_preview_rgba(
            *m_core,
            rust::Str(faceUtf8.data(), faceUtf8.size()),
            rust::Str(textUtf8.data(), textUtf8.size()),
            m_sizePx,
            m_dpr,
            m_maxWidthPx,
            m_colorRgba,
            rust::Str(varUtf8.data(), varUtf8.size()));

        if (dto.ok && dto.width > 0 && dto.height > 0 &&
            dto.rgba.size() == static_cast<size_t>(dto.width) * dto.height * 4) {
            QImage img(static_cast<int>(dto.width),
                       static_cast<int>(dto.height),
                       QImage::Format_RGBA8888_Premultiplied);
            std::memcpy(img.bits(), dto.rgba.data(), dto.rgba.size());
            img.setDevicePixelRatio(static_cast<qreal>(m_dpr));
            m_image = std::move(img);
        }
        emit finished();
    }

    QQuickTextureFactory *textureFactory() const override {
        return QQuickTextureFactory::textureFactoryForImage(m_image);
    }

private:
    const FontManagerCore *m_core;
    QString m_faceId;
    QString m_text;
    float m_sizePx;
    float m_dpr;
    uint32_t m_maxWidthPx;
    uint32_t m_colorRgba;
    QString m_varSpec;
    QImage m_image;
};

class PreviewTask : public QRunnable {
public:
    explicit PreviewTask(PreviewResponse *response) : m_response(response) {
        setAutoDelete(true);
    }
    void run() override { m_response->renderNow(); }

private:
    PreviewResponse *m_response;
};

uint32_t parseHexColorRgba(const QString &raw) {
    QColor c(raw.isEmpty() ? QStringLiteral("#e8e8e8") : raw);
    if (!c.isValid()) {
        c = QColor(232, 232, 232, 255);
    }
    return (static_cast<uint32_t>(c.red()) << 24) |
           (static_cast<uint32_t>(c.green()) << 16) |
           (static_cast<uint32_t>(c.blue()) << 8) |
           static_cast<uint32_t>(c.alpha());
}

} // namespace

FontPreviewImageProvider::FontPreviewImageProvider(const FontManagerCore *core)
    : m_core(core) {
    // Cap concurrency to 4-6 workers to keep scroll latency flat and memory predictable.
    const int threads = qBound(2, QThread::idealThreadCount() / 2, 6);
    m_pool.setMaxThreadCount(threads);
}

QQuickImageResponse *FontPreviewImageProvider::requestImageResponse(
    const QString &id,
    const QSize &requestedSize) {
    const int qPos = id.indexOf(QLatin1Char('?'));
    const QString faceId = QUrl::fromPercentEncoding(
        (qPos >= 0 ? id.left(qPos) : id).toUtf8());
    const QUrlQuery query(qPos >= 0 ? id.mid(qPos + 1) : QString());

    const QString text = QUrl::fromPercentEncoding(
        query.queryItemValue(QStringLiteral("text")).toUtf8());
    const float sizePx = qBound(8.0f, query.queryItemValue(QStringLiteral("size")).toFloat(), 144.0f);
    const float dpr = qBound(1.0f, query.queryItemValue(QStringLiteral("dpr")).toFloat(), 4.0f);
    uint32_t maxW = query.queryItemValue(QStringLiteral("w")).toUInt();
    if (maxW == 0 && requestedSize.width() > 0) {
        maxW = static_cast<uint32_t>(requestedSize.width());
    }
    if (maxW == 0) {
        maxW = 960;
    }
    const uint32_t colorRgba = parseHexColorRgba(
        QUrl::fromPercentEncoding(query.queryItemValue(QStringLiteral("color")).toUtf8()));
    const QString varSpec = QUrl::fromPercentEncoding(
        query.queryItemValue(QStringLiteral("var")).toUtf8());

    auto *response = new PreviewResponse(
        m_core,
        faceId,
        text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : text,
        sizePx > 0 ? sizePx : 32.0f,
        dpr > 0 ? dpr : 1.0f,
        maxW,
        colorRgba,
        varSpec);
    m_pool.start(new PreviewTask(response));
    return response;
}

} // namespace zfm
