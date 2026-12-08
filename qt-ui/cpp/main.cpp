#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTextStream>
#include <mutex>

#ifdef Q_OS_WIN
#include <windows.h>
#endif

#include "FontBackend.h"
#include "FontPreviewImageProvider.h"
#include "TrayAndHotkeyManager.h"
#include "WindowHelper.h"

namespace {

std::mutex g_logMutex;
QString g_logPath;

void appendLogLine(const QString &line) {
    std::lock_guard<std::mutex> lock(g_logMutex);
    if (g_logPath.isEmpty()) {
        return;
    }
    QFile f(g_logPath);
    if (f.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
        QTextStream ts(&f);
        ts << line << "\n";
        ts.flush();
    }
}

void qtLogHandler(QtMsgType type, const QMessageLogContext &ctx, const QString &msg) {
    if (type != QtCriticalMsg && type != QtFatalMsg && type != QtWarningMsg) {
        return;
    }
    const char *level = (type == QtFatalMsg) ? "FATAL" : (type == QtCriticalMsg ? "CRIT" : "WARN");
    appendLogLine(QStringLiteral("[%1] %2 (%3:%4)")
                      .arg(QString::fromLatin1(level),
                           msg,
                           ctx.file ? QString::fromUtf8(ctx.file) : QStringLiteral("?"),
                           QString::number(ctx.line)));
}

#ifdef Q_OS_WIN
QString formatAddr(void *addr) {
    HMODULE hMod = nullptr;
    if (::GetModuleHandleExA(
            GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            reinterpret_cast<LPCSTR>(addr),
            &hMod) &&
        hMod) {
        char modPath[MAX_PATH]{};
        ::GetModuleFileNameA(hMod, modPath, MAX_PATH);
        QString modName = QString::fromLocal8Bit(modPath).section('\\', -1);
        const quintptr offset =
            reinterpret_cast<quintptr>(addr) - reinterpret_cast<quintptr>(hMod);
        return QStringLiteral("%1+0x%2").arg(modName).arg(offset, 0, 16);
    }
    return QStringLiteral("0x%1").arg(reinterpret_cast<quintptr>(addr), 16, 16, QChar('0'));
}

LONG WINAPI unhandledExceptionFilter(EXCEPTION_POINTERS *ep) {
    appendLogLine(QStringLiteral("[CRASH] Exception 0x%1 at %2")
                      .arg(static_cast<qulonglong>(ep->ExceptionRecord->ExceptionCode), 8, 16, QChar('0'))
                      .arg(formatAddr(ep->ExceptionRecord->ExceptionAddress)));
    void *frames[32];
    const USHORT captured = ::CaptureStackBackTrace(0, 32, frames, nullptr);
    for (USHORT i = 0; i < captured; ++i) {
        appendLogLine(QStringLiteral("  #%1 %2").arg(i).arg(formatAddr(frames[i])));
    }
    return EXCEPTION_EXECUTE_HANDLER;
}
#endif

} // namespace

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
    app.setQuitOnLastWindowClosed(false);

    g_logPath = QDir::temp().filePath(QStringLiteral("FontManagerQt-crash.log"));
    qInstallMessageHandler(qtLogHandler);
#ifdef Q_OS_WIN
    ::SetUnhandledExceptionFilter(unhandledExceptionFilter);
#endif

    zfm::FontBackend backend;
    zfm::WindowHelper windowHelper;
    zfm::TrayAndHotkeyManager trayManager;

    QQmlApplicationEngine engine;
    engine.addImageProvider(
        QStringLiteral("fontpreview"),
        new zfm::FontPreviewImageProvider(backend.corePtr()));

    engine.rootContext()->setContextProperty(QStringLiteral("Backend"), &backend);
    engine.rootContext()->setContextProperty(QStringLiteral("WinHelper"), &windowHelper);
    engine.rootContext()->setContextProperty(QStringLiteral("TrayManager"), &trayManager);

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() {
            appendLogLine(QStringLiteral("[FATAL] QQmlApplicationEngine::objectCreationFailed"));
            QCoreApplication::exit(-1);
        },
        Qt::QueuedConnection);

    engine.loadFromModule(QStringLiteral("FontManager"), QStringLiteral("Main"));
    if (engine.rootObjects().isEmpty()) {
        appendLogLine(QStringLiteral("[FATAL] engine.rootObjects() is empty"));
        return -1;
    }

    backend.startScan();
    return app.exec();
}
