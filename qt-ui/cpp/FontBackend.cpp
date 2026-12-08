#include "FontBackend.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QPointer>
#include <thread>

namespace zfm {

namespace {

QString toQString(const rust::String &s) {
    return QString::fromUtf8(s.data(), static_cast<qsizetype>(s.size()));
}

rust::Vec<rust::String> toRustVec(const QStringList &list) {
    rust::Vec<rust::String> out;
    out.reserve(static_cast<size_t>(list.size()));
    for (const QString &item : list) {
        out.push_back(rust::String(item.toStdString()));
    }
    return out;
}

} // namespace

FontBackend::FontBackend(QObject *parent)
    : QObject(parent),
      m_core(create_core()),
      m_familyModel(m_core.operator->(), this) {
    m_uiScalePref = get_ui_scale_pref(*m_core);
    m_themePref = toQString(get_theme_pref(*m_core));
    m_locale = toQString(get_locale_pref(*m_core));

    for (const auto &opt : available_locales()) {
        QVariantMap m;
        m.insert(QStringLiteral("code"), toQString(opt.code));
        m.insert(QStringLiteral("label"), toQString(opt.label));
        m_availableLocales.push_back(m);
    }
    loadLocaleBundle(m_locale);

    // Poll RSS memory and raster cache footprint every 2 seconds for live diagnostics.
    m_statsTimer.setInterval(2000);
    connect(&m_statsTimer, &QTimer::timeout, this, &FontBackend::refreshStats);
    m_statsTimer.start();

    refreshSidebarLists();
    refreshTrash();
    refreshSettings();
    refreshApiStatus();
    refreshPlugins();
    refreshStats();
}

QString FontBackend::version() const {
    return toQString(app_version());
}

void FontBackend::setBusy(bool b) {
    if (m_busy == b) {
        return;
    }
    m_busy = b;
    emit busyChanged();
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

void FontBackend::setLocale(const QString &code) {
    if (m_locale == code || code.isEmpty()) {
        return;
    }
    const std::string utf8 = code.toStdString();
    try {
        set_locale_pref(*m_core, rust::Str(utf8.data(), utf8.size()));
    } catch (const std::exception &e) {
        emit errorMessage(QString::fromUtf8(e.what()));
    }
    m_locale = toQString(get_locale_pref(*m_core));
    loadLocaleBundle(m_locale);
    m_localeRev += 1;
    emit localeChanged();
}

void FontBackend::loadLocaleBundle(const QString &code) {
    const std::string utf8 = code.toStdString();
    const rust::String raw = locale_bundle_json(rust::Str(utf8.data(), utf8.size()));
    const QJsonDocument doc = QJsonDocument::fromJson(
        QByteArray(raw.data(), static_cast<qsizetype>(raw.size())));
    if (doc.isObject()) {
        m_localeStrings = doc.object().toVariantMap();
    } else {
        m_localeStrings.clear();
    }
}

QString FontBackend::trKey(const QString &key, const QString &fallback) const {
    const auto it = m_localeStrings.constFind(key);
    if (it != m_localeStrings.constEnd()) {
        const QString val = it.value().toString();
        if (!val.isEmpty()) {
            return val;
        }
    }
    return fallback.isEmpty() ? key : fallback;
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
    if (mode == QStringLiteral("trash")) {
        refreshTrash();
    } else {
        applyFilterNow();
    }
}

void FontBackend::setClassificationFilter(const QString &cls) {
    if (m_classification == cls) {
        return;
    }
    m_classification = cls;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setCopyrightFilter(const QString &cpy) {
    if (m_copyrightFilter == cpy) {
        return;
    }
    m_copyrightFilter = cpy;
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

QStringList FontBackend::selectedFamilies() const {
    QStringList out = m_selected.values();
    out.sort();
    return out;
}

bool FontBackend::isSelected(const QString &familyName) const {
    return m_selected.contains(familyName);
}

void FontBackend::toggleSelect(const QString &familyName) {
    if (familyName.isEmpty()) {
        return;
    }
    if (m_selected.contains(familyName)) {
        m_selected.remove(familyName);
    } else {
        m_selected.insert(familyName);
    }
    emit selectionChanged();
}

void FontBackend::selectAllFiltered() {
    m_selected.clear();
    for (const QString &name : m_familyModel.allFilteredNames()) {
        m_selected.insert(name);
    }
    emit selectionChanged();
}

void FontBackend::clearSelection() {
    if (m_selected.isEmpty()) {
        return;
    }
    m_selected.clear();
    emit selectionChanged();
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
                    emit self->toast(err, QStringLiteral("error"));
                }
                self->refreshSidebarLists();
                self->refreshTrash();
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
        emit detailMutated(familyName);
        refreshStats();
    } catch (const std::exception &e) {
        const QString msg = QString::fromUtf8(e.what());
        emit errorMessage(msg);
        emit toast(msg, QStringLiteral("error"));
    }
}

void FontBackend::setFaceActive(const QString &faceId, const QString &familyName, bool active) {
    const std::string utf8 = faceId.toStdString();
    try {
        set_face_active(*m_core, rust::Str(utf8.data(), utf8.size()), active);
        m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName);
        refreshStats();
    } catch (const std::exception &e) {
        const QString msg = QString::fromUtf8(e.what());
        emit errorMessage(msg);
        emit toast(msg, QStringLiteral("error"));
    }
}

void FontBackend::bulkSetSelectedActive(bool active) {
    if (m_selected.isEmpty() || m_busy) {
        return;
    }
    const QStringList list = selectedFamilies();
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, list, active]() {
        QString err;
        uint32_t done = 0;
        try {
            const rust::Vec<rust::String> rlist = toRustVec(list);
            done = set_families_active_bulk(
                *core,
                rust::Slice<const rust::String>(rlist.data(), rlist.size()),
                active);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, err, done, active]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                self->applyFilterNow();
                self->refreshStats();
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    emit self->toast(
                        active ? QStringLiteral("已批量启用 %1 个字体文件").arg(done)
                               : QStringLiteral("已批量停用 %1 个字体文件").arg(done),
                        QStringLiteral("success"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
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
        emit detailMutated(familyName);
        refreshStats();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setRating(const QString &familyName, int stars) {
    const std::string utf8 = familyName.toStdString();
    try {
        set_rating(*m_core, rust::Str(utf8.data(), utf8.size()), static_cast<uint8_t>(qBound(0, stars, 5)));
        m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName);
        refreshStats();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

QVariantMap FontBackend::familyDetailMeta(const QString &familyName) const {
    const std::string utf8 = familyName.toStdString();
    const FamilyDetailMetaDto dto = get_family_detail_meta(
        *m_core, rust::Str(utf8.data(), utf8.size()));
    QVariantMap out;
    out.insert(QStringLiteral("family"), toQString(dto.family));
    out.insert(QStringLiteral("rating"), static_cast<int>(dto.rating));
    out.insert(QStringLiteral("favorite"), dto.favorite);
    out.insert(QStringLiteral("note"), toQString(dto.note));
    out.insert(QStringLiteral("copyright"), toQString(dto.copyright));
    out.insert(QStringLiteral("copyrightClass"), toQString(dto.copyright_class));
    out.insert(QStringLiteral("autoCopyrightClass"), toQString(dto.auto_copyright_class));
    out.insert(QStringLiteral("copyrightOverride"), toQString(dto.copyright_override));
    out.insert(QStringLiteral("copyrightExpiry"), toQString(dto.copyright_expiry));
    out.insert(QStringLiteral("copyrightExpired"), dto.copyright_expired);
    out.insert(QStringLiteral("license"), toQString(dto.license));
    out.insert(QStringLiteral("licenseUrl"), toQString(dto.license_url));
    out.insert(QStringLiteral("licenseNote"), toQString(dto.license_note));
    out.insert(QStringLiteral("foundry"), toQString(dto.foundry));
    out.insert(QStringLiteral("hanCount"), static_cast<int>(dto.han_count));
    out.insert(QStringLiteral("charsetTotal"), static_cast<int>(dto.charset_total));
    out.insert(QStringLiteral("sessionActive"), dto.session_active);
    out.insert(QStringLiteral("totalSize"), static_cast<qulonglong>(dto.total_size));

    QStringList tags;
    for (const auto &t : dto.tags) {
        tags.push_back(toQString(t));
    }
    out.insert(QStringLiteral("tags"), tags);

    QStringList cols;
    for (const auto &c : dto.collections) {
        cols.push_back(toQString(c));
    }
    out.insert(QStringLiteral("collections"), cols);

    QStringList snaps;
    for (const auto &s : dto.snapshots) {
        snaps.push_back(toQString(s));
    }
    out.insert(QStringLiteral("snapshots"), snaps);

    QStringList infos;
    for (const auto &p : dto.info_files) {
        infos.push_back(toQString(p));
    }
    out.insert(QStringLiteral("infoFiles"), infos);

    QStringList conflicts;
    for (const auto &p : dto.conflict_paths) {
        conflicts.push_back(toQString(p));
    }
    out.insert(QStringLiteral("conflictPaths"), conflicts);
    return out;
}

void FontBackend::setFamilyTags(const QString &familyName, const QStringList &tags) {
    const std::string famUtf8 = familyName.toStdString();
    const rust::Vec<rust::String> rtags = toRustVec(tags);
    try {
        set_family_tags(
            *m_core,
            rust::Str(famUtf8.data(), famUtf8.size()),
            rust::Slice<const rust::String>(rtags.data(), rtags.size()));
        refreshSidebarLists();
        m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName);
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::addTagToSelected(const QString &tag) {
    const QString clean = tag.trimmed();
    if (clean.isEmpty() || m_selected.isEmpty()) {
        return;
    }
    const rust::Vec<rust::String> rfams = toRustVec(selectedFamilies());
    const std::string tagUtf8 = clean.toStdString();
    try {
        const uint32_t changed = add_tag_to_families(
            *m_core,
            rust::Slice<const rust::String>(rfams.data(), rfams.size()),
            rust::Str(tagUtf8.data(), tagUtf8.size()));
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已为 %1 个字族添加标签 #%2").arg(changed).arg(clean), QStringLiteral("success"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setFamilyNote(const QString &familyName, const QString &note) {
    const std::string famUtf8 = familyName.toStdString();
    const std::string noteUtf8 = note.toStdString();
    try {
        set_family_note(
            *m_core,
            rust::Str(famUtf8.data(), famUtf8.size()),
            rust::Str(noteUtf8.data(), noteUtf8.size()));
        emit detailMutated(familyName);
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::createCollection(const QString &name, const QStringList &families) {
    const QString clean = name.trimmed();
    if (clean.isEmpty()) {
        return;
    }
    const std::string nameUtf8 = clean.toStdString();
    const rust::Vec<rust::String> rfams = toRustVec(families);
    try {
        create_collection(
            *m_core,
            rust::Str(nameUtf8.data(), nameUtf8.size()),
            rust::Slice<const rust::String>(rfams.data(), rfams.size()));
        refreshSidebarLists();
        emit toast(QStringLiteral("已创建分组「%1」").arg(clean), QStringLiteral("success"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::addSelectedToCollection(const QString &name) {
    const QString clean = name.trimmed();
    if (clean.isEmpty() || m_selected.isEmpty()) {
        return;
    }
    const std::string nameUtf8 = clean.toStdString();
    const rust::Vec<rust::String> rfams = toRustVec(selectedFamilies());
    try {
        const uint32_t added = add_families_to_collection(
            *m_core,
            rust::Str(nameUtf8.data(), nameUtf8.size()),
            rust::Slice<const rust::String>(rfams.data(), rfams.size()));
        refreshSidebarLists();
        emit toast(QStringLiteral("已将 %1 个字族加入分组「%2」").arg(added).arg(clean), QStringLiteral("success"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::deleteCollection(const QString &name) {
    const std::string utf8 = name.toStdString();
    try {
        delete_collection(*m_core, rust::Str(utf8.data(), utf8.size()));
        if (m_navMode == QStringLiteral("collection:") + name) {
            setNavMode(QStringLiteral("all"));
        }
        refreshSidebarLists();
        emit toast(QStringLiteral("已删除分组「%1」").arg(name), QStringLiteral("info"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::applyCollection(const QString &name, bool merge) {
    if (m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, name, merge]() {
        QString err;
        ApplyReportDto rep;
        try {
            const std::string utf8 = name.toStdString();
            rep = apply_collection(*core, rust::Str(utf8.data(), utf8.size()), merge);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, err, rep, name, merge]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                self->applyFilterNow();
                self->refreshStats();
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    emit self->toast(
                        QStringLiteral("%1分组「%2」：启用 %3，停用 %4")
                            .arg(merge ? QStringLiteral("合并") : QStringLiteral("切换"))
                            .arg(name)
                            .arg(rep.activated)
                            .arg(rep.deactivated),
                        QStringLiteral("success"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::createSnapshot(const QString &name) {
    const QString clean = name.trimmed();
    if (clean.isEmpty()) {
        return;
    }
    const std::string utf8 = clean.toStdString();
    try {
        create_snapshot(*m_core, rust::Str(utf8.data(), utf8.size()));
        refreshSidebarLists();
        refreshStats();
        emit toast(QStringLiteral("已保存当前启用状态到快照「%1」").arg(clean), QStringLiteral("success"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::deleteSnapshot(const QString &name) {
    const std::string utf8 = name.toStdString();
    try {
        delete_snapshot(*m_core, rust::Str(utf8.data(), utf8.size()));
        if (m_navMode == QStringLiteral("snapshot:") + name) {
            setNavMode(QStringLiteral("all"));
        }
        refreshSidebarLists();
        refreshStats();
        emit toast(QStringLiteral("已删除快照「%1」").arg(name), QStringLiteral("info"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::applySnapshot(const QString &name, bool merge) {
    if (m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, name, merge]() {
        QString err;
        ApplyReportDto rep;
        try {
            const std::string utf8 = name.toStdString();
            rep = apply_snapshot(*core, rust::Str(utf8.data(), utf8.size()), merge);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, err, rep, name, merge]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                self->applyFilterNow();
                self->refreshStats();
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    emit self->toast(
                        QStringLiteral("%1快照「%2」：启用 %3，停用 %4，缺失 %5")
                            .arg(merge ? QStringLiteral("合并") : QStringLiteral("应用"))
                            .arg(name)
                            .arg(rep.activated)
                            .arg(rep.deactivated)
                            .arg(rep.missing),
                        QStringLiteral("success"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::refreshTrash() {
    m_trash.clear();
    for (const auto &e : list_trash(*m_core)) {
        QVariantMap m;
        m.insert(QStringLiteral("id"), toQString(e.id));
        m.insert(QStringLiteral("family"), toQString(e.family));
        m.insert(QStringLiteral("originalPath"), toQString(e.original_path));
        m.insert(QStringLiteral("trashedPath"), toQString(e.trashed_path));
        m.insert(QStringLiteral("trashedAt"), static_cast<qulonglong>(e.trashed_at));
        m_trash.push_back(m);
    }
    emit trashChanged();
}

void FontBackend::trashFamilies(const QStringList &families) {
    if (families.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, families]() {
        QString err;
        uint32_t moved = 0;
        try {
            const rust::Vec<rust::String> rfams = toRustVec(families);
            moved = trash_families(
                *core, rust::Slice<const rust::String>(rfams.data(), rfams.size()));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, err, moved]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                self->clearSelection();
                self->refreshTrash();
                self->refreshSidebarLists();
                self->applyFilterNow();
                self->refreshStats();
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    emit self->toast(QStringLiteral("已移入回收站：%1 个字体文件").arg(moved), QStringLiteral("info"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::trashSelected() {
    trashFamilies(selectedFamilies());
}

void FontBackend::restoreTrashEntry(const QString &entryId) {
    const std::string utf8 = entryId.toStdString();
    try {
        restore_trash_entry(*m_core, rust::Str(utf8.data(), utf8.size()));
        refreshTrash();
        emit toast(QStringLiteral("已从回收站恢复字体，正在刷新字库..."), QStringLiteral("success"));
        startScan();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::deleteTrashEntry(const QString &entryId) {
    const std::string utf8 = entryId.toStdString();
    try {
        delete_trash_entry(*m_core, rust::Str(utf8.data(), utf8.size()));
        refreshTrash();
        refreshStats();
        emit toast(QStringLiteral("已彻底删除该回收站项目"), QStringLiteral("info"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::emptyTrash() {
    try {
        empty_trash(*m_core);
        refreshTrash();
        refreshStats();
        emit toast(QStringLiteral("回收站已清空"), QStringLiteral("info"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::importDroppedUrls(const QList<QUrl> &urls, const QString &mode) {
    QStringList paths;
    for (const QUrl &u : urls) {
        if (u.isLocalFile()) {
            paths.push_back(u.toLocalFile());
        }
    }
    if (paths.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, paths, mode]() {
        QString err;
        ImportReportDto rep;
        try {
            const rust::Vec<rust::String> rpaths = toRustVec(paths);
            const std::string modeUtf8 = mode.toStdString();
            rep = import_font_paths(
                *core,
                rust::Slice<const rust::String>(rpaths.data(), rpaths.size()),
                rust::Str(modeUtf8.data(), modeUtf8.size()));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, err, rep]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    emit self->toast(toQString(rep.summary), QStringLiteral("success"));
                    if (rep.installed_count > 0) {
                        self->startScan();
                    }
                }
            },
            Qt::QueuedConnection);
    }).detach();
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

        QStringList scripts;
        scripts.reserve(static_cast<qsizetype>(f.scripts.size()));
        for (const auto &sc : f.scripts) {
            scripts.push_back(toQString(sc));
        }
        map.insert(QStringLiteral("scripts"), scripts);

        QStringList features;
        features.reserve(static_cast<qsizetype>(f.features.size()));
        for (const auto &ft : f.features) {
            features.push_back(toQString(ft));
        }
        map.insert(QStringLiteral("features"), features);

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

void FontBackend::copyText(const QString &text, const QString &toastLabel) {
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text);
        if (!toastLabel.isEmpty()) {
            emit toast(toastLabel, QStringLiteral("success"));
        }
    }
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
    m_sessionFamilies = static_cast<int>(st.session_families);
    m_deactivatedFamilies = static_cast<int>(st.deactivated_families);
    m_systemFamilies = static_cast<int>(st.system_families);
    m_lastImportedFamilies = static_cast<int>(st.last_imported_families);
    m_variableFamilies = static_cast<int>(st.variable_families);
    m_favoriteFamilies = static_cast<int>(st.favorite_families);
    m_trashCount = static_cast<int>(st.trash_count);
    m_snapshotCount = static_cast<int>(st.snapshot_count);
    m_cacheMb = static_cast<double>(st.cache_bytes) / (1024.0 * 1024.0);
    m_cacheLimitMb = static_cast<double>(st.cache_limit_bytes) / (1024.0 * 1024.0);
    m_rssMb = static_cast<double>(st.process_rss_bytes) / (1024.0 * 1024.0);
    emit statsChanged();

    const RunningAppsDto apps = running_design_apps();
    if (apps.photoshop != m_psRunning || apps.illustrator != m_aiRunning || apps.coreldraw != m_cdrRunning) {
        m_psRunning = apps.photoshop;
        m_aiRunning = apps.illustrator;
        m_cdrRunning = apps.coreldraw;
        emit appsChanged();
    }

    if (m_affinityEnabled) {
        const AffinityStatusDto aff = get_affinity_status(*m_core);
        QVariantMap nextAff;
        nextAff.insert(QStringLiteral("enabled"), aff.enabled);
        nextAff.insert(QStringLiteral("reachable"), aff.reachable);
        nextAff.insert(QStringLiteral("version"), toQString(aff.version));
        nextAff.insert(QStringLiteral("docCount"), static_cast<int>(aff.doc_count));
        nextAff.insert(QStringLiteral("error"), toQString(aff.error));
        if (nextAff != m_affinityStatus) {
            m_affinityStatus = nextAff;
            emit settingsChanged();
        }
    }

    if (!m_scanning && poll_watcher_dirty(*m_core)) {
        startScan();
    }
}

void FontBackend::applyFilterNow() {
    FilterQueryDto q;
    q.search = rust::String(m_searchQuery.toStdString());
    q.classification = rust::String(m_classification.toStdString());
    q.copyright_filter = rust::String(m_copyrightFilter.toStdString());
    q.nav_mode = rust::String(m_navMode.toStdString());
    q.sort_by = rust::String(m_sortBy.toStdString());
    q.rating_min = static_cast<uint8_t>(qBound(0, m_ratingFilter, 5));
    q.source_filter = rust::String(m_sourceFilter.toStdString());
    q.script_filter = rust::String(m_scriptFilter.toStdString());
    q.format_filter = rust::String(m_formatFilter.toStdString());
    q.feature_filter = rust::String(m_featureFilter.toStdString());
    q.char_filter = rust::String(m_charFilter.toStdString());
    q.variable_only = m_variableOnly;
    q.toggleable_only = m_toggleableOnly;
    q.incomplete_only = m_incompleteOnly;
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
        m.insert(QStringLiteral("color"), toQString(item.color));
        m.insert(QStringLiteral("group"), toQString(item.group));
        m_tags.push_back(m);
    }
    m_tagGroups.clear();
    for (const auto &g : list_tag_groups(*m_core)) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), toQString(g.name));
        m.insert(QStringLiteral("color"), toQString(g.color));
        m_tagGroups.push_back(m);
    }
    m_collections.clear();
    for (const auto &item : list_collections(*m_core)) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), toQString(item.name));
        m.insert(QStringLiteral("count"), static_cast<int>(item.count));
        m_collections.push_back(m);
    }
    m_snapshots.clear();
    for (const auto &item : list_snapshots(*m_core)) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), toQString(item.name));
        m.insert(QStringLiteral("createdAt"), static_cast<qulonglong>(item.created_at));
        m.insert(QStringLiteral("count"), static_cast<int>(item.entry_count));
        m_snapshots.push_back(m);
    }
    emit sidebarChanged();
}

// ── Phase 3: Compare, Settings, Export/Pack, Design Apps, Online Fonts ──

bool FontBackend::isInCompare(const QString &familyName) const {
    return m_compare.contains(familyName);
}

void FontBackend::toggleCompare(const QString &familyName) {
    if (familyName.isEmpty()) {
        return;
    }
    const int idx = m_compare.indexOf(familyName);
    if (idx >= 0) {
        m_compare.removeAt(idx);
    } else {
        if (m_compare.size() >= 6) {
            emit toast(QStringLiteral("最多同时对比 6 个字族"), QStringLiteral("info"));
            return;
        }
        m_compare.push_back(familyName);
    }
    emit compareChanged();
}

void FontBackend::addSelectedToCompare() {
    bool changed = false;
    for (const QString &fam : selectedFamilies()) {
        if (m_compare.size() >= 6) {
            break;
        }
        if (!m_compare.contains(fam)) {
            m_compare.push_back(fam);
            changed = true;
        }
    }
    if (changed) {
        emit compareChanged();
    }
}

void FontBackend::clearCompare() {
    if (m_compare.isEmpty()) {
        return;
    }
    m_compare.clear();
    emit compareChanged();
}

void FontBackend::refreshSettings() {
    const SettingsDto s = get_settings(*m_core);
    m_libraryDir = toQString(s.library_dir);
    m_defaultLibraryDir = toQString(s.default_library_dir);
    m_libraryDirEnabled = s.library_dir_enabled;
    m_libraryDirs.clear();
    for (const auto &d : s.library_dirs) {
        m_libraryDirs.push_back(toQString(d));
    }
    m_dataRoot = toQString(s.data_root);
    m_extraDirs.clear();
    for (const auto &d : s.extra_dirs) {
        m_extraDirs.push_back(toQString(d));
    }
    m_autoActivateImports = s.auto_activate_imports;
    m_watchEnabled = s.watch_enabled;
    m_onlineFontsEnabled = s.online_fonts_enabled;
    m_affinityEnabled = s.affinity_enabled;
    m_affinityDeactivateOnQuit = s.affinity_deactivate_on_quit;
    m_closeToTray = s.close_to_tray;
    m_startMinimized = s.start_minimized;
    m_restoreOnLaunch = s.restore_on_launch;
    m_reduceMotion = s.reduce_motion;
    m_soundLevel = toQString(s.sound_level);
    m_quickbarHotkey = toQString(s.quickbar_hotkey);
    m_quickbarHotkeyOpens = s.quickbar_hotkey_opens;
    m_textRenderMode = toQString(s.text_render_mode);
    m_frameGlow = toQString(s.frame_glow);
    m_frameGlowQuick = toQString(s.frame_glow_quick);
    m_reduceTransparency = s.reduce_transparency;
    m_autoTagEnabled = s.auto_tag_enabled;
    m_updateCheckAuto = s.update_check_auto;
    m_exportFonts = s.export_fonts;
    m_lastPackAt = toQString(s.last_pack_at);
    m_detailPanelWidth = static_cast<int>(s.detail_panel_width);
    m_sidebarWidth = static_cast<int>(s.sidebar_width);
    m_autostart = s.autostart;
    m_importMode = toQString(s.import_mode);

    const AffinityStatusDto aff = get_affinity_status(*m_core);
    m_affinityStatus.clear();
    m_affinityStatus.insert(QStringLiteral("enabled"), aff.enabled);
    m_affinityStatus.insert(QStringLiteral("reachable"), aff.reachable);
    m_affinityStatus.insert(QStringLiteral("version"), toQString(aff.version));
    m_affinityStatus.insert(QStringLiteral("docCount"), static_cast<int>(aff.doc_count));
    m_affinityStatus.insert(QStringLiteral("error"), toQString(aff.error));

    m_apiDangerousAllow.clear();
    for (const auto &id : get_api_dangerous_allow(*m_core)) {
        m_apiDangerousAllow.push_back(toQString(id));
    }
    emit settingsChanged();
}

void FontBackend::setAutoActivateImports(bool on) {
    if (m_autoActivateImports == on) {
        return;
    }
    try {
        set_auto_activate_imports(*m_core, on);
        refreshSettings();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setWatchEnabled(bool on) {
    if (m_watchEnabled == on) {
        return;
    }
    try {
        set_watch_enabled(*m_core, on);
        refreshSettings();
        emit toast(on ? QStringLiteral("已开启字库文件夹自动监听")
                      : QStringLiteral("已关闭文件夹自动监听"),
                   QStringLiteral("info"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setOnlineFontsEnabled(bool on) {
    if (m_onlineFontsEnabled == on) {
        return;
    }
    try {
        set_online_fonts_enabled(*m_core, on);
        refreshSettings();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setAffinityEnabled(bool on) {
    if (m_affinityEnabled == on) {
        return;
    }
    try {
        set_affinity_enabled(*m_core, on);
        refreshSettings();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setCloseToTray(bool on) {
    if (m_closeToTray == on) {
        return;
    }
    try {
        set_close_to_tray(*m_core, on);
        refreshSettings();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::checkForUpdate(bool force) {
    if (m_checkingUpdate) {
        return;
    }
    m_checkingUpdate = true;
    emit updateChanged();

    QPointer<FontBackend> self(this);
    std::thread([self, force]() {
        UpdateInfoDto info;
        QString err;
        try {
            info = check_for_update(force);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, info, err]() {
                if (!self) {
                    return;
                }
                self->m_checkingUpdate = false;
                if (!err.isEmpty()) {
                    emit self->updateChanged();
                    emit self->toast(err, QStringLiteral("error"));
                    return;
                }
                self->m_updateAvailable = info.has_update;
                self->m_latestVersion = toQString(info.latest);
                self->m_updateUrl = toQString(info.url);
                self->m_updateNotes = toQString(info.notes);
                emit self->updateChanged();
                if (info.has_update) {
                    emit self->toast(
                        QStringLiteral("发现新版本 v%1（当前 v%2）").arg(self->m_latestVersion, self->version()),
                        QStringLiteral("success"));
                } else {
                    emit self->toast(
                        QStringLiteral("当前已是最新版本 v%1").arg(self->version()),
                        QStringLiteral("info"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::setImportMode(const QString &mode) {
    if (m_importMode == mode || mode.isEmpty()) {
        return;
    }
    const std::string utf8 = mode.toStdString();
    try {
        set_import_mode(*m_core, rust::Str(utf8.data(), utf8.size()));
        refreshSettings();
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::addExtraDir(const QString &dir) {
    if (dir.trimmed().isEmpty()) {
        return;
    }
    const std::string utf8 = dir.trimmed().toStdString();
    try {
        if (add_extra_dir(*m_core, rust::Str(utf8.data(), utf8.size()))) {
            refreshSettings();
            emit toast(QStringLiteral("已添加额外扫描目录，正在重新扫描..."), QStringLiteral("success"));
            startScan();
        }
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::removeExtraDir(const QString &dir) {
    if (dir.trimmed().isEmpty()) {
        return;
    }
    const std::string utf8 = dir.trimmed().toStdString();
    try {
        if (remove_extra_dir(*m_core, rust::Str(utf8.data(), utf8.size()))) {
            refreshSettings();
            emit toast(QStringLiteral("已移除额外目录，正在重新扫描..."), QStringLiteral("info"));
            startScan();
        }
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::exportFamilyZip(const QString &familyName, const QString &destZip) {
    if (familyName.isEmpty() || destZip.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, familyName, destZip]() {
        QString okMsg, err;
        try {
            const std::string famUtf8 = familyName.toStdString();
            const std::string dstUtf8 = destZip.toStdString();
            okMsg = toQString(export_family_zip(
                *core,
                rust::Str(famUtf8.data(), famUtf8.size()),
                rust::Str(dstUtf8.data(), dstUtf8.size())));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, okMsg, err]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                emit self->toast(err.isEmpty() ? okMsg : err,
                                 err.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::exportLibraryPack(const QString &destPath) {
    if (destPath.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, destPath]() {
        QString okMsg, err;
        try {
            const std::string dstUtf8 = destPath.toStdString();
            okMsg = toQString(export_library_pack(*core, rust::Str(dstUtf8.data(), dstUtf8.size())));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, okMsg, err]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                emit self->toast(err.isEmpty() ? okMsg : err,
                                 err.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::importLibraryPack(const QString &srcPath) {
    if (srcPath.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, srcPath]() {
        QString okMsg, err;
        try {
            const std::string srcUtf8 = srcPath.toStdString();
            okMsg = toQString(import_library_pack(*core, rust::Str(srcUtf8.data(), srcUtf8.size())));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, okMsg, err]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                emit self->toast(err.isEmpty() ? okMsg : err,
                                 err.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
                if (err.isEmpty()) {
                    self->startScan();
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::applyFaceToApp(const QString &faceId, const QString &targetApp) {
    if (faceId.isEmpty() || targetApp.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, faceId, targetApp]() {
        QString okMsg, err;
        try {
            const std::string faceUtf8 = faceId.toStdString();
            const std::string appUtf8 = targetApp.toStdString();
            okMsg = toQString(apply_face_to_app(
                *core,
                rust::Str(faceUtf8.data(), faceUtf8.size()),
                rust::Str(appUtf8.data(), appUtf8.size())));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, okMsg, err]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                self->applyFilterNow();
                emit self->toast(err.isEmpty() ? okMsg : err,
                                 err.isEmpty() ? QStringLiteral("info") : QStringLiteral("error"));
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::setOnlineQuery(const QString &q) {
    if (m_onlineQuery == q) {
        return;
    }
    m_onlineQuery = q;
    rebuildOnlineFiltered();
    emit onlineChanged();
}

void FontBackend::setOnlineCategory(const QString &cat) {
    if (m_onlineCategory == cat) {
        return;
    }
    m_onlineCategory = cat;
    rebuildOnlineFiltered();
    emit onlineChanged();
}

void FontBackend::rebuildOnlineFiltered() {
    m_onlineFiltered.clear();
    const QString q = m_onlineQuery.trimmed().toLower();
    const QString cat = m_onlineCategory.trimmed().toLower();
    constexpr int kCap = 120;
    for (const QVariant &v : m_onlineAll) {
        const QVariantMap m = v.toMap();
        if (!cat.isEmpty() && m.value(QStringLiteral("category")).toString().toLower() != cat) {
            continue;
        }
        if (!q.isEmpty()) {
            const QString fam = m.value(QStringLiteral("family")).toString().toLower();
            const QString sub = m.value(QStringLiteral("subsets")).toString().toLower();
            if (!fam.contains(q) && !sub.contains(q)) {
                continue;
            }
        }
        m_onlineFiltered.push_back(m);
        if (m_onlineFiltered.size() >= kCap) {
            break;
        }
    }
}

void FontBackend::fetchOnlineCatalogue(bool force) {
    if (m_onlineLoading) {
        return;
    }
    if (!m_onlineFontsEnabled) {
        emit toast(QStringLiteral("请先在「在线字体」或「设置」中开启在线字体网络访问"), QStringLiteral("info"));
        return;
    }
    m_onlineLoading = true;
    emit onlineChanged();
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, force]() {
        QVariantList rows;
        QString err;
        try {
            const rust::Vec<OnlineFamilyDto> list = fetch_online_catalogue(*core, force);
            rows.reserve(static_cast<qsizetype>(list.size()));
            for (const auto &f : list) {
                QVariantMap m;
                m.insert(QStringLiteral("id"), toQString(f.id));
                m.insert(QStringLiteral("family"), toQString(f.family));
                m.insert(QStringLiteral("category"), toQString(f.category));
                m.insert(QStringLiteral("license"), toQString(f.license));
                m.insert(QStringLiteral("variable"), f.variable);
                m.insert(QStringLiteral("weightCount"), static_cast<int>(f.weight_count));
                m.insert(QStringLiteral("subsets"), toQString(f.subsets));
                m.insert(QStringLiteral("installed"), f.installed);
                rows.push_back(m);
            }
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, rows = std::move(rows), err]() mutable {
                if (!self) {
                    return;
                }
                self->m_onlineLoading = false;
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    self->m_onlineAll = std::move(rows);
                    self->rebuildOnlineFiltered();
                }
                emit self->onlineChanged();
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::installOnlineFamily(const QString &id) {
    if (id.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, id]() {
        QString okMsg, err;
        try {
            const std::string utf8 = id.toStdString();
            okMsg = toQString(install_online_family(*core, rust::Str(utf8.data(), utf8.size())));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, id, okMsg, err]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    for (QVariant &v : self->m_onlineAll) {
                        QVariantMap m = v.toMap();
                        if (m.value(QStringLiteral("id")).toString() == id) {
                            m.insert(QStringLiteral("installed"), true);
                            v = m;
                            break;
                        }
                    }
                    self->rebuildOnlineFiltered();
                    emit self->onlineChanged();
                    emit self->toast(okMsg, QStringLiteral("success"));
                    self->startScan();
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

// ── Phase 5: Local HTTP API & Duplicate Font Detection / Cleanup ──

void FontBackend::applyApiStatus(const ApiStatusDto &st) {
    m_apiEnabled = st.enabled;
    m_apiRunning = st.running;
    m_apiPort = static_cast<int>(st.port);
    m_apiRequestedPort = static_cast<int>(st.requested_port);
    m_apiToken = toQString(st.token);
    m_apiBaseUrl = toQString(st.base_url);
    m_apiJsonPath = toQString(st.api_json_path);
    m_apiDangerous = st.dangerous;
    emit apiChanged();
}

void FontBackend::refreshApiStatus() {
    applyApiStatus(get_api_status(*m_core));
}

void FontBackend::setApiEnabled(bool enabled) {
    if (m_apiEnabled == enabled && (!enabled || m_apiRunning)) {
        return;
    }
    try {
        const ApiStatusDto st = set_api_enabled(*m_core, enabled);
        applyApiStatus(st);
        if (st.running) {
            emit toast(
                QStringLiteral("本地 HTTP API 已启动：http://127.0.0.1:%1/api/v1").arg(st.port),
                QStringLiteral("success"));
        } else {
            emit toast(QStringLiteral("本地 HTTP API 已关闭"), QStringLiteral("info"));
        }
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setApiPort(int port) {
    if (port != 0 && (port < 1024 || port > 65535)) {
        emit toast(QStringLiteral("端口号需为 0（自动）或 1024～65535"), QStringLiteral("error"));
        return;
    }
    try {
        const ApiStatusDto st = set_api_port(*m_core, static_cast<uint16_t>(port));
        applyApiStatus(st);
        if (st.running) {
            emit toast(QStringLiteral("本地 API 端口已更新为 %1").arg(st.port), QStringLiteral("success"));
        } else {
            emit toast(QStringLiteral("本地 API 端口偏好已保存"), QStringLiteral("info"));
        }
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::setApiDangerous(bool dangerous) {
    if (m_apiDangerous == dangerous) {
        return;
    }
    try {
        const ApiStatusDto st = set_api_dangerous(*m_core, dangerous);
        applyApiStatus(st);
        emit toast(
            dangerous ? QStringLiteral("已允许本地 API 执行清空回收站等危险操作")
                      : QStringLiteral("已关闭本地 API 危险操作授权"),
            QStringLiteral("info"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::resetApiToken() {
    try {
        const ApiStatusDto st = reset_api_token(*m_core);
        applyApiStatus(st);
        emit toast(QStringLiteral("Bearer 访问令牌已重置，旧客户端需重新读取 api.json"), QStringLiteral("success"));
    } catch (const std::exception &e) {
        emit toast(QString::fromUtf8(e.what()), QStringLiteral("error"));
    }
}

void FontBackend::scanDuplicates() {
    if (m_duplicateScanning) {
        return;
    }
    m_duplicateScanning = true;
    emit duplicatesChanged();
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core]() {
        QVariantList groupsOut;
        int extraFiles = 0;
        quint64 reclaimBytes = 0;
        try {
            const rust::Vec<DuplicateGroupDto> groups = scan_library_duplicates(*core);
            groupsOut.reserve(static_cast<qsizetype>(groups.size()));
            for (const auto &g : groups) {
                QVariantMap gm;
                gm.insert(QStringLiteral("groupId"), toQString(g.group_id));
                gm.insert(QStringLiteral("kind"), toQString(g.kind));
                gm.insert(QStringLiteral("title"), toQString(g.title));
                gm.insert(QStringLiteral("subtitle"), toQString(g.subtitle));
                gm.insert(QStringLiteral("reclaimableBytes"), static_cast<qulonglong>(g.reclaimable_bytes));
                reclaimBytes += g.reclaimable_bytes;

                QVariantList items;
                items.reserve(static_cast<qsizetype>(g.items.size()));
                for (const auto &it : g.items) {
                    QVariantMap im;
                    im.insert(QStringLiteral("path"), toQString(it.path));
                    im.insert(QStringLiteral("fileName"), toQString(it.file_name));
                    im.insert(QStringLiteral("family"), toQString(it.family));
                    im.insert(QStringLiteral("style"), toQString(it.style));
                    im.insert(QStringLiteral("format"), toQString(it.format));
                    im.insert(QStringLiteral("fileSize"), static_cast<qulonglong>(it.file_size));
                    im.insert(QStringLiteral("active"), it.active);
                    im.insert(QStringLiteral("inManaged"), it.in_managed);
                    im.insert(QStringLiteral("recommendedKeep"), it.recommended_keep);
                    if (!it.recommended_keep) {
                        extraFiles += 1;
                    }
                    items.push_back(im);
                }
                gm.insert(QStringLiteral("items"), items);
                groupsOut.push_back(gm);
            }
        } catch (...) {
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, groupsOut = std::move(groupsOut), extraFiles, reclaimBytes]() mutable {
                if (!self) {
                    return;
                }
                self->m_duplicateScanning = false;
                self->m_duplicateGroups = std::move(groupsOut);
                self->m_duplicateExtraFiles = extraFiles;
                self->m_duplicateReclaimableMb = static_cast<double>(reclaimBytes) / (1024.0 * 1024.0);
                emit self->duplicatesChanged();
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::trashDuplicatePaths(const QStringList &paths) {
    if (paths.isEmpty() || m_busy) {
        return;
    }
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, paths]() {
        uint32_t moved = 0;
        QString err;
        try {
            const rust::Vec<rust::String> vec = toRustVec(paths);
            moved = trash_duplicate_files(*core, rust::Slice<const rust::String>(vec.data(), vec.size()));
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, moved, err]() {
                if (!self) {
                    return;
                }
                self->setBusy(false);
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else if (moved > 0) {
                    emit self->toast(
                        QStringLiteral("已安全将 %1 个重复字体文件移入回收站（可随时还原）").arg(moved),
                        QStringLiteral("success"));
                    self->refreshTrash();
                    self->startScan();
                    QTimer::singleShot(900, self.data(), &FontBackend::scanDuplicates);
                } else {
                    emit self->toast(QStringLiteral("未移动任何文件（可能已被移除或无权访问）"), QStringLiteral("info"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::runSystemDedupe(bool dryRun) {
    if (m_systemDedupeBusy) {
        return;
    }
    m_systemDedupeBusy = true;
    emit duplicatesChanged();
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, dryRun]() {
        QVariantMap repMap;
        QString err;
        try {
            const SystemDedupeReportDto rep = dedupe_against_system(*core, dryRun);
            repMap.insert(QStringLiteral("moved"), static_cast<int>(rep.moved));
            repMap.insert(QStringLiteral("failed"), static_cast<int>(rep.failed));
            repMap.insert(QStringLiteral("bytes"), static_cast<qulonglong>(rep.bytes));
            repMap.insert(QStringLiteral("dest"), toQString(rep.dest));
            repMap.insert(QStringLiteral("dryRun"), rep.dry_run);
            repMap.insert(QStringLiteral("skippedDifferent"), static_cast<int>(rep.skipped_different));
            repMap.insert(QStringLiteral("skippedPartial"), static_cast<int>(rep.skipped_partial));
            QStringList samples;
            for (const auto &s : rep.samples) {
                samples.push_back(toQString(s));
            }
            repMap.insert(QStringLiteral("samples"), samples);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, repMap, dryRun, err]() {
                if (!self) {
                    return;
                }
                self->m_systemDedupeBusy = false;
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    self->m_systemDedupeReport = repMap;
                    const int moved = repMap.value(QStringLiteral("moved")).toInt();
                    if (dryRun) {
                        emit self->toast(
                            moved > 0 ? QStringLiteral("试算完成：发现 %1 个与系统字体完全一致的冗余文件").arg(moved)
                                      : QStringLiteral("试算完成：字库中没有与系统重复的字体文件"),
                            QStringLiteral("info"));
                    } else if (moved > 0) {
                        emit self->toast(
                            QStringLiteral("已归置 %1 个与系统重复的字体到 _重复字体 目录").arg(moved),
                            QStringLiteral("success"));
                        self->startScan();
                    } else {
                        emit self->toast(QStringLiteral("无需归置：未发现可安全归置的系统重复字体"), QStringLiteral("info"));
                    }
                }
                emit self->duplicatesChanged();
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::restoreSystemDeduped() {
    if (m_systemDedupeBusy) {
        return;
    }
    m_systemDedupeBusy = true;
    emit duplicatesChanged();
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core]() {
        int moved = 0;
        int failed = 0;
        QString err;
        try {
            const SystemDedupeReportDto rep = restore_system_deduped(*core);
            moved = static_cast<int>(rep.moved);
            failed = static_cast<int>(rep.failed);
        } catch (const std::exception &e) {
            err = QString::fromUtf8(e.what());
        }
        if (!self) {
            return;
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, moved, failed, err]() {
                if (!self) {
                    return;
                }
                self->m_systemDedupeBusy = false;
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else if (moved > 0) {
                    emit self->toast(
                        QStringLiteral("已原路还原 %1 个归置字体%2")
                            .arg(moved)
                            .arg(failed > 0 ? QStringLiteral("（%1 个跳过）").arg(failed) : QString()),
                        QStringLiteral("success"));
                    self->startScan();
                } else {
                    emit self->toast(QStringLiteral("没有可还原的已归置重复字体"), QStringLiteral("info"));
                }
                emit self->duplicatesChanged();
            },
            Qt::QueuedConnection);
    }).detach();
}

} // namespace zfm
