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

#ifdef Q_OS_WIN
namespace {

template <typename DlgT>
QString runWinFileDialog(REFCLSID clsid, QQuickWindow *window, DWORD extraOpts,
                         const QString &title, const QString &defaultName,
                         const QString &filterDesc, const QString &filterSpec, bool hasFilter) {
    QString result;
    const HRESULT hrInit = ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
    DlgT *dlg = nullptr;
    if (SUCCEEDED(::CoCreateInstance(clsid, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&dlg)))) {
        DWORD opts = 0;
        if (SUCCEEDED(dlg->GetOptions(&opts))) dlg->SetOptions(opts | FOS_FORCEFILESYSTEM | extraOpts);
        if (!title.isEmpty()) { const auto wt = title.toStdWString(); dlg->SetTitle(wt.c_str()); }
        if (!defaultName.isEmpty()) { const auto wn = defaultName.toStdWString(); dlg->SetFileName(wn.c_str()); }
        std::wstring wd, ws;
        if (hasFilter) {
            wd = filterDesc.isEmpty() ? L"All Files" : filterDesc.toStdWString();
            ws = filterSpec.isEmpty() ? L"*.*" : filterSpec.toStdWString();
            COMDLG_FILTERSPEC spec{wd.c_str(), ws.c_str()};
            dlg->SetFileTypes(1, &spec);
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
    if (SUCCEEDED(hrInit)) ::CoUninitialize();
    return result;
}

} // namespace
#endif

WindowHelper::WindowHelper(QObject *parent) : QObject(parent) {}

void WindowHelper::applyNativeChrome(QQuickWindow *window, bool dark, bool micaEnabled) {
#ifdef Q_OS_WIN
    HWND hwnd = window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
    if (!hwnd) return;
    const BOOL darkValue = dark ? TRUE : FALSE;
    const DWORD cornerRound = 2;
    const DWORD backdropType = micaEnabled ? 2 : 1;
    ::DwmSetWindowAttribute(hwnd, 20, &darkValue, sizeof(darkValue));      // IMMERSIVE_DARK_MODE
    ::DwmSetWindowAttribute(hwnd, 33, &cornerRound, sizeof(cornerRound));  // WINDOW_CORNER_PREFERENCE
    ::DwmSetWindowAttribute(hwnd, 38, &backdropType, sizeof(backdropType)); // SYSTEMBACKDROP_TYPE
#else
    Q_UNUSED(window); Q_UNUSED(dark); Q_UNUSED(micaEnabled);
#endif
}

void WindowHelper::applyFrameGlow(QQuickWindow *window, const QString &glowKey, bool dark) {
#ifdef Q_OS_WIN
    HWND hwnd = window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
    if (!hwnd) return;
    DWORD colorRef = 0xFFFFFFFFu;
    const QString k = glowKey.trimmed().toLower();
    if (k == QStringLiteral("none")) colorRef = 0xFFFFFFFEu;
    else if (k == QStringLiteral("accent") || k == QStringLiteral("blue")) colorRef = dark ? RGB(76, 141, 255) : RGB(37, 99, 235);
    else if (k == QStringLiteral("#141412")) colorRef = RGB(20, 20, 18);
    else if (k == QStringLiteral("#ffffff")) colorRef = RGB(255, 255, 255);
    else if (k == QStringLiteral("#8a8a86") || k == QStringLiteral("subtle") || k == QStringLiteral("silver")) colorRef = RGB(138, 138, 134);
    else if (k == QStringLiteral("green")) colorRef = RGB(74, 222, 128);
    else if (k == QStringLiteral("amber")) colorRef = RGB(251, 191, 36);
    else if (k == QStringLiteral("violet")) colorRef = RGB(167, 139, 250);
    else if (k == QStringLiteral("rose") || k == QStringLiteral("red")) colorRef = RGB(244, 63, 94);
    else if (k.startsWith(QLatin1Char('#')) && k.size() == 7) {
        bool okR = false, okG = false, okB = false;
        const int r = k.mid(1, 2).toInt(&okR, 16), g = k.mid(3, 2).toInt(&okG, 16), b = k.mid(5, 2).toInt(&okB, 16);
        if (okR && okG && okB) colorRef = RGB(r, g, b);
    }
    ::DwmSetWindowAttribute(hwnd, 34, &colorRef, sizeof(colorRef)); // DWMWA_BORDER_COLOR
#else
    Q_UNUSED(window); Q_UNUSED(glowKey); Q_UNUSED(dark);
#endif
}

bool WindowHelper::isSystemDarkTheme() const {
#ifdef Q_OS_WIN
    HKEY hKey = nullptr;
    if (::RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize", 0, KEY_READ, &hKey) == ERROR_SUCCESS) {
        DWORD val = 0, sz = sizeof(val);
        const LONG rc = ::RegQueryValueExW(hKey, L"AppsUseLightTheme", nullptr, nullptr, reinterpret_cast<LPBYTE>(&val), &sz);
        ::RegCloseKey(hKey);
        if (rc == ERROR_SUCCESS) return val == 0;
    }
#endif
    return true;
}

void WindowHelper::openLocalFile(const QString &path) const {
    if (path.isEmpty()) return;
    const QFileInfo fi(path);
    if (!fi.exists()) return;
#ifdef Q_OS_WIN
    const std::wstring wp = QDir::toNativeSeparators(fi.absoluteFilePath()).toStdWString();
    ::ShellExecuteW(nullptr, L"open", wp.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
#else
    QDesktopServices::openUrl(QUrl::fromLocalFile(fi.absoluteFilePath()));
#endif
}

double WindowHelper::monitorScaleFactor(QQuickWindow *window) const {
    if (!window) return 1.0;
#ifdef Q_OS_WIN
    if (HWND hwnd = reinterpret_cast<HWND>(window->winId())) {
        using GetDpiFn = UINT(WINAPI *)(HWND);
        static auto fn = reinterpret_cast<GetDpiFn>(::GetProcAddress(::GetModuleHandleW(L"user32.dll"), "GetDpiForWindow"));
        if (fn) { if (const UINT dpi = fn(hwnd); dpi > 0) return static_cast<double>(dpi) / 96.0; }
    }
#endif
    return window->screen() ? window->screen()->devicePixelRatio() : window->effectiveDevicePixelRatio();
}

double WindowHelper::recommendedUiScale(QQuickWindow *window) const {
    if (!window) return 1.0;
    QScreen *screen = window->screen() ? window->screen() : QGuiApplication::primaryScreen();
    if (!screen) return 1.0;
    const QSize avail = screen->availableSize();
    if (avail.width() < 1180 || avail.height() < 740) return 0.85;
    if (avail.width() < 1280 || avail.height() < 800) return 0.90;
    if (avail.width() >= 2400 && avail.height() >= 1350) return 1.25;
    if (avail.width() >= 1920 && avail.height() >= 1080) return 1.10;
    return 1.0;
}

void WindowHelper::releaseGpuResources(QQuickWindow *window) { if (window) window->releaseResources(); }

void WindowHelper::trimProcessMemory() const {
#ifdef Q_OS_WIN
    ::SetProcessWorkingSetSize(::GetCurrentProcess(), static_cast<SIZE_T>(-1), static_cast<SIZE_T>(-1));
#endif
}

void WindowHelper::positionWindowAtCursorScreen(QQuickWindow *window) const {
    if (!window) return;
    QScreen *screen = QGuiApplication::screenAt(QCursor::pos());
    if (!screen) screen = QGuiApplication::primaryScreen();
    if (!screen) return;
    const QRect avail = screen->availableGeometry();
    window->setPosition(avail.x() + (avail.width() - window->width()) / 2,
                        avail.y() + qMax(48, (avail.height() - window->height()) / 4));
}

void WindowHelper::openExternalUrl(const QString &url) const {
    const QUrl u(url.trimmed());
    if (u.isValid() && (u.scheme() == QStringLiteral("https") || u.scheme() == QStringLiteral("http")))
        QDesktopServices::openUrl(u);
}

void WindowHelper::openPathInExplorer(const QString &path) const {
    if (path.isEmpty()) return;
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
    return runWinFileDialog<IFileOpenDialog>(CLSID_FileOpenDialog, window, FOS_PICKFOLDERS, title, {}, {}, {}, false);
#else
    Q_UNUSED(window); Q_UNUSED(title); return {};
#endif
}

QString WindowHelper::pickOpenFile(QQuickWindow *window, const QString &title,
                                   const QString &filterDesc, const QString &filterSpec) const {
#ifdef Q_OS_WIN
    return runWinFileDialog<IFileOpenDialog>(CLSID_FileOpenDialog, window, FOS_FILEMUSTEXIST, title, {}, filterDesc, filterSpec, true);
#else
    Q_UNUSED(window); Q_UNUSED(title); Q_UNUSED(filterDesc); Q_UNUSED(filterSpec); return {};
#endif
}

QString WindowHelper::pickSaveFile(QQuickWindow *window, const QString &title, const QString &defaultName,
                                   const QString &filterDesc, const QString &filterSpec) const {
#ifdef Q_OS_WIN
    return runWinFileDialog<IFileSaveDialog>(CLSID_FileSaveDialog, window, FOS_OVERWRITEPROMPT, title, defaultName, filterDesc, filterSpec, true);
#else
    Q_UNUSED(window); Q_UNUSED(title); Q_UNUSED(defaultName); Q_UNUSED(filterDesc); Q_UNUSED(filterSpec); return {};
#endif
}

} // namespace zfm
