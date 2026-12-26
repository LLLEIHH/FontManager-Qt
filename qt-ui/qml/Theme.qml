pragma Singleton
import QtQuick

QtObject {
    id: theme

    property bool dark: true
    property real uiScale: 1.0
    property real dpr: 1.0
    property bool reduceMotion: false
    property int localeRev: 0
    property string localeCode: "zh-CN"
    property var localeMap: ({})

    // Reactive i18n lookup with optional `{placeholder}` interpolation.
    // Reading `localeRev` and `localeMap` registers automatic QML property bindings.
    function t(key, fallback, vars) {
        var _ = localeRev
        var map = localeMap
        var raw = map ? map[key] : undefined
        var s = (raw !== undefined && raw !== null && String(raw).length > 0)
            ? String(raw)
            : (fallback !== undefined ? String(fallback) : String(key))
        if (vars) {
            for (var k in vars) {
                s = s.split("{" + k + "}").join(String(vars[k]))
            }
        }
        return s
    }

    // CLDR cardinal plural category for the 9 shipped locales, with automatic fallback to `_other`.
    function pluralSuffix(n) {
        var c = Math.abs(Math.floor(Number(n) || 0))
        var loc = (localeCode || "").toLowerCase()
        if (loc.indexOf("zh") === 0 || loc.indexOf("ja") === 0 || loc.indexOf("ko") === 0) return "other"
        if (loc.indexOf("ru") === 0) {
            var m10 = c % 10, m100 = c % 100
            if (m10 === 1 && m100 !== 11) return "one"
            if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return "few"
            return "many"
        }
        if (loc.indexOf("fr") === 0) return (c === 0 || c === 1) ? "one" : "other"
        return c === 1 ? "one" : "other"
    }

    function tp(baseKey, count, fallback, vars) {
        var _ = localeRev
        var map = localeMap
        var cat = pluralSuffix(count)
        var picked = baseKey + "_" + cat
        if (!map || !map[picked]) {
            if (cat === "many" && map && map[baseKey + "_other"]) picked = baseKey + "_other"
            else if (map && map[baseKey + "_other"]) picked = baseKey + "_other"
            else if (map && map[baseKey]) picked = baseKey
        }
        var merged = { count: count }
        if (vars) {
            for (var k in vars) merged[k] = vars[k]
        }
        return t(picked, fallback, merged)
    }

    // Scaled logical dimension helper
    function dp(value) {
        return Math.round(value * uiScale)
    }

    // Scaled typography size (minimum floor avoids unreadably tiny text on 4K)
    function fs(value) {
        return Math.max(10, Math.round(value * uiScale))
    }

    // Physical-pixel hairline: guarantees crisp 1px borders at 100% / 125% / 150% / 175% / 200% DPI
    function hairline() {
        var ratio = dpr > 0 ? dpr : 1.0
        return 1.0 / ratio
    }

    // Motion-aware animation duration & unified motion scale (CRAFT=8, MOTION=4)
    function animMs(ms) {
        return reduceMotion ? 1 : ms
    }
    readonly property int motionInstant: animMs(80)
    readonly property int motionFast: animMs(120)
    readonly property int motionBase: animMs(180)
    readonly property int motionMedium: animMs(220)
    readonly property int motionExit: animMs(140)

    // Refined minimalist design-tool palette (Linear / Figma / FontBase inspired)
    // Neutral graphite surface stack + unified cobalt blue interactive accent (#2563EB light / #5B9BFF dark)
    readonly property color canvas: dark ? "#0c0d10" : "#f3f4f6"
    readonly property color sidebarBg: dark ? "#101115" : "#f7f8fa"
    readonly property color panelBg: dark ? "#16171d" : "#ffffff"
    readonly property color cardBg: dark ? "#13141a" : "#ffffff"
    readonly property color cardHover: dark ? "#191b23" : "#fafbff"
    readonly property color cardSelected: dark ? "#162136" : "#eef4ff"
    readonly property color surfaceRaised: dark ? "#20222c" : "#ffffff"
    readonly property color surfaceSunken: dark ? "#090a0d" : "#eceef2"

    // Dark-mode top-edge inner highlights (replace invisible black shadows on near-black) + light-mode layered shadows
    readonly property color edgeHighlight: dark ? "#16ffffff" : "transparent"
    readonly property color edgeHighlightStrong: dark ? "#24ffffff" : "transparent"
    readonly property color shadowSoft: dark ? "#28000000" : "#0a0f172a"
    readonly property color shadowDirect: dark ? "#42000000" : "#120f172a"
    readonly property color shadowDeep: dark ? "#64000000" : "#1a0f172a"
    readonly property color scrim: dark ? "#b808090c" : "#520f172a"
    readonly property color scrimSubtle: dark ? "#8008090c" : "#360f172a"

    readonly property color e1: dark ? "#0affffff" : "#070f172a"
    readonly property color e2: dark ? "#14ffffff" : "#0e0f172a"
    readonly property color e3: dark ? "#1effffff" : "#160f172a"
    readonly property color e4: dark ? "#28ffffff" : "#200f172a"

    readonly property color textPrimary: dark ? "#f1f2f6" : "#111318"
    readonly property color textSecondary: dark ? "#a1a6b5" : "#4f5665"
    readonly property color textTertiary: dark ? "#6e7384" : "#7d8494"
    readonly property color textDisabled: dark ? "#454958" : "#b2b8c4"
    readonly property color previewColor: dark ? "#f1f2f6" : "#111318"
    readonly property string previewHex: dark ? "#f1f2f6" : "#111318"

    readonly property color border: dark ? "#16ffffff" : "#150f172a"
    readonly property color borderSubtle: dark ? "#0cffffff" : "#0c0f172a"
    readonly property color borderHover: dark ? "#2cffffff" : "#280f172a"

    // Neutral high-contrast chrome token (non-interactive emphasis) + unified Cobalt interactive scale
    readonly property color accent: dark ? "#e4e5ec" : "#27272a"
    readonly property color accentSoft: dark ? "#22e4e5ec" : "#1227272a"
    readonly property color focusBlue: dark ? "#5b9bff" : "#2563eb"
    readonly property color focusBlueHover: dark ? "#6ea8ff" : "#1d4ed8"
    readonly property color focusBluePressed: dark ? "#4788f5" : "#1e40af"
    readonly property color focusBlueSoft: dark ? "#1f5b9bff" : "#122563eb"
    readonly property color focusBlueSoftHover: dark ? "#2d5b9bff" : "#1e2563eb"
    readonly property color focusBlueBorder: dark ? "#5e5b9bff" : "#4d2563eb"
    readonly property color onPrimary: "#ffffff"
    readonly property color onDanger: "#ffffff"

    // Functional semantic status tokens
    readonly property color activeGreen: dark ? "#4ade80" : "#16a34a"
    readonly property color greenBg: dark ? "#1c4ade80" : "#1416a34a"
    readonly property color greenBorder: dark ? "#554ade80" : "#4516a34a"
    readonly property color starAmber: dark ? "#fbbf24" : "#d97706"
    readonly property color amberBg: dark ? "#1cfbbf24" : "#14d97706"
    readonly property color amberBorder: dark ? "#55fbbf24" : "#45d97706"
    readonly property color expiryRed: dark ? "#f87171" : "#dc2626"
    readonly property color redBg: dark ? "#1ef87171" : "#14dc2626"
    readonly property color redBorder: dark ? "#55f87171" : "#48dc2626"
    readonly property color dangerHover: dark ? "#fb8484" : "#b91c1c"
    readonly property color dangerPressed: dark ? "#ef5350" : "#991b1b"

    // Backwards-compatible aliases to unified cobalt accent
    readonly property color blueAccent: focusBlue
    readonly property color blueBg: focusBlueSoft

    // UI uses Microsoft YaHei (FreeType CJK clarity); tabular/technical metadata uses Consolas with YaHei fallback.
    readonly property string fontUi: "Microsoft YaHei"
    readonly property string fontMono: "Consolas"

    // Control heights, 8pt-aligned spacing scale, and varied role-based radii
    readonly property int ctlH: dp(28)
    readonly property int ctlLgH: dp(32)
    readonly property int ctlSmH: dp(24)
    readonly property int spaceXs: dp(4)
    readonly property int spaceSm: dp(8)
    readonly property int spaceMd: dp(12)
    readonly property int spaceLg: dp(16)
    readonly property int spaceXl: dp(24)
    readonly property int radiusLg: dp(14)
    readonly property int radius: dp(10)
    readonly property int radiusSm: dp(6)
    readonly property int radiusXs: dp(4)

    // 10 semantic tag colors matching original TagDock
    function tagColorHex(key) {
        if (dark) {
            switch (key) {
            case "gray":   return "#9ca3af"
            case "red":    return "#f87171"
            case "orange": return "#fb923c"
            case "amber":  return "#fbbf24"
            case "green":  return "#4ade80"
            case "teal":   return "#2dd4bf"
            case "blue":   return "#60a5fa"
            case "indigo": return "#818cf8"
            case "violet": return "#a78bfa"
            case "pink":   return "#f472b6"
            default:       return "#8c8c98"
            }
        } else {
            switch (key) {
            case "gray":   return "#6b7280"
            case "red":    return "#dc2626"
            case "orange": return "#ea580c"
            case "amber":  return "#d97706"
            case "green":  return "#16a34a"
            case "teal":   return "#0d9488"
            case "blue":   return "#2563eb"
            case "indigo": return "#4f46e5"
            case "violet": return "#7c3aed"
            case "pink":   return "#db2777"
            default:       return "#71717a"
            }
        }
    }

    function copyrightLabel(cls, expired) {
        if (expired) return t("copyright.expired", "版权已到期")
        switch (cls) {
        case "free":
        case "free_commercial": return t("copyright.free_commercial", "商用免费")
        case "free_personal":   return t("copyright.free_personal", "个人免费")
        case "paid":            return t("copyright.paid", "收费")
        case "timelimited":     return t("copyright.timelimited", "有时间限制")
        default:                return t("copyright.unknown", "未知")
        }
    }

    function copyrightBadgeLabel(cls, overrideStatus, expiry, expired) {
        if (expired) return t("copyright.expired", "版权已到期")
        var ov = (overrideStatus || "auto")
        if (ov === "paid") return t("copyright.paidBadge", "永久授权")
        if (ov === "timelimited") {
            return (expiry && expiry.length > 0)
                ? t("copyright.purchasedWithDate", "已购买（{date}）", { date: expiry })
                : t("copyright.purchasedBadge", "已购买")
        }
        return copyrightLabel(cls, false)
    }

    function autoLicenseLabel(cls) {
        switch (cls) {
        case "free":
        case "free_commercial": return t("license.open", "可能是开放许可")
        case "free_personal":   return t("license.personal", "免费，但仅限个人使用")
        case "paid":            return t("license.restrictive", "可能有使用限制")
        case "timelimited":     return t("copyright.timelimited", "有时间限制")
        default:                return t("license.unknown", "许可未识别")
        }
    }

    function copyrightBg(cls, expired) {
        if (expired) return redBg
        switch (cls) {
        case "free":
        case "free_commercial": return greenBg
        case "free_personal":   return blueBg
        case "paid":            return amberBg
        case "timelimited":     return amberBg
        default:                return e2
        }
    }

    function copyrightFg(cls, expired) {
        if (expired) return expiryRed
        switch (cls) {
        case "free":
        case "free_commercial": return activeGreen
        case "free_personal":   return blueAccent
        case "paid":            return starAmber
        case "timelimited":     return starAmber
        default:                return textTertiary
        }
    }

    function formatBytes(bytes) {
        if (!bytes || bytes <= 0) return "0 B"
        if (bytes < 1024) return bytes + " B"
        if (bytes < 1048576) return (bytes / 1024).toFixed(1) + " KB"
        return (bytes / 1048576).toFixed(2) + " MB"
    }
}
