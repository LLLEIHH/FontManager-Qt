pragma Singleton
import QtQuick

QtObject {
    id: theme

    property bool dark: true
    // Active UI density multiplier (1.0 = standard 1080p density, up to 2.0 for 4K)
    property real uiScale: 1.0
    property real dpr: 1.0

    // Scaled logical dimension helper
    function dp(value) {
        return Math.round(value * uiScale)
    }

    // Scaled typography size (minimum floor avoids unreadably tiny 9px text on 4K)
    function fs(value) {
        return Math.max(10, Math.round(value * uiScale))
    }

    // Physical-pixel hairline: guarantees crisp 1px borders at 125% / 150% / 175% / 200% DPI
    function hairline() {
        var ratio = dpr > 0 ? dpr : 1.0
        return 1.0 / ratio
    }

    // Refined 4K HiDPI surface & semantic tokens (dark + crisp neutral light mode)
    readonly property color canvas: dark ? "#0c0d10" : "#f8f9fb"
    readonly property color sidebarBg: dark ? "#111216" : "#f1f3f6"
    readonly property color panelBg: dark ? "#15171c" : "#ffffff"
    readonly property color cardBg: dark ? "#14161b" : "#ffffff"
    readonly property color cardHover: dark ? "#1a1d24" : "#f5f7fa"
    readonly property color cardSelected: dark ? "#1e222b" : "#eef2f8"
    readonly property color scrim: dark ? "#c8060709" : "#b8e6e9ef"

    readonly property color e1: dark ? "#0dffffff" : "#08141a24"
    readonly property color e2: dark ? "#14ffffff" : "#0f141a24"
    readonly property color e3: dark ? "#1effffff" : "#18141a24"
    readonly property color e4: dark ? "#28ffffff" : "#24141a24"

    readonly property color textPrimary: dark ? "#ededf0" : "#14161f"
    readonly property color textSecondary: dark ? "#a8ededf0" : "#b014161f"
    readonly property color textTertiary: dark ? "#6ee8e8ef" : "#7814161f"
    readonly property color textDisabled: dark ? "#42e8e8ef" : "#4814161f"
    readonly property string previewHex: dark ? "#ededf0" : "#14161f"

    readonly property color border: dark ? "#1affffff" : "#160f172a"
    readonly property color borderHover: dark ? "#34ffffff" : "#2c0f172a"
    readonly property color accent: dark ? "#e4e4ec" : "#272732"
    readonly property color accentSoft: dark ? "#2cd4d4e0" : "#1f272732"
    readonly property color activeGreen: dark ? "#4ade80" : "#15803d"
    readonly property color greenBg: dark ? "#224ade80" : "#1a16a34a"
    readonly property color starAmber: dark ? "#fbbf24" : "#b45309"
    readonly property color amberBg: dark ? "#22fbbf24" : "#1ad97706"
    readonly property color expiryRed: dark ? "#f05252" : "#c81e1e"
    readonly property color redBg: dark ? "#24f05252" : "#18dc2626"
    readonly property color blueAccent: dark ? "#60a5fa" : "#2563eb"
    readonly property color blueBg: dark ? "#2260a5fa" : "#182563eb"

    readonly property string fontUi: Qt.platform.os === "windows"
        ? "Segoe UI, Microsoft YaHei UI, Inter, sans-serif"
        : "Inter, PingFang SC, Noto Sans CJK SC, sans-serif"
    readonly property string fontMono: "JetBrains Mono, Cascadia Mono, Consolas, monospace"

    readonly property int ctlH: dp(30)
    readonly property int ctlSmH: dp(24)
    readonly property int radiusLg: dp(11)
    readonly property int radius: dp(8)
    readonly property int radiusSm: dp(5)
}
