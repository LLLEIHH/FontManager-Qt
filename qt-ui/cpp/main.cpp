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
#include <shellapi.h>
#include <cstdio>
#include <cstring>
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
wchar_t g_crashLogPathW[MAX_PATH * 4]{};

struct WinMutexGuard {
    HANDLE h = nullptr;
    ~WinMutexGuard() { if (h) ::CloseHandle(h); }
};

void writeCrashBytes(HANDLE hFile, const char *s) {
    if (hFile == INVALID_HANDLE_VALUE || !s) return;
    DWORD written = 0;
    ::WriteFile(hFile, s, static_cast<DWORD>(std::strlen(s)), &written, nullptr);
}

void writeCrashAddr(HANDLE hFile, void *addr) {
    char buf[MAX_PATH + 64]{};
    HMODULE hMod = nullptr;
    if (::GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCSTR>(addr), &hMod) && hMod) {
        char modPath[MAX_PATH]{};
        ::GetModuleFileNameA(hMod, modPath, MAX_PATH);
        const char *base = std::strrchr(modPath, '\\');
        const char *name = base ? (base + 1) : modPath;
        const unsigned long long off = static_cast<unsigned long long>(reinterpret_cast<uintptr_t>(addr) - reinterpret_cast<uintptr_t>(hMod));
        std::snprintf(buf, sizeof(buf), "%s+0x%llx", name, off);
    } else {
        std::snprintf(buf, sizeof(buf), "0x%016llx", static_cast<unsigned long long>(reinterpret_cast<uintptr_t>(addr)));
    }
    writeCrashBytes(hFile, buf);
}

// Strictly heap-free and lock-free SEH crash handler so corrupted heap or g_logMutex never deadlocks.
LONG WINAPI unhandledExceptionFilter(EXCEPTION_POINTERS *ep) {
    if (g_crashLogPathW[0] != L'\0' && ep && ep->ExceptionRecord) {
        HANDLE hFile = ::CreateFileW(g_crashLogPathW, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                     nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hFile != INVALID_HANDLE_VALUE) {
            char hdr[128]{};
            std::snprintf(hdr, sizeof(hdr), "[CRASH] Exception 0x%08lx at ", ep->ExceptionRecord->ExceptionCode);
            writeCrashBytes(hFile, hdr);
            writeCrashAddr(hFile, ep->ExceptionRecord->ExceptionAddress);
            writeCrashBytes(hFile, "\r\n");
            void *frames[32]{};
            const USHORT n = ::CaptureStackBackTrace(0, 32, frames, nullptr);
            for (USHORT i = 0; i < n; ++i) {
                char idx[24]{};
                std::snprintf(idx, sizeof(idx), "  #%u ", static_cast<unsigned>(i));
                writeCrashBytes(hFile, idx);
                writeCrashAddr(hFile, frames[i]);
                writeCrashBytes(hFile, "\r\n");
            }
            ::CloseHandle(hFile);
        }
    }
    return EXCEPTION_EXECUTE_HANDLER;
}

void wakeExistingInstance() {
    constexpr ULONG_PTR kWakeMagic = 0x5A464D31u;
    std::wstring cliArg;
    int wargc = 0;
    if (LPWSTR *wargv = ::CommandLineToArgvW(::GetCommandLineW(), &wargc)) {
        if (wargc > 1 && wargv[1] && wargv[1][0] != L'\0') cliArg = wargv[1];
        ::LocalFree(wargv);
    }
    if (HWND tray = ::FindWindowW(L"FontManagerQtTrayHostWnd", nullptr)) {
        COPYDATASTRUCT cds{};
        cds.dwData = kWakeMagic;
        if (!cliArg.empty()) {
            cds.lpData = const_cast<wchar_t *>(cliArg.c_str());
            cds.cbData = static_cast<DWORD>((cliArg.size() + 1) * sizeof(wchar_t));
        }
        ::SendMessageTimeoutW(tray, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&cds), SMTO_ABORTIFHUNG, 2000, nullptr);
        return;
    }
    if (HWND ex = ::FindWindowW(nullptr, L"FontManager")) {
        if (::IsIconic(ex)) ::ShowWindow(ex, SW_RESTORE);
        else ::ShowWindow(ex, SW_SHOW);
        ::SetForegroundWindow(ex);
    }
}

void ensureUiFontsInFreeType() {
    bool hasYaHei = false;
    bool hasConsolas = false;
    for (const QString &f : QFontDatabase::families()) {
        if (f.compare(QStringLiteral("Microsoft YaHei"), Qt::CaseInsensitive) == 0) hasYaHei = true;
        else if (f.compare(QStringLiteral("Consolas"), Qt::CaseInsensitive) == 0) hasConsolas = true;
    }
    if (!hasYaHei) {
        for (const char *name : {"msyh.ttc", "msyhbd.ttc", "msyhl.ttc"}) {
            const QString p = QStringLiteral("C:/Windows/Fonts/") + QString::fromLatin1(name);
            if (QFile::exists(p)) QFontDatabase::addApplicationFont(p);
        }
    }
    if (!hasConsolas) {
        for (const char *name : {"consola.ttf", "consolab.ttf"}) {
            const QString p = QStringLiteral("C:/Windows/Fonts/") + QString::fromLatin1(name);
            if (QFile::exists(p)) QFontDatabase::addApplicationFont(p);
        }
    }
}
#endif

} // namespace

int main(int argc, char *argv[]) {
#ifdef Q_OS_WIN
    WinMutexGuard singleMutex{::CreateMutexW(nullptr, TRUE, L"Local\\FontManagerQt_SingleInstance_v2")};
    if (singleMutex.h && ::GetLastError() == ERROR_ALREADY_EXISTS) {
        wakeExistingInstance();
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
    ensureUiFontsInFreeType();
#endif

    QFont uiFont(QStringLiteral("Microsoft YaHei"));
    uiFont.setPixelSize(13);
    uiFont.setStyleStrategy(static_cast<QFont::StyleStrategy>(QFont::PreferAntialias | QFont::NoSubpixelAntialias));
    uiFont.setHintingPreference(QFont::PreferVerticalHinting);
    app.setFont(uiFont);
    QFont::insertSubstitutions(QStringLiteral("Microsoft YaHei"), {QStringLiteral("Microsoft YaHei UI"), QStringLiteral("Segoe UI Symbol")});
    QFont::insertSubstitutions(QStringLiteral("Consolas"), {QStringLiteral("Cascadia Mono"), QStringLiteral("Microsoft YaHei"), QStringLiteral("Segoe UI Symbol")});

    g_logPath = QDir::temp().filePath(QStringLiteral("FontManagerQt-crash.log"));
#ifdef Q_OS_WIN
    {
        const std::wstring lp = QDir::toNativeSeparators(g_logPath).toStdWString();
        ::wcsncpy_s(g_crashLogPathW, lp.c_str(), _TRUNCATE);
    }
#endif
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

    auto syncTrayLocale = [&]() {
        trayManager.updateTrayStrings(
            backend.trKey(QStringLiteral("qt.tray.tip"), QStringLiteral("FontManager ({hotkey} 速览选字)")),
            backend.trKey(QStringLiteral("qt.tray.show"), QStringLiteral("显示主窗口 FontManager")),
            backend.trKey(QStringLiteral("qt.tray.quickbar"), QStringLiteral("速览选字浮窗 ({hotkey})")),
            backend.trKey(QStringLiteral("qt.tray.rescan"), QStringLiteral("重新扫描字体库")),
            backend.trKey(QStringLiteral("qt.tray.trim"), QStringLiteral("释放缓存与显存")),
            backend.trKey(QStringLiteral("qt.tray.quit"), QStringLiteral("退出 FontManager")));
    };
    syncTrayLocale();
    QObject::connect(&backend, &zfm::FontBackend::localeChanged, &trayManager, syncTrayLocale);

    trayManager.setHotkey(backend.quickbarHotkey());
    QObject::connect(&backend, &zfm::FontBackend::settingsChanged, &trayManager, [&]() {
        const QString want = backend.quickbarHotkey();
        if (trayManager.hotkeyLabel() != want) {
            const bool ok = trayManager.setHotkey(want);
            backend.notifyHotkeyResult(want, ok, trayManager.hotkeyLabel());
        }
    });
    QObject::connect(&trayManager, &zfm::TrayAndHotkeyManager::openCliFileRequested, &backend, &zfm::FontBackend::openCliFile);

    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("lucide"), new zfm::IconImageProvider());
    engine.rootContext()->setContextProperty(QStringLiteral("Backend"), &backend);
    engine.rootContext()->setContextProperty(QStringLiteral("WinHelper"), &windowHelper);
    engine.rootContext()->setContextProperty(QStringLiteral("TrayManager"), &trayManager);

    if (QObject *themeObj = engine.singletonInstance<QObject *>(QStringLiteral("FontManager"), QStringLiteral("Theme"))) {
        auto syncThemeLocale = [themeObj, &backend]() {
            themeObj->setProperty("localeCode", backend.locale());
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
    return rc;
}
