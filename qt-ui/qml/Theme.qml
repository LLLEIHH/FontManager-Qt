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

    // Design tokens aligned with src/design/tokens.css
    readonly property color canvas: dark ? "#0e0e0e" : "#ffffff"
    readonly property color sidebarBg: dark ? "#121214" : "#f7f7f9"
    readonly property color panelBg: dark ? "#161618" : "#fcfcfd"
    readonly property color e1: dark ? "#0affffff" : "#0a161620"
    readonly property color e2: dark ? "#12ffffff" : "#12161620"
    readonly property color e3: dark ? "#1affffff" : "#a8fdfdff"
    readonly property color e4: dark ? "#22ffffff" : "#c8fdfdff"

    readonly property color textPrimary: dark ? "#e8e8e8" : "#1c1c24"
    readonly property color textSecondary: dark ? "#99e8e8e8" : "#9e1c1c26"
    readonly property color textTertiary: dark ? "#66e8e8e8" : "#701c1c26"
    readonly property color textDisabled: dark ? "#40e8e8e8" : "#471c1c26"
    readonly property string previewHex: dark ? "#e8e8e8" : "#1c1c24"

    readonly property color border: dark ? "#17ffffff" : "#1a000000"
    readonly property color borderHover: dark ? "#2effffff" : "#2e000000"
    readonly property color accent: dark ? "#d4d4d8" : "#3f3f46"
    readonly property color accentSoft: dark ? "#38d4d4d8" : "#283f3f46"
    readonly property color activeGreen: dark ? "#4ade80" : "#16a34a"
    readonly property color starAmber: dark ? "#fbbf24" : "#d97706"
    readonly property color expiryRed: dark ? "#e5484d" : "#d13438"

    readonly property string fontUi: Qt.platform.os === "windows"
        ? "Segoe UI, Microsoft YaHei UI, Inter, sans-serif"
        : "Inter, PingFang SC, Noto Sans CJK SC, sans-serif"
    readonly property string fontMono: "JetBrains Mono, Cascadia Mono, Consolas, monospace"

    readonly property int ctlH: dp(30)
    readonly property int ctlSmH: dp(24)
    readonly property int radius: dp(8)
    readonly property int radiusSm: dp(5)
}
