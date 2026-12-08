#pragma once

#include <QObject>

namespace zfm {

/**
 * Lightweight native Windows System Tray icon + Global Hotkey (Alt+`) manager.
 *
 * Uses Win32 `Shell_NotifyIconW` + `RegisterHotKey` on a hidden `HWND_MESSAGE`
 * window directly — avoiding `QtWidgets` (QSystemTrayIcon) so runtime memory
 * stays minimal.
 */
class TrayAndHotkeyManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool hotkeyRegistered READ hotkeyRegistered CONSTANT)

public:
    explicit TrayAndHotkeyManager(QObject *parent = nullptr);
    ~TrayAndHotkeyManager() override;

    bool hotkeyRegistered() const { return m_hotkeyOk; }

    /// Show a native Windows tray balloon notification (used when minimizing to tray).
    Q_INVOKABLE void showTrayNotice(const QString &title, const QString &message);

signals:
    void showMainWindowRequested();
    void toggleQuickBarRequested();
    void rescanRequested();
    void trimMemoryRequested();
    void quitRequested();

private:
    void initNative();
    void teardownNative();

    void *m_hwnd = nullptr;
    void *m_icon = nullptr;
    bool m_trayAdded = false;
    bool m_hotkeyOk = false;
};

} // namespace zfm
