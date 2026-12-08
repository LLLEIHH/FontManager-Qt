#include "FontBackend.h"

#include <QMetaObject>
#include <QPointer>
#include <QVariantMap>
#include <thread>

namespace zfm {

namespace {
QString toQString(const rust::String &s) {
    return QString::fromUtf8(s.data(), static_cast<qsizetype>(s.size()));
}
} // namespace

FontBackend::FontBackend(QObject *parent)
    : QObject(parent),
      m_core(create_core()),
      m_familyModel(m_core.operator->(), this) {
    m_uiScalePref = get_ui_scale_pref(*m_core);
    m_themePref = toQString(get_theme_pref(*m_core));

    // Poll RSS memory and raster cache footprint every 2 seconds for live diagnostics.
    m_statsTimer.setInterval(2000);
    connect(&m_statsTimer, &QTimer::timeout, this, &FontBackend::refreshStats);
    m_statsTimer.start();

    refreshStats();
}

QString FontBackend::version() const {
    return toQString(app_version());
}

void FontBackend::setUiScalePref(double scale) {
    if (qFuzzyCompare(m_uiScalePref + 1.0, scale + 1.0)) {
        return;
    }
    m_uiScalePref = scale;
    try {
        set_ui_scale_pref(*m_core, scale);
    } catch (const std::exception &e) {
        emit errorMessage(QString::fromUtf8(e.what()));
    }
    emit uiScalePrefChanged();
}

void FontBackend::setThemePref(const QString &theme) {
    if (m_themePref == theme) {
        return;
    }
    m_themePref = theme;
    const std::string utf8 = theme.toStdString();
    try {
        set_theme_pref(*m_core, rust::Str(utf8.data(), utf8.size()));
    } catch (const std::exception &e) {
        emit errorMessage(QString::fromUtf8(e.what()));
    }
    emit themePrefChanged();
}

void FontBackend::setSearchQuery(const QString &q) {
    if (m_searchQuery == q) {
        return;
    }
    m_searchQuery = q;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setNavMode(const QString &mode) {
    if (m_navMode == mode) {
        return;
    }
    m_navMode = mode;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setClassificationFilter(const QString &cls) {
    if (m_classification == cls) {
        return;
    }
    m_classification = cls;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setSortBy(const QString &sort) {
    if (m_sortBy == sort) {
        return;
    }
    m_sortBy = sort;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::startScan() {
    if (m_scanning) {
        return;
    }
    m_scanning = true;
    emit scanningChanged();

    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core]() {
        QString err;
        try {
            scan_library_sync(*core);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, err]() {
                if (!self) {
                    return;
                }
                self->m_scanning = false;
                emit self->scanningChanged();
                if (!err.isEmpty()) {
                    emit self->errorMessage(err);
                }
                self->refreshSidebarLists();
                self->applyFilterNow();
                self->refreshStats();
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::toggleFamilyActive(const QString &familyName, bool active) {
    const std::string utf8 = familyName.toStdString();
    try {
        set_family_active(*m_core, rust::Str(utf8.data(), utf8.size()), active);
        if (m_navMode == QStringLiteral("active")) {
            applyFilterNow();
        } else {
            m_familyModel.notifyFamilyMutated(familyName);
        }
        refreshStats();
    } catch (const std::exception &e) {
        emit errorMessage(QString::fromUtf8(e.what()));
    }
}

void FontBackend::toggleFavorite(const QString &familyName, bool favorite) {
    const std::string utf8 = familyName.toStdString();
    try {
        set_favorite(*m_core, rust::Str(utf8.data(), utf8.size()), favorite);
        if (m_navMode == QStringLiteral("favorites")) {
            applyFilterNow();
        } else {
            m_familyModel.notifyFamilyMutated(familyName);
        }
        refreshStats();
    } catch (const std::exception &e) {
        emit errorMessage(QString::fromUtf8(e.what()));
    }
}

QVariantList FontBackend::familyFaces(const QString &familyName) const {
    QVariantList out;
    const std::string utf8 = familyName.toStdString();
    const rust::Vec<FaceSummaryDto> faces =
        get_family_faces(*m_core, rust::Str(utf8.data(), utf8.size()));
    out.reserve(static_cast<qsizetype>(faces.size()));
    for (const auto &f : faces) {
        QVariantMap map;
        map.insert(QStringLiteral("id"), toQString(f.id));
        map.insert(QStringLiteral("path"), toQString(f.path));
        map.insert(QStringLiteral("previewPath"), toQString(f.preview_path));
        map.insert(QStringLiteral("faceIndex"), static_cast<int>(f.face_index));
        map.insert(QStringLiteral("family"), toQString(f.family));
        map.insert(QStringLiteral("style"), toQString(f.style));
        map.insert(QStringLiteral("postscriptName"), toQString(f.postscript_name));
        map.insert(QStringLiteral("format"), toQString(f.format));
        map.insert(QStringLiteral("weight"), static_cast<int>(f.weight));
        map.insert(QStringLiteral("italic"), f.italic);
        map.insert(QStringLiteral("isVariable"), f.is_variable);
        map.insert(QStringLiteral("active"), f.active);
        map.insert(QStringLiteral("deactivatable"), f.deactivatable);
        map.insert(QStringLiteral("source"), toQString(f.source));
        map.insert(QStringLiteral("glyphCount"), static_cast<int>(f.glyph_count));
        map.insert(QStringLiteral("fileSize"), static_cast<qulonglong>(f.file_size));

        QVariantList axes;
        axes.reserve(static_cast<qsizetype>(f.axes.size()));
        for (const auto &ax : f.axes) {
            QVariantMap axMap;
            axMap.insert(QStringLiteral("tag"), toQString(ax.tag));
            axMap.insert(QStringLiteral("min"), ax.min);
            axMap.insert(QStringLiteral("defaultVal"), ax.default_val);
            axMap.insert(QStringLiteral("max"), ax.max);
            axes.push_back(axMap);
        }
        map.insert(QStringLiteral("axes"), axes);
        out.push_back(map);
    }
    return out;
}

QVariantList FontBackend::faceCharset(const QString &faceId, int maxCount) const {
    QVariantList out;
    const std::string utf8 = faceId.toStdString();
    const rust::Vec<uint32_t> cps = get_charset_codepoints(
        *m_core,
        rust::Str(utf8.data(), utf8.size()),
        static_cast<uint32_t>(qBound(1, maxCount, 4096)));
    out.reserve(static_cast<qsizetype>(cps.size()));
    for (uint32_t cp : cps) {
        out.push_back(static_cast<uint>(cp));
    }
    return out;
}

void FontBackend::clearPreviewCache() {
    clear_raster_cache(*m_core);
    refreshStats();
}

void FontBackend::setPreviewCacheLimitMb(int mb) {
    set_raster_cache_limit_mb(*m_core, static_cast<uint32_t>(qBound(8, mb, 512)));
    refreshStats();
}

void FontBackend::refreshStats() {
    const LibraryStatsDto st = library_stats(*m_core);
    m_totalFamilies = static_cast<int>(st.total_families);
    m_filteredFamilies = static_cast<int>(st.filtered_families);
    m_totalFaces = static_cast<int>(st.total_faces);
    m_activeFamilies = static_cast<int>(st.active_families);
    m_favoriteFamilies = static_cast<int>(st.favorite_families);
    m_cacheMb = static_cast<double>(st.cache_bytes) / (1024.0 * 1024.0);
    m_cacheLimitMb = static_cast<double>(st.cache_limit_bytes) / (1024.0 * 1024.0);
    m_rssMb = static_cast<double>(st.process_rss_bytes) / (1024.0 * 1024.0);
    emit statsChanged();
}

void FontBackend::applyFilterNow() {
    FilterQueryDto q;
    q.search = rust::String(m_searchQuery.toStdString());
    q.classification = rust::String(m_classification.toStdString());
    q.nav_mode = rust::String(m_navMode.toStdString());
    q.sort_by = rust::String(m_sortBy.toStdString());
    set_filter(*m_core, q);
    m_familyModel.reload();
    refreshStats();
}

void FontBackend::refreshSidebarLists() {
    m_tags.clear();
    for (const auto &item : list_tags(*m_core)) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), toQString(item.name));
        m.insert(QStringLiteral("count"), static_cast<int>(item.count));
        m_tags.push_back(m);
    }
    m_collections.clear();
    for (const auto &item : list_collections(*m_core)) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), toQString(item.name));
        m.insert(QStringLiteral("count"), static_cast<int>(item.count));
        m_collections.push_back(m);
    }
    emit sidebarChanged();
}

} // namespace zfm
