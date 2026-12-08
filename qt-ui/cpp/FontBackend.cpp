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
    out.insert(QStringLiteral("license"), toQString(dto.license));
    out.insert(QStringLiteral("licenseNote"), toQString(dto.license_note));
    out.insert(QStringLiteral("foundry"), toQString(dto.foundry));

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
    m_favoriteFamilies = static_cast<int>(st.favorite_families);
    m_trashCount = static_cast<int>(st.trash_count);
    m_snapshotCount = static_cast<int>(st.snapshot_count);
    m_cacheMb = static_cast<double>(st.cache_bytes) / (1024.0 * 1024.0);
    m_cacheLimitMb = static_cast<double>(st.cache_limit_bytes) / (1024.0 * 1024.0);
    m_rssMb = static_cast<double>(st.process_rss_bytes) / (1024.0 * 1024.0);
    emit statsChanged();
}

void FontBackend::applyFilterNow() {
    FilterQueryDto q;
    q.search = rust::String(m_searchQuery.toStdString());
    q.classification = rust::String(m_classification.toStdString());
    q.copyright_filter = rust::String(m_copyrightFilter.toStdString());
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

} // namespace zfm
