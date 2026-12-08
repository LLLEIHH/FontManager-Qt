#include "FontPreviewImageProvider.h"

#include <QColor>
#include <QImage>
#include <QMetaObject>
#include <QPointer>
#include <QThread>
#include <QUrl>
#include <QUrlQuery>
#include <atomic>
#include <cstring>
#include <memory>
#include <mutex>

namespace zfm {

namespace {

struct PreviewJobParams {
    const FontManagerCore *core = nullptr;
    QString faceId;
    QString text;
    float sizePx = 32.0f;
    float dpr = 1.0f;
    uint32_t maxWidthPx = 960;
    uint32_t colorRgba = 0xe8e8e8ffu;
    QString varSpec;
    std::shared_ptr<std::atomic<bool>> cancelled;
};

class PreviewResponse : public QQuickImageResponse {
public:
    explicit PreviewResponse(std::shared_ptr<std::atomic<bool>> cancelled)
        : m_cancelled(std::move(cancelled)) {}

    ~PreviewResponse() override {
        if (m_cancelled) {
            m_cancelled->store(true, std::memory_order_release);
        }
    }

    void cancel() override {
        if (m_cancelled) {
            m_cancelled->store(true, std::memory_order_release);
        }
        finishOnce();
    }

    void completeWithImage(QImage img) {
        if (m_cancelled && m_cancelled->load(std::memory_order_acquire)) {
            return;
        }
        {
            std::lock_guard<std::mutex> lock(m_imgMutex);
            m_image = std::move(img);
        }
        finishOnce();
    }

    QQuickTextureFactory *textureFactory() const override {
        std::lock_guard<std::mutex> lock(m_imgMutex);
        if (m_image.isNull()) {
            return nullptr;
        }
        return QQuickTextureFactory::textureFactoryForImage(m_image);
    }

private:
    void finishOnce() {
        bool expected = false;
        if (m_finished.compare_exchange_strong(expected, true, std::memory_order_acq_rel)) {
            emit finished();
        }
    }

    std::shared_ptr<std::atomic<bool>> m_cancelled;
    std::atomic<bool> m_finished{false};
    mutable std::mutex m_imgMutex;
    QImage m_image;
};

class PreviewTask : public QRunnable {
public:
    PreviewTask(QPointer<PreviewResponse> response, PreviewJobParams params)
        : m_response(std::move(response)), m_params(std::move(params)) {
        setAutoDelete(true);
    }

    void run() override {
        if (!m_params.core || !m_params.cancelled ||
            m_params.cancelled->load(std::memory_order_acquire)) {
            return;
        }

        const std::string faceUtf8 = m_params.faceId.toStdString();
        const std::string textUtf8 = m_params.text.toStdString();
        const std::string varUtf8 = m_params.varSpec.toStdString();

        RasterImageDto dto = render_preview_rgba(
            *m_params.core,
            rust::Str(faceUtf8.data(), faceUtf8.size()),
            rust::Str(textUtf8.data(), textUtf8.size()),
            m_params.sizePx,
            m_params.dpr,
            m_params.maxWidthPx,
            m_params.colorRgba,
            rust::Str(varUtf8.data(), varUtf8.size()),
            rust::Str("", 0));

        if (m_params.cancelled->load(std::memory_order_acquire)) {
            return;
        }

        QImage img;
        if (dto.ok && dto.width > 0 && dto.height > 0 &&
            dto.rgba.size() == static_cast<size_t>(dto.width) * dto.height * 4) {
            QImage rendered(static_cast<int>(dto.width),
                            static_cast<int>(dto.height),
                            QImage::Format_RGBA8888_Premultiplied);
            std::memcpy(rendered.bits(), dto.rgba.data(), dto.rgba.size());
            rendered.setDevicePixelRatio(static_cast<qreal>(m_params.dpr));
            img = std::move(rendered);
        }

        QPointer<PreviewResponse> resp = m_response;
        if (!resp) {
            return;
        }
        QMetaObject::invokeMethod(
            resp.data(),
            [resp, img = std::move(img)]() mutable {
                if (resp) {
                    resp->completeWithImage(std::move(img));
                }
            },
            Qt::QueuedConnection);
    }

private:
    QPointer<PreviewResponse> m_response;
    PreviewJobParams m_params;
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
    // Keep worker count tight (2..3) so simultaneous CJK .ttc font reads never spike RSS.
    const int threads = qBound(2, QThread::idealThreadCount() / 4, 3);
    m_pool.setMaxThreadCount(threads);
}

FontPreviewImageProvider::~FontPreviewImageProvider() {
    m_pool.clear();
    m_pool.waitForDone();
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

    auto cancelled = std::make_shared<std::atomic<bool>>(false);
    auto *response = new PreviewResponse(cancelled);

    PreviewJobParams params;
    params.core = m_core;
    params.faceId = faceId;
    params.text = text.isEmpty() ? QStringLiteral("永和九年 FontManager 0123") : text;
    params.sizePx = sizePx > 0 ? sizePx : 32.0f;
    params.dpr = dpr > 0 ? dpr : 1.0f;
    params.maxWidthPx = maxW;
    params.colorRgba = colorRgba;
    params.varSpec = varSpec;
    params.cancelled = std::move(cancelled);

    m_pool.start(new PreviewTask(QPointer<PreviewResponse>(response), std::move(params)));
    return response;
}

} // namespace zfm
