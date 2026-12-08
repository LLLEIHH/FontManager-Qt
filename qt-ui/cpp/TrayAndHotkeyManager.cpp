#include "TrayAndHotkeyManager.h"

#include <QMetaObject>

#ifdef Q_OS_WIN
#include <windows.h>
#include <shellapi.h>
#endif

namespace zfm {

#ifdef Q_OS_WIN
namespace {

constexpr UINT kTrayMsg = WM_APP + 0x42;
constexpr int kHotkeyQuickBarId = 1;
constexpr UINT_PTR kMenuShow = 1001;
constexpr UINT_PTR kMenuQuickBar = 1002;
constexpr UINT_PTR kMenuRescan = 1003;
constexpr UINT_PTR kMenuTrim = 1004;
constexpr UINT_PTR kMenuQuit = 1005;

LRESULT CALLBACK trayWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    auto *mgr = reinterpret_cast<TrayAndHotkeyManager *>(::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (msg == WM_HOTKEY && static_cast<int>(wParam) == kHotkeyQuickBarId && mgr) {
        QMetaObject::invokeMethod(mgr, "toggleQuickBarRequested", Qt::QueuedConnection);
        return 0;
    }
    if (msg == kTrayMsg && mgr) {
        const UINT ev = LOWORD(lParam);
        if (ev == WM_LBUTTONUP || ev == WM_LBUTTONDBLCLK) {
            QMetaObject::invokeMethod(mgr, "showMainWindowRequested", Qt::QueuedConnection);
            return 0;
        }
        if (ev == WM_RBUTTONUP || ev == WM_CONTEXTMENU) {
            HMENU menu = ::CreatePopupMenu();
            if (menu) {
                ::AppendMenuW(menu, MF_STRING, kMenuShow, L"显示主窗口 FontManager");
                ::AppendMenuW(menu, MF_STRING, kMenuQuickBar, L"速览选字浮窗 (Alt+`)");
                ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
                ::AppendMenuW(menu, MF_STRING, kMenuRescan, L"重新扫描字库");
                ::AppendMenuW(menu, MF_STRING, kMenuTrim, L"释放缓存与显存");
                ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
                ::AppendMenuW(menu, MF_STRING, kMenuQuit, L"退出 FontManager");

                POINT pt{};
                ::GetCursorPos(&pt);
                ::SetForegroundWindow(hwnd);
                const UINT cmd = ::TrackPopupMenu(
                    menu,
                    TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                    pt.x,
                    pt.y,
                    0,
                    hwnd,
                    nullptr);
                ::DestroyMenu(menu);
                ::PostMessageW(hwnd, WM_NULL, 0, 0);

                if (cmd == kMenuShow) {
                    QMetaObject::invokeMethod(mgr, "showMainWindowRequested", Qt::QueuedConnection);
                } else if (cmd == kMenuQuickBar) {
                    QMetaObject::invokeMethod(mgr, "toggleQuickBarRequested", Qt::QueuedConnection);
                } else if (cmd == kMenuRescan) {
                    QMetaObject::invokeMethod(mgr, "rescanRequested", Qt::QueuedConnection);
                } else if (cmd == kMenuTrim) {
                    QMetaObject::invokeMethod(mgr, "trimMemoryRequested", Qt::QueuedConnection);
                } else if (cmd == kMenuQuit) {
                    QMetaObject::invokeMethod(mgr, "quitRequested", Qt::QueuedConnection);
                }
            }
            return 0;
        }
    }
    return ::DefWindowProcW(hwnd, msg, wParam, lParam);
}

} // namespace
#endif

TrayAndHotkeyManager::TrayAndHotkeyManager(QObject *parent) : QObject(parent) {
    initNative();
}

TrayAndHotkeyManager::~TrayAndHotkeyManager() {
    teardownNative();
}

void TrayAndHotkeyManager::initNative() {
#ifdef Q_OS_WIN
    HINSTANCE hInst = ::GetModuleHandleW(nullptr);
    static const wchar_t *kClassName = L"FontManagerQtTrayHostWnd";

    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = trayWndProc;
    wc.hInstance = hInst;
    wc.lpszClassName = kClassName;
    ::RegisterClassExW(&wc);

    HWND hwnd = ::CreateWindowExW(
        0,
        kClassName,
        L"FontManagerTrayHost",
        0,
        0, 0, 0, 0,
        HWND_MESSAGE,
        nullptr,
        hInst,
        nullptr);
    if (!hwnd) {
        return;
    }
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
    m_hwnd = hwnd;

    // Load embedded resource icon 101 (src-tauri/icons/icon.ico), fallback to app icon.
    HICON icon = static_cast<HICON>(::LoadImageW(
        hInst,
        MAKEINTRESOURCEW(101),
        IMAGE_ICON,
        ::GetSystemMetrics(SM_CXSMICON),
        ::GetSystemMetrics(SM_CYSMICON),
        LR_DEFAULTCOLOR));
    if (!icon) {
        icon = ::LoadIconW(nullptr, IDI_APPLICATION);
    }
    m_icon = icon;

    NOTIFYICONDATAW nid{};
    nid.cbSize = sizeof(nid);
    nid.hWnd = hwnd;
    nid.uID = 1;
    nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    nid.uCallbackMessage = kTrayMsg;
    nid.hIcon = icon;
    ::wcsncpy_s(nid.szTip, L"FontManager (Qt 6 · Alt+` 速览选字)", _TRUNCATE);
    m_trayAdded = (::Shell_NotifyIconW(NIM_ADD, &nid) != FALSE);

    // Register global Alt+` (VK_OEM_3 = 0xC0) hotkey for cross-app QuickBar activation.
    m_hotkeyOk = (::RegisterHotKey(hwnd, kHotkeyQuickBarId, MOD_ALT | MOD_NOREPEAT, VK_OEM_3) != FALSE);
#endif
}

void TrayAndHotkeyManager::teardownNative() {
#ifdef Q_OS_WIN
    HWND hwnd = static_cast<HWND>(m_hwnd);
    if (hwnd) {
        if (m_hotkeyOk) {
            ::UnregisterHotKey(hwnd, kHotkeyQuickBarId);
            m_hotkeyOk = false;
        }
        if (m_trayAdded) {
            NOTIFYICONDATAW nid{};
            nid.cbSize = sizeof(nid);
            nid.hWnd = hwnd;
            nid.uID = 1;
            ::Shell_NotifyIconW(NIM_DELETE, &nid);
            m_trayAdded = false;
        }
        ::DestroyWindow(hwnd);
        m_hwnd = nullptr;
    }
    if (m_icon) {
        ::DestroyIcon(static_cast<HICON>(m_icon));
        m_icon = nullptr;
    }
#endif
}

void TrayAndHotkeyManager::showTrayNotice(const QString &title, const QString &message) {
#ifdef Q_OS_WIN
    if (!m_trayAdded || !m_hwnd) {
        return;
    }
    NOTIFYICONDATAW nid{};
    nid.cbSize = sizeof(nid);
    nid.hWnd = static_cast<HWND>(m_hwnd);
    nid.uID = 1;
    nid.uFlags = NIF_INFO;
    nid.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
    const std::wstring wTitle = title.toStdWString();
    const std::wstring wMsg = message.toStdWString();
    ::wcsncpy_s(nid.szInfoTitle, wTitle.c_str(), _TRUNCATE);
    ::wcsncpy_s(nid.szInfo, wMsg.c_str(), _TRUNCATE);
    ::Shell_NotifyIconW(NIM_MODIFY, &nid);
#else
    Q_UNUSED(title);
    Q_UNUSED(message);
#endif
}

} // namespace zfm
