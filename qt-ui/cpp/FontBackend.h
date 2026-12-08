#pragma once

#include <QObject>
#include <QSet>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

#include "FontFamilyModel.h"
#include "fontmanager-ffi/src/lib.rs.h"

namespace zfm {

/**
 * Primary QML controller bridging asynchronous Rust core operations to Qt 6 Quick.
 */
class FontBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(int totalFamilies READ totalFamilies NOTIFY statsChanged)
    Q_PROPERTY(int filteredFamilies READ filteredFamilies NOTIFY statsChanged)
    Q_PROPERTY(int totalFaces READ totalFaces NOTIFY statsChanged)
    Q_PROPERTY(int activeFamilies READ activeFamilies NOTIFY statsChanged)
    Q_PROPERTY(int favoriteFamilies READ favoriteFamilies NOTIFY statsChanged)
    Q_PROPERTY(int trashCount READ trashCount NOTIFY statsChanged)
    Q_PROPERTY(int snapshotCount READ snapshotCount NOTIFY statsChanged)
    Q_PROPERTY(double cacheMegabytes READ cacheMegabytes NOTIFY statsChanged)
    Q_PROPERTY(double cacheLimitMegabytes READ cacheLimitMegabytes NOTIFY statsChanged)
    Q_PROPERTY(double rssMegabytes READ rssMegabytes NOTIFY statsChanged)

    Q_PROPERTY(double uiScalePref READ uiScalePref WRITE setUiScalePref NOTIFY uiScalePrefChanged)
    Q_PROPERTY(QString themePref READ themePref WRITE setThemePref NOTIFY themePrefChanged)
    Q_PROPERTY(QString locale READ locale WRITE setLocale NOTIFY localeChanged)
    Q_PROPERTY(int localeRev READ localeRev NOTIFY localeChanged)
    Q_PROPERTY(QVariantList availableLocales READ availableLocales CONSTANT)

    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY filterChanged)
    Q_PROPERTY(QString navMode READ navMode WRITE setNavMode NOTIFY filterChanged)
    Q_PROPERTY(QString classificationFilter READ classificationFilter WRITE setClassificationFilter NOTIFY filterChanged)
    Q_PROPERTY(QString copyrightFilter READ copyrightFilter WRITE setCopyrightFilter NOTIFY filterChanged)
    Q_PROPERTY(QString sortBy READ sortBy WRITE setSortBy NOTIFY filterChanged)

    Q_PROPERTY(QVariantList tagList READ tagList NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList collectionList READ collectionList NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList snapshotList READ snapshotList NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList trashList READ trashList NOTIFY trashChanged)

    Q_PROPERTY(QStringList selectedFamilies READ selectedFamilies NOTIFY selectionChanged)
    Q_PROPERTY(int selectionCount READ selectionCount NOTIFY selectionChanged)
    Q_PROPERTY(FontFamilyModel *familyModel READ familyModel CONSTANT)

public:
    explicit FontBackend(QObject *parent = nullptr);
    ~FontBackend() override = default;

    const FontManagerCore *corePtr() const { return m_core.operator->(); }

    QString version() const;
    bool scanning() const { return m_scanning; }
    bool busy() const { return m_busy; }
    int totalFamilies() const { return m_totalFamilies; }
    int filteredFamilies() const { return m_filteredFamilies; }
    int totalFaces() const { return m_totalFaces; }
    int activeFamilies() const { return m_activeFamilies; }
    int favoriteFamilies() const { return m_favoriteFamilies; }
    int trashCount() const { return m_trashCount; }
    int snapshotCount() const { return m_snapshotCount; }
    double cacheMegabytes() const { return m_cacheMb; }
    double cacheLimitMegabytes() const { return m_cacheLimitMb; }
    double rssMegabytes() const { return m_rssMb; }

    double uiScalePref() const { return m_uiScalePref; }
    void setUiScalePref(double scale);

    QString themePref() const { return m_themePref; }
    void setThemePref(const QString &theme);

    QString locale() const { return m_locale; }
    void setLocale(const QString &code);
    int localeRev() const { return m_localeRev; }
    QVariantList availableLocales() const { return m_availableLocales; }

    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &q);

    QString navMode() const { return m_navMode; }
    void setNavMode(const QString &mode);

    QString classificationFilter() const { return m_classification; }
    void setClassificationFilter(const QString &cls);

    QString copyrightFilter() const { return m_copyrightFilter; }
    void setCopyrightFilter(const QString &cpy);

    QString sortBy() const { return m_sortBy; }
    void setSortBy(const QString &sort);

    QVariantList tagList() const { return m_tags; }
    QVariantList collectionList() const { return m_collections; }
    QVariantList snapshotList() const { return m_snapshots; }
    QVariantList trashList() const { return m_trash; }

    QStringList selectedFamilies() const;
    int selectionCount() const { return static_cast<int>(m_selected.size()); }
    FontFamilyModel *familyModel() { return &m_familyModel; }

    // 9-language translation lookup (directly backed by src/locales/*.json)
    Q_INVOKABLE QString trKey(const QString &key, const QString &fallback = QString()) const;

    // Scanning & activation
    Q_INVOKABLE void startScan();
    Q_INVOKABLE void toggleFamilyActive(const QString &familyName, bool active);
    Q_INVOKABLE void setFaceActive(const QString &faceId, const QString &familyName, bool active);
    Q_INVOKABLE void bulkSetSelectedActive(bool active);

    // Selection
    Q_INVOKABLE bool isSelected(const QString &familyName) const;
    Q_INVOKABLE void toggleSelect(const QString &familyName);
    Q_INVOKABLE void selectAllFiltered();
    Q_INVOKABLE void clearSelection();

    // Curation: favorites, ratings, tags, notes
    Q_INVOKABLE void toggleFavorite(const QString &familyName, bool favorite);
    Q_INVOKABLE void setRating(const QString &familyName, int stars);
    Q_INVOKABLE QVariantMap familyDetailMeta(const QString &familyName) const;
    Q_INVOKABLE void setFamilyTags(const QString &familyName, const QStringList &tags);
    Q_INVOKABLE void addTagToSelected(const QString &tag);
    Q_INVOKABLE void setFamilyNote(const QString &familyName, const QString &note);

    // Collections
    Q_INVOKABLE void createCollection(const QString &name, const QStringList &families = QStringList());
    Q_INVOKABLE void addSelectedToCollection(const QString &name);
    Q_INVOKABLE void deleteCollection(const QString &name);
    Q_INVOKABLE void applyCollection(const QString &name, bool merge);

    // Snapshots
    Q_INVOKABLE void createSnapshot(const QString &name);
    Q_INVOKABLE void deleteSnapshot(const QString &name);
    Q_INVOKABLE void applySnapshot(const QString &name, bool merge);

    // Trash & Drag-Drop Import
    Q_INVOKABLE void refreshTrash();
    Q_INVOKABLE void trashFamilies(const QStringList &families);
    Q_INVOKABLE void trashSelected();
    Q_INVOKABLE void restoreTrashEntry(const QString &entryId);
    Q_INVOKABLE void deleteTrashEntry(const QString &entryId);
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE void importDroppedUrls(const QList<QUrl> &urls, const QString &mode = QStringLiteral("copy"));

    // Detail helpers, clipboard, and memory cache controls
    Q_INVOKABLE QVariantList familyFaces(const QString &familyName) const;
    Q_INVOKABLE QVariantList faceCharset(const QString &faceId, int maxCount = 512) const;
    Q_INVOKABLE void copyText(const QString &text, const QString &toastLabel = QString());
    Q_INVOKABLE void clearPreviewCache();
    Q_INVOKABLE void setPreviewCacheLimitMb(int mb);
    Q_INVOKABLE void refreshStats();

signals:
    void scanningChanged();
    void busyChanged();
    void statsChanged();
    void uiScalePrefChanged();
    void themePrefChanged();
    void localeChanged();
    void filterChanged();
    void sidebarChanged();
    void trashChanged();
    void selectionChanged();
    void detailMutated(const QString &familyName);
    void toast(const QString &message, const QString &kind);
    void errorMessage(const QString &message);

private:
    void applyFilterNow();
    void refreshSidebarLists();
    void loadLocaleBundle(const QString &code);
    void setBusy(bool b);

    rust::Box<FontManagerCore> m_core;
    FontFamilyModel m_familyModel;
    QTimer m_statsTimer;

    bool m_scanning = false;
    bool m_busy = false;
    int m_totalFamilies = 0;
    int m_filteredFamilies = 0;
    int m_totalFaces = 0;
    int m_activeFamilies = 0;
    int m_favoriteFamilies = 0;
    int m_trashCount = 0;
    int m_snapshotCount = 0;
    double m_cacheMb = 0.0;
    double m_cacheLimitMb = 48.0;
    double m_rssMb = 0.0;

    double m_uiScalePref = 0.0; // 0.0 = Auto
    QString m_themePref = QStringLiteral("dark");
    QString m_locale = QStringLiteral("zh-CN");
    int m_localeRev = 0;
    QVariantMap m_localeStrings;
    QVariantList m_availableLocales;

    QString m_searchQuery;
    QString m_navMode = QStringLiteral("all");
    QString m_classification;
    QString m_copyrightFilter;
    QString m_sortBy = QStringLiteral("name");
    QVariantList m_tags;
    QVariantList m_collections;
    QVariantList m_snapshots;
    QVariantList m_trash;
    QSet<QString> m_selected;
};

} // namespace zfm
