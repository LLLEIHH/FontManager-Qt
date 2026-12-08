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

    /// Apply Windows 11 DWM border accent glow color (`none` / `subtle` / `blue` / `green` / `amber` / `violet`).
    Q_INVOKABLE void applyFrameGlow(QQuickWindow *window, const QString &glowKey, bool dark);

    /// Query OS dark mode preference (Windows AppsUseLightTheme registry value).
    Q_INVOKABLE bool isSystemDarkTheme() const;

    /// Open any local file (e.g. license .txt/.pdf/.md) using the OS default application.
    Q_INVOKABLE void openLocalFile(const QString &path) const;

    /// True Per-Monitor DPI scale factor for the screen currently hosting `window`
    /// (uses `GetDpiForWindow` on Windows instead of primary-monitor `GetDeviceCaps`).
    Q_INVOKABLE double monitorScaleFactor(QQuickWindow *window) const;

    /// Compute recommended UI density scale for 4K / high-res monitors.
    Q_INVOKABLE double recommendedUiScale(QQuickWindow *window) const;

    /// Reclaim Scene Graph GPU textures and buffers when minimizing to tray.
    Q_INVOKABLE void releaseGpuResources(QQuickWindow *window);

    /// Ask the OS to trim idle process working-set pages (especially effective when hidden to tray).
    Q_INVOKABLE void trimProcessMemory() const;

    /// Position a floating window nicely centered on whichever display currently hosts the mouse cursor.
    Q_INVOKABLE void positionWindowAtCursorScreen(QQuickWindow *window) const;

    /// Open an https:// URL in the default system browser.
    Q_INVOKABLE void openExternalUrl(const QString &url) const;

    /// Reveal a file or open a directory in the OS file manager (Windows Explorer / Finder).
    Q_INVOKABLE void openPathInExplorer(const QString &path) const;

    /// Native Win32 folder picker (zero QtWidgets dependency).
    Q_INVOKABLE QString pickDirectory(QQuickWindow *window, const QString &title) const;

    /// Native Win32 open-file picker.
    Q_INVOKABLE QString pickOpenFile(QQuickWindow *window,
                                     const QString &title,
                                     const QString &filterDesc,
                                     const QString &filterSpec) const;

    /// Native Win32 save-file picker.
    Q_INVOKABLE QString pickSaveFile(QQuickWindow *window,
                                     const QString &title,
                                     const QString &defaultName,
                                     const QString &filterDesc,
                                     const QString &filterSpec) const;
};

} // namespace zfm
