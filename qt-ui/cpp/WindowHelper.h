#pragma once

#include <QObject>
#include <QQuickWindow>

namespace zfm {

/**
 * Platform window helper for 4K Per-Monitor DPI, Windows 11 DWM Mica/Acrylic
 * backdrop, rounded corners, and GPU resource reclamation when hidden.
 */
class WindowHelper : public QObject {
    Q_OBJECT
public:
    explicit WindowHelper(QObject *parent = nullptr);

    /// Apply native window styling (dark/light titlebar, DWM Mica backdrop, rounded corners).
    Q_INVOKABLE void applyNativeChrome(QQuickWindow *window, bool dark, bool micaEnabled = true);

    /// True Per-Monitor DPI scale factor for the screen currently hosting `window`
    /// (uses `GetDpiForWindow` on Windows instead of primary-monitor `GetDeviceCaps`).
    Q_INVOKABLE double monitorScaleFactor(QQuickWindow *window) const;

    /// Compute recommended UI density scale for 4K / high-res monitors.
    Q_INVOKABLE double recommendedUiScale(QQuickWindow *window) const;

    /// Reclaim Scene Graph GPU textures and buffers when minimizing to tray.
    Q_INVOKABLE void releaseGpuResources(QQuickWindow *window);
};

} // namespace zfm
