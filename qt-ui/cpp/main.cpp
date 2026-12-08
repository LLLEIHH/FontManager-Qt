#include <QDir>
#include <QFile>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTextStream>
#include <QtQml>
#include <mutex>

#ifdef Q_OS_WIN
#include <windows.h>
#endif

#include "FontBackend.h"
#include "FontPreviewImageProvider.h"
#include "FontPreviewItem.h"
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

void ensureMicrosoftYaHeiInFreeType() {
    // Under Qt's built-in FreeType fontengine (`windows:fontengine=freetype`), explicitly
    // load Microsoft YaHei font files from C:\Windows\Fonts if not already indexed so UI
    // text always renders via Qt's internal FreeType + HarfBuzz pipeline (never GDI/DirectWrite).
    const QStringList existing = QFontDatabase::families();
    bool hasYaHei = false;
    for (const QString &f : existing) {
        if (f.compare(QStringLiteral("Microsoft YaHei"), Qt::CaseInsensitive) == 0) {
            hasYaHei = true;
            break;
        }
    }
    if (!hasYaHei) {
        const QString winFonts = QStringLiteral("C:/Windows/Fonts/");
        const QStringList files = {
            winFonts + QStringLiteral("msyh.ttc"),
            winFonts + QStringLiteral("msyhbd.ttc"),
            winFonts + QStringLiteral("msyhl.ttc"),
        };
        for (const QString &p : files) {
            if (QFile::exists(p)) {
                QFontDatabase::addApplicationFont(p);
            }
        }
    }
}
#endif

} // namespace

int main(int argc, char *argv[]) {
#ifdef Q_OS_WIN
    // Single-instance guard: bring existing window to front instead of spawning duplicates.
    HANDLE singleMutex = ::CreateMutexW(nullptr, TRUE, L"Local\\FontManagerQt_SingleInstance_v2");
    if (singleMutex && ::GetLastError() == ERROR_ALREADY_EXISTS) {
        HWND existing = ::FindWindowW(nullptr, L"FontManager");
        if (existing) {
            ::ShowWindow(existing, SW_RESTORE);
            ::SetForegroundWindow(existing);
        }
        ::CloseHandle(singleMutex);
        return 0;
    }

    // Force Qt's built-in FreeType + HarfBuzz font engine instead of Windows GDI/DirectWrite
    // (immune to ClearType color fringing, DirectWrite blur, or third-party Windows hooks).
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM")) {
        qputenv("QT_QPA_PLATFORM", QByteArrayLiteral("windows:fontengine=freetype"));
    }
#endif

    // PassThrough preserves exact fractional HiDPI scaling (125% / 150% / 175% / 200%)
    // on 4K displays instead of rounding to coarse integer steps.
    QGuiApplication::setHighDpiScaleFactorRoundingPolicy(
        Qt::HighDpiScaleFactorRoundingPolicy::PassThrough);

    QQuickStyle::setStyle(QStringLiteral("Basic"));

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("FontManager"));
    app.setOrganizationName(QStringLiteral("IIEOzo"));
    app.setQuitOnLastWindowClosed(false);

#ifdef Q_OS_WIN
    ensureMicrosoftYaHeiInFreeType();
#endif

    // Configure Microsoft YaHei as the universal application UI font (excluding font previews)
    // using crisp grayscale FreeType antialiasing & vertical hinting.
    QFont uiFont(QStringLiteral("Microsoft YaHei"));
    uiFont.setPixelSize(13);
    uiFont.setStyleStrategy(static_cast<QFont::StyleStrategy>(
        QFont::PreferAntialias | QFont::NoSubpixelAntialias));
    uiFont.setHintingPreference(QFont::PreferVerticalHinting);
    app.setFont(uiFont);
    QFont::insertSubstitutions(
        QStringLiteral("Microsoft YaHei"),
        {QStringLiteral("Microsoft YaHei UI"), QStringLiteral("Segoe UI Symbol")});

    g_logPath = QDir::temp().filePath(QStringLiteral("FontManagerQt-crash.log"));
    qInstallMessageHandler(qtLogHandler);
#ifdef Q_OS_WIN
    ::SetUnhandledExceptionFilter(unhandledExceptionFilter);
#endif

    zfm::FontBackend backend;
    zfm::WindowHelper windowHelper;
    zfm::TrayAndHotkeyManager trayManager;

    // Select Qt Quick's built-in text rendering path (all backed by Qt's internal FreeType
    // engine, never Windows GDI/DirectWrite):
    // - "freetype" (default): NativeTextRendering on QWindowsFontDatabaseFT = exact 1:1 FreeType
    //   rasterized alpha masks (sharpest small 11-13px Microsoft YaHei CJK strokes).
    // - "curve": Qt 6.8 GPU quadratic Bezier curve shader (pure vector curves on GPU).
    // - "sdf": Qt 6 distance-field shader.
    const QString renderMode = backend.textRenderMode();
    if (renderMode == QStringLiteral("curve")) {
        QQuickWindow::setTextRenderType(QQuickWindow::CurveTextRendering);
    } else if (renderMode == QStringLiteral("sdf")) {
        QQuickWindow::setTextRenderType(QQuickWindow::QtTextRendering);
    } else {
        QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
    }

    // Bind custom 1:1 physical-pixel FontPreview QQuickItem to Rust core.
    zfm::FontPreviewItem::setCore(backend.corePtr());
    qmlRegisterType<zfm::FontPreviewItem>("FontManager", 2, 9, "FontPreview");

    // Sync persisted QuickBar global hotkey to Win32 RegisterHotKey.
    trayManager.setHotkey(backend.quickbarHotkey());
    QObject::connect(&backend, &zfm::FontBackend::settingsChanged, &trayManager, [&backend, &trayManager]() {
        if (trayManager.hotkeyLabel() != backend.quickbarHotkey()) {
            trayManager.setHotkey(backend.quickbarHotkey());
        }
    });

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
        zfm::FontPreviewItem::shutdownPool();
#ifdef Q_OS_WIN
        if (singleMutex) {
            ::CloseHandle(singleMutex);
        }
#endif
        return -1;
    }

    backend.startScan();

    // Handle CLI file open argument (e.g. double-clicking .P-FontManager / .S-FontManager / .ttf)
    const QStringList args = app.arguments();
    if (args.size() > 1 && QFile::exists(args.at(1))) {
        const QString fileArg = args.at(1);
        QMetaObject::invokeMethod(
            &backend,
            [&backend, fileArg]() { backend.openCliFile(fileArg); },
            Qt::QueuedConnection);
    }

    const int rc = app.exec();
    zfm::FontPreviewItem::shutdownPool();
    zfm::FontPreviewItem::setCore(nullptr);
#ifdef Q_OS_WIN
    if (singleMutex) {
        ::CloseHandle(singleMutex);
    }
#endif
    return rc;
}
