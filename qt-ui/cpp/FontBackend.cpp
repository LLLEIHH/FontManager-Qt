#include "FontBackend.h"
#include "IconImageProvider.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDate>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QPointer>
#include <QThreadPool>
#include <cmath>
#include <tuple>

namespace zfm {

namespace {

inline QString toQStr(const rust::String &s) { return QString::fromUtf8(s.data(), static_cast<qsizetype>(s.size())); }
inline QStringList toQStrList(const rust::Vec<rust::String> &v) {
    QStringList out; out.reserve(static_cast<qsizetype>(v.size()));
    for (const auto &s : v) out.push_back(toQStr(s));
    return out;
}
inline rust::Vec<rust::String> toRustVec(const QStringList &list) {
    rust::Vec<rust::String> out; out.reserve(static_cast<size_t>(list.size()));
    for (const QString &item : list) out.push_back(rust::String(item.toStdString()));
    return out;
}
struct Utf8 {
    std::string s;
    explicit Utf8(const QString &q) : s(q.toStdString()) {}
    operator rust::Str() const { return rust::Str(s.data(), s.size()); }
};

template <typename Fn>
void tryToast(FontBackend *self, Fn &&fn, bool alsoErr = false) {
    try { fn(); } catch (const std::exception &e) {
        const QString msg = QString::fromUtf8(e.what());
        if (alsoErr) emit self->errorMessage(msg);
        emit self->toast(msg, QStringLiteral("error"));
    }
}

QThreadPool &bgPool() {
    static QThreadPool pool;
    static const bool inited = [&]() { pool.setMaxThreadCount(4); return true; }();
    Q_UNUSED(inited);
    return pool;
}

template <typename Work, typename Done>
void runDetached(FontBackend *self, Work &&work, Done &&done) {
    QPointer<FontBackend> guard(self);
    bgPool().start([guard, w = std::forward<Work>(work), d = std::forward<Done>(done)]() mutable {
        auto res = w();
        QCoreApplication *app = QCoreApplication::instance();
        if (!app) return;
        QMetaObject::invokeMethod(
            app,
            [guard, d = std::move(d), res = std::move(res)]() mutable { if (guard) d(guard.data(), std::move(res)); },
            Qt::QueuedConnection);
    });
}

} // namespace

FontBackend::FontBackend(QObject *parent)
    : QObject(parent), m_core(create_core()), m_familyModel(m_core.operator->(), this) {
    m_uiScalePref = get_ui_scale_pref(*m_core);
    m_themePref = toQStr(get_theme_pref(*m_core));
    m_locale = toQStr(get_locale_pref(*m_core));
    for (const auto &opt : available_locales())
        m_availableLocales.push_back(QVariantMap{{QStringLiteral("code"), toQStr(opt.code)}, {QStringLiteral("label"), toQStr(opt.label)}});
    loadLocaleBundle(m_locale);
    m_searchDebounceTimer.setSingleShot(true);
    m_searchDebounceTimer.setInterval(120);
    connect(&m_searchDebounceTimer, &QTimer::timeout, this, &FontBackend::applyFilterNow);
    m_charDebounceTimer.setSingleShot(true);
    m_charDebounceTimer.setInterval(200);
    connect(&m_charDebounceTimer, &QTimer::timeout, this, &FontBackend::dispatchCharFilterWarm);
    m_statsTimer.setInterval(2000);
    connect(&m_statsTimer, &QTimer::timeout, this, &FontBackend::refreshStats);
    m_statsTimer.start();
    m_updateProgressTimer.setInterval(180);
    connect(&m_updateProgressTimer, &QTimer::timeout, this, &FontBackend::pollUpdateProgress);
    m_autoUpdateTimer.setSingleShot(true);
    m_autoUpdateTimer.setInterval(5000);
    connect(&m_autoUpdateTimer, &QTimer::timeout, this, &FontBackend::runAutoStartupUpdateCheck);
    refreshSidebarLists(); refreshTrash(); refreshSettings(); refreshApiStatus(); refreshPlugins(); refreshStats();
    if (m_updateCheckAuto) m_autoUpdateTimer.start();
}

FontBackend::~FontBackend() {
    m_statsTimer.stop();
    m_searchDebounceTimer.stop();
    m_charDebounceTimer.stop();
    m_updateProgressTimer.stop();
    m_autoUpdateTimer.stop();
    cancel_update_download();
    bgPool().clear();
    bgPool().waitForDone();
}

void FontBackend::setWindowVisible(bool visible) {
    if (m_windowVisible == visible) return;
    m_windowVisible = visible;
    m_statsTimer.setInterval(visible ? 2000 : 10000);
    if (visible) refreshStats();
}

QString FontBackend::tagColor(const QString &tagName) const {
    return m_tagColorMap.value(tagName);
}

QString FontBackend::version() const { return toQStr(app_version()); }
void FontBackend::setBusy(bool b) { if (m_busy != b) { m_busy = b; emit busyChanged(); } }

void FontBackend::setUiScalePref(double scale) {
    if (qFuzzyCompare(m_uiScalePref + 1.0, scale + 1.0)) return;
    m_uiScalePref = scale;
    try { set_ui_scale_pref(*m_core, scale); } catch (const std::exception &e) { emit errorMessage(QString::fromUtf8(e.what())); }
    emit uiScalePrefChanged();
}

void FontBackend::setThemePref(const QString &theme) {
    if (m_themePref == theme) return;
    m_themePref = theme;
    try { set_theme_pref(*m_core, Utf8(theme)); } catch (const std::exception &e) { emit errorMessage(QString::fromUtf8(e.what())); }
    emit themePrefChanged();
}

void FontBackend::setLocale(const QString &code) {
    if (m_locale == code || code.isEmpty()) return;
    try { set_locale_pref(*m_core, Utf8(code)); } catch (const std::exception &e) { emit errorMessage(QString::fromUtf8(e.what())); }
    m_locale = toQStr(get_locale_pref(*m_core));
    loadLocaleBundle(m_locale); ++m_localeRev; emit localeChanged();
}

void FontBackend::loadLocaleBundle(const QString &code) {
    const rust::String raw = locale_bundle_json(Utf8(code));
    const QJsonDocument doc = QJsonDocument::fromJson(QByteArray(raw.data(), static_cast<qsizetype>(raw.size())));
    m_localeStrings = doc.isObject() ? doc.object().toVariantMap() : QVariantMap{};
}

QString FontBackend::trKey(const QString &key, const QString &fallback) const {
    const auto it = m_localeStrings.constFind(key);
    if (it != m_localeStrings.constEnd()) { const QString v = it.value().toString(); if (!v.isEmpty()) return v; }
    return fallback.isEmpty() ? key : fallback;
}

QString FontBackend::trFmt(const QString &key, const QString &fallback,
                           std::initializer_list<std::pair<QString, QString>> vars) const {
    QString s = trKey(key, fallback);
    for (const auto &kv : vars) {
        s.replace(QStringLiteral("{") + kv.first + QStringLiteral("}"), kv.second);
    }
    return s;
}

// ── Filters & Selection ────────────────────────────────────────────────────

#define ZFM_FLT_SET(method, argType, member, expr) \
    void FontBackend::method(argType v) {          \
        const auto next = (expr);                  \
        if (member == next) return;                \
        member = next; emit filterChanged(); applyFilterNow(); \
    }

void FontBackend::setSearchQuery(const QString &v) {
    if (m_searchQuery == v) return;
    m_searchQuery = v; emit filterChanged();
    if (v.trimmed().isEmpty()) { m_searchDebounceTimer.stop(); applyFilterNow(); }
    else m_searchDebounceTimer.start();
}
ZFM_FLT_SET(setClassificationFilter, const QString &, m_classification, v)
ZFM_FLT_SET(setCopyrightFilter, const QString &, m_copyrightFilter, v)
ZFM_FLT_SET(setSortBy, const QString &, m_sortBy, v)
ZFM_FLT_SET(setRatingFilter, int, m_ratingFilter, qBound(0, v, 5))
ZFM_FLT_SET(setSourceFilter, const QString &, m_sourceFilter, v)
ZFM_FLT_SET(setScriptFilter, const QString &, m_scriptFilter, v)
ZFM_FLT_SET(setFormatFilter, const QString &, m_formatFilter, v)
ZFM_FLT_SET(setFeatureFilter, const QString &, m_featureFilter, v)
void FontBackend::setCharFilter(const QString &v) {
    const QString next = v.trimmed();
    if (m_charFilter == next) return;
    m_charFilter = next; emit filterChanged();
    ++m_charFilterGen;
    m_charDebounceTimer.stop();
    if (next.isEmpty()) { applyFilterNow(); return; }
    m_charDebounceTimer.start();
}

void FontBackend::dispatchCharFilterWarm() {
    const QString next = m_charFilter;
    const uint64_t gen = m_charFilterGen;
    if (next.isEmpty()) { applyFilterNow(); return; }
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, next]() -> bool { return warm_char_filter(*core, Utf8(next)); },
        [gen](FontBackend *self, bool) {
            if (self->m_charFilterGen == gen) self->applyFilterNow();
        });
}
ZFM_FLT_SET(setVariableOnly, bool, m_variableOnly, v)
ZFM_FLT_SET(setToggleableOnly, bool, m_toggleableOnly, v)
ZFM_FLT_SET(setIncompleteOnly, bool, m_incompleteOnly, v)
#undef ZFM_FLT_SET

void FontBackend::setNavMode(const QString &mode) {
    if (m_navMode == mode) return;
    m_navMode = mode; emit filterChanged();
    if (mode == QStringLiteral("trash")) refreshTrash(); else applyFilterNow();
}

int FontBackend::activeFilterCount() const {
    return int(!m_classification.isEmpty()) + int(!m_copyrightFilter.isEmpty()) + int(m_ratingFilter > 0)
         + int(!m_sourceFilter.isEmpty() && m_sourceFilter != QStringLiteral("all"))
         + int(!m_scriptFilter.isEmpty()) + int(!m_formatFilter.isEmpty())
         + int(!m_featureFilter.isEmpty()) + int(!m_charFilter.isEmpty())
         + int(m_variableOnly) + int(m_toggleableOnly) + int(m_incompleteOnly);
}

QStringList FontBackend::filteredFamilyNames() const { return m_familyModel.allFilteredNames(); }

void FontBackend::resetAllFilters() {
    m_searchQuery.clear(); m_classification.clear(); m_copyrightFilter.clear();
    m_ratingFilter = 0; m_sourceFilter.clear(); m_scriptFilter.clear();
    m_formatFilter.clear(); m_featureFilter.clear(); m_charFilter.clear();
    ++m_charFilterGen; m_charDebounceTimer.stop();
    m_variableOnly = m_toggleableOnly = m_incompleteOnly = false;
    if (m_navMode.startsWith(QStringLiteral("tag:")) || m_navMode.startsWith(QStringLiteral("collection:")) || m_navMode.startsWith(QStringLiteral("snapshot:")))
        m_navMode = QStringLiteral("all");
    emit filterChanged(); applyFilterNow();
}

QStringList FontBackend::selectedFamilies() const { QStringList out = m_selected.values(); out.sort(); return out; }
bool FontBackend::isSelected(const QString &familyName) const { return m_selected.contains(familyName); }
void FontBackend::toggleSelect(const QString &familyName) {
    if (familyName.isEmpty()) return;
    if (m_selected.contains(familyName)) m_selected.remove(familyName); else m_selected.insert(familyName);
    emit selectionChanged();
}
void FontBackend::selectAllFiltered() {
    m_selected.clear();
    for (const QString &n : m_familyModel.allFilteredNames()) m_selected.insert(n);
    emit selectionChanged();
}
void FontBackend::selectRange(const QString &fromFamily, const QString &toFamily) {
    for (const QString &f : m_familyModel.rangeNames(fromFamily, toFamily)) m_selected.insert(f);
    emit selectionChanged();
}
void FontBackend::clearSelection() { if (!m_selected.isEmpty()) { m_selected.clear(); emit selectionChanged(); } }

// ── Scanning & Activation ──────────────────────────────────────────────────

void FontBackend::startScan() {
    if (m_scanning) return;
    m_scanning = true; emit scanningChanged();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core]() -> QString { try { scan_library_sync(*core); return {}; } catch (const std::exception &e) { return QString::fromUtf8(e.what()); } },
        [](FontBackend *self, QString err) {
            self->m_scanning = false; emit self->scanningChanged();
            if (!err.isEmpty()) { emit self->errorMessage(err); emit self->toast(err, QStringLiteral("error")); }
            self->refreshSidebarLists(); self->refreshTrash(); self->applyFilterNow(); self->pruneStaleFamilyRefs(); self->refreshStats();
            if (self->m_rescanDuplicatesAfterScan) {
                self->m_rescanDuplicatesAfterScan = false;
                self->scanDuplicates();
            }
        });
}

bool FontBackend::filterDependsOnActive() const {
    return m_navMode == QStringLiteral("active")
        || m_navMode == QStringLiteral("deactivated")
        || m_navMode == QStringLiteral("session")
        || m_sortBy == QStringLiteral("activated");
}

void FontBackend::pruneStaleFamilyRefs() {
    bool selChanged = false;
    for (auto it = m_selected.begin(); it != m_selected.end(); ) {
        if (get_family_faces(*m_core, Utf8(*it)).empty()) { it = m_selected.erase(it); selChanged = true; }
        else ++it;
    }
    if (selChanged) emit selectionChanged();

    bool cmpChanged = false;
    for (int i = m_compare.size() - 1; i >= 0; --i) {
        if (get_family_faces(*m_core, Utf8(m_compare.at(i))).empty()) { m_compare.removeAt(i); cmpChanged = true; }
    }
    if (cmpChanged) emit compareChanged();
}

void FontBackend::toggleFamilyActive(const QString &familyName, bool active) {
    tryToast(this, [&] {
        set_family_active(*m_core, Utf8(familyName), active);
        if (filterDependsOnActive()) applyFilterNow(); else m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName); refreshStats();
    }, true);
}

void FontBackend::setFaceActive(const QString &faceId, const QString &familyName, bool active) {
    tryToast(this, [&] {
        set_face_active(*m_core, Utf8(faceId), active);
        if (filterDependsOnActive()) applyFilterNow(); else m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName); refreshStats();
    }, true);
}

void FontBackend::bulkSetSelectedActive(bool active) {
    if (m_selected.isEmpty() || m_busy) return;
    const QStringList list = selectedFamilies(); setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, list, active]() -> std::pair<uint32_t, QString> {
            try { const auto v = toRustVec(list); return {set_families_active_bulk(*core, rust::Slice<const rust::String>(v.data(), v.size()), active), {}}; }
            catch (const std::exception &e) { return {0, QString::fromUtf8(e.what())}; }
        },
        [active](FontBackend *self, std::pair<uint32_t, QString> res) {
            self->setBusy(false); self->applyFilterNow(); self->refreshStats();
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else emit self->toast(self->trFmt(
                active ? QStringLiteral("qt.toast.bulkActivated") : QStringLiteral("qt.toast.bulkDeactivated"),
                active ? QStringLiteral("已批量启用 {count} 个字体文件") : QStringLiteral("已批量停用 {count} 个字体文件"),
                {{QStringLiteral("count"), QString::number(res.first)}}), QStringLiteral("success"));
        });
}

void FontBackend::activateFamiliesSession(const QStringList &families) {
    if (families.isEmpty() || m_busy) return;
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, families]() -> std::pair<uint32_t, QString> {
            try { const auto v = toRustVec(families); return {activate_families_session(*core, rust::Slice<const rust::String>(v.data(), v.size())), {}}; }
            catch (const std::exception &ex) { return {0, QString::fromUtf8(ex.what())}; }
        },
        [families](FontBackend *self, std::pair<uint32_t, QString> res) {
            self->setBusy(false); self->applyFilterNow(); self->refreshStats();
            if (!res.second.isEmpty()) emit self->toast(self->trFmt(QStringLiteral("qt.toast.sessionFailed"), QStringLiteral("临时启用失败：{err}"), {{QStringLiteral("err"), res.second}}), QStringLiteral("error"));
            else {
                self->playSound(QStringLiteral("toggle-on"));
                for (const QString &f : families) emit self->detailMutated(f);
                emit self->toast(self->trFmt(QStringLiteral("qt.toast.sessionActivated"), QStringLiteral("已临时启用 {count} 个字面（关闭软件后自动停用）"), {{QStringLiteral("count"), QString::number(res.first)}}), QStringLiteral("success"));
            }
        });
}
void FontBackend::activateSelectedSession() { activateFamiliesSession(selectedFamilies()); }

// ── Curation, Copyright & Tags ─────────────────────────────────────────────

void FontBackend::toggleFavorite(const QString &familyName, bool favorite) {
    tryToast(this, [&] {
        set_favorite(*m_core, Utf8(familyName), favorite);
        if (m_navMode == QStringLiteral("favorites")) applyFilterNow(); else m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName); refreshStats();
    });
}

void FontBackend::setRating(const QString &familyName, int stars) {
    tryToast(this, [&] {
        set_rating(*m_core, Utf8(familyName), static_cast<uint8_t>(qBound(0, stars, 5)));
        if (m_ratingFilter > 0 || m_navMode == QStringLiteral("favorites")) applyFilterNow();
        else m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName); refreshStats();
    });
}

void FontBackend::setCopyrightStatus(const QString &familyName, const QString &status) {
    tryToast(this, [&] {
        set_copyright_status(*m_core, Utf8(familyName), Utf8(status));
        if (!m_copyrightFilter.isEmpty()) applyFilterNow();
        else m_familyModel.notifyFamilyMutated(familyName);
        refreshStats(); emit detailMutated(familyName);
        playSound(QStringLiteral("tick")); emit toast(trKey(QStringLiteral("qt.toast.copyrightUpdated"), QStringLiteral("已更新版权状态")), QStringLiteral("success"));
    });
}

void FontBackend::setCopyrightExpiry(const QString &familyName, const QString &expiry) {
    tryToast(this, [&] {
        set_copyright_expiry(*m_core, Utf8(familyName), Utf8(expiry));
        m_familyModel.notifyFamilyMutated(familyName); emit detailMutated(familyName);
    });
}

QVariantMap FontBackend::familyDetailMeta(const QString &familyName) const {
    const FamilyDetailMetaDto d = get_family_detail_meta(*m_core, Utf8(familyName));
    return {
        {QStringLiteral("family"), toQStr(d.family)}, {QStringLiteral("rating"), int(d.rating)},
        {QStringLiteral("favorite"), d.favorite}, {QStringLiteral("note"), toQStr(d.note)},
        {QStringLiteral("copyright"), toQStr(d.copyright)}, {QStringLiteral("copyrightClass"), toQStr(d.copyright_class)},
        {QStringLiteral("autoCopyrightClass"), toQStr(d.auto_copyright_class)},
        {QStringLiteral("copyrightOverride"), toQStr(d.copyright_override)},
        {QStringLiteral("copyrightExpiry"), toQStr(d.copyright_expiry)}, {QStringLiteral("copyrightExpired"), d.copyright_expired},
        {QStringLiteral("license"), toQStr(d.license)}, {QStringLiteral("licenseUrl"), toQStr(d.license_url)},
        {QStringLiteral("licenseNote"), toQStr(d.license_note)}, {QStringLiteral("foundry"), toQStr(d.foundry)},
        {QStringLiteral("hanCount"), int(d.han_count)}, {QStringLiteral("charsetTotal"), int(d.charset_total)},
        {QStringLiteral("sessionActive"), d.session_active}, {QStringLiteral("totalSize"), static_cast<qulonglong>(d.total_size)},
        {QStringLiteral("tags"), toQStrList(d.tags)}, {QStringLiteral("collections"), toQStrList(d.collections)},
        {QStringLiteral("snapshots"), toQStrList(d.snapshots)}, {QStringLiteral("infoFiles"), toQStrList(d.info_files)},
        {QStringLiteral("conflictPaths"), toQStrList(d.conflict_paths)},
    };
}

void FontBackend::setFamilyTags(const QString &familyName, const QStringList &tags) {
    tryToast(this, [&] {
        const auto v = toRustVec(tags);
        set_family_tags(*m_core, Utf8(familyName), rust::Slice<const rust::String>(v.data(), v.size()));
        refreshSidebarLists();
        if (m_navMode.startsWith(QStringLiteral("tag:")) || !m_searchQuery.trimmed().isEmpty()) applyFilterNow();
        else m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName);
    });
}

void FontBackend::addTagToSelected(const QString &tag) {
    const QString clean = tag.trimmed();
    if (clean.isEmpty() || m_selected.isEmpty()) return;
    tryToast(this, [&] {
        const auto v = toRustVec(selectedFamilies());
        const uint32_t n = add_tag_to_families(*m_core, rust::Slice<const rust::String>(v.data(), v.size()), Utf8(clean));
        refreshSidebarLists(); applyFilterNow();
        emit toast(trFmt(QStringLiteral("qt.toast.tagAddedSelected"), QStringLiteral("已为 {count} 个字族添加标签 #{tag}"), {{QStringLiteral("count"), QString::number(n)}, {QStringLiteral("tag"), clean}}), QStringLiteral("success"));
    });
}

void FontBackend::setFamilyNote(const QString &familyName, const QString &note) {
    tryToast(this, [&] { set_family_note(*m_core, Utf8(familyName), Utf8(note)); emit detailMutated(familyName); });
}

void FontBackend::setTagColor(const QString &tag, const QString &color) { tryToast(this, [&] { set_tag_color(*m_core, Utf8(tag), Utf8(color)); refreshSidebarLists(); }); }
void FontBackend::setTagGroup(const QString &tag, const QString &group) { tryToast(this, [&] { set_tag_group(*m_core, Utf8(tag), Utf8(group)); refreshSidebarLists(); }); }
void FontBackend::renameTag(const QString &oldName, const QString &newName) {
    tryToast(this, [&] {
        const uint32_t n = rename_tag(*m_core, Utf8(oldName), Utf8(newName));
        if (m_navMode == QStringLiteral("tag:") + oldName) { m_navMode = QStringLiteral("tag:") + newName.trimmed(); emit filterChanged(); }
        refreshSidebarLists(); applyFilterNow();
        emit toast(trFmt(QStringLiteral("qt.toast.tagRenamed"), QStringLiteral("已重命名标签（影响 {count} 个字族）"), {{QStringLiteral("count"), QString::number(n)}}), QStringLiteral("success"));
    });
}
void FontBackend::deleteTag(const QString &tag) {
    tryToast(this, [&] {
        const uint32_t n = delete_tag(*m_core, Utf8(tag));
        if (m_navMode == QStringLiteral("tag:") + tag) { m_navMode = QStringLiteral("all"); emit filterChanged(); }
        refreshSidebarLists(); applyFilterNow(); playSound(QStringLiteral("tag-remove"));
        emit toast(trFmt(QStringLiteral("qt.toast.tagDeleted"), QStringLiteral("已从 {count} 个字族移除标签「{tag}」"), {{QStringLiteral("count"), QString::number(n)}, {QStringLiteral("tag"), tag}}), QStringLiteral("info"));
    });
}
void FontBackend::createTagGroup(const QString &name, const QString &color) {
    tryToast(this, [&] { create_tag_group(*m_core, Utf8(name), Utf8(color)); refreshSidebarLists(); emit toast(trFmt(QStringLiteral("qt.toast.tagGroupCreated"), QStringLiteral("已创建标签分组「{name}」"), {{QStringLiteral("name"), name}}), QStringLiteral("success")); });
}
void FontBackend::renameTagGroup(const QString &oldName, const QString &newName) { tryToast(this, [&] { rename_tag_group(*m_core, Utf8(oldName), Utf8(newName)); refreshSidebarLists(); }); }
void FontBackend::deleteTagGroup(const QString &name) {
    tryToast(this, [&] { delete_tag_group(*m_core, Utf8(name)); refreshSidebarLists(); emit toast(trFmt(QStringLiteral("qt.toast.tagGroupDeleted"), QStringLiteral("已解散标签分组「{name}」"), {{QStringLiteral("name"), name}}), QStringLiteral("info")); });
}

// ── Collections & Snapshots ────────────────────────────────────────────────

void FontBackend::createCollection(const QString &name, const QStringList &families) {
    const QString clean = name.trimmed(); if (clean.isEmpty()) return;
    tryToast(this, [&] {
        const auto v = toRustVec(families);
        create_collection(*m_core, Utf8(clean), rust::Slice<const rust::String>(v.data(), v.size()));
        refreshSidebarLists(); emit toast(trFmt(QStringLiteral("qt.toast.colCreated"), QStringLiteral("已创建分组「{name}」"), {{QStringLiteral("name"), clean}}), QStringLiteral("success"));
    });
}
void FontBackend::addSelectedToCollection(const QString &name) {
    if (m_selected.isEmpty()) return;
    addFamiliesToCollection(name, selectedFamilies());
}
void FontBackend::addFamiliesToCollection(const QString &name, const QStringList &families) {
    const QString clean = name.trimmed(); if (clean.isEmpty() || families.isEmpty()) return;
    tryToast(this, [&] {
        const auto v = toRustVec(families);
        const uint32_t n = add_families_to_collection(*m_core, Utf8(clean), rust::Slice<const rust::String>(v.data(), v.size()));
        refreshSidebarLists();
        if (m_navMode == QStringLiteral("collection:") + clean) applyFilterNow();
        for (const QString &f : families) emit detailMutated(f);
        emit toast(trFmt(QStringLiteral("qt.toast.colAdded"), QStringLiteral("已将 {count} 个字族加入分组「{name}」"), {{QStringLiteral("count"), QString::number(n)}, {QStringLiteral("name"), clean}}), QStringLiteral("success"));
    });
}
void FontBackend::deleteCollection(const QString &name) {
    tryToast(this, [&] {
        delete_collection(*m_core, Utf8(name));
        if (m_navMode == QStringLiteral("collection:") + name) setNavMode(QStringLiteral("all"));
        refreshSidebarLists(); emit toast(trFmt(QStringLiteral("qt.toast.colDeleted"), QStringLiteral("已删除分组「{name}」"), {{QStringLiteral("name"), name}}), QStringLiteral("info"));
    });
}
void FontBackend::renameCollection(const QString &oldName, const QString &newName) {
    tryToast(this, [&] {
        rename_collection(*m_core, Utf8(oldName), Utf8(newName));
        if (m_navMode == QStringLiteral("collection:") + oldName) { m_navMode = QStringLiteral("collection:") + newName.trimmed(); emit filterChanged(); }
        refreshSidebarLists(); applyFilterNow(); emit toast(trKey(QStringLiteral("qt.toast.colRenamed"), QStringLiteral("已重命名分组")), QStringLiteral("success"));
    });
}
void FontBackend::removeFamiliesFromCollection(const QString &name, const QStringList &families) {
    tryToast(this, [&] {
        const auto v = toRustVec(families);
        const uint32_t n = remove_families_from_collection(*m_core, Utf8(name), rust::Slice<const rust::String>(v.data(), v.size()));
        refreshSidebarLists(); applyFilterNow();
        for (const QString &f : families) emit detailMutated(f);
        emit toast(trFmt(QStringLiteral("qt.toast.colRemoved"), QStringLiteral("已从分组「{name}」移出 {count} 个字族"), {{QStringLiteral("name"), name}, {QStringLiteral("count"), QString::number(n)}}), QStringLiteral("info"));
    });
}
void FontBackend::createSnapshotFromCollection(const QString &colName, const QString &snapName) {
    tryToast(this, [&] {
        const uint32_t n = create_snapshot_from_collection(*m_core, Utf8(colName), Utf8(snapName));
        refreshSidebarLists(); refreshStats(); emit toast(trFmt(QStringLiteral("qt.toast.snapFromCol"), QStringLiteral("已从分组创建快照（{count} 条）"), {{QStringLiteral("count"), QString::number(n)}}), QStringLiteral("success"));
    });
}
void FontBackend::applyCollection(const QString &name, bool merge) {
    if (m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, name, merge]() -> std::pair<ApplyReportDto, QString> {
            try { return {apply_collection(*core, Utf8(name), merge), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [name, merge](FontBackend *self, std::pair<ApplyReportDto, QString> res) {
            self->setBusy(false); self->applyFilterNow(); self->refreshStats();
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else emit self->toast(self->trFmt(
                merge ? QStringLiteral("qt.toast.colAppliedMerge") : QStringLiteral("qt.toast.colAppliedSwitch"),
                merge ? QStringLiteral("合并分组「{name}」：启用 {activated}，停用 {deactivated}") : QStringLiteral("切换分组「{name}」：启用 {activated}，停用 {deactivated}"),
                {{QStringLiteral("name"), name}, {QStringLiteral("activated"), QString::number(res.first.activated)}, {QStringLiteral("deactivated"), QString::number(res.first.deactivated)}}), QStringLiteral("success"));
        });
}

void FontBackend::createSnapshot(const QString &name) {
    const QString clean = name.trimmed(); if (clean.isEmpty()) return;
    tryToast(this, [&] { create_snapshot(*m_core, Utf8(clean)); refreshSidebarLists(); refreshStats(); emit toast(trFmt(QStringLiteral("qt.toast.snapCreated"), QStringLiteral("已保存当前启用状态到快照「{name}」"), {{QStringLiteral("name"), clean}}), QStringLiteral("success")); });
}
void FontBackend::deleteSnapshot(const QString &name) {
    tryToast(this, [&] {
        delete_snapshot(*m_core, Utf8(name));
        if (m_navMode == QStringLiteral("snapshot:") + name) setNavMode(QStringLiteral("all"));
        refreshSidebarLists(); refreshStats(); emit toast(trFmt(QStringLiteral("qt.toast.snapDeleted"), QStringLiteral("已删除快照「{name}」"), {{QStringLiteral("name"), name}}), QStringLiteral("info"));
    });
}
void FontBackend::renameSnapshot(const QString &oldName, const QString &newName) {
    tryToast(this, [&] {
        rename_snapshot(*m_core, Utf8(oldName), Utf8(newName));
        if (m_navMode == QStringLiteral("snapshot:") + oldName) { m_navMode = QStringLiteral("snapshot:") + newName.trimmed(); emit filterChanged(); }
        refreshSidebarLists(); applyFilterNow(); emit toast(trKey(QStringLiteral("qt.toast.snapRenamed"), QStringLiteral("已重命名快照")), QStringLiteral("success"));
    });
}
void FontBackend::clearSnapshot(const QString &name) {
    tryToast(this, [&] { clear_snapshot(*m_core, Utf8(name)); refreshSidebarLists(); applyFilterNow(); emit toast(trFmt(QStringLiteral("qt.toast.snapCleared"), QStringLiteral("已清空快照「{name}」"), {{QStringLiteral("name"), name}}), QStringLiteral("info")); });
}
void FontBackend::addActiveToSnapshot(const QString &name) {
    tryToast(this, [&] {
        const uint32_t n = add_active_to_snapshot(*m_core, Utf8(name));
        refreshSidebarLists(); applyFilterNow(); emit toast(trFmt(QStringLiteral("qt.toast.snapAddedActive"), QStringLiteral("已补入 {count} 个当前启用的字面到快照"), {{QStringLiteral("count"), QString::number(n)}}), QStringLiteral("success"));
    });
}
void FontBackend::toggleFamilyInSnapshot(const QString &snapName, const QString &familyName) {
    tryToast(this, [&] {
        const bool nowIn = toggle_family_in_snapshot(*m_core, Utf8(snapName), Utf8(familyName));
        refreshSidebarLists(); emit detailMutated(familyName);
        playSound(nowIn ? QStringLiteral("tag-add") : QStringLiteral("tag-remove"));
    });
}
void FontBackend::removeMissingFromSnapshot(const QString &name) {
    tryToast(this, [&] {
        const uint32_t n = remove_missing_from_snapshot(*m_core, Utf8(name));
        refreshSidebarLists(); applyFilterNow(); emit toast(trFmt(QStringLiteral("qt.toast.snapRemovedMissing"), QStringLiteral("已清理 {count} 条缺失条目"), {{QStringLiteral("count"), QString::number(n)}}), QStringLiteral("info"));
    });
}
void FontBackend::applySnapshot(const QString &name, bool merge) {
    if (m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, name, merge]() -> std::pair<ApplyReportDto, QString> {
            try { return {apply_snapshot(*core, Utf8(name), merge), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [name, merge](FontBackend *self, std::pair<ApplyReportDto, QString> res) {
            self->setBusy(false); self->applyFilterNow(); self->refreshStats();
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else emit self->toast(self->trFmt(
                merge ? QStringLiteral("qt.toast.snapAppliedMerge") : QStringLiteral("qt.toast.snapAppliedSwitch"),
                merge ? QStringLiteral("合并快照「{name}」：启用 {activated}，停用 {deactivated}，缺失 {missing}") : QStringLiteral("应用快照「{name}」：启用 {activated}，停用 {deactivated}，缺失 {missing}"),
                {{QStringLiteral("name"), name}, {QStringLiteral("activated"), QString::number(res.first.activated)}, {QStringLiteral("deactivated"), QString::number(res.first.deactivated)}, {QStringLiteral("missing"), QString::number(res.first.missing)}}), QStringLiteral("success"));
        });
}
void FontBackend::exportSnapshotFile(const QString &name, const QString &destPath) {
    if (!destPath.isEmpty()) tryToast(this, [&] { emit toast(toQStr(export_snapshot_file(*m_core, Utf8(name), Utf8(destPath))), QStringLiteral("success")); });
}
void FontBackend::importSnapshotFile(const QString &srcPath, const QString &mode) {
    if (srcPath.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, srcPath, mode]() -> std::pair<QString, QString> {
            try { return {toQStr(import_snapshot_file(*core, Utf8(srcPath), Utf8(mode))), {}}; } catch (const std::exception &ex) { return {{}, QString::fromUtf8(ex.what())}; }
        },
        [](FontBackend *self, std::pair<QString, QString> res) {
            self->setBusy(false); self->refreshSidebarLists(); self->applyFilterNow(); self->refreshStats();
            emit self->toast(res.second.isEmpty() ? res.first : res.second, res.second.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
        });
}

// ── Trash & Import ─────────────────────────────────────────────────────────

void FontBackend::refreshTrash() {
    m_trash.clear();
    for (const auto &e : list_trash(*m_core))
        m_trash.push_back(QVariantMap{{QStringLiteral("id"), toQStr(e.id)}, {QStringLiteral("family"), toQStr(e.family)},
            {QStringLiteral("originalPath"), toQStr(e.original_path)}, {QStringLiteral("trashedPath"), toQStr(e.trashed_path)},
            {QStringLiteral("trashedAt"), static_cast<qulonglong>(e.trashed_at)}});
    emit trashChanged();
}

void FontBackend::trashFamilies(const QStringList &families) {
    if (families.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, families]() -> std::pair<uint32_t, QString> {
            try { const auto v = toRustVec(families); return {trash_families(*core, rust::Slice<const rust::String>(v.data(), v.size())), {}}; }
            catch (const std::exception &e) { return {0, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<uint32_t, QString> res) {
            self->setBusy(false); self->clearSelection(); self->refreshTrash(); self->refreshSidebarLists(); self->applyFilterNow(); self->pruneStaleFamilyRefs(); self->refreshStats();
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else emit self->toast(self->trFmt(QStringLiteral("qt.toast.trashedCount"), QStringLiteral("已移入回收站：{count} 个字体文件"), {{QStringLiteral("count"), QString::number(res.first)}}), QStringLiteral("info"));
        });
}
void FontBackend::trashSelected() { trashFamilies(selectedFamilies()); }
void FontBackend::restoreTrashEntry(const QString &entryId) {
    tryToast(this, [&] { restore_trash_entry(*m_core, Utf8(entryId)); refreshTrash(); emit toast(trKey(QStringLiteral("qt.toast.trashRestored"), QStringLiteral("已从回收站恢复字体，正在刷新字库…")), QStringLiteral("success")); startScan(); });
}
void FontBackend::deleteTrashEntry(const QString &entryId) {
    tryToast(this, [&] { delete_trash_entry(*m_core, Utf8(entryId)); refreshTrash(); refreshStats(); emit toast(trKey(QStringLiteral("qt.toast.trashDeleted"), QStringLiteral("已彻底删除该回收站项目")), QStringLiteral("info")); });
}
void FontBackend::emptyTrash() {
    tryToast(this, [&] { empty_trash(*m_core); refreshTrash(); refreshStats(); emit toast(trKey(QStringLiteral("qt.toast.trashEmptied"), QStringLiteral("回收站已清空")), QStringLiteral("info")); });
}

void FontBackend::importDroppedUrls(const QList<QUrl> &urls, const QString &mode) {
    QStringList paths;
    for (const QUrl &u : urls) if (u.isLocalFile()) paths.push_back(u.toLocalFile());
    importLocalPaths(paths, mode);
}

void FontBackend::importLocalPaths(const QStringList &paths, const QString &mode) {
    QStringList clean;
    clean.reserve(paths.size());
    for (const QString &p : paths) if (!p.trimmed().isEmpty()) clean.push_back(p.trimmed());
    if (clean.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, clean, mode]() -> std::pair<ImportReportDto, QString> {
            try { const auto v = toRustVec(clean); return {import_font_paths(*core, rust::Slice<const rust::String>(v.data(), v.size()), Utf8(mode)), {}}; }
            catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<ImportReportDto, QString> res) {
            self->setBusy(false);
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else { emit self->toast(toQStr(res.first.summary), QStringLiteral("success")); if (res.first.installed_count > 0) self->startScan(); }
        });
}

// ── Detail, Faces, Charset, Stats & Filter Sync ────────────────────────────

QVariantList FontBackend::familyFaces(const QString &familyName) const {
    QVariantList out;
    const auto faces = get_family_faces(*m_core, Utf8(familyName));
    out.reserve(static_cast<qsizetype>(faces.size()));
    for (const auto &f : faces) {
        QVariantList axes; axes.reserve(static_cast<qsizetype>(f.axes.size()));
        for (const auto &ax : f.axes)
            axes.push_back(QVariantMap{{QStringLiteral("tag"), toQStr(ax.tag)}, {QStringLiteral("min"), ax.min}, {QStringLiteral("defaultVal"), ax.default_val}, {QStringLiteral("max"), ax.max}});
        QVariantList instances; instances.reserve(static_cast<qsizetype>(f.instances.size()));
        for (const auto &inst : f.instances) {
            QVariantList coords; coords.reserve(static_cast<qsizetype>(inst.coordinates.size()));
            QStringList varParts; varParts.reserve(static_cast<qsizetype>(inst.coordinates.size()));
            QStringList lblParts; lblParts.reserve(static_cast<qsizetype>(inst.coordinates.size()));
            for (const auto &c : inst.coordinates) {
                const QString tag = toQStr(c.tag);
                coords.push_back(QVariantMap{{QStringLiteral("tag"), tag}, {QStringLiteral("value"), double(c.value)}});
                varParts.push_back(QStringLiteral("%1:%2").arg(tag, QString::number(double(c.value), 'f', 1)));
                const bool isInt = std::abs(double(c.value) - std::round(double(c.value))) < 0.05;
                lblParts.push_back(QStringLiteral("%1 %2").arg(
                    tag, isInt ? QString::number(qRound(double(c.value))) : QString::number(double(c.value), 'f', 1)));
            }
            instances.push_back(QVariantMap{
                {QStringLiteral("name"), toQStr(inst.name)},
                {QStringLiteral("postscriptName"), toQStr(inst.postscript_name)},
                {QStringLiteral("variation"), varParts.join(QLatin1Char(','))},
                {QStringLiteral("coordLabel"), lblParts.join(QStringLiteral(" · "))},
                {QStringLiteral("coordinates"), coords},
            });
        }
        out.push_back(QVariantMap{
            {QStringLiteral("id"), toQStr(f.id)}, {QStringLiteral("path"), toQStr(f.path)}, {QStringLiteral("previewPath"), toQStr(f.preview_path)},
            {QStringLiteral("faceIndex"), int(f.face_index)}, {QStringLiteral("family"), toQStr(f.family)}, {QStringLiteral("style"), toQStr(f.style)},
            {QStringLiteral("postscriptName"), toQStr(f.postscript_name)}, {QStringLiteral("format"), toQStr(f.format)}, {QStringLiteral("weight"), int(f.weight)},
            {QStringLiteral("italic"), f.italic}, {QStringLiteral("isVariable"), f.is_variable}, {QStringLiteral("active"), f.active},
            {QStringLiteral("deactivatable"), f.deactivatable}, {QStringLiteral("source"), toQStr(f.source)}, {QStringLiteral("glyphCount"), int(f.glyph_count)},
            {QStringLiteral("fileSize"), static_cast<qulonglong>(f.file_size)}, {QStringLiteral("axes"), axes},
            {QStringLiteral("instances"), instances},
            {QStringLiteral("scripts"), toQStrList(f.scripts)}, {QStringLiteral("features"), toQStrList(f.features)},
        });
    }
    return out;
}

QVariantList FontBackend::faceCharset(const QString &faceId, int maxCount) const {
    QVariantList out;
    const auto cps = get_charset_codepoints(*m_core, Utf8(faceId), static_cast<uint32_t>(qBound(1, maxCount, 4096)));
    out.reserve(static_cast<qsizetype>(cps.size()));
    for (uint32_t cp : cps) out.push_back(static_cast<uint>(cp));
    return out;
}

void FontBackend::copyText(const QString &text, const QString &toastLabel) {
    if (QClipboard *cb = QGuiApplication::clipboard()) { cb->setText(text); if (!toastLabel.isEmpty()) emit toast(toastLabel, QStringLiteral("success")); }
}
void FontBackend::clearPreviewCache() {
    clear_raster_cache(*m_core);
    IconImageProvider::clearCache();
    refreshStats();
}
void FontBackend::setPreviewCacheLimitMb(int mb) { set_raster_cache_limit_mb(*m_core, static_cast<uint32_t>(qBound(8, mb, 512))); refreshStats(); }

void FontBackend::refreshStats() {
    trim_idle_cache(*m_core);
    const LibraryStatsDto st = library_stats(*m_core);
    const double nextCacheMb = double(st.cache_bytes) / (1024.0 * 1024.0);
    const double nextCacheLimitMb = double(st.cache_limit_bytes) / (1024.0 * 1024.0);
    const double nextRssMb = double(st.process_rss_bytes) / (1024.0 * 1024.0);
    const bool changed =
        m_totalFamilies != int(st.total_families) || m_filteredFamilies != int(st.filtered_families) ||
        m_totalFaces != int(st.total_faces) || m_activeFamilies != int(st.active_families) ||
        m_sessionFamilies != int(st.session_families) || m_deactivatedFamilies != int(st.deactivated_families) ||
        m_systemFamilies != int(st.system_families) || m_lastImportedFamilies != int(st.last_imported_families) ||
        m_variableFamilies != int(st.variable_families) || m_favoriteFamilies != int(st.favorite_families) ||
        m_trashCount != int(st.trash_count) || m_snapshotCount != int(st.snapshot_count) ||
        std::abs(m_cacheMb - nextCacheMb) >= 0.05 || std::abs(m_cacheLimitMb - nextCacheLimitMb) >= 0.05 ||
        std::abs(m_rssMb - nextRssMb) >= 0.5;
    m_totalFamilies = int(st.total_families); m_filteredFamilies = int(st.filtered_families); m_totalFaces = int(st.total_faces);
    m_activeFamilies = int(st.active_families); m_sessionFamilies = int(st.session_families); m_deactivatedFamilies = int(st.deactivated_families);
    m_systemFamilies = int(st.system_families); m_lastImportedFamilies = int(st.last_imported_families); m_variableFamilies = int(st.variable_families);
    m_favoriteFamilies = int(st.favorite_families); m_trashCount = int(st.trash_count); m_snapshotCount = int(st.snapshot_count);
    m_cacheMb = nextCacheMb; m_cacheLimitMb = nextCacheLimitMb; m_rssMb = nextRssMb;
    if (changed) emit statsChanged();

    if (m_windowVisible) {
        if (!m_appsProbing) {
            m_appsProbing = true;
            runDetached(this,
                []() -> RunningAppsDto { return running_design_apps(); },
                [](FontBackend *self, RunningAppsDto apps) {
                    self->m_appsProbing = false;
                    if (apps.photoshop != self->m_psRunning || apps.illustrator != self->m_aiRunning || apps.coreldraw != self->m_cdrRunning) {
                        self->m_psRunning = apps.photoshop; self->m_aiRunning = apps.illustrator; self->m_cdrRunning = apps.coreldraw;
                        emit self->appsChanged();
                    }
                });
        }
        if (m_affinityEnabled) {
            const AffinityStatusDto a = get_affinity_status(*m_core);
            const QVariantMap next{{QStringLiteral("enabled"), a.enabled}, {QStringLiteral("reachable"), a.reachable}, {QStringLiteral("version"), toQStr(a.version)}, {QStringLiteral("docCount"), int(a.doc_count)}, {QStringLiteral("error"), toQStr(a.error)}};
            if (next != m_affinityStatus) { m_affinityStatus = next; emit settingsChanged(); }
        }
    }
    if (!m_scanning && poll_watcher_dirty(*m_core)) startScan();
}

void FontBackend::applyFilterNow() {
    m_searchDebounceTimer.stop();
    FilterQueryDto q;
    q.search = rust::String(m_searchQuery.toStdString()); q.classification = rust::String(m_classification.toStdString());
    q.copyright_filter = rust::String(m_copyrightFilter.toStdString()); q.nav_mode = rust::String(m_navMode.toStdString());
    q.sort_by = rust::String(m_sortBy.toStdString()); q.rating_min = static_cast<uint8_t>(qBound(0, m_ratingFilter, 5));
    q.source_filter = rust::String(m_sourceFilter.toStdString()); q.script_filter = rust::String(m_scriptFilter.toStdString());
    q.format_filter = rust::String(m_formatFilter.toStdString()); q.feature_filter = rust::String(m_featureFilter.toStdString());
    q.char_filter = rust::String(m_charFilter.toStdString());
    q.variable_only = m_variableOnly; q.toggleable_only = m_toggleableOnly; q.incomplete_only = m_incompleteOnly;
    set_filter(*m_core, q); m_familyModel.reload(); refreshStats();
}

void FontBackend::refreshSidebarLists() {
    m_tags.clear();
    m_tagColorMap.clear();
    for (const auto &it : list_tags(*m_core)) {
        const QString name = toQStr(it.name), color = toQStr(it.color);
        if (!color.isEmpty()) m_tagColorMap.insert(name, color);
        m_tags.push_back(QVariantMap{{QStringLiteral("name"), name}, {QStringLiteral("count"), int(it.count)}, {QStringLiteral("color"), color}, {QStringLiteral("group"), toQStr(it.group)}});
    }
    ++m_tagRev;
    m_tagGroups.clear();
    for (const auto &g : list_tag_groups(*m_core))
        m_tagGroups.push_back(QVariantMap{{QStringLiteral("name"), toQStr(g.name)}, {QStringLiteral("color"), toQStr(g.color)}});
    m_collections.clear();
    for (const auto &it : list_collections(*m_core))
        m_collections.push_back(QVariantMap{{QStringLiteral("name"), toQStr(it.name)}, {QStringLiteral("count"), int(it.count)}});
    m_snapshots.clear();
    for (const auto &it : list_snapshots(*m_core))
        m_snapshots.push_back(QVariantMap{{QStringLiteral("name"), toQStr(it.name)}, {QStringLiteral("createdAt"), static_cast<qulonglong>(it.created_at)}, {QStringLiteral("count"), int(it.entry_count)}});
    emit sidebarChanged();
}

// ── Compare ────────────────────────────────────────────────────────────────

bool FontBackend::isInCompare(const QString &familyName) const { return m_compare.contains(familyName); }
void FontBackend::toggleCompare(const QString &familyName) {
    if (familyName.isEmpty()) return;
    if (const int idx = m_compare.indexOf(familyName); idx >= 0) m_compare.removeAt(idx);
    else { if (m_compare.size() >= 6) { emit toast(trKey(QStringLiteral("qt.toast.compareLimit"), QStringLiteral("最多同时对比 6 个字族")), QStringLiteral("info")); return; } m_compare.push_back(familyName); }
    emit compareChanged();
}
void FontBackend::addSelectedToCompare() {
    bool changed = false;
    for (const QString &f : selectedFamilies()) { if (m_compare.size() >= 6) break; if (!m_compare.contains(f)) { m_compare.push_back(f); changed = true; } }
    if (changed) emit compareChanged();
}
void FontBackend::clearCompare() { if (!m_compare.isEmpty()) { m_compare.clear(); emit compareChanged(); } }

// ── Settings, Libraries, Preferences & Resync ──────────────────────────────

void FontBackend::refreshSettings() {
    const SettingsDto s = get_settings(*m_core);
    m_libraryDir = toQStr(s.library_dir); m_defaultLibraryDir = toQStr(s.default_library_dir);
    m_libraryDirEnabled = s.library_dir_enabled; m_libraryDirs = toQStrList(s.library_dirs);
    m_dataRoot = toQStr(s.data_root); m_extraDirs = toQStrList(s.extra_dirs);
    m_autoActivateImports = s.auto_activate_imports; m_watchEnabled = s.watch_enabled;
    m_onlineFontsEnabled = s.online_fonts_enabled; m_affinityEnabled = s.affinity_enabled;
    m_affinityDeactivateOnQuit = s.affinity_deactivate_on_quit; m_closeToTray = s.close_to_tray;
    m_startMinimized = s.start_minimized; m_restoreOnLaunch = s.restore_on_launch;
    m_focusAppAfterApply = s.focus_app_after_apply;
    m_reduceMotion = s.reduce_motion; m_soundLevel = toQStr(s.sound_level);
    m_quickbarHotkey = toQStr(s.quickbar_hotkey); m_quickbarHotkeyOpens = s.quickbar_hotkey_opens;
    m_textRenderMode = toQStr(s.text_render_mode); m_frameGlow = toQStr(s.frame_glow);
    m_frameGlowQuick = toQStr(s.frame_glow_quick); m_reduceTransparency = s.reduce_transparency;
    m_autoTagEnabled = s.auto_tag_enabled; m_updateCheckAuto = s.update_check_auto;
    m_updateMode = toQStr(s.update_mode); m_lastUpdateCheck = toQStr(s.last_update_check);
    if (m_updateMode != QStringLiteral("auto")) m_updateMode = QStringLiteral("manual");
    m_exportFonts = s.export_fonts; m_lastPackAt = toQStr(s.last_pack_at);
    m_detailPanelWidth = int(s.detail_panel_width); m_sidebarWidth = int(s.sidebar_width);
    m_autostart = s.autostart; m_importMode = toQStr(s.import_mode);
    const AffinityStatusDto a = get_affinity_status(*m_core);
    m_affinityStatus = {{QStringLiteral("enabled"), a.enabled}, {QStringLiteral("reachable"), a.reachable}, {QStringLiteral("version"), toQStr(a.version)}, {QStringLiteral("docCount"), int(a.doc_count)}, {QStringLiteral("error"), toQStr(a.error)}};
    m_apiDangerousAllow = toQStrList(get_api_dangerous_allow(*m_core));
    emit settingsChanged();
}

#define ZFM_BOOL_SETTING(method, member, rustFn) void FontBackend::method(bool on) { if (member != on) tryToast(this, [&] { rustFn(*m_core, on); refreshSettings(); }); }
ZFM_BOOL_SETTING(setAutoActivateImports, m_autoActivateImports, set_auto_activate_imports)
ZFM_BOOL_SETTING(setOnlineFontsEnabled, m_onlineFontsEnabled, set_online_fonts_enabled)
ZFM_BOOL_SETTING(setAffinityEnabled, m_affinityEnabled, set_affinity_enabled)
ZFM_BOOL_SETTING(setCloseToTray, m_closeToTray, set_close_to_tray)
#undef ZFM_BOOL_SETTING

#define ZFM_BOOL_PREF(method, member, prefKey) void FontBackend::method(bool on) { if (member != on) tryToast(this, [&] { set_bool_pref(*m_core, rust::Str(prefKey), on); member = on; emit settingsChanged(); }); }
ZFM_BOOL_PREF(setStartMinimized, m_startMinimized, "startMinimized")
ZFM_BOOL_PREF(setRestoreOnLaunch, m_restoreOnLaunch, "restoreOnLaunch")
ZFM_BOOL_PREF(setFocusAppAfterApply, m_focusAppAfterApply, "focusAppAfterApply")
ZFM_BOOL_PREF(setQuickbarHotkeyOpens, m_quickbarHotkeyOpens, "quickbarHotkeyOpens")
ZFM_BOOL_PREF(setAutoTagEnabled, m_autoTagEnabled, "autoTagEnabled")
ZFM_BOOL_PREF(setUpdateCheckAuto, m_updateCheckAuto, "updateCheck")
ZFM_BOOL_PREF(setExportFonts, m_exportFonts, "exportFonts")
#undef ZFM_BOOL_PREF

void FontBackend::setUpdateMode(const QString &mode) {
    const QString norm = (mode == QStringLiteral("auto")) ? QStringLiteral("auto") : QStringLiteral("manual");
    if (m_updateMode == norm) return;
    if (norm != QStringLiteral("auto")) m_installAfterDownload = false;
    tryToast(this, [&] {
        set_string_pref(*m_core, rust::Str("updateMode"), Utf8(norm));
        m_updateMode = norm;
        emit settingsChanged();
        emit updateChanged();
    });
    if (m_updateMode == QStringLiteral("auto") && m_updateAvailable && m_canAutoInstall
        && m_updatePhase == QStringLiteral("available") && !m_updateDownloading) {
        downloadUpdate(true);
    }
}

void FontBackend::setWatchEnabled(bool on) {
    if (m_watchEnabled == on) return;
    tryToast(this, [&] { set_watch_enabled(*m_core, on); refreshSettings(); emit toast(trKey(on ? QStringLiteral("qt.toast.watchOn") : QStringLiteral("qt.toast.watchOff"), on ? QStringLiteral("已开启字库文件夹自动监听") : QStringLiteral("已关闭文件夹自动监听")), QStringLiteral("info")); });
}
void FontBackend::setAffinityDeactivateOnQuit(bool on) {
    if (m_affinityDeactivateOnQuit != on) tryToast(this, [&] { set_affinity_deactivate_on_quit(*m_core, on); m_affinityDeactivateOnQuit = on; emit settingsChanged(); });
}
void FontBackend::setReduceMotion(bool on) {
    if (m_reduceMotion != on) tryToast(this, [&] { set_string_pref(*m_core, rust::Str("motionPref"), on ? rust::Str("reduced") : rust::Str("system")); m_reduceMotion = on; emit settingsChanged(); });
}
void FontBackend::setReduceTransparency(bool on) {
    if (m_reduceTransparency != on) tryToast(this, [&] { set_string_pref(*m_core, rust::Str("transparencyPref"), on ? rust::Str("reduced") : rust::Str("full")); m_reduceTransparency = on; emit settingsChanged(); });
}
void FontBackend::setSoundLevel(const QString &lvl) {
    const QString norm = (lvl == QStringLiteral("off") || lvl == QStringLiteral("on")) ? lvl : QStringLiteral("subtle");
    if (m_soundLevel == norm) return;
    tryToast(this, [&] { set_string_pref(*m_core, rust::Str("soundPref"), Utf8(norm)); m_soundLevel = norm; emit settingsChanged(); if (norm != QStringLiteral("off")) playSound(QStringLiteral("tick")); });
}
void FontBackend::setQuickbarHotkey(const QString &hk) {
    const QString clean = hk.trimmed().isEmpty() ? QStringLiteral("Alt+`") : hk.trimmed();
    if (m_quickbarHotkey == clean) return;
    tryToast(this, [&] {
        set_string_pref(*m_core, rust::Str("quickbarHotkeyLabel"), Utf8(clean));
        m_quickbarHotkey = clean;
        emit settingsChanged();
    });
}
void FontBackend::notifyHotkeyResult(const QString &requested, bool ok, const QString &activeLabel) {
    if (ok) {
        emit toast(trFmt(QStringLiteral("qt.toast.hotkeyUpdated"), QStringLiteral("速览快捷键已更新为 {hotkey}"), {{QStringLiteral("hotkey"), requested}}), QStringLiteral("success"));
        return;
    }
    const QString fallback = activeLabel.trimmed().isEmpty() ? QStringLiteral("Alt+`") : activeLabel.trimmed();
    if (m_quickbarHotkey != fallback) {
        m_quickbarHotkey = fallback;
        try { set_string_pref(*m_core, rust::Str("quickbarHotkeyLabel"), Utf8(fallback)); } catch (...) {}
        emit settingsChanged();
    }
    emit toast(trFmt(QStringLiteral("qt.toast.hotkeyConflict"), QStringLiteral("快捷键 {requested} 已被其他程序占用，已保持为 {fallback}"), {{QStringLiteral("requested"), requested}, {QStringLiteral("fallback"), fallback}}), QStringLiteral("error"));
}
void FontBackend::setTextRenderMode(const QString &mode) {
    const QString norm = (mode == QStringLiteral("curve") || mode == QStringLiteral("sdf")) ? mode : QStringLiteral("freetype");
    if (m_textRenderMode == norm) return;
    tryToast(this, [&] { set_string_pref(*m_core, rust::Str("textRenderMode"), Utf8(norm)); m_textRenderMode = norm; emit settingsChanged(); emit toast(trKey(QStringLiteral("qt.toast.renderSaved"), QStringLiteral("界面字体渲染模式已保存，重启软件后生效")), QStringLiteral("info")); });
}
void FontBackend::setFrameGlow(const QString &glow) {
    const QString clean = glow.trimmed().isEmpty() ? QStringLiteral("subtle") : glow.trimmed().toLower();
    if (m_frameGlow != clean) tryToast(this, [&] { set_string_pref(*m_core, rust::Str("frameGlowMain"), Utf8(clean)); m_frameGlow = clean; emit settingsChanged(); });
}
void FontBackend::setFrameGlowQuick(const QString &glow) {
    const QString clean = glow.trimmed().isEmpty() ? QStringLiteral("subtle") : glow.trimmed().toLower();
    if (m_frameGlowQuick != clean) tryToast(this, [&] { set_string_pref(*m_core, rust::Str("frameGlowQuick"), Utf8(clean)); m_frameGlowQuick = clean; emit settingsChanged(); });
}
void FontBackend::recordExportPackNow() {
    const QString ymd = QDate::currentDate().toString(QStringLiteral("yyyy-MM-dd"));
    try { set_string_pref(*m_core, rust::Str("lastExportPackAt"), Utf8(ymd)); m_lastPackAt = ymd; emit settingsChanged(); } catch (...) {}
}
void FontBackend::setDetailPanelWidth(int width) {
    const int c = qBound(280, width, 680); if (m_detailPanelWidth == c) return;
    m_detailPanelWidth = c; emit settingsChanged(); try { set_detail_panel_width(*m_core, static_cast<uint32_t>(c)); } catch (...) {}
}
void FontBackend::setSidebarWidth(int width) {
    const int c = qBound(176, width, 420); if (m_sidebarWidth == c) return;
    m_sidebarWidth = c; emit settingsChanged(); try { set_sidebar_width(*m_core, static_cast<uint32_t>(c)); } catch (...) {}
}
void FontBackend::setImportMode(const QString &mode) {
    if (m_importMode != mode && !mode.isEmpty()) tryToast(this, [&] { set_import_mode(*m_core, Utf8(mode)); refreshSettings(); });
}
void FontBackend::setAutostart(bool on) {
    if (m_autostart == on) return;
    tryToast(this, [&] { set_autostart(on); m_autostart = get_autostart(); emit settingsChanged(); emit toast(trKey(m_autostart ? QStringLiteral("qt.toast.autostartOn") : QStringLiteral("qt.toast.autostartOff"), m_autostart ? QStringLiteral("已开启开机自启") : QStringLiteral("已关闭开机自启")), QStringLiteral("success")); });
}
void FontBackend::setLibraryDirEnabled(bool on) {
    if (m_libraryDirEnabled != on) tryToast(this, [&] { set_library_dir_enabled(*m_core, on); refreshSettings(); startScan(); });
}
void FontBackend::addLibraryDir(const QString &dir) {
    if (!dir.trimmed().isEmpty()) tryToast(this, [&] { add_library_dir(*m_core, Utf8(dir)); refreshSettings(); startScan(); emit toast(trFmt(QStringLiteral("qt.toast.libSwitched"), QStringLiteral("已切换到字体库：{dir}"), {{QStringLiteral("dir"), dir}}), QStringLiteral("success")); });
}
void FontBackend::switchLibraryDir(const QString &dir) {
    if (!dir.trimmed().isEmpty()) tryToast(this, [&] { switch_library_dir(*m_core, Utf8(dir)); refreshSettings(); startScan(); emit toast(trFmt(QStringLiteral("qt.toast.libSwitched"), QStringLiteral("已切换到字体库：{dir}"), {{QStringLiteral("dir"), dir}}), QStringLiteral("success")); });
}
void FontBackend::changeLibraryDir(const QString &oldDir, const QString &newDir) {
    if (!newDir.trimmed().isEmpty() && oldDir.compare(newDir, Qt::CaseInsensitive) != 0)
        tryToast(this, [&] { change_library_dir(*m_core, Utf8(oldDir), Utf8(newDir)); refreshSettings(); startScan(); emit toast(trFmt(QStringLiteral("qt.toast.libUpdated"), QStringLiteral("字体库地址已更新：{dir}"), {{QStringLiteral("dir"), newDir}}), QStringLiteral("success")); });
}
void FontBackend::removeLibraryDir(const QString &dir) {
    if (!dir.trimmed().isEmpty()) tryToast(this, [&] { remove_library_dir(*m_core, Utf8(dir)); refreshSettings(); startScan(); });
}
void FontBackend::addExtraDir(const QString &dir) {
    if (!dir.trimmed().isEmpty()) tryToast(this, [&] { if (add_extra_dir(*m_core, Utf8(dir.trimmed()))) { refreshSettings(); emit toast(trKey(QStringLiteral("qt.toast.extraDirAdded"), QStringLiteral("已添加额外扫描目录，正在重新扫描…")), QStringLiteral("success")); startScan(); } });
}
void FontBackend::removeExtraDir(const QString &dir) {
    if (!dir.trimmed().isEmpty()) tryToast(this, [&] { if (remove_extra_dir(*m_core, Utf8(dir.trimmed()))) { refreshSettings(); emit toast(trKey(QStringLiteral("qt.toast.extraDirRemoved"), QStringLiteral("已移除额外目录，正在重新扫描…")), QStringLiteral("info")); startScan(); } });
}

void FontBackend::runLabelResync(bool dryRun) {
    if (m_labelResyncBusy) return;
    m_labelResyncBusy = true; emit resyncChanged();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, dryRun]() -> std::pair<QVariantMap, QString> {
            try {
                const auto r = resync_library_labels(*core, dryRun);
                return {{{QStringLiteral("dryRun"), r.dry_run}, {QStringLiteral("checked"), int(r.checked)}, {QStringLiteral("changed"), int(r.changed)},
                         {QStringLiteral("unchanged"), int(r.unchanged)}, {QStringLiteral("noEvidence"), int(r.no_evidence)},
                         {QStringLiteral("samples"), toQStrList(r.samples)}, {QStringLiteral("errors"), toQStrList(r.errors)}}, {}};
            } catch (const std::exception &ex) { return {{}, QString::fromUtf8(ex.what())}; }
        },
        [dryRun](FontBackend *self, std::pair<QVariantMap, QString> res) {
            self->m_labelResyncBusy = false;
            if (!res.second.isEmpty()) { emit self->resyncChanged(); emit self->toast(res.second, QStringLiteral("error")); return; }
            self->m_labelResyncReport = std::move(res.first); emit self->resyncChanged();
            const int ch = self->m_labelResyncReport.value(QStringLiteral("changed")).toInt();
            if (!dryRun && ch > 0) { self->applyFilterNow(); self->refreshStats(); emit self->toast(self->trFmt(QStringLiteral("qt.toast.resyncDone"), QStringLiteral("已完成目录版权后缀重算（修改 {count} 项）"), {{QStringLiteral("count"), QString::number(ch)}}), QStringLiteral("success")); }
        });
}

// ── Exports, Packs, Design Apps, Online & Update ───────────────────────────

void FontBackend::exportFamilyZip(const QString &familyName, const QString &destZip) {
    if (familyName.isEmpty() || destZip.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, familyName, destZip]() -> std::pair<QString, QString> {
            try { return {toQStr(export_family_zip(*core, Utf8(familyName), Utf8(destZip))), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<QString, QString> res) {
            self->setBusy(false); emit self->toast(res.second.isEmpty() ? res.first : res.second, res.second.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
        });
}
void FontBackend::exportLibraryPack(const QString &destPath) {
    if (destPath.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, destPath]() -> std::pair<QString, QString> {
            try { return {toQStr(export_library_pack(*core, Utf8(destPath))), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<QString, QString> res) {
            self->setBusy(false); emit self->toast(res.second.isEmpty() ? res.first : res.second, res.second.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
        });
}
void FontBackend::importLibraryPack(const QString &srcPath) {
    if (srcPath.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, srcPath]() -> std::pair<QString, QString> {
            try { return {toQStr(import_library_pack(*core, Utf8(srcPath))), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<QString, QString> res) {
            self->setBusy(false); emit self->toast(res.second.isEmpty() ? res.first : res.second, res.second.isEmpty() ? QStringLiteral("success") : QStringLiteral("error"));
            if (res.second.isEmpty()) self->startScan();
        });
}
void FontBackend::exportSingleFace(const QString &faceId, const QString &destPath) {
    if (!destPath.isEmpty()) tryToast(this, [&] { export_single_face(*m_core, Utf8(faceId), Utf8(destPath)); emit toast(trFmt(QStringLiteral("qt.toast.exportedFace"), QStringLiteral("已导出字体文件：{path}"), {{QStringLiteral("path"), destPath}}), QStringLiteral("success")); });
}
void FontBackend::exportFamiliesToDir(const QStringList &families, const QString &destDir) {
    if (families.isEmpty() || destDir.isEmpty()) return;
    tryToast(this, [&] {
        const auto v = toRustVec(families);
        const uint32_t n = export_families_to_dir(*m_core, rust::Slice<const rust::String>(v.data(), v.size()), Utf8(destDir));
        emit toast(trFmt(QStringLiteral("qt.toast.exportedDir"), QStringLiteral("已导出 {count} 个字体文件到目标目录"), {{QStringLiteral("count"), QString::number(n)}}), QStringLiteral("success"));
    });
}
void FontBackend::exportFontListMd(const QStringList &families, const QString &title, const QString &destPath) {
    if (destPath.isEmpty()) return;
    tryToast(this, [&] {
        const auto v = toRustVec(families);
        emit toast(toQStr(export_font_list_md(*m_core, rust::Slice<const rust::String>(v.data(), v.size()), Utf8(title), Utf8(destPath))), QStringLiteral("success"));
    });
}
void FontBackend::exportCurationJson(const QString &destPath) {
    if (!destPath.isEmpty()) tryToast(this, [&] { emit toast(toQStr(export_curation_json(*m_core, Utf8(destPath))), QStringLiteral("success")); });
}
void FontBackend::importCurationJson(const QString &srcPath) {
    if (!srcPath.isEmpty()) tryToast(this, [&] { const auto msg = import_curation_json(*m_core, Utf8(srcPath)); refreshSidebarLists(); applyFilterNow(); emit toast(toQStr(msg), QStringLiteral("success")); });
}
void FontBackend::importLibraryAuto(const QString &srcPath) {
    const QFileInfo fi(srcPath);
    if (!fi.exists()) { emit toast(trKey(QStringLiteral("qt.toast.fileNotFound"), QStringLiteral("文件不存在")), QStringLiteral("error")); return; }
    const QString lo = fi.fileName().toLower();
    if (lo.endsWith(QStringLiteral(".p-fontmanager"))) importLibraryPack(fi.absoluteFilePath());
    else if (lo.endsWith(QStringLiteral(".s-fontmanager"))) importSnapshotFile(fi.absoluteFilePath(), QStringLiteral("none"));
    else importCurationJson(fi.absoluteFilePath());
}

void FontBackend::applyFaceToApp(const QString &faceId, const QString &targetApp) {
    applyFaceInstanceToApp(faceId, targetApp, QString(), QString());
}

void FontBackend::applyFaceInstanceToApp(const QString &faceId, const QString &targetApp,
                                         const QString &instanceName, const QString &instancePostscript) {
    if (faceId.isEmpty() || targetApp.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    const uint64_t genBefore = index_generation(*core);
    runDetached(this,
        [core, faceId, targetApp, instanceName, instancePostscript, genBefore]() -> std::tuple<QString, QString, bool> {
            try {
                const QString msg = toQStr(apply_face_instance_to_app(*core, Utf8(faceId), Utf8(targetApp),
                                                                      Utf8(instanceName), Utf8(instancePostscript)));
                return {msg, {}, index_generation(*core) != genBefore};
            } catch (const std::exception &e) {
                return {{}, QString::fromUtf8(e.what()), index_generation(*core) != genBefore};
            }
        },
        [](FontBackend *self, std::tuple<QString, QString, bool> res) {
            self->setBusy(false);
            if (std::get<2>(res)) {
                if (self->filterDependsOnActive()) self->applyFilterNow();
                else self->m_familyModel.refreshInPlace();
                self->refreshStats();
            }
            const QString &msg = std::get<0>(res);
            const QString &err = std::get<1>(res);
            emit self->toast(err.isEmpty() ? msg : err, err.isEmpty() ? QStringLiteral("info") : QStringLiteral("error"));
        });
}

void FontBackend::scanAppDocFonts(const QString &targetApp) {
    if (m_docFontsScanning) return;
    const QString app = targetApp.trimmed().isEmpty() ? QStringLiteral("photoshop") : targetApp.trimmed().toLower();
    m_docFontsScanning = true;
    emit docFontsChanged();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, app]() -> std::pair<QVariantMap, QString> {
            try {
                const QString raw = toQStr(scan_app_document_fonts(*core, Utf8(app)));
                const QJsonDocument doc = QJsonDocument::fromJson(raw.toUtf8());
                if (doc.isObject()) return {doc.object().toVariantMap(), {}};
                return {{}, QStringLiteral("无效的扫描结果")};
            } catch (const std::exception &e) {
                return {{}, QString::fromUtf8(e.what())};
            }
        },
        [app](FontBackend *self, std::pair<QVariantMap, QString> res) {
            self->m_docFontsScanning = false;
            if (!res.second.isEmpty()) {
                self->m_docFontsReport = QVariantMap{
                    {QStringLiteral("ok"), false},
                    {QStringLiteral("app"), app},
                    {QStringLiteral("code"), QStringLiteral("error")},
                    {QStringLiteral("error"), res.second}
                };
            } else {
                self->m_docFontsReport = std::move(res.first);
            }
            emit self->docFontsChanged();
            emit self->docFontsScanCompleted();
        });
}

void FontBackend::locateAppDocLayer(const QString &targetApp, int layerId) {
    if (layerId <= 0) return;
    const QString app = targetApp.trimmed().isEmpty() ? QStringLiteral("photoshop") : targetApp.trimmed().toLower();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, app, layerId]() -> std::pair<QVariantMap, QString> {
            try {
                const QString raw = toQStr(locate_app_document_layer(*core, Utf8(app), layerId));
                const QJsonDocument doc = QJsonDocument::fromJson(raw.toUtf8());
                if (doc.isObject()) return {doc.object().toVariantMap(), {}};
                return {{}, QStringLiteral("定位图层失败")};
            } catch (const std::exception &e) {
                return {{}, QString::fromUtf8(e.what())};
            }
        },
        [](FontBackend *self, std::pair<QVariantMap, QString> res) {
            if (!res.second.isEmpty()) {
                emit self->toast(res.second, QStringLiteral("error"));
                return;
            }
            if (!res.first.value(QStringLiteral("ok")).toBool()) {
                const QString code = res.first.value(QStringLiteral("code")).toString();
                const QString msg = (code == QStringLiteral("layer-not-found"))
                    ? self->trKey(QStringLiteral("qt.doc.locateNotFound"), QStringLiteral("未找到该图层（文档可能已修改，请重新扫描）"))
                    : self->trKey(QStringLiteral("qt.doc.locateFailed"), QStringLiteral("无法定位到该图层，请确认 Photoshop 无弹窗阻塞"));
                emit self->toast(msg, QStringLiteral("error"));
            }
        });
}

void FontBackend::activateDocMissingFonts(const QStringList &faceIds, const QString &rescanApp) {
    if (faceIds.isEmpty() || m_docFontsReplacing) return;
    m_docFontsReplacing = true;
    emit docFontsChanged();
    const FontManagerCore *core = m_core.operator->();
    const uint64_t genBefore = index_generation(*core);
    runDetached(this,
        [core, faceIds, genBefore]() -> std::tuple<uint32_t, QString, bool> {
            try {
                const auto v = toRustVec(faceIds);
                const uint32_t n = activate_doc_missing_fonts(*core, rust::Slice<const rust::String>(v.data(), v.size()));
                return {n, {}, index_generation(*core) != genBefore};
            } catch (const std::exception &e) {
                return {0, QString::fromUtf8(e.what()), index_generation(*core) != genBefore};
            }
        },
        [rescanApp](FontBackend *self, std::tuple<uint32_t, QString, bool> res) {
            self->m_docFontsReplacing = false;
            if (std::get<2>(res)) {
                if (self->filterDependsOnActive()) self->applyFilterNow();
                else self->m_familyModel.refreshInPlace();
                self->refreshStats();
            }
            emit self->docFontsChanged();
            const uint32_t activated = std::get<0>(res);
            const QString &err = std::get<1>(res);
            if (!err.isEmpty()) {
                emit self->toast(err, QStringLiteral("error"));
            } else if (activated > 0) {
                emit self->toast(self->trFmt(QStringLiteral("qt.doc.activatedToast"),
                    QStringLiteral("已启用 {count} 个本地缺失字体，正在刷新文档状态…"),
                    {{QStringLiteral("count"), QString::number(activated)}}), QStringLiteral("success"));
                self->scanAppDocFonts(rescanApp);
            } else {
                emit self->toast(self->trKey(QStringLiteral("qt.doc.alreadyActiveToast"),
                    QStringLiteral("所选字体已是启用状态，正在刷新文档状态…")), QStringLiteral("info"));
                self->scanAppDocFonts(rescanApp);
            }
        });
}

void FontBackend::replaceAppDocFonts(const QString &targetApp, const QVariantMap &request) {
    if (m_docFontsReplacing) return;
    const QString app = targetApp.trimmed().isEmpty() ? QStringLiteral("photoshop") : targetApp.trimmed().toLower();
    const QString reqJson = QString::fromUtf8(QJsonDocument::fromVariant(request).toJson(QJsonDocument::Compact));
    m_docFontsReplacing = true;
    emit docFontsChanged();
    const FontManagerCore *core = m_core.operator->();
    const uint64_t genBefore = index_generation(*core);
    runDetached(this,
        [core, app, reqJson, genBefore]() -> std::tuple<QVariantMap, QString, bool> {
            try {
                const QString raw = toQStr(replace_app_document_fonts(*core, Utf8(app), Utf8(reqJson)));
                const QJsonDocument doc = QJsonDocument::fromJson(raw.toUtf8());
                if (doc.isObject()) return {doc.object().toVariantMap(), {}, index_generation(*core) != genBefore};
                return {{}, QStringLiteral("无效的替换结果"), index_generation(*core) != genBefore};
            } catch (const std::exception &e) {
                return {{}, QString::fromUtf8(e.what()), index_generation(*core) != genBefore};
            }
        },
        [app](FontBackend *self, std::tuple<QVariantMap, QString, bool> res) {
            self->m_docFontsReplacing = false;
            if (std::get<2>(res)) {
                if (self->filterDependsOnActive()) self->applyFilterNow();
                else self->m_familyModel.refreshInPlace();
                self->refreshStats();
            }
            const QVariantMap rep = std::get<0>(res);
            const QString &err = std::get<1>(res);
            if (!err.isEmpty()) {
                emit self->docFontsChanged();
                emit self->toast(err, QStringLiteral("error"));
                return;
            }
            self->m_docFontsLastReplace = rep;
            emit self->docFontsChanged();
            emit self->docFontsReplaceCompleted(rep);

            const bool ok = rep.value(QStringLiteral("ok")).toBool();
            const QString code = rep.value(QStringLiteral("code")).toString();
            const int layers = rep.value(QStringLiteral("replacedLayers")).toInt();
            const int ranges = rep.value(QStringLiteral("replacedRanges")).toInt();
            const int skipped = rep.value(QStringLiteral("skippedHidden")).toInt() + rep.value(QStringLiteral("skippedLocked")).toInt();
            const QVariantList unres = rep.value(QStringLiteral("unresolvedTargets")).toList();

            if (!ok) {
                QString msg = rep.value(QStringLiteral("error")).toString();
                if (code == QStringLiteral("app-busy")) msg = self->trKey(QStringLiteral("qt.doc.errBusy"), QStringLiteral("Photoshop 正忙或存在未关闭弹窗，请先关闭弹窗后重试"));
                else if (code == QStringLiteral("not-running")) msg = self->trKey(QStringLiteral("qt.doc.errNotRunning"), QStringLiteral("未检测到正在运行的 Photoshop"));
                else if (code == QStringLiteral("no-document")) msg = self->trKey(QStringLiteral("qt.doc.errNoDoc"), QStringLiteral("Photoshop 中没有打开的文档"));
                else if (code == QStringLiteral("target-font-not-found")) msg = self->trKey(QStringLiteral("qt.doc.errTargetNotFound"), QStringLiteral("Photoshop 尚未识别到所选目标字体（如刚启用请稍候再试）"));
                else if (msg.isEmpty()) msg = self->trKey(QStringLiteral("qt.doc.replaceFailed"), QStringLiteral("字体替换失败"));
                emit self->toast(msg, QStringLiteral("error"));
                return;
            }

            if (layers > 0) {
                QString msg = self->trFmt(QStringLiteral("qt.doc.replaceDone"),
                    QStringLiteral("已替换 {layers} 个文字图层（{ranges} 处），PS 中按一次 Ctrl+Z 可撤回"),
                    {{QStringLiteral("layers"), QString::number(layers)}, {QStringLiteral("ranges"), QString::number(ranges)}});
                if (skipped > 0) {
                    msg += self->trFmt(QStringLiteral("qt.doc.replaceSkippedSuffix"),
                        QStringLiteral("（跳过 {count} 个隐藏/锁定图层）"),
                        {{QStringLiteral("count"), QString::number(skipped)}});
                }
                if (!unres.isEmpty()) {
                    msg += self->trFmt(QStringLiteral("qt.doc.replaceUnresolvedSuffix"),
                        QStringLiteral("（{count} 项目标字体未识别）"),
                        {{QStringLiteral("count"), QString::number(unres.size())}});
                }
                emit self->toast(msg, unres.isEmpty() ? QStringLiteral("success") : QStringLiteral("info"));
            } else {
                emit self->toast(self->trKey(QStringLiteral("qt.doc.replaceNone"),
                    QStringLiteral("未修改任何图层（可能均被隐藏/锁定过滤或文档已变更）")), QStringLiteral("info"));
            }
            self->scanAppDocFonts(app);
        });
}

QVariantList FontBackend::searchReplacementFonts(const QString &query, const QString &scope, int limit) const {
    const QString raw = toQStr(search_replacement_fonts(*m_core, Utf8(query), Utf8(scope), static_cast<uint32_t>(qBound(1, limit, 100))));
    const QJsonDocument doc = QJsonDocument::fromJson(raw.toUtf8());
    return doc.isArray() ? doc.toVariant().toList() : QVariantList{};
}

void FontBackend::setOnlineQuery(const QString &q) { if (m_onlineQuery != q) { m_onlineQuery = q; rebuildOnlineFiltered(); emit onlineChanged(); } }
void FontBackend::setOnlineCategory(const QString &cat) { if (m_onlineCategory != cat) { m_onlineCategory = cat; rebuildOnlineFiltered(); emit onlineChanged(); } }

void FontBackend::rebuildOnlineFiltered() {
    m_onlineFiltered.clear();
    const QString q = m_onlineQuery.trimmed().toLower(), cat = m_onlineCategory.trimmed().toLower();
    for (const QVariant &v : m_onlineAll) {
        const QVariantMap m = v.toMap();
        if (!cat.isEmpty() && m.value(QStringLiteral("category")).toString().toLower() != cat) continue;
        if (!q.isEmpty() && !m.value(QStringLiteral("family")).toString().toLower().contains(q) && !m.value(QStringLiteral("subsets")).toString().toLower().contains(q)) continue;
        m_onlineFiltered.push_back(m);
        if (m_onlineFiltered.size() >= 120) break;
    }
}

void FontBackend::fetchOnlineCatalogue(bool force) {
    if (m_onlineLoading) return;
    if (!m_onlineFontsEnabled) { emit toast(trKey(QStringLiteral("qt.toast.onlineDisabled"), QStringLiteral("请先在「在线字体」或「设置」中开启在线字体网络访问")), QStringLiteral("info")); return; }
    m_onlineLoading = true; emit onlineChanged();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, force]() -> std::pair<QVariantList, QString> {
            QVariantList rows;
            try {
                const auto list = fetch_online_catalogue(*core, force); rows.reserve(static_cast<qsizetype>(list.size()));
                for (const auto &f : list)
                    rows.push_back(QVariantMap{{QStringLiteral("id"), toQStr(f.id)}, {QStringLiteral("family"), toQStr(f.family)}, {QStringLiteral("category"), toQStr(f.category)}, {QStringLiteral("license"), toQStr(f.license)}, {QStringLiteral("variable"), f.variable}, {QStringLiteral("weightCount"), int(f.weight_count)}, {QStringLiteral("subsets"), toQStr(f.subsets)}, {QStringLiteral("installed"), f.installed}});
                return {std::move(rows), {}};
            } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<QVariantList, QString> res) {
            self->m_onlineLoading = false;
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else { self->m_onlineAll = std::move(res.first); self->rebuildOnlineFiltered(); }
            emit self->onlineChanged();
        });
}

void FontBackend::installOnlineFamily(const QString &id) {
    if (id.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, id]() -> std::pair<QString, QString> {
            try { return {toQStr(install_online_family(*core, Utf8(id))), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [id](FontBackend *self, std::pair<QString, QString> res) {
            self->setBusy(false);
            if (!res.second.isEmpty()) { emit self->toast(res.second, QStringLiteral("error")); return; }
            for (QVariant &v : self->m_onlineAll) {
                QVariantMap m = v.toMap();
                if (m.value(QStringLiteral("id")).toString() == id) { m.insert(QStringLiteral("installed"), true); v = m; break; }
            }
            self->rebuildOnlineFiltered(); emit self->onlineChanged(); emit self->toast(res.first, QStringLiteral("success")); self->startScan();
        });
}

void FontBackend::runAutoStartupUpdateCheck() {
    if (!m_updateCheckAuto) return;
    const QString today = QDate::currentDate().toString(QStringLiteral("yyyy-MM-dd"));
    if (m_lastUpdateCheck == today) return;
    checkForUpdate(false, true);
}

void FontBackend::pollUpdateProgress() {
    const UpdateProgressDto p = get_update_progress();
    QString phase = toQStr(p.phase);
    if (phase == QStringLiteral("download")) phase = QStringLiteral("downloading");
    else if (phase == QStringLiteral("verify")) phase = QStringLiteral("verifying");
    const int pct = qBound(0, static_cast<int>(p.percent), 100);
    const qint64 rx = static_cast<qint64>(p.received);
    const qint64 tot = static_cast<qint64>(p.total);
    bool changed = false;
    if (!phase.isEmpty() && phase != QStringLiteral("idle") && m_updatePhase != phase
        && (phase == QStringLiteral("downloading") || phase == QStringLiteral("verifying"))) {
        m_updatePhase = phase; changed = true;
    }
    if (m_updateProgressPercent != pct) { m_updateProgressPercent = pct; changed = true; }
    if (m_updateDownloadedBytes != rx) { m_updateDownloadedBytes = rx; changed = true; }
    if (m_updateTotalBytes != tot) { m_updateTotalBytes = tot; changed = true; }
    if (changed) emit updateChanged();
}

void FontBackend::checkForUpdate(bool force, bool silentCheck) {
    if (m_checkingUpdate || m_updateDownloading || m_updatePhase == QStringLiteral("installing")) return;
    m_checkingUpdate = true;
    m_updateError.clear();
    if (!m_updateAvailable) m_updatePhase = QStringLiteral("checking");
    emit updateChanged();
    runDetached(this,
        [force]() -> std::pair<UpdateInfoDto, QString> {
            try { return {check_for_update(force), {}}; } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [silentCheck](FontBackend *self, std::pair<UpdateInfoDto, QString> res) {
            self->m_checkingUpdate = false;
            if (!res.second.isEmpty()) {
                const bool keepReady = self->m_updatePhase == QStringLiteral("ready")
                    && !self->m_updateDownloadedPath.isEmpty()
                    && QFileInfo::exists(self->m_updateDownloadedPath);
                if (!silentCheck) {
                    if (!keepReady) self->m_updatePhase = QStringLiteral("error");
                    self->m_updateError = res.second;
                    emit self->updateChanged();
                    emit self->toast(res.second, QStringLiteral("error"));
                } else {
                    if (self->m_updatePhase == QStringLiteral("checking")) self->m_updatePhase = QStringLiteral("idle");
                    emit self->updateChanged();
                }
                return;
            }
            const QString today = QDate::currentDate().toString(QStringLiteral("yyyy-MM-dd"));
            if (self->m_lastUpdateCheck != today) {
                self->m_lastUpdateCheck = today;
                try { set_string_pref(*self->m_core, rust::Str("lastUpdateCheck"), Utf8(today)); } catch (...) {}
            }
            const auto &i = res.first;
            self->m_updateAvailable = i.has_update;
            self->m_latestVersion = toQStr(i.latest);
            self->m_updateUrl = toQStr(i.url);
            self->m_updateNotes = toQStr(i.notes);
            self->m_updateSource = toQStr(i.source);
            self->m_updateSetupUrl = toQStr(i.setup_url);
            self->m_updateSetupName = toQStr(i.setup_name);
            self->m_updateSha256 = toQStr(i.sha256);
            self->m_updateSetupAssetId = i.setup_asset_id;
            self->m_canAutoInstall = i.can_auto_install;
            self->m_updateInstallKind = toQStr(i.install_kind);
            self->m_updateBlockedReason = toQStr(i.auto_install_blocked);
            self->m_updateError.clear();

            if (i.has_update) {
                const bool alreadyReady = !self->m_updateDownloadedPath.isEmpty()
                    && !self->m_updateSha256.isEmpty()
                    && self->m_updateDownloadedSha == self->m_updateSha256
                    && QFileInfo::exists(self->m_updateDownloadedPath);
                if (alreadyReady) {
                    self->m_updatePhase = QStringLiteral("ready");
                    self->m_updateProgressPercent = 100;
                } else {
                    self->m_updateDownloadedPath.clear();
                    self->m_updateDownloadedSha.clear();
                    self->m_updatePhase = QStringLiteral("available");
                    self->m_updateProgressPercent = 0;
                    self->m_updateDownloadedBytes = 0;
                    self->m_updateTotalBytes = 0;
                }
                emit self->updateChanged();

                if (self->m_updateMode == QStringLiteral("auto") && self->m_canAutoInstall && self->hasSetupAsset()) {
                    if (self->m_updatePhase == QStringLiteral("available")) {
                        if (!silentCheck) {
                            emit self->toast(self->trFmt(QStringLiteral("qt.toast.updateAutoDownloading"), QStringLiteral("发现新版本 v{version}，正在后台自动下载安装包…"), {{QStringLiteral("version"), self->m_latestVersion}}), QStringLiteral("info"));
                        }
                        self->downloadUpdate(silentCheck);
                    } else if (!silentCheck) {
                        emit self->toast(self->trFmt(QStringLiteral("qt.toast.updateReadySilent"), QStringLiteral("新版本 v{version} 已下载就绪，可立即静默更新"), {{QStringLiteral("version"), self->m_latestVersion}}), QStringLiteral("success"));
                    }
                } else {
                    emit self->toast(self->trFmt(QStringLiteral("qt.toast.updateFound"), QStringLiteral("发现新版本 v{latest}（当前 v{current}）"), {{QStringLiteral("latest"), self->m_latestVersion}, {QStringLiteral("current"), self->version()}}), QStringLiteral("success"));
                }
            } else {
                self->m_updatePhase = QStringLiteral("idle");
                self->m_updateDownloadedPath.clear();
                self->m_updateDownloadedSha.clear();
                self->m_updateProgressPercent = 0;
                self->m_updateDownloadedBytes = 0;
                self->m_updateTotalBytes = 0;
                emit self->updateChanged();
                if (!silentCheck) {
                    emit self->toast(self->trFmt(QStringLiteral("qt.toast.updateUpToDate"), QStringLiteral("当前已是最新版本 v{version}"), {{QStringLiteral("version"), self->version()}}), QStringLiteral("info"));
                }
            }
        });
}

void FontBackend::downloadUpdate(bool silentBg) {
    if (m_updateDownloading || m_updatePhase == QStringLiteral("installing")) return;
    if (!hasSetupAsset()) {
        if (!silentBg) emit toast(trKey(QStringLiteral("qt.toast.updateNoAsset"), QStringLiteral("当前版本没有可用的安装包直链，请打开发布页手动下载")), QStringLiteral("error"));
        return;
    }
    m_updateDownloading = true;
    m_updatePhase = QStringLiteral("downloading");
    m_updateProgressPercent = 0;
    m_updateDownloadedBytes = 0;
    m_updateTotalBytes = 0;
    m_updateError.clear();
    emit updateChanged();
    m_updateProgressTimer.start();

    const QString url = m_updateSetupUrl;
    const QString name = m_updateSetupName;
    const QString sha = m_updateSha256;
    const uint64_t assetId = m_updateSetupAssetId;
    runDetached(this,
        [url, name, sha, assetId]() -> std::pair<QString, QString> {
            try { return {toQStr(download_update_setup(Utf8(url), Utf8(name), Utf8(sha), assetId)), {}}; }
            catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [silentBg, sha](FontBackend *self, std::pair<QString, QString> res) {
            self->m_updateProgressTimer.stop();
            self->m_updateDownloading = false;
            if (!res.second.isEmpty()) {
                const bool installQueued = self->m_installAfterDownload;
                self->m_installAfterDownload = false;
                self->m_updatePhase = QStringLiteral("error");
                self->m_updateError = res.second;
                emit self->updateChanged();
                if (!silentBg || installQueued) emit self->toast(res.second, QStringLiteral("error"));
                return;
            }
            self->m_updateDownloadedPath = res.first;
            self->m_updateDownloadedSha = sha;
            self->m_updatePhase = QStringLiteral("ready");
            self->m_updateProgressPercent = 100;
            self->m_updateError.clear();
            emit self->updateChanged();

            if (self->m_installAfterDownload) {
                self->m_installAfterDownload = false;
                if (self->m_updateMode == QStringLiteral("auto") && self->m_canAutoInstall) {
                    self->installUpdateNow();
                    return;
                }
            }
            if (self->m_updateMode == QStringLiteral("auto") && self->m_canAutoInstall) {
                emit self->toast(self->trFmt(QStringLiteral("qt.toast.updateDownloadedAuto"), QStringLiteral("新版本 v{version} 已下载就绪，可立即重启更新（退出时也将自动静默安装）"), {{QStringLiteral("version"), self->m_latestVersion}}), QStringLiteral("success"));
            } else {
                emit self->toast(self->trKey(QStringLiteral("qt.toast.updateDownloadedManual"), QStringLiteral("安装包已下载并校验通过，请点击「运行安装包」完成更新")), QStringLiteral("success"));
            }
        });
}

void FontBackend::installUpdateNow() {
    if (m_installLaunched || m_updateLaunching || m_updatePhase == QStringLiteral("installing")) return;
    if (!m_canAutoInstall) {
        emit toast(trKey(QStringLiteral("qt.toast.updateCannotAuto"), QStringLiteral("当前安装方式不支持后台静默覆盖，请下载安装包手动更新")), QStringLiteral("info"));
        return;
    }
    if (m_updatePhase != QStringLiteral("ready") || m_updateDownloadedPath.isEmpty() || !QFileInfo::exists(m_updateDownloadedPath)) {
        if (!hasSetupAsset()) {
            emit toast(trKey(QStringLiteral("qt.toast.updateNoAsset"), QStringLiteral("当前版本没有可用的安装包直链，请打开发布页手动下载")), QStringLiteral("error"));
            return;
        }
        m_installAfterDownload = true;
        downloadUpdate(false);
        return;
    }
    m_updateLaunching = true;
    m_updatePhase = QStringLiteral("verifying");
    m_updateError.clear();
    emit updateChanged();
    const QString pkgPath = m_updateDownloadedPath;
    const QString sha = m_updateSha256;
    const QString ver = m_latestVersion;
    runDetached(this,
        [pkgPath, sha, ver]() -> QString {
            try { install_update_setup(Utf8(pkgPath), Utf8(sha), Utf8(ver), true); return {}; }
            catch (const std::exception &e) { return QString::fromUtf8(e.what()); }
        },
        [ver](FontBackend *self, QString err) {
            self->m_updateLaunching = false;
            if (!err.isEmpty()) {
                self->m_updatePhase = QStringLiteral("error");
                self->m_updateError = err;
                emit self->updateChanged();
                emit self->toast(err, QStringLiteral("error"));
                return;
            }
            self->m_installLaunched = true;
            self->m_updatePhase = QStringLiteral("installing");
            self->m_updateError.clear();
            emit self->updateChanged();
            emit self->toast(self->trFmt(QStringLiteral("qt.toast.updateInstalling"), QStringLiteral("正在静默安装 v{version}，软件将在片刻后自动重启…"), {{QStringLiteral("version"), ver}}), QStringLiteral("info"));
            QTimer::singleShot(500, self, [self]() { emit self->updateQuitRequested(); });
        });
}

void FontBackend::launchDownloadedInstaller() {
    if (m_updateLaunching || m_updatePhase == QStringLiteral("installing")) return;
    if (m_updateDownloadedPath.isEmpty() || !QFileInfo::exists(m_updateDownloadedPath)) {
        if (hasSetupAsset()) downloadUpdate(false);
        else emit toast(trKey(QStringLiteral("qt.toast.updateNotDownloaded"), QStringLiteral("安装包尚未下载，请先下载安装包")), QStringLiteral("info"));
        return;
    }
    m_updateLaunching = true;
    m_updatePhase = QStringLiteral("verifying");
    m_updateError.clear();
    emit updateChanged();
    const QString pkgPath = m_updateDownloadedPath;
    const QString sha = m_updateSha256;
    runDetached(this,
        [pkgPath, sha]() -> QString {
            try { launch_manual_update_setup(Utf8(pkgPath), Utf8(sha)); return {}; }
            catch (const std::exception &e) { return QString::fromUtf8(e.what()); }
        },
        [](FontBackend *self, QString err) {
            self->m_updateLaunching = false;
            if (!err.isEmpty()) {
                self->m_updatePhase = QStringLiteral("error");
                self->m_updateError = err;
                emit self->updateChanged();
                emit self->toast(err, QStringLiteral("error"));
                return;
            }
            self->m_updatePhase = QStringLiteral("ready");
            self->m_updateError.clear();
            emit self->updateChanged();
            emit self->toast(self->trKey(QStringLiteral("qt.toast.updateManualLaunched"), QStringLiteral("已打开安装程序，请按向导完成更新")), QStringLiteral("success"));
        });
}

void FontBackend::applyPendingUpdateOnExit() {
    if (m_installLaunched) return;
    if (!updateAutoSilentPending()) return;
    if (!QFileInfo::exists(m_updateDownloadedPath)) return;
    try {
        install_update_setup(Utf8(m_updateDownloadedPath), Utf8(m_updateSha256), Utf8(m_latestVersion), false);
        m_installLaunched = true;
    } catch (...) {
        // Never block app exit on silent update failure
    }
}

// ── Local HTTP API, Duplicates, Sound, Plugins & CLI ───────────────────────

void FontBackend::applyApiStatus(const ApiStatusDto &st) {
    m_apiEnabled = st.enabled; m_apiRunning = st.running; m_apiPort = int(st.port); m_apiRequestedPort = int(st.requested_port);
    m_apiToken = toQStr(st.token); m_apiBaseUrl = toQStr(st.base_url); m_apiJsonPath = toQStr(st.api_json_path); m_apiDangerous = st.dangerous;
    emit apiChanged();
}
void FontBackend::refreshApiStatus() { applyApiStatus(get_api_status(*m_core)); }
void FontBackend::setApiEnabled(bool enabled) {
    if (m_apiEnabled == enabled && (!enabled || m_apiRunning)) return;
    tryToast(this, [&] {
        const auto st = set_api_enabled(*m_core, enabled); applyApiStatus(st);
        emit toast(st.running
            ? trFmt(QStringLiteral("qt.toast.apiStarted"), QStringLiteral("本地 HTTP API 已启动：http://127.0.0.1:{port}/api/v1"), {{QStringLiteral("port"), QString::number(st.port)}})
            : trKey(QStringLiteral("qt.toast.apiStopped"), QStringLiteral("本地 HTTP API 已关闭")), st.running ? QStringLiteral("success") : QStringLiteral("info"));
    });
}
void FontBackend::setApiPort(int port) {
    if (port != 0 && (port < 1024 || port > 65535)) { emit toast(trKey(QStringLiteral("qt.toast.apiPortInvalid"), QStringLiteral("端口号需为 0（自动）或 1024～65535")), QStringLiteral("error")); return; }
    tryToast(this, [&] {
        const auto st = set_api_port(*m_core, static_cast<uint16_t>(port)); applyApiStatus(st);
        emit toast(st.running
            ? trFmt(QStringLiteral("qt.toast.apiPortUpdated"), QStringLiteral("本地 API 端口已更新为 {port}"), {{QStringLiteral("port"), QString::number(st.port)}})
            : trKey(QStringLiteral("qt.toast.apiPortSaved"), QStringLiteral("本地 API 端口偏好已保存")), st.running ? QStringLiteral("success") : QStringLiteral("info"));
    });
}
void FontBackend::setApiDangerous(bool dangerous) {
    if (m_apiDangerous == dangerous) return;
    tryToast(this, [&] { applyApiStatus(set_api_dangerous(*m_core, dangerous)); emit toast(trKey(dangerous ? QStringLiteral("qt.toast.apiDangerousOn") : QStringLiteral("qt.toast.apiDangerousOff"), dangerous ? QStringLiteral("已允许本地 API 执行重大操作") : QStringLiteral("已关闭本地 API 危险操作授权")), QStringLiteral("info")); });
}
void FontBackend::resetApiToken() {
    tryToast(this, [&] { applyApiStatus(reset_api_token(*m_core)); emit toast(trKey(QStringLiteral("qt.toast.apiTokenReset"), QStringLiteral("Bearer 访问令牌已重置，旧客户端需重新读取 api.json")), QStringLiteral("success")); });
}
void FontBackend::setApiDangerousAllow(const QString &clientId, bool allowed) {
    tryToast(this, [&] { m_apiDangerousAllow = toQStrList(set_api_dangerous_allow(*m_core, Utf8(clientId), allowed)); emit apiChanged(); });
}

void FontBackend::scanDuplicates() {
    if (m_duplicateScanning) return; m_duplicateScanning = true; emit duplicatesChanged();
    const FontManagerCore *core = m_core.operator->();
    struct DupRes { QVariantList groups; int extra = 0; quint64 reclaim = 0; };
    runDetached(this,
        [core]() -> DupRes {
            DupRes out;
            try {
                const auto groups = scan_library_duplicates(*core); out.groups.reserve(static_cast<qsizetype>(groups.size()));
                for (const auto &g : groups) {
                    out.reclaim += g.reclaimable_bytes;
                    QVariantList items; items.reserve(static_cast<qsizetype>(g.items.size()));
                    for (const auto &it : g.items) {
                        if (!it.recommended_keep) out.extra += 1;
                        items.push_back(QVariantMap{{QStringLiteral("path"), toQStr(it.path)}, {QStringLiteral("fileName"), toQStr(it.file_name)}, {QStringLiteral("family"), toQStr(it.family)}, {QStringLiteral("style"), toQStr(it.style)}, {QStringLiteral("format"), toQStr(it.format)}, {QStringLiteral("fileSize"), static_cast<qulonglong>(it.file_size)}, {QStringLiteral("active"), it.active}, {QStringLiteral("inManaged"), it.in_managed}, {QStringLiteral("recommendedKeep"), it.recommended_keep}});
                    }
                    out.groups.push_back(QVariantMap{{QStringLiteral("groupId"), toQStr(g.group_id)}, {QStringLiteral("kind"), toQStr(g.kind)}, {QStringLiteral("title"), toQStr(g.title)}, {QStringLiteral("subtitle"), toQStr(g.subtitle)}, {QStringLiteral("reclaimableBytes"), static_cast<qulonglong>(g.reclaimable_bytes)}, {QStringLiteral("items"), items}});
                }
            } catch (...) {}
            return out;
        },
        [](FontBackend *self, DupRes res) {
            self->m_duplicateScanning = false; self->m_duplicateGroups = std::move(res.groups);
            self->m_duplicateExtraFiles = res.extra; self->m_duplicateReclaimableMb = double(res.reclaim) / (1024.0 * 1024.0);
            emit self->duplicatesChanged();
        });
}

void FontBackend::trashDuplicatePaths(const QStringList &paths) {
    if (paths.isEmpty() || m_busy) return; setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, paths]() -> std::pair<uint32_t, QString> {
            try { const auto v = toRustVec(paths); return {trash_duplicate_files(*core, rust::Slice<const rust::String>(v.data(), v.size())), {}}; }
            catch (const std::exception &e) { return {0, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::pair<uint32_t, QString> res) {
            self->setBusy(false);
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else if (res.first > 0) {
                emit self->toast(self->trFmt(QStringLiteral("qt.toast.dupTrashed"), QStringLiteral("已安全将 {count} 个重复字体文件移入回收站（可随时还原）"), {{QStringLiteral("count"), QString::number(res.first)}}), QStringLiteral("success"));
                self->m_rescanDuplicatesAfterScan = true;
                self->refreshTrash(); self->startScan();
            } else emit self->toast(self->trKey(QStringLiteral("qt.toast.dupNoneMoved"), QStringLiteral("未移动任何文件（可能已被移除或无权访问）")), QStringLiteral("info"));
        });
}

void FontBackend::runSystemDedupe(bool dryRun) {
    if (m_systemDedupeBusy) return; m_systemDedupeBusy = true; emit duplicatesChanged();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core, dryRun]() -> std::pair<QVariantMap, QString> {
            try {
                const auto r = dedupe_against_system(*core, dryRun);
                return {{{QStringLiteral("moved"), int(r.moved)}, {QStringLiteral("failed"), int(r.failed)}, {QStringLiteral("bytes"), static_cast<qulonglong>(r.bytes)}, {QStringLiteral("dest"), toQStr(r.dest)}, {QStringLiteral("dryRun"), r.dry_run}, {QStringLiteral("skippedDifferent"), int(r.skipped_different)}, {QStringLiteral("skippedPartial"), int(r.skipped_partial)}, {QStringLiteral("samples"), toQStrList(r.samples)}}, {}};
            } catch (const std::exception &e) { return {{}, QString::fromUtf8(e.what())}; }
        },
        [dryRun](FontBackend *self, std::pair<QVariantMap, QString> res) {
            self->m_systemDedupeBusy = false;
            if (!res.second.isEmpty()) emit self->toast(res.second, QStringLiteral("error"));
            else {
                self->m_systemDedupeReport = std::move(res.first);
                const int m = self->m_systemDedupeReport.value(QStringLiteral("moved")).toInt();
                if (dryRun) emit self->toast(m > 0
                    ? self->trFmt(QStringLiteral("qt.toast.sysDedupePreviewFound"), QStringLiteral("试算完成：发现 {count} 个与系统字体完全一致的冗余文件"), {{QStringLiteral("count"), QString::number(m)}})
                    : self->trKey(QStringLiteral("qt.toast.sysDedupePreviewClean"), QStringLiteral("试算完成：字库中没有与系统重复的字体文件")), QStringLiteral("info"));
                else if (m > 0) { emit self->toast(self->trFmt(QStringLiteral("qt.toast.sysDedupeMoved"), QStringLiteral("已归置 {count} 个与系统重复的字体到 _重复字体 目录"), {{QStringLiteral("count"), QString::number(m)}}), QStringLiteral("success")); self->startScan(); }
                else emit self->toast(self->trKey(QStringLiteral("qt.toast.sysDedupeNone"), QStringLiteral("无需归置：未发现可安全归置的系统重复字体")), QStringLiteral("info"));
            }
            emit self->duplicatesChanged();
        });
}

void FontBackend::restoreSystemDeduped() {
    if (m_systemDedupeBusy) return; m_systemDedupeBusy = true; emit duplicatesChanged();
    const FontManagerCore *core = m_core.operator->();
    runDetached(this,
        [core]() -> std::tuple<int, int, QString> {
            try { const auto r = restore_system_deduped(*core); return {int(r.moved), int(r.failed), {}}; }
            catch (const std::exception &e) { return {0, 0, QString::fromUtf8(e.what())}; }
        },
        [](FontBackend *self, std::tuple<int, int, QString> res) {
            self->m_systemDedupeBusy = false;
            const auto &[moved, failed, err] = res;
            if (!err.isEmpty()) emit self->toast(err, QStringLiteral("error"));
            else if (moved > 0) {
                emit self->toast(failed > 0
                    ? self->trFmt(QStringLiteral("qt.toast.sysDedupeRestoredSkipped"), QStringLiteral("已原路还原 {moved} 个归置字体（{failed} 个跳过）"), {{QStringLiteral("moved"), QString::number(moved)}, {QStringLiteral("failed"), QString::number(failed)}})
                    : self->trFmt(QStringLiteral("qt.toast.sysDedupeRestored"), QStringLiteral("已原路还原 {moved} 个归置字体"), {{QStringLiteral("moved"), QString::number(moved)}}), QStringLiteral("success"));
                self->startScan();
            }
            else emit self->toast(self->trKey(QStringLiteral("qt.toast.sysDedupeRestoreNone"), QStringLiteral("没有可还原的已归置重复字体")), QStringLiteral("info"));
            emit self->duplicatesChanged();
        });
}

void FontBackend::playSound(const QString &kind) { if (m_soundLevel != QStringLiteral("off")) play_ui_sound(*m_core, Utf8(kind)); }
QString FontBackend::pluginsDir() const { return toQStr(plugins_dir_path()); }

QString FontBackend::mcpScriptPath() const {
    const QDir exeDir(QCoreApplication::applicationDirPath());
    const QString bundled = QDir::cleanPath(exeDir.filePath(QStringLiteral("mcp/index.mjs")));
    if (QFileInfo::exists(bundled)) return QDir::toNativeSeparators(bundled);
    const QString repoDev = QDir::cleanPath(exeDir.filePath(QStringLiteral("../../mcp/index.mjs")));
    if (QFileInfo::exists(repoDev)) return QDir::toNativeSeparators(repoDev);
    return QDir::toNativeSeparators(bundled);
}

void FontBackend::refreshPlugins() {
    m_installedPlugins.clear();
    for (const auto &p : list_installed_plugins())
        m_installedPlugins.push_back(QVariantMap{{QStringLiteral("id"), toQStr(p.id)}, {QStringLiteral("name"), toQStr(p.name)}, {QStringLiteral("version"), toQStr(p.version)}, {QStringLiteral("description"), toQStr(p.description)}, {QStringLiteral("dir"), toQStr(p.dir)}, {QStringLiteral("enabled"), p.enabled}});
    emit pluginsChanged();
}

void FontBackend::openCliFile(const QString &path) {
    const QFileInfo fi(path); if (!fi.exists()) return;
    const QString lo = fi.fileName().toLower();
    if (lo.endsWith(QStringLiteral(".p-fontmanager"))) importLibraryPack(fi.absoluteFilePath());
    else if (lo.endsWith(QStringLiteral(".s-fontmanager"))) importSnapshotFile(fi.absoluteFilePath(), QStringLiteral("none"));
    else importDroppedUrls({QUrl::fromLocalFile(fi.absoluteFilePath())}, m_importMode);
}

} // namespace zfm
