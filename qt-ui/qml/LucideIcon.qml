import QtQuick

// Crisp vector icon renderer matching original FontManager's Lucide + custom Titlebar glyphs.
// Uses QtSvg (qsvg.dll) rasterized at exact physical monitor DPI (size * Theme.dpr).
Item {
    id: ico

    property string name: ""
    property real size: Theme.dp(14)
    property color color: Theme.textSecondary
    property color cutoutColor: Theme.canvas
    property bool filled: false
    property real strokeWidth: 1.6

    implicitWidth: Math.round(size)
    implicitHeight: Math.round(size)

    function colorHex(c) {
        var r = Math.round(c.r * 255).toString(16).padStart(2, "0")
        var g = Math.round(c.g * 255).toString(16).padStart(2, "0")
        var b = Math.round(c.b * 255).toString(16).padStart(2, "0")
        return "#" + r + g + b
    }

    function buildSvg(iconName, fg, bg, isFilled, sw) {
        if (!iconName) return ""
        var fillAttr = isFilled ? fg : "none"

        // Custom original Titlebar glyphs
        if (iconName === "settings") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" fill="none" stroke="' + fg + '" stroke-width="1.5" stroke-linecap="round">'
                 + '<line x1="2.75" y1="4.75" x2="7.5" y2="4.75"/>'
                 + '<line x1="12.9" y1="4.75" x2="13.25" y2="4.75"/>'
                 + '<circle cx="10.2" cy="4.75" r="2"/>'
                 + '<line x1="2.75" y1="11.25" x2="3.1" y2="11.25"/>'
                 + '<line x1="8.5" y1="11.25" x2="13.25" y2="11.25"/>'
                 + '<circle cx="5.8" cy="11.25" r="2"/>'
                 + '</svg>'
        }
        if (iconName === "import-folder") {
            return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">'
                 + '<g transform="scale(0.86)" stroke="' + fg + '" stroke-width="' + sw + '" stroke-linecap="round" stroke-linejoin="round">'
                 + '<path d="m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"/>'
                 + '</g>'
                 + '<g stroke-linecap="round" fill="none">'
                 + '<path d="M17.9 14.7v6.3" stroke="' + bg + '" stroke-width="4.2"/>'
                 + '<path d="M14.7 17.85h6.3" stroke="' + bg + '" stroke-width="4.2"/>'
                 + '<path d="M17.9 14.7v6.3" stroke="' + fg + '" stroke-width="' + sw + '"/>'
                 + '<path d="M14.7 17.85h6.3" stroke="' + fg + '" stroke-width="' + sw + '"/>'
                 + '</g></svg>'
        }

        var body = ""
        switch (iconName) {
        case "search":
            body = '<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>'
            break
        case "type":
            body = '<polyline points="4 7 4 4 20 4 20 7"/><line x1="9" x2="15" y1="20" y2="20"/><line x1="12" x2="12" y1="4" y2="20"/>'
            break
        case "x":
            body = '<path d="M18 6 6 18"/><path d="m6 6 12 12"/>'
            break
        case "check":
            body = '<path d="M20 6 9 17l-5-5"/>'
            break
        case "filter":
            body = '<polygon points="22 3 2 3 10 12.46 10 19 14 21 14 12.46 22 3"/>'
            break
        case "arrow-up-down":
            body = '<path d="m21 16-4 4-4-4"/><path d="M17 20V4"/><path d="m3 8 4-4 4 4"/><path d="M7 4v16"/>'
            break
        case "columns-2":
            body = '<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M12 3v18"/>'
            break
        case "rows-2":
            body = '<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M3 12h18"/>'
            break
        case "layout-grid":
            body = '<rect width="7" height="7" x="3" y="3" rx="1"/><rect width="7" height="7" x="14" y="3" rx="1"/><rect width="7" height="7" x="14" y="14" rx="1"/><rect width="7" height="7" x="3" y="14" rx="1"/>'
            break
        case "list":
            body = '<line x1="3" x2="3.01" y1="6" y2="6"/><line x1="3" x2="3.01" y1="12" y2="12"/><line x1="3" x2="3.01" y1="18" y2="18"/><line x1="8" x2="21" y1="6" y2="6"/><line x1="8" x2="21" y1="12" y2="12"/><line x1="8" x2="21" y1="18" y2="18"/>'
            break
        case "columns-3":
            body = '<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M9 3v18"/><path d="M15 3v18"/>'
            break
        case "refresh-cw":
            body = '<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/>'
            break
        case "panel-top":
            body = '<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M3 9h18"/>'
            break
        case "library":
            body = '<path d="m16 6 4 14"/><path d="M12 6v14"/><path d="M8 8v12"/><path d="M4 4v16"/>'
            break
        case "star":
            body = '<polygon fill="' + fillAttr + '" points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/>'
            break
        case "history":
            body = '<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/><path d="M12 7v5l4 2"/>'
            break
        case "power":
            body = '<path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.77.04"/>'
            break
        case "clock":
            body = '<circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/>'
            break
        case "power-off":
            body = '<path d="M18.36 6.64A9 9 0 0 1 20.77 15"/><path d="M6.16 6.16a9 9 0 1 0 12.68 12.68"/><path d="M12 2v4"/><path d="m2 2 20 20"/>'
            break
        case "monitor":
            body = '<rect width="20" height="14" x="2" y="3" rx="2"/><line x1="8" x2="16" y1="21" y2="21"/><line x1="12" x2="12" y1="17" y2="21"/>'
            break
        case "sliders":
            body = '<line x1="21" x2="14" y1="4" y2="4"/><line x1="10" x2="3" y1="4" y2="4"/><line x1="21" x2="12" y1="12" y2="12"/><line x1="8" x2="3" y1="12" y2="12"/><line x1="21" x2="16" y1="20" y2="20"/><line x1="12" x2="3" y1="20" y2="20"/><line x1="14" x2="14" y1="2" y2="6"/><line x1="8" x2="8" y1="10" y2="14"/><line x1="16" x2="16" y1="18" y2="22"/>'
            break
        case "camera":
            body = '<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3z"/><circle cx="12" cy="13" r="3"/>'
            break
        case "folder-open":
            body = '<path d="m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"/>'
            break
        case "file-up":
            body = '<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"/><path d="M14 2v4a2 2 0 0 0 2 2h4"/><path d="M12 12v6"/><path d="m15 15-3-3-3 3"/>'
            break
        case "plus":
            body = '<path d="M5 12h14"/><path d="M12 5v14"/>'
            break
        case "tag":
            body = '<path d="M12.586 2.586A2 2 0 0 0 11.172 2H4a2 2 0 0 0-2 2v7.172a2 2 0 0 0 .586 1.414l8.704 8.704a2.426 2.426 0 0 0 3.42 0l6.58-6.58a2.426 2.426 0 0 0 0-3.42z"/><circle cx="7.5" cy="7.5" r="0.9" fill="' + fg + '"/>'
            break
        case "sparkles":
            body = '<path d="M9.937 15.5A2 2 0 0 0 8.5 14.063l-6.135-1.582a.5.5 0 0 1 0-.962L8.5 9.936A2 2 0 0 0 9.937 8.5l1.582-6.135a.5.5 0 0 1 .963 0L14.063 8.5A2 2 0 0 0 15.5 9.937l6.135 1.581a.5.5 0 0 1 0 .964L15.5 14.063a2 2 0 0 0-1.437 1.437l-1.582 6.135a.5.5 0 0 1-.963 0z"/>'
            break
        case "globe":
            body = '<circle cx="12" cy="12" r="10"/><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/><path d="M2 12h20"/>'
            break
        case "trash-2":
            body = '<path d="M3 6h18"/><path d="M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6"/><path d="M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"/><line x1="10" x2="10" y1="11" y2="17"/><line x1="14" x2="14" y1="11" y2="17"/>'
            break
        case "info":
            body = '<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>'
            break
        case "keyboard":
            body = '<rect width="20" height="16" x="2" y="4" rx="2"/><path d="M6 8h.01"/><path d="M10 8h.01"/><path d="M14 8h.01"/><path d="M18 8h.01"/><path d="M8 12h.01"/><path d="M12 12h.01"/><path d="M16 12h.01"/><path d="M7 16h10"/>'
            break
        case "copy":
            body = '<rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/>'
            break
        case "layers":
            body = '<polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/>'
            break
        case "lock":
            body = '<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/>'
            break
        case "alert-triangle":
            body = '<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"/><path d="M12 9v4"/><path d="M12 17h.01"/>'
            break
        case "chevron-right":
            body = '<path d="m9 18 6-6-6-6"/>'
            break
        case "chevron-down":
            body = '<path d="m6 9 6 6 6-6"/>'
            break
        case "download":
            body = '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" x2="12" y1="15" y2="3"/>'
            break
        case "rotate-ccw":
            body = '<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/>'
            break
        case "external-link":
            body = '<path d="M15 3h6v6"/><path d="M10 14 21 3"/><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>'
            break
        case "pencil":
            body = '<path d="M17 3a2.85 2.83 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5Z"/>'
            break
        case "eye":
            body = '<path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7Z"/><circle cx="12" cy="12" r="3"/>'
            break
        case "eye-off":
            body = '<path d="M9.88 9.88a3 3 0 1 0 4.24 4.24"/><path d="M10.73 5.08A10.43 10.43 0 0 1 12 5c7 0 10 7 10 7a13.16 13.16 0 0 1-1.67 2.68"/><path d="M6.61 6.61A13.526 13.526 0 0 0 2 12s3 7 10 7a9.74 9.74 0 0 0 5.39-1.61"/><line x1="2" x2="22" y1="2" y2="22"/>'
            break
        case "command":
            body = '<path d="M15 6v12a3 3 0 1 0 3-3H6a3 3 0 1 0 3 3V6a3 3 0 1 0-3 3h12a3 3 0 1 0-3-3"/>'
            break
        default:
            return ""
        }

        return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + fg
             + '" stroke-width="' + sw + '" stroke-linecap="round" stroke-linejoin="round">'
             + body + '</svg>'
    }

    Image {
        anchors.fill: parent
        smooth: true
        antialiasing: true
        mipmap: false
        asynchronous: false
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(
            Math.max(16, Math.round(ico.implicitWidth * Math.max(1.0, Theme.dpr))),
            Math.max(16, Math.round(ico.implicitHeight * Math.max(1.0, Theme.dpr))))
        source: {
            var svg = ico.buildSvg(
                ico.name,
                ico.colorHex(ico.color),
                ico.colorHex(ico.cutoutColor),
                ico.filled,
                ico.strokeWidth)
            return svg ? ("data:image/svg+xml;utf8," + encodeURIComponent(svg)) : ""
        }
    }
}
