#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>

#include "FontBackend.h"
#include "FontPreviewImageProvider.h"
#include "WindowHelper.h"

int main(int argc, char *argv[]) {
    // PassThrough preserves exact fractional HiDPI scaling (125% / 150% / 175% / 200%)
    // on 4K displays instead of rounding to coarse integer steps.
    QGuiApplication::setHighDpiScaleFactorRoundingPolicy(
        Qt::HighDpiScaleFactorRoundingPolicy::PassThrough);

    // NativeTextRendering uses DirectWrite on Windows / CoreText on macOS for
    // crisp small UI typography at 4K without distance-field blur.
    QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("FontManager"));
    app.setOrganizationName(QStringLiteral("IIEOzo"));

    zfm::FontBackend backend;
    zfm::WindowHelper windowHelper;

    QQmlApplicationEngine engine;
    // Ownership of the image provider transfers to QQmlEngine.
    engine.addImageProvider(
        QStringLiteral("fontpreview"),
        new zfm::FontPreviewImageProvider(backend.corePtr()));

    engine.rootContext()->setContextProperty(QStringLiteral("Backend"), &backend);
    engine.rootContext()->setContextProperty(QStringLiteral("WinHelper"), &windowHelper);

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);

    engine.loadFromModule(QStringLiteral("FontManager"), QStringLiteral("Main"));
    if (engine.rootObjects().isEmpty()) {
        return -1;
    }

    // Kick off non-blocking font library scan immediately after UI shell is live.
    backend.startScan();
    return app.exec();
}
