#include "FontBackend.h"

#include <QDate>
#include <QFileInfo>
#include <QMetaObject>
#include <QPointer>
#include <QUrl>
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

// ── Extended Filter Setters & Active Filter Count ──────────────────────────

void FontBackend::setRatingFilter(int minStars) {
    const int clamped = qBound(0, minStars, 5);
    if (m_ratingFilter == clamped) return;
    m_ratingFilter = clamped;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setSourceFilter(const QString &src) {
    if (m_sourceFilter == src) return;
    m_sourceFilter = src;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setScriptFilter(const QString &sc) {
    if (m_scriptFilter == sc) return;
    m_scriptFilter = sc;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setFormatFilter(const QString &fmt) {
    if (m_formatFilter == fmt) return;
    m_formatFilter = fmt;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setFeatureFilter(const QString &feat) {
    if (m_featureFilter == feat) return;
    m_featureFilter = feat;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setCharFilter(const QString &ch) {
    const QString clean = ch.trimmed();
    if (m_charFilter == clean) return;
    m_charFilter = clean;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setVariableOnly(bool on) {
    if (m_variableOnly == on) return;
    m_variableOnly = on;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setToggleableOnly(bool on) {
    if (m_toggleableOnly == on) return;
    m_toggleableOnly = on;
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::setIncompleteOnly(bool on) {
    if (m_incompleteOnly == on) return;
    m_incompleteOnly = on;
    emit filterChanged();
    applyFilterNow();
}

int FontBackend::activeFilterCount() const {
    int n = 0;
    if (!m_classification.isEmpty()) ++n;
    if (!m_copyrightFilter.isEmpty()) ++n;
    if (m_ratingFilter > 0) ++n;
    if (!m_sourceFilter.isEmpty() && m_sourceFilter != QStringLiteral("all")) ++n;
    if (!m_scriptFilter.isEmpty()) ++n;
    if (!m_formatFilter.isEmpty()) ++n;
    if (!m_featureFilter.isEmpty()) ++n;
    if (!m_charFilter.isEmpty()) ++n;
    if (m_variableOnly) ++n;
    if (m_toggleableOnly) ++n;
    if (m_incompleteOnly) ++n;
    return n;
}

QStringList FontBackend::filteredFamilyNames() const {
    return m_familyModel.allFilteredNames();
}

void FontBackend::resetAllFilters() {
    m_searchQuery.clear();
    m_classification.clear();
    m_copyrightFilter.clear();
    m_ratingFilter = 0;
    m_sourceFilter.clear();
    m_scriptFilter.clear();
    m_formatFilter.clear();
    m_featureFilter.clear();
    m_charFilter.clear();
    m_variableOnly = false;
    m_toggleableOnly = false;
    m_incompleteOnly = false;
    if (m_navMode.startsWith(QStringLiteral("tag:")) ||
        m_navMode.startsWith(QStringLiteral("collection:")) ||
        m_navMode.startsWith(QStringLiteral("snapshot:"))) {
        m_navMode = QStringLiteral("all");
    }
    emit filterChanged();
    applyFilterNow();
}

void FontBackend::selectRange(const QString &fromFamily, const QString &toFamily) {
    const QStringList range = m_familyModel.rangeNames(fromFamily, toFamily);
    for (const QString &f : range) {
        m_selected.insert(f);
    }
    emit selectionChanged();
}

// ── Session Activation ("启用直到关闭") ─────────────────────────────────────

void FontBackend::activateFamiliesSession(const QStringList &families) {
    if (families.isEmpty() || m_busy) return;
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, families]() {
        QString err;
        uint32_t count = 0;
        try {
            const rust::Vec<rust::String> vec = toRustVec(families);
            count = activate_families_session(*core, rust::Slice<const rust::String>(vec.data(), vec.size()));
        } catch (const std::exception &ex) {
            err = QString::fromUtf8(ex.what());
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, count, err, families]() {
                if (!self) return;
                self->setBusy(false);
                self->m_familyModel.reload();
                self->refreshStats();
                if (!err.isEmpty()) {
                    emit self->toast(QStringLiteral("会话启用失败：") + err, QStringLiteral("error"));
                } else {
                    self->playSound(QStringLiteral("toggle-on"));
                    for (const QString &f : families) {
                        emit self->detailMutated(f);
                    }
                    emit self->toast(
                        QStringLiteral("已临时启用 %1 个字面（关闭软件后自动停用）").arg(count),
                        QStringLiteral("success"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

void FontBackend::activateSelectedSession() {
    activateFamiliesSession(selectedFamilies());
}

// ── Manual Copyright Override & Expiry ─────────────────────────────────────

void FontBackend::setCopyrightStatus(const QString &familyName, const QString &status) {
    try {
        const std::string f = familyName.toStdString();
        const std::string s = status.toStdString();
        set_copyright_status(
            *m_core, rust::Str(f.data(), f.size()), rust::Str(s.data(), s.size()));
        m_familyModel.reload();
        refreshStats();
        emit detailMutated(familyName);
        playSound(QStringLiteral("tick"));
        emit toast(QStringLiteral("已更新版权状态"), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setCopyrightExpiry(const QString &familyName, const QString &expiry) {
    try {
        const std::string f = familyName.toStdString();
        const std::string e = expiry.toStdString();
        set_copyright_expiry(
            *m_core, rust::Str(f.data(), f.size()), rust::Str(e.data(), e.size()));
        m_familyModel.notifyFamilyMutated(familyName);
        emit detailMutated(familyName);
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

// ── Tag Color / Group / Rename / Delete ────────────────────────────────────

void FontBackend::setTagColor(const QString &tag, const QString &color) {
    try {
        const std::string t = tag.toStdString();
        const std::string c = color.toStdString();
        set_tag_color(*m_core, rust::Str(t.data(), t.size()), rust::Str(c.data(), c.size()));
        refreshSidebarLists();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setTagGroup(const QString &tag, const QString &group) {
    try {
        const std::string t = tag.toStdString();
        const std::string g = group.toStdString();
        set_tag_group(*m_core, rust::Str(t.data(), t.size()), rust::Str(g.data(), g.size()));
        refreshSidebarLists();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::renameTag(const QString &oldName, const QString &newName) {
    try {
        const std::string o = oldName.toStdString();
        const std::string n = newName.toStdString();
        const uint32_t touched =
            rename_tag(*m_core, rust::Str(o.data(), o.size()), rust::Str(n.data(), n.size()));
        if (m_navMode == QStringLiteral("tag:") + oldName) {
            m_navMode = QStringLiteral("tag:") + newName.trimmed();
            emit filterChanged();
        }
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已重命名标签（影响 %1 个字族）").arg(touched), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::deleteTag(const QString &tag) {
    try {
        const std::string t = tag.toStdString();
        const uint32_t touched = delete_tag(*m_core, rust::Str(t.data(), t.size()));
        if (m_navMode == QStringLiteral("tag:") + tag) {
            m_navMode = QStringLiteral("all");
            emit filterChanged();
        }
        refreshSidebarLists();
        applyFilterNow();
        playSound(QStringLiteral("tag-remove"));
        emit toast(QStringLiteral("已从 %1 个字族移除标签「%2」").arg(touched).arg(tag), QStringLiteral("info"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::createTagGroup(const QString &name, const QString &color) {
    try {
        const std::string n = name.toStdString();
        const std::string c = color.toStdString();
        create_tag_group(*m_core, rust::Str(n.data(), n.size()), rust::Str(c.data(), c.size()));
        refreshSidebarLists();
        emit toast(QStringLiteral("已创建标签分组「%1」").arg(name), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::renameTagGroup(const QString &oldName, const QString &newName) {
    try {
        const std::string o = oldName.toStdString();
        const std::string n = newName.toStdString();
        rename_tag_group(*m_core, rust::Str(o.data(), o.size()), rust::Str(n.data(), n.size()));
        refreshSidebarLists();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::deleteTagGroup(const QString &name) {
    try {
        const std::string n = name.toStdString();
        delete_tag_group(*m_core, rust::Str(n.data(), n.size()));
        refreshSidebarLists();
        emit toast(QStringLiteral("已解散标签分组「%1」").arg(name), QStringLiteral("info"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

// ── Collection & Snapshot Full Lifecycle ───────────────────────────────────

void FontBackend::renameCollection(const QString &oldName, const QString &newName) {
    try {
        const std::string o = oldName.toStdString();
        const std::string n = newName.toStdString();
        rename_collection(*m_core, rust::Str(o.data(), o.size()), rust::Str(n.data(), n.size()));
        if (m_navMode == QStringLiteral("collection:") + oldName) {
            m_navMode = QStringLiteral("collection:") + newName.trimmed();
            emit filterChanged();
        }
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已重命名分组"), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::removeFamiliesFromCollection(const QString &name, const QStringList &families) {
    try {
        const std::string n = name.toStdString();
        const rust::Vec<rust::String> vec = toRustVec(families);
        const uint32_t removed = remove_families_from_collection(
            *m_core, rust::Str(n.data(), n.size()), rust::Slice<const rust::String>(vec.data(), vec.size()));
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已从分组「%1」移出 %2 个字族").arg(name).arg(removed), QStringLiteral("info"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::createSnapshotFromCollection(const QString &colName, const QString &snapName) {
    try {
        const std::string c = colName.toStdString();
        const std::string s = snapName.toStdString();
        const uint32_t n = create_snapshot_from_collection(
            *m_core, rust::Str(c.data(), c.size()), rust::Str(s.data(), s.size()));
        refreshSidebarLists();
        refreshStats();
        emit toast(QStringLiteral("已从分组创建快照（%1 条）").arg(n), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::renameSnapshot(const QString &oldName, const QString &newName) {
    try {
        const std::string o = oldName.toStdString();
        const std::string n = newName.toStdString();
        rename_snapshot(*m_core, rust::Str(o.data(), o.size()), rust::Str(n.data(), n.size()));
        if (m_navMode == QStringLiteral("snapshot:") + oldName) {
            m_navMode = QStringLiteral("snapshot:") + newName.trimmed();
            emit filterChanged();
        }
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已重命名快照"), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::clearSnapshot(const QString &name) {
    try {
        const std::string n = name.toStdString();
        clear_snapshot(*m_core, rust::Str(n.data(), n.size()));
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已清空快照「%1」").arg(name), QStringLiteral("info"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::addActiveToSnapshot(const QString &name) {
    try {
        const std::string n = name.toStdString();
        const uint32_t added = add_active_to_snapshot(*m_core, rust::Str(n.data(), n.size()));
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已补入 %1 个当前启用的字面到快照").arg(added), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::toggleFamilyInSnapshot(const QString &snapName, const QString &familyName) {
    try {
        const std::string s = snapName.toStdString();
        const std::string f = familyName.toStdString();
        const bool nowIn = toggle_family_in_snapshot(
            *m_core, rust::Str(s.data(), s.size()), rust::Str(f.data(), f.size()));
        refreshSidebarLists();
        emit detailMutated(familyName);
        playSound(nowIn ? QStringLiteral("tag-add") : QStringLiteral("tag-remove"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::removeMissingFromSnapshot(const QString &name) {
    try {
        const std::string n = name.toStdString();
        const uint32_t removed = remove_missing_from_snapshot(*m_core, rust::Str(n.data(), n.size()));
        refreshSidebarLists();
        applyFilterNow();
        emit toast(QStringLiteral("已清理 %1 条缺失条目").arg(removed), QStringLiteral("info"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::exportSnapshotFile(const QString &name, const QString &destPath) {
    if (destPath.isEmpty()) return;
    try {
        const std::string n = name.toStdString();
        const std::string d = destPath.toStdString();
        const rust::String msg = export_snapshot_file(
            *m_core, rust::Str(n.data(), n.size()), rust::Str(d.data(), d.size()));
        emit toast(toQString(msg), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::importSnapshotFile(const QString &srcPath, const QString &mode) {
    if (srcPath.isEmpty() || m_busy) return;
    setBusy(true);
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, srcPath, mode]() {
        QString msg;
        QString err;
        try {
            const std::string s = srcPath.toStdString();
            const std::string m = mode.toStdString();
            msg = toQString(import_snapshot_file(
                *core, rust::Str(s.data(), s.size()), rust::Str(m.data(), m.size())));
        } catch (const std::exception &ex) {
            err = QString::fromUtf8(ex.what());
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, msg, err]() {
                if (!self) return;
                self->setBusy(false);
                self->refreshSidebarLists();
                self->m_familyModel.reload();
                self->refreshStats();
                if (!err.isEmpty()) {
                    emit self->toast(err, QStringLiteral("error"));
                } else {
                    emit self->toast(msg, QStringLiteral("success"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

// ── Export Extras (Single Face, Bulk Dir, Markdown List, Curation JSON) ────

void FontBackend::exportSingleFace(const QString &faceId, const QString &destPath) {
    if (destPath.isEmpty()) return;
    try {
        const std::string id = faceId.toStdString();
        const std::string dst = destPath.toStdString();
        export_single_face(*m_core, rust::Str(id.data(), id.size()), rust::Str(dst.data(), dst.size()));
        emit toast(QStringLiteral("已导出字体文件：") + destPath, QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::exportFamiliesToDir(const QStringList &families, const QString &destDir) {
    if (families.isEmpty() || destDir.isEmpty()) return;
    try {
        const rust::Vec<rust::String> vec = toRustVec(families);
        const std::string dst = destDir.toStdString();
        const uint32_t n = export_families_to_dir(
            *m_core,
            rust::Slice<const rust::String>(vec.data(), vec.size()),
            rust::Str(dst.data(), dst.size()));
        emit toast(QStringLiteral("已导出 %1 个字体文件到目标目录").arg(n), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::exportFontListMd(const QStringList &families,
                                   const QString &title,
                                   const QString &destPath) {
    if (destPath.isEmpty()) return;
    try {
        const rust::Vec<rust::String> vec = toRustVec(families);
        const std::string t = title.toStdString();
        const std::string dst = destPath.toStdString();
        const rust::String msg = export_font_list_md(
            *m_core,
            rust::Slice<const rust::String>(vec.data(), vec.size()),
            rust::Str(t.data(), t.size()),
            rust::Str(dst.data(), dst.size()));
        emit toast(toQString(msg), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::exportCurationJson(const QString &destPath) {
    if (destPath.isEmpty()) return;
    try {
        const std::string dst = destPath.toStdString();
        const rust::String msg = export_curation_json(*m_core, rust::Str(dst.data(), dst.size()));
        emit toast(toQString(msg), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::importCurationJson(const QString &srcPath) {
    if (srcPath.isEmpty()) return;
    try {
        const std::string src = srcPath.toStdString();
        const rust::String msg = import_curation_json(*m_core, rust::Str(src.data(), src.size()));
        refreshSidebarLists();
        applyFilterNow();
        emit toast(toQString(msg), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

// ── Multi-Library Directories & Label Resync ───────────────────────────────

void FontBackend::setLibraryDirEnabled(bool on) {
    if (m_libraryDirEnabled == on) return;
    try {
        set_library_dir_enabled(*m_core, on);
        refreshSettings();
        startScan();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::addLibraryDir(const QString &dir) {
    if (dir.trimmed().isEmpty()) return;
    try {
        const std::string d = dir.toStdString();
        add_library_dir(*m_core, rust::Str(d.data(), d.size()));
        refreshSettings();
        startScan();
        emit toast(QStringLiteral("已切换字体库：") + dir, QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::switchLibraryDir(const QString &dir) {
    if (dir.trimmed().isEmpty()) return;
    try {
        const std::string d = dir.toStdString();
        switch_library_dir(*m_core, rust::Str(d.data(), d.size()));
        refreshSettings();
        startScan();
        emit toast(QStringLiteral("已切换到字体库：") + dir, QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::changeLibraryDir(const QString &oldDir, const QString &newDir) {
    if (newDir.trimmed().isEmpty() || oldDir.compare(newDir, Qt::CaseInsensitive) == 0) return;
    try {
        const std::string o = oldDir.toStdString();
        const std::string n = newDir.toStdString();
        change_library_dir(*m_core, rust::Str(o.data(), o.size()), rust::Str(n.data(), n.size()));
        refreshSettings();
        startScan();
        emit toast(QStringLiteral("字体库地址已更新：") + newDir, QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::removeLibraryDir(const QString &dir) {
    if (dir.trimmed().isEmpty()) return;
    try {
        const std::string d = dir.toStdString();
        remove_library_dir(*m_core, rust::Str(d.data(), d.size()));
        refreshSettings();
        startScan();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::runLabelResync(bool dryRun) {
    if (m_labelResyncBusy) return;
    m_labelResyncBusy = true;
    emit resyncChanged();
    const FontManagerCore *core = m_core.operator->();
    QPointer<FontBackend> self(this);
    std::thread([self, core, dryRun]() {
        QVariantMap repMap;
        QString err;
        try {
            const LabelResyncReportDto rep = resync_library_labels(*core, dryRun);
            repMap.insert(QStringLiteral("dryRun"), rep.dry_run);
            repMap.insert(QStringLiteral("checked"), static_cast<int>(rep.checked));
            repMap.insert(QStringLiteral("changed"), static_cast<int>(rep.changed));
            repMap.insert(QStringLiteral("unchanged"), static_cast<int>(rep.unchanged));
            repMap.insert(QStringLiteral("noEvidence"), static_cast<int>(rep.no_evidence));
            QStringList samples;
            for (const auto &s : rep.samples) samples.push_back(toQString(s));
            repMap.insert(QStringLiteral("samples"), samples);
            QStringList errs;
            for (const auto &e : rep.errors) errs.push_back(toQString(e));
            repMap.insert(QStringLiteral("errors"), errs);
        } catch (const std::exception &ex) {
            err = QString::fromUtf8(ex.what());
        }
        QMetaObject::invokeMethod(
            self.data(),
            [self, repMap, err, dryRun]() {
                if (!self) return;
                self->m_labelResyncBusy = false;
                if (!err.isEmpty()) {
                    emit self->resyncChanged();
                    emit self->toast(err, QStringLiteral("error"));
                    return;
                }
                self->m_labelResyncReport = repMap;
                emit self->resyncChanged();
                if (!dryRun && repMap.value(QStringLiteral("changed")).toInt() > 0) {
                    self->m_familyModel.reload();
                    self->refreshStats();
                    emit self->toast(
                        QStringLiteral("已完成目录版权后缀重算（修改 %1 项）")
                            .arg(repMap.value(QStringLiteral("changed")).toInt()),
                        QStringLiteral("success"));
                }
            },
            Qt::QueuedConnection);
    }).detach();
}

// ── Settings, Experience, Sound, API Allowlist & Plugins ───────────────────

void FontBackend::setAffinityDeactivateOnQuit(bool on) {
    if (m_affinityDeactivateOnQuit == on) return;
    try {
        set_affinity_deactivate_on_quit(*m_core, on);
        m_affinityDeactivateOnQuit = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setStartMinimized(bool on) {
    if (m_startMinimized == on) return;
    try {
        set_bool_pref(*m_core, rust::Str("startMinimized"), on);
        m_startMinimized = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setRestoreOnLaunch(bool on) {
    if (m_restoreOnLaunch == on) return;
    try {
        set_bool_pref(*m_core, rust::Str("restoreOnLaunch"), on);
        m_restoreOnLaunch = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setReduceMotion(bool on) {
    if (m_reduceMotion == on) return;
    try {
        set_string_pref(
            *m_core,
            rust::Str("motionPref"),
            on ? rust::Str("reduced") : rust::Str("system"));
        m_reduceMotion = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setSoundLevel(const QString &lvl) {
    const QString norm = (lvl == QStringLiteral("off") || lvl == QStringLiteral("on"))
        ? lvl
        : QStringLiteral("subtle");
    if (m_soundLevel == norm) return;
    try {
        const std::string s = norm.toStdString();
        set_string_pref(*m_core, rust::Str("soundPref"), rust::Str(s.data(), s.size()));
        m_soundLevel = norm;
        emit settingsChanged();
        if (norm != QStringLiteral("off")) {
            playSound(QStringLiteral("tick"));
        }
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setQuickbarHotkey(const QString &hk) {
    const QString clean = hk.trimmed().isEmpty() ? QStringLiteral("Alt+`") : hk.trimmed();
    if (m_quickbarHotkey == clean) return;
    try {
        const std::string s = clean.toStdString();
        set_string_pref(*m_core, rust::Str("quickbarHotkeyLabel"), rust::Str(s.data(), s.size()));
        m_quickbarHotkey = clean;
        emit settingsChanged();
        emit toast(QStringLiteral("速览快捷键已更新为 %1").arg(clean), QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setQuickbarHotkeyOpens(bool on) {
    if (m_quickbarHotkeyOpens == on) return;
    try {
        set_bool_pref(*m_core, rust::Str("quickbarHotkeyOpens"), on);
        m_quickbarHotkeyOpens = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setTextRenderMode(const QString &mode) {
    const QString norm = (mode == QStringLiteral("curve") || mode == QStringLiteral("sdf"))
        ? mode
        : QStringLiteral("freetype");
    if (m_textRenderMode == norm) return;
    try {
        const std::string s = norm.toStdString();
        set_string_pref(*m_core, rust::Str("textRenderMode"), rust::Str(s.data(), s.size()));
        m_textRenderMode = norm;
        emit settingsChanged();
        emit toast(QStringLiteral("内置字体渲染模式已保存，重启软件后生效"), QStringLiteral("info"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setFrameGlow(const QString &glow) {
    const QString clean = glow.trimmed().isEmpty() ? QStringLiteral("accent") : glow.trimmed().toLower();
    if (m_frameGlow == clean) return;
    try {
        const std::string s = clean.toStdString();
        set_string_pref(*m_core, rust::Str("frameGlowMain"), rust::Str(s.data(), s.size()));
        m_frameGlow = clean;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setFrameGlowQuick(const QString &glow) {
    const QString clean = glow.trimmed().isEmpty() ? QStringLiteral("accent") : glow.trimmed().toLower();
    if (m_frameGlowQuick == clean) return;
    try {
        const std::string s = clean.toStdString();
        set_string_pref(*m_core, rust::Str("frameGlowQuick"), rust::Str(s.data(), s.size()));
        m_frameGlowQuick = clean;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setReduceTransparency(bool on) {
    if (m_reduceTransparency == on) return;
    try {
        set_string_pref(
            *m_core,
            rust::Str("transparencyPref"),
            on ? rust::Str("reduced") : rust::Str("full"));
        m_reduceTransparency = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setAutoTagEnabled(bool on) {
    if (m_autoTagEnabled == on) return;
    try {
        set_bool_pref(*m_core, rust::Str("autoTagEnabled"), on);
        m_autoTagEnabled = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setUpdateCheckAuto(bool on) {
    if (m_updateCheckAuto == on) return;
    try {
        set_bool_pref(*m_core, rust::Str("updateCheck"), on);
        m_updateCheckAuto = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setExportFonts(bool on) {
    if (m_exportFonts == on) return;
    try {
        set_bool_pref(*m_core, rust::Str("exportFonts"), on);
        m_exportFonts = on;
        emit settingsChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::recordExportPackNow() {
    const QString ymd = QDate::currentDate().toString(QStringLiteral("yyyy-MM-dd"));
    try {
        const std::string s = ymd.toStdString();
        set_string_pref(*m_core, rust::Str("lastExportPackAt"), rust::Str(s.data(), s.size()));
        m_lastPackAt = ymd;
        emit settingsChanged();
    } catch (...) {
    }
}

void FontBackend::setDetailPanelWidth(int width) {
    const int clamped = qBound(280, width, 680);
    if (m_detailPanelWidth == clamped) return;
    m_detailPanelWidth = clamped;
    emit settingsChanged();
    try {
        set_detail_panel_width(*m_core, static_cast<uint32_t>(clamped));
    } catch (...) {
    }
}

void FontBackend::setSidebarWidth(int width) {
    const int clamped = qBound(176, width, 420);
    if (m_sidebarWidth == clamped) return;
    m_sidebarWidth = clamped;
    emit settingsChanged();
    try {
        set_sidebar_width(*m_core, static_cast<uint32_t>(clamped));
    } catch (...) {
    }
}

void FontBackend::importLibraryAuto(const QString &srcPath) {
    const QFileInfo fi(srcPath);
    if (!fi.exists()) {
        emit toast(QStringLiteral("文件不存在"), QStringLiteral("error"));
        return;
    }
    const QString lower = fi.fileName().toLower();
    if (lower.endsWith(QStringLiteral(".p-fontmanager"))) {
        importLibraryPack(fi.absoluteFilePath());
    } else if (lower.endsWith(QStringLiteral(".s-fontmanager"))) {
        importSnapshotFile(fi.absoluteFilePath(), QStringLiteral("none"));
    } else {
        importCurationJson(fi.absoluteFilePath());
    }
}

void FontBackend::setAutostart(bool on) {
    if (m_autostart == on) return;
    try {
        set_autostart(on);
        m_autostart = get_autostart();
        emit settingsChanged();
        emit toast(
            m_autostart ? QStringLiteral("已开启开机自启") : QStringLiteral("已关闭开机自启"),
            QStringLiteral("success"));
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::setApiDangerousAllow(const QString &clientId, bool allowed) {
    try {
        const std::string c = clientId.toStdString();
        const auto updated = set_api_dangerous_allow(*m_core, rust::Str(c.data(), c.size()), allowed);
        m_apiDangerousAllow.clear();
        for (const auto &id : updated) {
            m_apiDangerousAllow.push_back(toQString(id));
        }
        emit apiChanged();
    } catch (const std::exception &ex) {
        emit toast(QString::fromUtf8(ex.what()), QStringLiteral("error"));
    }
}

void FontBackend::playSound(const QString &kind) {
    if (m_soundLevel == QStringLiteral("off")) return;
    const std::string k = kind.toStdString();
    play_ui_sound(*m_core, rust::Str(k.data(), k.size()));
}

QString FontBackend::pluginsDir() const {
    return toQString(plugins_dir_path());
}

void FontBackend::refreshPlugins() {
    m_installedPlugins.clear();
    for (const auto &p : list_installed_plugins()) {
        QVariantMap m;
        m.insert(QStringLiteral("id"), toQString(p.id));
        m.insert(QStringLiteral("name"), toQString(p.name));
        m.insert(QStringLiteral("version"), toQString(p.version));
        m.insert(QStringLiteral("description"), toQString(p.description));
        m.insert(QStringLiteral("dir"), toQString(p.dir));
        m.insert(QStringLiteral("enabled"), p.enabled);
        m_installedPlugins.push_back(m);
    }
    emit pluginsChanged();
}

void FontBackend::openCliFile(const QString &path) {
    const QFileInfo fi(path);
    if (!fi.exists()) return;
    const QString lower = fi.fileName().toLower();
    if (lower.endsWith(QStringLiteral(".p-fontmanager"))) {
        importLibraryPack(fi.absoluteFilePath());
    } else if (lower.endsWith(QStringLiteral(".s-fontmanager"))) {
        importSnapshotFile(fi.absoluteFilePath(), QStringLiteral("none"));
    } else {
        importDroppedUrls({QUrl::fromLocalFile(fi.absoluteFilePath())}, m_importMode);
    }
}

} // namespace zfm
