#include "WindowHelper.h"

#include <QCoreApplication>
#include <QCursor>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QScreen>
#include <QStyleHints>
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

UINT queryWindowDpi(HWND hwnd) {
    using GetDpiFn = UINT(WINAPI *)(HWND);
    static auto fn = reinterpret_cast<GetDpiFn>(::GetProcAddress(::GetModuleHandleW(L"user32.dll"), "GetDpiForWindow"));
    if (fn) {
        if (const UINT dpi = fn(hwnd); dpi > 0) return dpi;
    }
    return 96;
}

int querySystemMetricForDpi(int index, UINT dpi) {
    using GetMetricFn = int(WINAPI *)(int, UINT);
    static auto fn = reinterpret_cast<GetMetricFn>(::GetProcAddress(::GetModuleHandleW(L"user32.dll"), "GetSystemMetricsForDpi"));
    if (fn) return fn(index, dpi);
    return ::GetSystemMetrics(index);
}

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

class WindowHelper::FramelessEventFilter final : public QAbstractNativeEventFilter {
public:
#ifdef Q_OS_WIN
    HWND hwnd = nullptr;
#endif
    int titleBarHeightDip = 36;
    int rightExcludeDip = 0;
    bool dragEnabled = true;

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override {
#ifdef Q_OS_WIN
        if (!hwnd || eventType != "windows_generic_MSG" || !message) return false;
        const MSG *msg = static_cast<const MSG *>(message);
        if (msg->hwnd != hwnd) return false;

        if (msg->message == WM_NCCALCSIZE && msg->wParam == TRUE) {
            auto *params = reinterpret_cast<NCCALCSIZE_PARAMS *>(msg->lParam);
            if (::IsZoomed(hwnd)) {
                HMONITOR mon = ::MonitorFromRect(&params->rgrc[0], MONITOR_DEFAULTTONEAREST);
                MONITORINFO mi{};
                mi.cbSize = sizeof(mi);
                if (mon && ::GetMonitorInfoW(mon, &mi)) {
                    params->rgrc[0] = mi.rcWork;
                    // If auto-hide taskbar is active on this monitor (rcWork == rcMonitor), inset 2px on its edge.
                    APPBARDATA abd{};
                    abd.cbSize = sizeof(abd);
                    if ((::SHAppBarMessage(ABM_GETSTATE, &abd) & ABS_AUTOHIDE) != 0 &&
                        mi.rcWork.left == mi.rcMonitor.left && mi.rcWork.top == mi.rcMonitor.top &&
                        mi.rcWork.right == mi.rcMonitor.right && mi.rcWork.bottom == mi.rcMonitor.bottom) {
                        if (::SHAppBarMessage(ABM_GETTASKBARPOS, &abd)) {
                            switch (abd.uEdge) {
                            case ABE_LEFT:   params->rgrc[0].left += 2; break;
                            case ABE_TOP:    params->rgrc[0].top += 2; break;
                            case ABE_RIGHT:  params->rgrc[0].right -= 2; break;
                            case ABE_BOTTOM:
                            default:         params->rgrc[0].bottom -= 2; break;
                            }
                        } else {
                            params->rgrc[0].bottom -= 2;
                        }
                    }
                } else {
                    const UINT dpi = queryWindowDpi(hwnd);
                    const int fx = querySystemMetricForDpi(SM_CXSIZEFRAME, dpi) + querySystemMetricForDpi(SM_CXPADDEDBORDER, dpi);
                    const int fy = querySystemMetricForDpi(SM_CYSIZEFRAME, dpi) + querySystemMetricForDpi(SM_CXPADDEDBORDER, dpi);
                    params->rgrc[0].left += fx;
                    params->rgrc[0].top += fy;
                    params->rgrc[0].right -= fx;
                    params->rgrc[0].bottom -= fy;
                }
            }
            if (result) *result = 0;
            return true;
        }

        if (msg->message == WM_NCHITTEST) {
            RECT rc{};
            if (!::GetWindowRect(hwnd, &rc)) return false;
            const int x = static_cast<int>(static_cast<short>(LOWORD(msg->lParam)));
            const int y = static_cast<int>(static_cast<short>(HIWORD(msg->lParam)));
            const int w = rc.right - rc.left;
            const int h = rc.bottom - rc.top;
            const int lx = x - rc.left;
            const int ly = y - rc.top;

            const UINT dpi = queryWindowDpi(hwnd);
            const double dpr = static_cast<double>(dpi) / 96.0;

            if (!::IsZoomed(hwnd)) {
                const int border = qMax(6, querySystemMetricForDpi(SM_CXSIZEFRAME, dpi) + querySystemMetricForDpi(SM_CXPADDEDBORDER, dpi));
                const int topBorder = qMax(4, border / 2);
                const bool onL = lx < border;
                const bool onR = lx >= w - border;
                const bool onT = ly < topBorder;
                const bool onB = ly >= h - border;
                if (onT && onL) { if (result) *result = HTTOPLEFT; return true; }
                if (onT && onR) { if (result) *result = HTTOPRIGHT; return true; }
                if (onB && onL) { if (result) *result = HTBOTTOMLEFT; return true; }
                if (onB && onR) { if (result) *result = HTBOTTOMRIGHT; return true; }
                if (onL) { if (result) *result = HTLEFT; return true; }
                if (onR) { if (result) *result = HTRIGHT; return true; }
                if (onT) { if (result) *result = HTTOP; return true; }
                if (onB) { if (result) *result = HTBOTTOM; return true; }
            }

            if (dragEnabled && titleBarHeightDip > 0) {
                POINT cpt{x, y};
                RECT crc{};
                if (::ScreenToClient(hwnd, &cpt) && ::GetClientRect(hwnd, &crc)) {
                    const int cw = crc.right - crc.left;
                    const int tbH = qRound(titleBarHeightDip * dpr);
                    const int rightEx = qRound(rightExcludeDip * dpr);
                    if (cpt.y >= 0 && cpt.y < tbH && cpt.x >= 0 && cpt.x < (cw - rightEx)) {
                        if (result) *result = HTCAPTION;
                        return true;
                    }
                }
            }
            return false;
        }
#else
        Q_UNUSED(eventType); Q_UNUSED(message); Q_UNUSED(result);
#endif
        return false;
    }
};

WindowHelper::WindowHelper(QObject *parent) : QObject(parent) {
    if (QStyleHints *hints = QGuiApplication::styleHints()) {
        connect(hints, &QStyleHints::colorSchemeChanged, this, [this](Qt::ColorScheme) {
            emit systemThemeChanged();
        });
    }
}

WindowHelper::~WindowHelper() {
    if (m_framelessFilter && QCoreApplication::instance()) {
        QCoreApplication::instance()->removeNativeEventFilter(m_framelessFilter.get());
    }
}

void WindowHelper::installFramelessChrome(QQuickWindow *window) {
#ifdef Q_OS_WIN
    if (!window) return;
    HWND hwnd = reinterpret_cast<HWND>(window->winId());
    if (!hwnd) return;

    if (!m_framelessFilter) {
        m_framelessFilter = std::make_unique<FramelessEventFilter>();
        if (QCoreApplication::instance()) {
            QCoreApplication::instance()->installNativeEventFilter(m_framelessFilter.get());
        }
    }
    const bool changed = (m_framelessFilter->hwnd != hwnd);
    m_framelessFilter->hwnd = hwnd;

    const LONG_PTR style = ::GetWindowLongPtrW(hwnd, GWL_STYLE);
    const LONG_PTR want = style | WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU;
    if (want != style) ::SetWindowLongPtrW(hwnd, GWL_STYLE, want);

    const MARGINS margins{0, 0, 1, 0};
    ::DwmExtendFrameIntoClientArea(hwnd, &margins);
    if (changed) {
        ::SetWindowPos(hwnd, nullptr, 0, 0, 0, 0, SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
    }
#else
    Q_UNUSED(window);
#endif
}

void WindowHelper::setFramelessHitTest(int titleBarHeightDip, int rightControlsWidthDip, bool dragEnabled) {
    if (!m_framelessFilter) return;
    m_framelessFilter->titleBarHeightDip = qMax(0, titleBarHeightDip);
    m_framelessFilter->rightExcludeDip = qMax(0, rightControlsWidthDip);
    m_framelessFilter->dragEnabled = dragEnabled;
}

void WindowHelper::minimizeWindow(QQuickWindow *window) const {
    if (!window) return;
#ifdef Q_OS_WIN
    if (HWND hwnd = reinterpret_cast<HWND>(window->winId())) {
        ::ShowWindow(hwnd, SW_MINIMIZE);
        return;
    }
#endif
    window->showMinimized();
}

void WindowHelper::toggleMaximize(QQuickWindow *window) const {
    if (!window) return;
#ifdef Q_OS_WIN
    if (HWND hwnd = reinterpret_cast<HWND>(window->winId())) {
        ::ShowWindow(hwnd, ::IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
        return;
    }
#endif
    if (window->visibility() == QWindow::Maximized) window->showNormal();
    else window->showMaximized();
}

void WindowHelper::restoreAndActivate(QQuickWindow *window) const {
    if (!window) return;
#ifdef Q_OS_WIN
    if (HWND hwnd = reinterpret_cast<HWND>(window->winId())) {
        if (::IsIconic(hwnd)) {
            ::ShowWindow(hwnd, SW_RESTORE);
        } else if (::IsZoomed(hwnd)) {
            window->showMaximized();
            window->raise();
            window->requestActivate();
            return;
        }
    }
#endif
    if (window->visibility() == QWindow::Minimized) window->showNormal();
    else if (window->visibility() == QWindow::Maximized) window->showMaximized();
    else window->show();
    window->raise();
    window->requestActivate();
}

void WindowHelper::applyNativeChrome(QQuickWindow *window, bool dark, bool micaEnabled) {
#ifdef Q_OS_WIN
    HWND hwnd = window ? reinterpret_cast<HWND>(window->winId()) : nullptr;
    if (!hwnd) return;
    const BOOL darkValue = dark ? TRUE : FALSE;
    const DWORD cornerRound = 2;
    const DWORD backdropType = micaEnabled ? 2 : 1;
    const COLORREF captionColor = dark ? RGB(18, 18, 21) : RGB(245, 246, 248);
    ::DwmSetWindowAttribute(hwnd, 20, &darkValue, sizeof(darkValue));      // IMMERSIVE_DARK_MODE
    ::DwmSetWindowAttribute(hwnd, 33, &cornerRound, sizeof(cornerRound));  // WINDOW_CORNER_PREFERENCE
    ::DwmSetWindowAttribute(hwnd, 35, &captionColor, sizeof(captionColor)); // CAPTION_COLOR (no startup flash)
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
    else if (k == QStringLiteral("subtle") || k == QStringLiteral("silver") || k == QStringLiteral("#8a8a86") || k == QStringLiteral("#cfd2d9") || k.isEmpty())
        colorRef = dark ? RGB(68, 68, 78) : RGB(207, 210, 217);
    else if (k == QStringLiteral("accent") || k == QStringLiteral("blue")) colorRef = dark ? RGB(76, 141, 255) : RGB(37, 99, 235);
    else if (k == QStringLiteral("#141412")) colorRef = RGB(20, 20, 18);
    else if (k == QStringLiteral("#ffffff")) colorRef = RGB(255, 255, 255);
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
    if (!fi.exists() || !fi.isFile()) return;
    // Allow only non-executable document/font/image file types so untrusted font packs cannot launch scripts/binaries.
    static const QStringList kSafeExts = {
        QStringLiteral("txt"), QStringLiteral("md"), QStringLiteral("pdf"), QStringLiteral("rtf"),
        QStringLiteral("html"), QStringLiteral("htm"), QStringLiteral("png"), QStringLiteral("jpg"),
        QStringLiteral("jpeg"), QStringLiteral("webp"), QStringLiteral("gif"), QStringLiteral("bmp"),
        QStringLiteral("svg"), QStringLiteral("ttf"), QStringLiteral("otf"), QStringLiteral("ttc"),
        QStringLiteral("otc"), QStringLiteral("woff"), QStringLiteral("woff2"), QStringLiteral("json"),
        QStringLiteral("log")
    };
    const QString ext = fi.suffix().toLower();
    if (!kSafeExts.contains(ext)) {
        openPathInExplorer(fi.absoluteFilePath());
        return;
    }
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
    window->setScreen(screen);
    const QRect avail = screen->availableGeometry();
    const int x = qBound(avail.left(), avail.x() + (avail.width() - window->width()) / 2,
                         qMax(avail.left(), avail.right() - window->width() + 1));
    const int y = qBound(avail.top(), avail.y() + qMax(48, (avail.height() - window->height()) / 4),
                         qMax(avail.top(), avail.bottom() - window->height() + 1));
    window->setPosition(x, y);
}

void WindowHelper::openExternalUrl(const QString &url) const {
    const QUrl u(url.trimmed());
    if (u.isValid() && (u.scheme() == QStringLiteral("https") || u.scheme() == QStringLiteral("http")))
        QDesktopServices::openUrl(u);
}

void WindowHelper::openPathInExplorer(const QString &path) const {
    if (path.isEmpty()) return;
    const QFileInfo fi(path);
    if (!fi.exists()) return;
#ifdef Q_OS_WIN
    const QString native = QDir::toNativeSeparators(fi.absoluteFilePath());
    if (fi.isFile()) {
        const std::wstring arg = L"/select,\"" + native.toStdWString() + L"\"";
        ::ShellExecuteW(nullptr, L"open", L"explorer.exe", arg.c_str(), nullptr, SW_SHOWNORMAL);
    } else if (fi.isDir()) {
        const std::wstring arg = L"\"" + native.toStdWString() + L"\"";
        ::ShellExecuteW(nullptr, L"open", L"explorer.exe", arg.c_str(), nullptr, SW_SHOWNORMAL);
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
