#include "TrayAndHotkeyManager.h"

#include <QMetaObject>
#include <QPointer>
#include <QStringList>

#ifdef Q_OS_WIN
#include <windows.h>
#include <shellapi.h>
#endif

namespace zfm {

#ifdef Q_OS_WIN
namespace {

bool parseWinHotkey(const QString &label, UINT &modsOut, UINT &vkOut) {
    modsOut = MOD_NOREPEAT; vkOut = 0;
    for (const QString &raw : label.split(QLatin1Char('+'), Qt::SkipEmptyParts)) {
        const QString p = raw.trimmed().toLower();
        if (p == QStringLiteral("alt")) modsOut |= MOD_ALT;
        else if (p == QStringLiteral("ctrl") || p == QStringLiteral("control")) modsOut |= MOD_CONTROL;
        else if (p == QStringLiteral("shift")) modsOut |= MOD_SHIFT;
        else if (p == QStringLiteral("win") || p == QStringLiteral("meta")) modsOut |= MOD_WIN;
        else if (p == QStringLiteral("`") || p == QStringLiteral("~") || p == QStringLiteral("backquote") || p == QStringLiteral("grave")) vkOut = VK_OEM_3;
        else if (p == QStringLiteral("space")) vkOut = VK_SPACE;
        else if (p == QStringLiteral("tab")) vkOut = VK_TAB;
        else if (p.size() == 1) {
            const QChar ch = p[0].toUpper();
            if ((ch >= QLatin1Char('A') && ch <= QLatin1Char('Z')) || (ch >= QLatin1Char('0') && ch <= QLatin1Char('9')))
                vkOut = static_cast<UINT>(ch.unicode());
        } else if (p.startsWith(QLatin1Char('f')) && p.size() <= 3) {
            bool ok = false; const int f = p.mid(1).toInt(&ok);
            if (ok && f >= 1 && f <= 12) vkOut = VK_F1 + static_cast<UINT>(f - 1);
        }
    }
    return (modsOut != MOD_NOREPEAT) && (vkOut != 0);
}

constexpr UINT kTrayMsg = WM_APP + 0x42;
constexpr ULONG_PTR kWakeCopyDataMagic = 0x5A464D31u; // "ZFM1"
constexpr int kHotkeyQuickBarId = 1;
constexpr UINT_PTR kMenuShow = 1001, kMenuQuickBar = 1002, kMenuRescan = 1003, kMenuTrim = 1004, kMenuQuit = 1005;

LRESULT CALLBACK trayWndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    auto *mgr = reinterpret_cast<TrayAndHotkeyManager *>(::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (mgr && mgr->taskbarCreatedMsg() != 0 && msg == mgr->taskbarCreatedMsg()) {
        mgr->readdTrayIcon();
        return 0;
    }
    if (msg == WM_COPYDATA && mgr) {
        const auto *cds = reinterpret_cast<const COPYDATASTRUCT *>(lParam);
        if (cds && cds->dwData == kWakeCopyDataMagic) {
            QMetaObject::invokeMethod(mgr, "showMainWindowRequested", Qt::QueuedConnection);
            if (cds->lpData && cds->cbData >= sizeof(wchar_t) && cds->cbData <= 65536) {
                const size_t wlen = cds->cbData / sizeof(wchar_t);
                QString path = QString::fromWCharArray(reinterpret_cast<const wchar_t *>(cds->lpData), static_cast<qsizetype>(wlen));
                while (!path.isEmpty() && path.back() == QChar(0)) path.chop(1);
                if (!path.isEmpty()) {
                    QMetaObject::invokeMethod(mgr, "openCliFileRequested", Qt::QueuedConnection, Q_ARG(QString, path));
                }
            }
            return TRUE;
        }
    }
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
            QPointer<TrayAndHotkeyManager> guard(mgr);
            if (HMENU menu = ::CreatePopupMenu()) {
                const std::wstring showW = mgr->trayShowLabel().toStdWString();
                const std::wstring qbW = mgr->trayQuickBarFormat().replace(QStringLiteral("{hotkey}"), mgr->hotkeyLabel()).toStdWString();
                const std::wstring rescanW = mgr->trayRescanLabel().toStdWString();
                const std::wstring trimW = mgr->trayTrimLabel().toStdWString();
                const std::wstring quitW = mgr->trayQuitLabel().toStdWString();
                ::AppendMenuW(menu, MF_STRING, kMenuShow, showW.c_str());
                ::AppendMenuW(menu, MF_STRING, kMenuQuickBar, qbW.c_str());
                ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
                ::AppendMenuW(menu, MF_STRING, kMenuRescan, rescanW.c_str());
                ::AppendMenuW(menu, MF_STRING, kMenuTrim, trimW.c_str());
                ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
                ::AppendMenuW(menu, MF_STRING, kMenuQuit, quitW.c_str());
                POINT pt{}; ::GetCursorPos(&pt); ::SetForegroundWindow(hwnd);
                const UINT cmd = ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
                ::DestroyMenu(menu); ::PostMessageW(hwnd, WM_NULL, 0, 0);
                const char *sig = cmd == kMenuShow ? "showMainWindowRequested"
                    : cmd == kMenuQuickBar ? "toggleQuickBarRequested"
                    : cmd == kMenuRescan ? "rescanRequested"
                    : cmd == kMenuTrim ? "trimMemoryRequested"
                    : cmd == kMenuQuit ? "quitRequested" : nullptr;
                if (guard && sig) QMetaObject::invokeMethod(guard.data(), sig, Qt::QueuedConnection);
            }
            return 0;
        }
    }
    return ::DefWindowProcW(hwnd, msg, wParam, lParam);
}

} // namespace
#endif

TrayAndHotkeyManager::TrayAndHotkeyManager(QObject *parent) : QObject(parent) { initNative(); }
TrayAndHotkeyManager::~TrayAndHotkeyManager() { teardownNative(); }

void TrayAndHotkeyManager::initNative() {
#ifdef Q_OS_WIN
    HINSTANCE hInst = ::GetModuleHandleW(nullptr);
    static const wchar_t *kClassName = L"FontManagerQtTrayHostWnd";
    WNDCLASSEXW wc{sizeof(WNDCLASSEXW)}; wc.lpfnWndProc = trayWndProc; wc.hInstance = hInst; wc.lpszClassName = kClassName;
    ::RegisterClassExW(&wc);
    m_taskbarCreatedMsg = ::RegisterWindowMessageW(L"TaskbarCreated");
    // Use a hidden top-level tool window (NOT HWND_MESSAGE) so we receive TaskbarCreated broadcasts & WM_COPYDATA.
    HWND hwnd = ::CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kClassName, L"FontManagerTrayHost",
                                  WS_POPUP, 0, 0, 0, 0, nullptr, nullptr, hInst, nullptr);
    if (!hwnd) return;
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
    m_hwnd = hwnd;

    HICON icon = static_cast<HICON>(::LoadImageW(hInst, MAKEINTRESOURCEW(101), IMAGE_ICON, ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON), LR_DEFAULTCOLOR));
    m_ownsIcon = (icon != nullptr);
    m_icon = icon ? icon : ::LoadIconW(nullptr, IDI_APPLICATION);
    readdTrayIcon();
#endif
}

void TrayAndHotkeyManager::readdTrayIcon() {
#ifdef Q_OS_WIN
    HWND hwnd = static_cast<HWND>(m_hwnd);
    if (!hwnd) return;
    NOTIFYICONDATAW nid{sizeof(NOTIFYICONDATAW)};
    nid.hWnd = hwnd; nid.uID = 1; nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    nid.uCallbackMessage = kTrayMsg; nid.hIcon = static_cast<HICON>(m_icon);
    const std::wstring tip = QString(m_strTipFmt).replace(QStringLiteral("{hotkey}"), m_hotkeyLabel).toStdWString();
    ::wcsncpy_s(nid.szTip, tip.c_str(), _TRUNCATE);
    m_trayAdded = (::Shell_NotifyIconW(NIM_ADD, &nid) != FALSE);
#endif
}

void TrayAndHotkeyManager::updateTrayTip() {
#ifdef Q_OS_WIN
    if (!m_trayAdded || !m_hwnd) return;
    NOTIFYICONDATAW nid{sizeof(NOTIFYICONDATAW)};
    nid.hWnd = static_cast<HWND>(m_hwnd); nid.uID = 1; nid.uFlags = NIF_TIP;
    const std::wstring tip = QString(m_strTipFmt).replace(QStringLiteral("{hotkey}"), m_hotkeyLabel).toStdWString();
    ::wcsncpy_s(nid.szTip, tip.c_str(), _TRUNCATE);
    ::Shell_NotifyIconW(NIM_MODIFY, &nid);
#endif
}

void TrayAndHotkeyManager::updateTrayStrings(const QString &tipFormat,
                                             const QString &showLabel,
                                             const QString &quickBarFormat,
                                             const QString &rescanLabel,
                                             const QString &trimLabel,
                                             const QString &quitLabel) {
    if (!tipFormat.isEmpty()) m_strTipFmt = tipFormat;
    if (!showLabel.isEmpty()) m_strShow = showLabel;
    if (!quickBarFormat.isEmpty()) m_strQuickBarFmt = quickBarFormat;
    if (!rescanLabel.isEmpty()) m_strRescan = rescanLabel;
    if (!trimLabel.isEmpty()) m_strTrim = trimLabel;
    if (!quitLabel.isEmpty()) m_strQuit = quitLabel;
    updateTrayTip();
}

bool TrayAndHotkeyManager::setHotkey(const QString &label) {
    const QString clean = label.trimmed().isEmpty() ? QStringLiteral("Alt+`") : label.trimmed();
#ifdef Q_OS_WIN
    HWND hwnd = static_cast<HWND>(m_hwnd);
    UINT mods = 0, vk = 0;
    if (!hwnd || !parseWinHotkey(clean, mods, vk)) return false;
    const bool hadOld = m_hotkeyOk;
    const UINT oldMods = m_hotkeyMods, oldVk = m_hotkeyVk;
    const QString oldLabel = m_hotkeyLabel;
    if (hadOld) { ::UnregisterHotKey(hwnd, kHotkeyQuickBarId); m_hotkeyOk = false; }
    if (::RegisterHotKey(hwnd, kHotkeyQuickBarId, mods, vk) != FALSE) {
        m_hotkeyOk = true;
        m_hotkeyMods = mods;
        m_hotkeyVk = vk;
        m_hotkeyLabel = clean;
        updateTrayTip();
        emit hotkeyChanged();
        return true;
    }
    // Roll back to previous hotkey so global QuickBar shortcut is not silently lost.
    if (hadOld && oldVk != 0 && ::RegisterHotKey(hwnd, kHotkeyQuickBarId, oldMods, oldVk) != FALSE) {
        m_hotkeyOk = true;
        m_hotkeyMods = oldMods;
        m_hotkeyVk = oldVk;
        m_hotkeyLabel = oldLabel;
    }
    emit hotkeyChanged();
    return false;
#else
    m_hotkeyLabel = clean; emit hotkeyChanged(); return false;
#endif
}

void TrayAndHotkeyManager::teardownNative() {
#ifdef Q_OS_WIN
    if (HWND hwnd = static_cast<HWND>(m_hwnd)) {
        ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, 0);
        if (m_hotkeyOk) { ::UnregisterHotKey(hwnd, kHotkeyQuickBarId); m_hotkeyOk = false; }
        if (m_trayAdded) { NOTIFYICONDATAW nid{sizeof(NOTIFYICONDATAW)}; nid.hWnd = hwnd; nid.uID = 1; ::Shell_NotifyIconW(NIM_DELETE, &nid); m_trayAdded = false; }
        ::DestroyWindow(hwnd); m_hwnd = nullptr;
    }
    if (m_icon) {
        if (m_ownsIcon) ::DestroyIcon(static_cast<HICON>(m_icon));
        m_icon = nullptr;
        m_ownsIcon = false;
    }
#endif
}

void TrayAndHotkeyManager::showTrayNotice(const QString &title, const QString &message) {
#ifdef Q_OS_WIN
    if (!m_trayAdded || !m_hwnd) return;
    NOTIFYICONDATAW nid{sizeof(NOTIFYICONDATAW)};
    nid.hWnd = static_cast<HWND>(m_hwnd); nid.uID = 1; nid.uFlags = NIF_INFO; nid.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
    const std::wstring wt = title.toStdWString(), wm = message.toStdWString();
    ::wcsncpy_s(nid.szInfoTitle, wt.c_str(), _TRUNCATE); ::wcsncpy_s(nid.szInfo, wm.c_str(), _TRUNCATE);
    ::Shell_NotifyIconW(NIM_MODIFY, &nid);
#else
    Q_UNUSED(title); Q_UNUSED(message);
#endif
}

} // namespace zfm
