#include <QDir>
#include <QFile>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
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
#include "FontPreviewItem.h"
#include "IconImageProvider.h"
#include "TrayAndHotkeyManager.h"
#include "WindowHelper.h"

namespace {

std::mutex g_logMutex;
QString g_logPath;

void appendLogLine(const QString &line) {
    std::lock_guard<std::mutex> lock(g_logMutex);
    if (g_logPath.isEmpty()) return;
    QFile f(g_logPath);
    if (f.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) { QTextStream ts(&f); ts << line << "\n"; ts.flush(); }
}

void qtLogHandler(QtMsgType type, const QMessageLogContext &ctx, const QString &msg) {
    if (type != QtCriticalMsg && type != QtFatalMsg && type != QtWarningMsg) return;
    const char *lvl = (type == QtFatalMsg) ? "FATAL" : (type == QtCriticalMsg ? "CRIT" : "WARN");
    appendLogLine(QStringLiteral("[%1] %2 (%3:%4)").arg(QString::fromLatin1(lvl), msg, ctx.file ? QString::fromUtf8(ctx.file) : QStringLiteral("?"), QString::number(ctx.line)));
}

#ifdef Q_OS_WIN
QString formatAddr(void *addr) {
    HMODULE hMod = nullptr;
    if (::GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCSTR>(addr), &hMod) && hMod) {
        char modPath[MAX_PATH]{}; ::GetModuleFileNameA(hMod, modPath, MAX_PATH);
        return QStringLiteral("%1+0x%2").arg(QString::fromLocal8Bit(modPath).section('\\', -1)).arg(reinterpret_cast<quintptr>(addr) - reinterpret_cast<quintptr>(hMod), 0, 16);
    }
    return QStringLiteral("0x%1").arg(reinterpret_cast<quintptr>(addr), 16, 16, QChar('0'));
}

LONG WINAPI unhandledExceptionFilter(EXCEPTION_POINTERS *ep) {
    appendLogLine(QStringLiteral("[CRASH] Exception 0x%1 at %2").arg(static_cast<qulonglong>(ep->ExceptionRecord->ExceptionCode), 8, 16, QChar('0')).arg(formatAddr(ep->ExceptionRecord->ExceptionAddress)));
    void *frames[32];
    const USHORT n = ::CaptureStackBackTrace(0, 32, frames, nullptr);
    for (USHORT i = 0; i < n; ++i) appendLogLine(QStringLiteral("  #%1 %2").arg(i).arg(formatAddr(frames[i])));
    return EXCEPTION_EXECUTE_HANDLER;
}

void ensureMicrosoftYaHeiInFreeType() {
    for (const QString &f : QFontDatabase::families())
        if (f.compare(QStringLiteral("Microsoft YaHei"), Qt::CaseInsensitive) == 0) return;
    for (const char *name : {"msyh.ttc", "msyhbd.ttc", "msyhl.ttc"}) {
        const QString p = QStringLiteral("C:/Windows/Fonts/") + QString::fromLatin1(name);
        if (QFile::exists(p)) QFontDatabase::addApplicationFont(p);
    }
}
#endif

} // namespace

int main(int argc, char *argv[]) {
#ifdef Q_OS_WIN
    HANDLE singleMutex = ::CreateMutexW(nullptr, TRUE, L"Local\\FontManagerQt_SingleInstance_v2");
    if (singleMutex && ::GetLastError() == ERROR_ALREADY_EXISTS) {
        if (HWND ex = ::FindWindowW(nullptr, L"FontManager")) { ::ShowWindow(ex, SW_RESTORE); ::SetForegroundWindow(ex); }
        ::CloseHandle(singleMutex);
        return 0;
    }
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORM")) qputenv("QT_QPA_PLATFORM", QByteArrayLiteral("windows:fontengine=freetype"));
#endif

    QGuiApplication::setHighDpiScaleFactorRoundingPolicy(Qt::HighDpiScaleFactorRoundingPolicy::PassThrough);
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("FontManager"));
    app.setOrganizationName(QStringLiteral("IIEOzo"));
    app.setWindowIcon(QIcon(QStringLiteral(":/qt/qml/FontManager/resources/app-icon.png")));
    app.setQuitOnLastWindowClosed(false);

#ifdef Q_OS_WIN
    ensureMicrosoftYaHeiInFreeType();
#endif

    QFont uiFont(QStringLiteral("Microsoft YaHei"));
    uiFont.setPixelSize(13);
    uiFont.setStyleStrategy(static_cast<QFont::StyleStrategy>(QFont::PreferAntialias | QFont::NoSubpixelAntialias));
    uiFont.setHintingPreference(QFont::PreferVerticalHinting);
    app.setFont(uiFont);
    QFont::insertSubstitutions(QStringLiteral("Microsoft YaHei"), {QStringLiteral("Microsoft YaHei UI"), QStringLiteral("Segoe UI Symbol")});

    g_logPath = QDir::temp().filePath(QStringLiteral("FontManagerQt-crash.log"));
    qInstallMessageHandler(qtLogHandler);
#ifdef Q_OS_WIN
    ::SetUnhandledExceptionFilter(unhandledExceptionFilter);
#endif

    zfm::FontBackend backend;
    zfm::WindowHelper windowHelper;
    zfm::TrayAndHotkeyManager trayManager;

    QObject::connect(&app, &QCoreApplication::aboutToQuit, &backend, &zfm::FontBackend::applyPendingUpdateOnExit);

    const QString rm = backend.textRenderMode();
    QQuickWindow::setTextRenderType(rm == QStringLiteral("curve") ? QQuickWindow::CurveTextRendering
        : rm == QStringLiteral("sdf") ? QQuickWindow::QtTextRendering : QQuickWindow::NativeTextRendering);

    zfm::FontPreviewItem::setCore(backend.corePtr());
    qmlRegisterType<zfm::FontPreviewItem>("FontManager", 2, 9, "FontPreview");

    trayManager.setHotkey(backend.quickbarHotkey());
    QObject::connect(&backend, &zfm::FontBackend::settingsChanged, &trayManager, [&]() {
        if (trayManager.hotkeyLabel() != backend.quickbarHotkey()) trayManager.setHotkey(backend.quickbarHotkey());
    });

    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("lucide"), new zfm::IconImageProvider());
    engine.rootContext()->setContextProperty(QStringLiteral("Backend"), &backend);
    engine.rootContext()->setContextProperty(QStringLiteral("WinHelper"), &windowHelper);
    engine.rootContext()->setContextProperty(QStringLiteral("TrayManager"), &trayManager);

    if (QObject *themeObj = engine.singletonInstance<QObject *>(QStringLiteral("FontManager"), QStringLiteral("Theme"))) {
        auto syncThemeLocale = [themeObj, &backend]() {
            themeObj->setProperty("localeMap", backend.localeStrings());
            themeObj->setProperty("localeRev", backend.localeRev());
        };
        syncThemeLocale();
        QObject::connect(&backend, &zfm::FontBackend::localeChanged, themeObj, syncThemeLocale);
    }

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, []() {
        appendLogLine(QStringLiteral("[FATAL] QQmlApplicationEngine::objectCreationFailed"));
        QCoreApplication::exit(-1);
    }, Qt::QueuedConnection);

    engine.loadFromModule(QStringLiteral("FontManager"), QStringLiteral("Main"));
    if (engine.rootObjects().isEmpty()) {
        appendLogLine(QStringLiteral("[FATAL] engine.rootObjects() is empty"));
        zfm::FontPreviewItem::shutdownPool();
#ifdef Q_OS_WIN
        if (singleMutex) ::CloseHandle(singleMutex);
#endif
        return -1;
    }

    backend.startScan();
    const QStringList args = app.arguments();
    if (args.size() > 1 && QFile::exists(args.at(1))) {
        const QString fileArg = args.at(1);
        QMetaObject::invokeMethod(&backend, [&backend, fileArg]() { backend.openCliFile(fileArg); }, Qt::QueuedConnection);
    }

    const int rc = app.exec();
    zfm::FontPreviewItem::shutdownPool();
    zfm::FontPreviewItem::setCore(nullptr);
#ifdef Q_OS_WIN
    if (singleMutex) ::CloseHandle(singleMutex);
#endif
    return rc;
}
