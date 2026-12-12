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
    Q_PROPERTY(bool hotkeyRegistered READ hotkeyRegistered NOTIFY hotkeyChanged)
    Q_PROPERTY(QString hotkeyLabel READ hotkeyLabel NOTIFY hotkeyChanged)

public:
    explicit TrayAndHotkeyManager(QObject *parent = nullptr);
    ~TrayAndHotkeyManager() override;

    bool hotkeyRegistered() const { return m_hotkeyOk; }
    QString hotkeyLabel() const { return m_hotkeyLabel; }

    /// Dynamically re-register the global QuickBar hotkey (e.g. "Alt+`", "Ctrl+Alt+F", "Alt+Space").
    Q_INVOKABLE bool setHotkey(const QString &label);

    /// Show a native Windows tray balloon notification (used when minimizing to tray).
    Q_INVOKABLE void showTrayNotice(const QString &title, const QString &message);

    /// Update localized tray menu labels and tooltip text (called on startup and locale change).
    void updateTrayStrings(const QString &tipFormat,
                           const QString &showLabel,
                           const QString &quickBarFormat,
                           const QString &rescanLabel,
                           const QString &trimLabel,
                           const QString &quitLabel);

    QString trayShowLabel() const { return m_strShow; }
    QString trayQuickBarFormat() const { return m_strQuickBarFmt; }
    QString trayRescanLabel() const { return m_strRescan; }
    QString trayTrimLabel() const { return m_strTrim; }
    QString trayQuitLabel() const { return m_strQuit; }
    unsigned int taskbarCreatedMsg() const { return m_taskbarCreatedMsg; }
    void readdTrayIcon();

signals:
    void hotkeyChanged();
    void showMainWindowRequested();
    void toggleQuickBarRequested();
    void rescanRequested();
    void trimMemoryRequested();
    void quitRequested();
    void openCliFileRequested(const QString &path);

private:
    void initNative();
    void teardownNative();
    void updateTrayTip();

    void *m_hwnd = nullptr;
    void *m_icon = nullptr;
    bool m_ownsIcon = false;
    bool m_trayAdded = false;
    bool m_hotkeyOk = false;
    unsigned int m_hotkeyMods = 0;
    unsigned int m_hotkeyVk = 0;
    unsigned int m_taskbarCreatedMsg = 0;
    QString m_hotkeyLabel = QStringLiteral("Alt+`");
    QString m_strTipFmt = QStringLiteral("FontManager ({hotkey})");
    QString m_strShow = QStringLiteral("显示主窗口 FontManager");
    QString m_strQuickBarFmt = QStringLiteral("速览选字浮窗 ({hotkey})");
    QString m_strRescan = QStringLiteral("重新扫描字库");
    QString m_strTrim = QStringLiteral("释放缓存与显存");
    QString m_strQuit = QStringLiteral("退出 FontManager");
};

} // namespace zfm
