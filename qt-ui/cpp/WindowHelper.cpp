#include "WindowHelper.h"

#include <QCursor>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QScreen>
#include <QUrl>
#include <QtMath>

#ifdef Q_OS_WIN
#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <shobjidl.h>
#endif

namespace zfm {

WindowHelper::WindowHelper(QObject *parent) : QObject(parent) {}

void WindowHelper::applyNativeChrome(QQuickWindow *window, bool dark, bool micaEnabled) {
    if (!window) {
        return;
    }
#ifdef Q_OS_WIN
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd) {
        return;
    }

    // DWMWA_USE_IMMERSIVE_DARK_MODE (20)
    const DWORD darkAttr = 20;
    const BOOL darkValue = dark ? TRUE : FALSE;
    ::DwmSetWindowAttribute(hwnd, darkAttr, &darkValue, sizeof(darkValue));

    // DWMWA_WINDOW_CORNER_PREFERENCE (33) -> DWMWCP_ROUND (2) on Win11
    const DWORD cornerAttr = 33;
    const DWORD cornerRound = 2;
    ::DwmSetWindowAttribute(hwnd, cornerAttr, &cornerRound, sizeof(cornerRound));

    // DWMWA_SYSTEMBACKDROP_TYPE (38): 2 = MainWindow (Mica), 1 = None
    // Offloads translucency directly to Windows DWM instead of expensive 4K CSS blur().
    const DWORD backdropAttr = 38;
    const DWORD backdropType = micaEnabled ? 2 : 1;
    ::DwmSetWindowAttribute(hwnd, backdropAttr, &backdropType, sizeof(backdropType));
#else
    Q_UNUSED(dark);
    Q_UNUSED(micaEnabled);
#endif
}

void WindowHelper::applyFrameGlow(QQuickWindow *window, const QString &glowKey, bool dark) {
    if (!window) {
        return;
    }
#ifdef Q_OS_WIN
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd) {
        return;
    }
    // DWMWA_BORDER_COLOR (34): COLORREF (0x00BBGGRR), DWMWA_COLOR_NONE (0xFFFFFFFE), or DEFAULT (0xFFFFFFFF)
    const DWORD borderAttr = 34;
    DWORD colorRef = 0xFFFFFFFFu;
    const QString k = glowKey.trimmed().toLower();
    if (k == QStringLiteral("none")) {
        colorRef = 0xFFFFFFFEu; // DWMWA_COLOR_NONE
    } else if (k == QStringLiteral("accent") || k == QStringLiteral("blue")) {
        colorRef = dark ? RGB(76, 141, 255) : RGB(37, 99, 235);
    } else if (k == QStringLiteral("#141412")) {
        colorRef = RGB(20, 20, 18);
    } else if (k == QStringLiteral("#ffffff")) {
        colorRef = RGB(255, 255, 255);
    } else if (k == QStringLiteral("#8a8a86") || k == QStringLiteral("subtle") || k == QStringLiteral("silver")) {
        colorRef = RGB(138, 138, 134);
    } else if (k.startsWith(QLatin1Char('#')) && k.size() == 7) {
        bool okR = false, okG = false, okB = false;
        const int r = k.mid(1, 2).toInt(&okR, 16);
        const int g = k.mid(3, 2).toInt(&okG, 16);
        const int b = k.mid(5, 2).toInt(&okB, 16);
        if (okR && okG && okB) {
            colorRef = RGB(r, g, b);
        }
    } else if (k == QStringLiteral("green")) {
        colorRef = RGB(74, 222, 128);
    } else if (k == QStringLiteral("amber")) {
        colorRef = RGB(251, 191, 36);
    } else if (k == QStringLiteral("violet")) {
        colorRef = RGB(167, 139, 250);
    } else if (k == QStringLiteral("rose") || k == QStringLiteral("red")) {
        colorRef = RGB(244, 63, 94);
    }
    ::DwmSetWindowAttribute(hwnd, borderAttr, &colorRef, sizeof(colorRef));
#else
    Q_UNUSED(glowKey);
    Q_UNUSED(dark);
#endif
}

bool WindowHelper::isSystemDarkTheme() const {
#ifdef Q_OS_WIN
    HKEY hKey = nullptr;
    if (::RegOpenKeyExW(
            HKEY_CURRENT_USER,
            L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
            0,
            KEY_READ,
            &hKey) == ERROR_SUCCESS) {
        DWORD val = 0;
        DWORD sz = sizeof(val);
        const LONG rc = ::RegQueryValueExW(
            hKey, L"AppsUseLightTheme", nullptr, nullptr, reinterpret_cast<LPBYTE>(&val), &sz);
        ::RegCloseKey(hKey);
        if (rc == ERROR_SUCCESS) {
            return val == 0;
        }
    }
#endif
    return true;
}

void WindowHelper::openLocalFile(const QString &path) const {
    if (path.isEmpty()) {
        return;
    }
    const QFileInfo fi(path);
    if (!fi.exists()) {
        return;
    }
#ifdef Q_OS_WIN
    const std::wstring wpath = QDir::toNativeSeparators(fi.absoluteFilePath()).toStdWString();
    ::ShellExecuteW(nullptr, L"open", wpath.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
#else
    QDesktopServices::openUrl(QUrl::fromLocalFile(fi.absoluteFilePath()));
#endif
}

double WindowHelper::monitorScaleFactor(QQuickWindow *window) const {
    if (!window) {
        return 1.0;
    }
#ifdef Q_OS_WIN
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (hwnd) {
        // Dynamically resolve GetDpiForWindow (Windows 10 1607+) so multi-monitor
        // 1080p + 4K setups always report the window's actual display DPI.
        using GetDpiForWindowFn = UINT(WINAPI *)(HWND);
        static auto fn = reinterpret_cast<GetDpiForWindowFn>(
            ::GetProcAddress(::GetModuleHandleW(L"user32.dll"), "GetDpiForWindow"));
        if (fn) {
            const UINT dpi = fn(hwnd);
            if (dpi > 0) {
                return static_cast<double>(dpi) / 96.0;
            }
        }
    }
#endif
    if (QScreen *screen = window->screen()) {
        return screen->devicePixelRatio();
    }
    return window->effectiveDevicePixelRatio();
}

double WindowHelper::recommendedUiScale(QQuickWindow *window) const {
    if (!window) {
        return 1.0;
    }
    QScreen *screen = window->screen();
    if (!screen) {
        screen = QGuiApplication::primaryScreen();
    }
    if (!screen) {
        return 1.0;
    }

    const QSize avail = screen->availableSize(); // logical px after OS DPI scaling
    // Unlike legacy auto_ui_scale (capped at 1.0), allow comfortable density upscaling
    // on spacious 4K/ultrawide displays while still shrinking cleanly on compact laptops.
    if (avail.width() < 1180 || avail.height() < 740) {
        return 0.85;
    }
    if (avail.width() < 1280 || avail.height() < 800) {
        return 0.90;
    }
    if (avail.width() >= 2400 && avail.height() >= 1350) {
        // e.g. 4K at 100% or 150% OS scaling: boost UI readability cleanly
        return 1.25;
    }
    if (avail.width() >= 1920 && avail.height() >= 1080) {
        return 1.10;
    }
    return 1.0;
}

void WindowHelper::releaseGpuResources(QQuickWindow *window) {
    if (window) {
        window->releaseResources();
    }
}

void WindowHelper::trimProcessMemory() const {
#ifdef Q_OS_WIN
    ::SetProcessWorkingSetSize(
        ::GetCurrentProcess(),
        static_cast<SIZE_T>(-1),
        static_cast<SIZE_T>(-1));
#endif
}

void WindowHelper::positionWindowAtCursorScreen(QQuickWindow *window) const {
    if (!window) {
        return;
    }
    const QPoint cursor = QCursor::pos();
    QScreen *screen = QGuiApplication::screenAt(cursor);
    if (!screen) {
        screen = QGuiApplication::primaryScreen();
    }
    if (!screen) {
        return;
    }
    const QRect avail = screen->availableGeometry();
    const int x = avail.x() + (avail.width() - window->width()) / 2;
    const int y = avail.y() + qMax(48, (avail.height() - window->height()) / 4);
    window->setPosition(x, y);
}

void WindowHelper::openExternalUrl(const QString &url) const {
    const QUrl u(url.trimmed());
    if (u.isValid() && (u.scheme() == QStringLiteral("https") || u.scheme() == QStringLiteral("http"))) {
        QDesktopServices::openUrl(u);
    }
}

void WindowHelper::openPathInExplorer(const QString &path) const {
    if (path.isEmpty()) {
        return;
    }
    const QFileInfo fi(path);
#ifdef Q_OS_WIN
    const QString native = QDir::toNativeSeparators(fi.absoluteFilePath());
    if (fi.isFile()) {
        const std::wstring arg = L"/select,\"" + native.toStdWString() + L"\"";
        ::ShellExecuteW(nullptr, L"open", L"explorer.exe", arg.c_str(), nullptr, SW_SHOWNORMAL);
    } else {
        const std::wstring dirW = native.toStdWString();
        ::ShellExecuteW(nullptr, L"open", dirW.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    }
#else
    QDesktopServices::openUrl(QUrl::fromLocalFile(fi.isFile() ? fi.absolutePath() : fi.absoluteFilePath()));
#endif
}

QString WindowHelper::pickDirectory(QQuickWindow *window, const QString &title) const {
#ifdef Q_OS_WIN
    QString result;
    const HRESULT hrInit = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    IFileOpenDialog *dlg = nullptr;
    if (SUCCEEDED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&dlg)))) {
        DWORD opts = 0;
        if (SUCCEEDED(dlg->GetOptions(&opts))) {
            dlg->SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM);
        }
        if (!title.isEmpty()) {
            const std::wstring wtitle = title.toStdWString();
            dlg->SetTitle(wtitle.c_str());
        }
        HWND owner = window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
        if (SUCCEEDED(dlg->Show(owner))) {
            IShellItem *item = nullptr;
            if (SUCCEEDED(dlg->GetResult(&item)) && item) {
                PWSTR path = nullptr;
                if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
                    result = QString::fromWCharArray(path);
                    ::CoTaskMemFree(path);
                }
                item->Release();
            }
        }
        dlg->Release();
    }
    if (SUCCEEDED(hrInit)) {
        ::CoUninitialize();
    }
    return result;
#else
    Q_UNUSED(window);
    Q_UNUSED(title);
    return {};
#endif
}

QString WindowHelper::pickOpenFile(QQuickWindow *window,
                                   const QString &title,
                                   const QString &filterDesc,
                                   const QString &filterSpec) const {
#ifdef Q_OS_WIN
    QString result;
    const HRESULT hrInit = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    IFileOpenDialog *dlg = nullptr;
    if (SUCCEEDED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&dlg)))) {
        DWORD opts = 0;
        if (SUCCEEDED(dlg->GetOptions(&opts))) {
            dlg->SetOptions(opts | FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST);
        }
        if (!title.isEmpty()) {
            const std::wstring wtitle = title.toStdWString();
            dlg->SetTitle(wtitle.c_str());
        }
        const std::wstring wdesc = filterDesc.isEmpty() ? L"All Files" : filterDesc.toStdWString();
        const std::wstring wspec = filterSpec.isEmpty() ? L"*.*" : filterSpec.toStdWString();
        COMDLG_FILTERSPEC spec{wdesc.c_str(), wspec.c_str()};
        dlg->SetFileTypes(1, &spec);
        HWND owner = window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
        if (SUCCEEDED(dlg->Show(owner))) {
            IShellItem *item = nullptr;
            if (SUCCEEDED(dlg->GetResult(&item)) && item) {
                PWSTR path = nullptr;
                if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
                    result = QString::fromWCharArray(path);
                    ::CoTaskMemFree(path);
                }
                item->Release();
            }
        }
        dlg->Release();
    }
    if (SUCCEEDED(hrInit)) {
        ::CoUninitialize();
    }
    return result;
#else
    Q_UNUSED(window);
    Q_UNUSED(title);
    Q_UNUSED(filterDesc);
    Q_UNUSED(filterSpec);
    return {};
#endif
}

QString WindowHelper::pickSaveFile(QQuickWindow *window,
                                   const QString &title,
                                   const QString &defaultName,
                                   const QString &filterDesc,
                                   const QString &filterSpec) const {
#ifdef Q_OS_WIN
    QString result;
    const HRESULT hrInit = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    IFileSaveDialog *dlg = nullptr;
    if (SUCCEEDED(::CoCreateInstance(CLSID_FileSaveDialog, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&dlg)))) {
        DWORD opts = 0;
        if (SUCCEEDED(dlg->GetOptions(&opts))) {
            dlg->SetOptions(opts | FOS_FORCEFILESYSTEM | FOS_OVERWRITEPROMPT);
        }
        if (!title.isEmpty()) {
            const std::wstring wtitle = title.toStdWString();
            dlg->SetTitle(wtitle.c_str());
        }
        if (!defaultName.isEmpty()) {
            const std::wstring wname = defaultName.toStdWString();
            dlg->SetFileName(wname.c_str());
        }
        const std::wstring wdesc = filterDesc.isEmpty() ? L"All Files" : filterDesc.toStdWString();
        const std::wstring wspec = filterSpec.isEmpty() ? L"*.*" : filterSpec.toStdWString();
        COMDLG_FILTERSPEC spec{wdesc.c_str(), wspec.c_str()};
        dlg->SetFileTypes(1, &spec);
        HWND owner = window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
        if (SUCCEEDED(dlg->Show(owner))) {
            IShellItem *item = nullptr;
            if (SUCCEEDED(dlg->GetResult(&item)) && item) {
                PWSTR path = nullptr;
                if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
                    result = QString::fromWCharArray(path);
                    ::CoTaskMemFree(path);
                }
                item->Release();
            }
        }
        dlg->Release();
    }
    if (SUCCEEDED(hrInit)) {
        ::CoUninitialize();
    }
    return result;
#else
    Q_UNUSED(window);
    Q_UNUSED(title);
    Q_UNUSED(defaultName);
    Q_UNUSED(filterDesc);
    Q_UNUSED(filterSpec);
    return {};
#endif
}

} // namespace zfm
