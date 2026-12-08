#include "WindowHelper.h"

#include <QGuiApplication>
#include <QScreen>
#include <QtMath>

#ifdef Q_OS_WIN
#include <windows.h>
#include <dwmapi.h>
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

} // namespace zfm
