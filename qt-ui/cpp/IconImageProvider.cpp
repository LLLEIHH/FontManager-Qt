#include "IconImageProvider.h"

#include <QByteArray>
#include <QCache>
#include <QHash>
#include <QMutex>
#include <QMutexLocker>
#include <QPainter>
#include <QSvgRenderer>

namespace zfm {

namespace {

constexpr qsizetype kIconCacheMaxBytes = 4 * 1024 * 1024;

QMutex &cacheMutex() {
    static QMutex m;
    return m;
}

QCache<QString, QImage> &iconCache() {
    static QCache<QString, QImage> c(kIconCacheMaxBytes);
    return c;
}

QByteArray sanitizeHex6(const QString &raw, const char *fallback) {
    QString s = raw.trimmed();
    if (s.startsWith(QLatin1Char('#'))) s.remove(0, 1);
    if (s.size() != 6) return QByteArray(fallback);
    for (const QChar ch : s) {
        const ushort u = ch.unicode();
        const bool ok = (u >= '0' && u <= '9') || (u >= 'a' && u <= 'f') || (u >= 'A' && u <= 'F');
        if (!ok) return QByteArray(fallback);
    }
    QByteArray out;
    out.reserve(7);
    out.append('#');
    out.append(s.toLower().toLatin1());
    return out;
}

// Static lookup table of all Lucide 24x24 icon bodies.
// Placeholders: `$F` -> fillAttr (fg or "none"), `$C` -> fg color.
const QHash<QString, QByteArray> &iconBodies() {
    static const QHash<QString, QByteArray> map = {
        {QStringLiteral("search"), R"(<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>)"},
        {QStringLiteral("type"), R"(<polyline points="4 7 4 4 20 4 20 7"/><line x1="9" x2="15" y1="20" y2="20"/><line x1="12" x2="12" y1="4" y2="20"/>)"},
        {QStringLiteral("x"), R"(<path d="M18 6 6 18"/><path d="m6 6 12 12"/>)"},
        {QStringLiteral("minus"), R"(<path d="M5 12h14"/>)"},
        {QStringLiteral("square"), R"(<rect width="16" height="16" x="4" y="4" rx="2"/>)"},
        {QStringLiteral("restore"), R"(<rect width="12" height="12" x="4" y="8" rx="1.5"/><path d="M8 8V6a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-2"/>)"},
        {QStringLiteral("check"), R"(<path d="M20 6 9 17l-5-5"/>)"},
        {QStringLiteral("filter"), R"(<polygon points="22 3 2 3 10 12.46 10 19 14 21 14 12.46 22 3"/>)"},
        {QStringLiteral("arrow-up-down"), R"(<path d="m21 16-4 4-4-4"/><path d="M17 20V4"/><path d="m3 8 4-4 4 4"/><path d="M7 4v16"/>)"},
        {QStringLiteral("columns-2"), R"(<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M12 3v18"/>)"},
        {QStringLiteral("rows-2"), R"(<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M3 12h18"/>)"},
        {QStringLiteral("layout-grid"), R"(<rect width="7" height="7" x="3" y="3" rx="1"/><rect width="7" height="7" x="14" y="3" rx="1"/><rect width="7" height="7" x="14" y="14" rx="1"/><rect width="7" height="7" x="3" y="14" rx="1"/>)"},
        {QStringLiteral("list"), R"(<line x1="3" x2="3.01" y1="6" y2="6"/><line x1="3" x2="3.01" y1="12" y2="12"/><line x1="3" x2="3.01" y1="18" y2="18"/><line x1="8" x2="21" y1="6" y2="6"/><line x1="8" x2="21" y1="12" y2="12"/><line x1="8" x2="21" y1="18" y2="18"/>)"},
        {QStringLiteral("columns-3"), R"(<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M9 3v18"/><path d="M15 3v18"/>)"},
        {QStringLiteral("refresh-cw"), R"(<path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/>)"},
        {QStringLiteral("panel-top"), R"(<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M3 9h18"/>)"},
        {QStringLiteral("panel-left"), R"(<rect width="18" height="18" x="3" y="3" rx="2"/><path d="M9 3v18"/>)"},
        {QStringLiteral("library"), R"(<path d="m16 6 4 14"/><path d="M12 6v14"/><path d="M8 8v12"/><path d="M4 4v16"/>)"},
        {QStringLiteral("star"), R"(<polygon fill="$F" points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/>)"},
        {QStringLiteral("history"), R"(<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/><path d="M12 7v5l4 2"/>)"},
        {QStringLiteral("power"), R"(<path d="M12 2v10"/><path d="M18.4 6.6a9 9 0 1 1-12.77.04"/>)"},
        {QStringLiteral("clock"), R"(<circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/>)"},
        {QStringLiteral("power-off"), R"(<path d="M18.36 6.64A9 9 0 0 1 20.77 15"/><path d="M6.16 6.16a9 9 0 1 0 12.68 12.68"/><path d="M12 2v4"/><path d="m2 2 20 20"/>)"},
        {QStringLiteral("monitor"), R"(<rect width="20" height="14" x="2" y="3" rx="2"/><line x1="8" x2="16" y1="21" y2="21"/><line x1="12" x2="12" y1="17" y2="21"/>)"},
        {QStringLiteral("sliders"), R"(<line x1="21" x2="14" y1="4" y2="4"/><line x1="10" x2="3" y1="4" y2="4"/><line x1="21" x2="12" y1="12" y2="12"/><line x1="8" x2="3" y1="12" y2="12"/><line x1="21" x2="16" y1="20" y2="20"/><line x1="12" x2="3" y1="20" y2="20"/><line x1="14" x2="14" y1="2" y2="6"/><line x1="8" x2="8" y1="10" y2="14"/><line x1="16" x2="16" y1="18" y2="22"/>)"},
        {QStringLiteral("camera"), R"(<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3z"/><circle cx="12" cy="13" r="3"/>)"},
        {QStringLiteral("folder-open"), R"(<path d="m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"/>)"},
        {QStringLiteral("file-up"), R"(<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"/><path d="M14 2v4a2 2 0 0 0 2 2h4"/><path d="M12 12v6"/><path d="m15 15-3-3-3 3"/>)"},
        {QStringLiteral("plus"), R"(<path d="M5 12h14"/><path d="M12 5v14"/>)"},
        {QStringLiteral("tag"), R"(<path d="M12.586 2.586A2 2 0 0 0 11.172 2H4a2 2 0 0 0-2 2v7.172a2 2 0 0 0 .586 1.414l8.704 8.704a2.426 2.426 0 0 0 3.42 0l6.58-6.58a2.426 2.426 0 0 0 0-3.42z"/><circle cx="7.5" cy="7.5" r="0.9" fill="$C"/>)"},
        {QStringLiteral("sparkles"), R"(<path d="M9.937 15.5A2 2 0 0 0 8.5 14.063l-6.135-1.582a.5.5 0 0 1 0-.962L8.5 9.936A2 2 0 0 0 9.937 8.5l1.582-6.135a.5.5 0 0 1 .963 0L14.063 8.5A2 2 0 0 0 15.5 9.937l6.135 1.581a.5.5 0 0 1 0 .964L15.5 14.063a2 2 0 0 0-1.437 1.437l-1.582 6.135a.5.5 0 0 1-.963 0z"/>)"},
        {QStringLiteral("globe"), R"(<circle cx="12" cy="12" r="10"/><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/><path d="M2 12h20"/>)"},
        {QStringLiteral("trash-2"), R"(<path d="M3 6h18"/><path d="M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6"/><path d="M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"/><line x1="10" x2="10" y1="11" y2="17"/><line x1="14" x2="14" y1="11" y2="17"/>)"},
        {QStringLiteral("info"), R"(<circle cx="12" cy="12" r="10"/><path d="M12 16v-4"/><path d="M12 8h.01"/>)"},
        {QStringLiteral("keyboard"), R"(<rect width="20" height="16" x="2" y="4" rx="2"/><path d="M6 8h.01"/><path d="M10 8h.01"/><path d="M14 8h.01"/><path d="M18 8h.01"/><path d="M8 12h.01"/><path d="M12 12h.01"/><path d="M16 12h.01"/><path d="M7 16h10"/>)"},
        {QStringLiteral("copy"), R"(<rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/>)"},
        {QStringLiteral("layers"), R"(<polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/>)"},
        {QStringLiteral("lock"), R"(<rect width="18" height="11" x="3" y="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/>)"},
        {QStringLiteral("alert-triangle"), R"(<path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"/><path d="M12 9v4"/><path d="M12 17h.01"/>)"},
        {QStringLiteral("chevron-right"), R"(<path d="m9 18 6-6-6-6"/>)"},
        {QStringLiteral("chevron-down"), R"(<path d="m6 9 6 6 6-6"/>)"},
        {QStringLiteral("download"), R"(<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" x2="12" y1="15" y2="3"/>)"},
        {QStringLiteral("rotate-ccw"), R"(<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/>)"},
        {QStringLiteral("external-link"), R"(<path d="M15 3h6v6"/><path d="M10 14 21 3"/><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>)"},
        {QStringLiteral("pencil"), R"(<path d="M17 3a2.85 2.83 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5Z"/>)"},
        {QStringLiteral("eye"), R"(<path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7Z"/><circle cx="12" cy="12" r="3"/>)"},
        {QStringLiteral("eye-off"), R"(<path d="M9.88 9.88a3 3 0 1 0 4.24 4.24"/><path d="M10.73 5.08A10.43 10.43 0 0 1 12 5c7 0 10 7 10 7a13.16 13.16 0 0 1-1.67 2.68"/><path d="M6.61 6.61A13.526 13.526 0 0 0 2 12s3 7 10 7a9.74 9.74 0 0 0 5.39-1.61"/><line x1="2" x2="22" y1="2" y2="22"/>)"},
        {QStringLiteral("command"), R"(<path d="M15 6v12a3 3 0 1 0 3-3H6a3 3 0 1 0 3 3V6a3 3 0 1 0-3 3h12a3 3 0 1 0-3-3"/>)"},
        {QStringLiteral("folder-sync"), R"(<path d="M9 20H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H20a2 2 0 0 1 2 2v.5"/><path d="M12 10v4h4"/><path d="m12 14 1.535-1.605a5 5 0 0 1 8 1.5"/><path d="M22 22v-4h-4"/><path d="m22 18-1.535 1.605a5 5 0 0 1-8-1.5"/>)"},
        {QStringLiteral("puzzle"), R"(<path d="M19.439 7.85c-.049.322.059.648.289.878l1.568 1.568c.47.47.706 1.087.706 1.704s-.235 1.233-.706 1.704l-1.611 1.611a.98.98 0 0 1-.837.276c-.47-.07-.802-.48-.968-.925a2.501 2.501 0 1 0-3.214 3.214c.446.166.855.497.925.968a.979.979 0 0 1-.276.837l-1.61 1.61a2.404 2.404 0 0 1-1.705.707 2.402 2.402 0 0 1-1.704-.706l-1.568-1.568a1.026 1.026 0 0 0-.877-.29c-.493.074-.84.504-1.02.968a2.5 2.5 0 1 1-3.237-3.237c.464-.18.894-.527.967-1.02a1.026 1.026 0 0 0-.289-.877l-1.568-1.568A2.402 2.402 0 0 1 1.998 12c0-.617.236-1.234.706-1.704L4.23 8.77c.24-.24.581-.353.917-.303.515.077.877.528 1.073 1.01a2.5 2.5 0 1 0 3.259-3.259c-.482-.196-.933-.558-1.01-1.073-.05-.336.062-.676.303-.917l1.525-1.525A2.402 2.402 0 0 1 12 1.998c.617 0 1.234.236 1.704.706l1.568 1.568c.23.23.556.338.877.29.493-.074.84-.504 1.02-.968a2.5 2.5 0 1 1 3.237 3.237c-.464.18-.894.527-.967 1.02Z"/>)"},
        {QStringLiteral("database-backup"), R"(<ellipse cx="12" cy="5" rx="9" ry="3"/><path d="M3 12a9 3 0 0 0 5 2.69"/><path d="M21 9.3V5"/><path d="M3 5v14a9 3 0 0 0 6.47 2.88"/><path d="M12 12v4h4"/><path d="M13 20a5 5 0 0 0 9-3 4.5 4.5 0 0 0-4.5-4.5c-1.33 0-2.54.54-3.41 1.41L12 16"/>)"},
        {QStringLiteral("sun-moon"), R"(<path d="M12 8a2.83 2.83 0 0 0 4 4 4 4 0 1 1-4-4"/><path d="M12 2v2"/><path d="M12 20v2"/><path d="m4.9 4.9 1.4 1.4"/><path d="m17.7 17.7 1.4 1.4"/><path d="M2 12h2"/><path d="M20 12h2"/><path d="m6.3 17.7-1.4 1.4"/><path d="m19.1 4.9-1.4 1.4"/>)"},
        {QStringLiteral("languages"), R"(<path d="m5 8 6 6"/><path d="m4 14 6-6 2-3"/><path d="M2 5h12"/><path d="M7 2h1"/><path d="m22 22-5-10-5 10"/><path d="M14 18h6"/>)"},
        {QStringLiteral("book-open"), R"(<path d="M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z"/><path d="M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z"/>)"},
        {QStringLiteral("message-square-plus"), R"(<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/><path d="M12 7v6"/><path d="M9 10h6"/>)"},
        {QStringLiteral("arrow-up-right"), R"(<path d="M7 7h10v10"/><path d="M7 17 17 7"/>)"},
        {QStringLiteral("minimize-2"), R"(<polyline points="4 14 10 14 10 20"/><polyline points="20 10 14 10 14 4"/><line x1="14" x2="21" y1="10" y2="3"/><line x1="3" x2="10" y1="21" y2="14"/>)"},
        {QStringLiteral("plug"), R"(<path d="M12 22v-5"/><path d="M9 8V2"/><path d="M15 8V2"/><path d="M18 8v5a4 4 0 0 1-4 4h-4a4 4 0 0 1-4-4V8Z"/>)"},
        {QStringLiteral("key-round"), R"(<path d="M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z"/><circle cx="16.5" cy="7.5" r=".5" fill="$C"/>)"},
        {QStringLiteral("cloud"), R"(<path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/>)"},
        {QStringLiteral("palette"), R"(<circle cx="13.5" cy="6.5" r=".5" fill="$C"/><circle cx="17.5" cy="10.5" r=".5" fill="$C"/><circle cx="8.5" cy="7.5" r=".5" fill="$C"/><circle cx="6.5" cy="12.5" r=".5" fill="$C"/><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.555-2.503 5.555-5.554C21.965 6.012 17.461 2 12 2z"/>)"},
        {QStringLiteral("scaling"), R"(<path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7"/><path d="M14 15H9v-5"/><path d="M16 3h5v5"/><path d="M21 3 9 15"/>)"},
        {QStringLiteral("volume-2"), R"(<polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/><path d="M19.07 4.93a10 10 0 0 1 0 14.14"/>)"},
        {QStringLiteral("grip-vertical"), R"(<circle cx="9" cy="12" r="1"/><circle cx="9" cy="5" r="1"/><circle cx="9" cy="19" r="1"/><circle cx="15" cy="12" r="1"/><circle cx="15" cy="5" r="1"/><circle cx="15" cy="19" r="1"/>)"},
        {QStringLiteral("scale"), R"(<path d="m16 16 3-8 3 8c-.87.65-1.92 1-3 1s-2.13-.35-3-1Z"/><path d="m2 16 3-8 3 8c-.87.65-1.92 1-3 1s-2.13-.35-3-1Z"/><path d="M7 21h10"/><path d="M12 3v18"/><path d="M3 7h2c2 0 5-1 7-2 2 1 5 2 7 2h2"/>)"},
        {QStringLiteral("file-search"), R"(<path d="M14 2v4a2 2 0 0 0 2 2h4"/><path d="M4.268 21a2 2 0 0 0 1.727 1H18a2 2 0 0 0 2-2V7l-5-5H6a2 2 0 0 0-2 2v3"/><path d="m9 18-1.5-1.5"/><circle cx="5" cy="14" r="3"/>)"},
        {QStringLiteral("arrow-right"), R"(<path d="M5 12h14"/><path d="m12 5 7 7-7 7"/>)"},
        {QStringLiteral("crosshair"), R"(<circle cx="12" cy="12" r="10"/><line x1="22" x2="18" y1="12" y2="12"/><line x1="6" x2="2" y1="12" y2="12"/><line x1="12" x2="12" y1="6" y2="2"/><line x1="12" x2="12" y1="22" y2="18"/>)"},
        {QStringLiteral("check-circle"), R"(<path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/><path d="m9 11 3 3L22 4"/>)"},
        {QStringLiteral("wand-2"), R"(<path d="m21.64 3.64-1.28-1.28a1.21 1.21 0 0 0-1.72 0L2.36 18.64a1.21 1.21 0 0 0 0 1.72l1.28 1.28a1.2 1.2 0 0 0 1.72 0L21.64 5.36a1.2 1.2 0 0 0 0-1.72Z"/><path d="m14 7 3 3"/><path d="M5 6v4"/><path d="M19 14v4"/><path d="M10 2v2"/><path d="M7 8H3"/><path d="M21 16h-4"/><path d="M11 3H9"/>)"},
    };
    return map;
}

QByteArray buildSvgBytes(const QString &name, const QByteArray &fg, const QByteArray &bg, bool filled, const QByteArray &sw) {
    if (name == QStringLiteral("settings")) {
        return QByteArrayLiteral(R"svg(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" fill="none" stroke=")svg") + fg
             + QByteArrayLiteral(R"svg(" stroke-width="1.5" stroke-linecap="round"><line x1="2.75" y1="4.75" x2="7.5" y2="4.75"/><line x1="12.9" y1="4.75" x2="13.25" y2="4.75"/><circle cx="10.2" cy="4.75" r="2"/><line x1="2.75" y1="11.25" x2="3.1" y2="11.25"/><line x1="8.5" y1="11.25" x2="13.25" y2="11.25"/><circle cx="5.8" cy="11.25" r="2"/></svg>)svg");
    }
    if (name == QStringLiteral("import-folder")) {
        return QByteArrayLiteral(R"svg(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g transform="scale(0.86)" stroke=")svg") + fg
             + QByteArrayLiteral(R"svg(" stroke-width=")svg") + sw
             + QByteArrayLiteral(R"svg(" stroke-linecap="round" stroke-linejoin="round"><path d="m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"/></g><g stroke-linecap="round" fill="none"><path d="M17.9 14.7v6.3" stroke=")svg") + bg
             + QByteArrayLiteral(R"svg(" stroke-width="4.2"/><path d="M14.7 17.85h6.3" stroke=")svg") + bg
             + QByteArrayLiteral(R"svg(" stroke-width="4.2"/><path d="M17.9 14.7v6.3" stroke=")svg") + fg
             + QByteArrayLiteral(R"svg(" stroke-width=")svg") + sw
             + QByteArrayLiteral(R"svg("/><path d="M14.7 17.85h6.3" stroke=")svg") + fg
             + QByteArrayLiteral(R"svg(" stroke-width=")svg") + sw
             + QByteArrayLiteral(R"svg("/></g></svg>)svg");
    }
    const auto &bodies = iconBodies();
    const auto it = bodies.constFind(name);
    if (it == bodies.constEnd()) return {};

    QByteArray body = it.value();
    if (body.contains("$F")) body.replace("$F", filled ? fg : QByteArrayLiteral("none"));
    if (body.contains("$C")) body.replace("$C", fg);

    QByteArray out;
    out.reserve(body.size() + 140);
    out.append(R"(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke=")");
    out.append(fg);
    out.append(R"(" stroke-width=")");
    out.append(sw);
    out.append(R"(" stroke-linecap="round" stroke-linejoin="round">)");
    out.append(body);
    out.append("</svg>");
    return out;
}

} // namespace

IconImageProvider::IconImageProvider()
    : QQuickImageProvider(QQuickImageProvider::Image) {}

void IconImageProvider::clearCache() {
    QMutexLocker lock(&cacheMutex());
    iconCache().clear();
}

QImage IconImageProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    const QStringList parts = id.split(QLatin1Char('/'));
    if (parts.isEmpty() || parts[0].isEmpty()) {
        if (size) *size = QSize();
        return {};
    }
    const QString &name = parts[0];
    const QByteArray fg = sanitizeHex6(parts.size() > 1 ? parts[1] : QString(), "#a1a1aa");
    const QByteArray bg = sanitizeHex6(parts.size() > 2 ? parts[2] : QString(), "#121215");
    const bool filled = (parts.size() > 3 && parts[3] == QStringLiteral("1"));
    bool swOk = false;
    const int sw10 = qBound(5, (parts.size() > 4 ? parts[4].toInt(&swOk) : 16), 40);
    const QByteArray sw = QByteArray::number((swOk ? sw10 : 16) / 10.0, 'f', 1);

    const int w = requestedSize.width() > 0 ? qBound(8, requestedSize.width(), 256) : 24;
    const int h = requestedSize.height() > 0 ? qBound(8, requestedSize.height(), 256) : w;

    QString key;
    if (name == QStringLiteral("import-folder")) {
        key = name + QLatin1Char('|') + QString::fromLatin1(fg) + QLatin1Char('|') + QString::fromLatin1(bg)
            + QLatin1Char('|') + QString::fromLatin1(sw) + QLatin1Char('|') + QString::number(w) + QLatin1Char('x') + QString::number(h);
    } else if (name == QStringLiteral("star")) {
        key = name + QLatin1Char('|') + QString::fromLatin1(fg) + (filled ? QStringLiteral("|1|") : QStringLiteral("|0|"))
            + QString::fromLatin1(sw) + QLatin1Char('|') + QString::number(w) + QLatin1Char('x') + QString::number(h);
    } else {
        key = name + QLatin1Char('|') + QString::fromLatin1(fg) + QLatin1Char('|') + QString::fromLatin1(sw)
            + QLatin1Char('|') + QString::number(w) + QLatin1Char('x') + QString::number(h);
    }

    {
        QMutexLocker lock(&cacheMutex());
        if (QImage *hit = iconCache().object(key)) {
            if (size) *size = hit->size();
            return *hit;
        }
    }

    const QByteArray svg = buildSvgBytes(name, fg, bg, filled, sw);
    if (svg.isEmpty()) {
        if (size) *size = QSize();
        return {};
    }

    QImage img(w, h, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QSvgRenderer renderer(svg);
    if (renderer.isValid()) {
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing, true);
        p.setRenderHint(QPainter::SmoothPixmapTransform, true);
        renderer.render(&p, QRectF(0.0, 0.0, static_cast<qreal>(w), static_cast<qreal>(h)));
    }

    if (size) *size = img.size();
    {
        QMutexLocker lock(&cacheMutex());
        iconCache().insert(key, new QImage(img), qMax<qsizetype>(1, img.sizeInBytes()));
    }
    return img;
}

} // namespace zfm
