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

    // Motion-aware animation duration
    function animMs(ms) {
        return reduceMotion ? 1 : ms
    }

    // Refined minimalist design-tool palette (Linear / Figma / FontBase inspired)
    // Neutral graphite primary + crisp cobalt blue interactive focus (#2563EB light / #5B9BFF dark)
    readonly property color canvas: dark ? "#0d0e11" : "#f4f5f7"
    readonly property color sidebarBg: dark ? "#111216" : "#f8f9fb"
    readonly property color panelBg: dark ? "#17181d" : "#ffffff"
    readonly property color cardBg: dark ? "#14151a" : "#ffffff"
    readonly property color cardHover: dark ? "#1a1c23" : "#fcfdff"
    readonly property color cardSelected: dark ? "#172033" : "#eff5ff"
    readonly property color surfaceRaised: dark ? "#23252f" : "#ffffff"
    readonly property color shadowSoft: dark ? "#38000000" : "#0b0f172a"
    readonly property color shadowDeep: dark ? "#5c000000" : "#150f172a"
    readonly property color scrim: dark ? "#c808090c" : "#a8e4e7ee"

    readonly property color e1: dark ? "#0affffff" : "#080f172a"
    readonly property color e2: dark ? "#14ffffff" : "#0f0f172a"
    readonly property color e3: dark ? "#1effffff" : "#170f172a"
    readonly property color e4: dark ? "#28ffffff" : "#210f172a"

    readonly property color textPrimary: dark ? "#f0f1f5" : "#111318"
    readonly property color textSecondary: dark ? "#a0a5b4" : "#525866"
    readonly property color textTertiary: dark ? "#6c7182" : "#868c98"
    readonly property color textDisabled: dark ? "#434756" : "#b4b9c4"
    readonly property color previewColor: dark ? "#f0f1f5" : "#111318"
    readonly property string previewHex: dark ? "#f0f1f5" : "#111318"

    readonly property color border: dark ? "#15ffffff" : "#140f172a"
    readonly property color borderSubtle: dark ? "#0cffffff" : "#0c0f172a"
    readonly property color borderHover: dark ? "#2bffffff" : "#260f172a"
    readonly property color accent: dark ? "#e4e5ec" : "#27272a"
    readonly property color accentSoft: dark ? "#22e4e5ec" : "#1227272a"
    readonly property color focusBlue: dark ? "#5b9bff" : "#2563eb"
    readonly property color focusBlueSoft: dark ? "#225b9bff" : "#142563eb"
    readonly property color focusBlueBorder: dark ? "#665b9bff" : "#552563eb"
    readonly property color activeGreen: dark ? "#4ade80" : "#16a34a"
    readonly property color greenBg: dark ? "#1e4ade80" : "#1516a34a"
    readonly property color starAmber: dark ? "#fbbf24" : "#d97706"
    readonly property color amberBg: dark ? "#1efbbf24" : "#16d97706"
    readonly property color expiryRed: dark ? "#f87171" : "#dc2626"
    readonly property color redBg: dark ? "#20f87171" : "#14dc2626"
    readonly property color blueAccent: dark ? "#5b9bff" : "#2563eb"
    readonly property color blueBg: dark ? "#225b9bff" : "#142563eb"

    // Application UI uses Microsoft YaHei universally (rendered via built-in FreeType,
    // never Windows GDI/DirectWrite); font previews use their own font via Rust swash.
    readonly property string fontUi: "Microsoft YaHei"
    readonly property string fontMono: "Microsoft YaHei"

    readonly property int ctlH: dp(28)
    readonly property int ctlLgH: dp(30)
    readonly property int ctlSmH: dp(24)
    readonly property int radiusLg: dp(11)
    readonly property int radius: dp(8)
    readonly property int radiusSm: dp(6)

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
