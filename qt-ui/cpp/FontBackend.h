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

    // Phase 3: Side-by-side compare, settings, running design apps, and online fonts
    Q_PROPERTY(QStringList compareFamilies READ compareFamilies NOTIFY compareChanged)
    Q_PROPERTY(int compareCount READ compareCount NOTIFY compareChanged)

    Q_PROPERTY(QString libraryDir READ libraryDir NOTIFY settingsChanged)
    Q_PROPERTY(QString dataRoot READ dataRoot NOTIFY settingsChanged)
    Q_PROPERTY(QStringList extraDirs READ extraDirs NOTIFY settingsChanged)
    Q_PROPERTY(bool autoActivateImports READ autoActivateImports WRITE setAutoActivateImports NOTIFY settingsChanged)
    Q_PROPERTY(bool watchEnabled READ watchEnabled WRITE setWatchEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool onlineFontsEnabled READ onlineFontsEnabled WRITE setOnlineFontsEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool affinityEnabled READ affinityEnabled WRITE setAffinityEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool closeToTray READ closeToTray WRITE setCloseToTray NOTIFY settingsChanged)
    Q_PROPERTY(QString importMode READ importMode WRITE setImportMode NOTIFY settingsChanged)

    Q_PROPERTY(bool checkingUpdate READ checkingUpdate NOTIFY updateChanged)
    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY updateChanged)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY updateChanged)
    Q_PROPERTY(QString updateUrl READ updateUrl NOTIFY updateChanged)
    Q_PROPERTY(QString updateNotes READ updateNotes NOTIFY updateChanged)

    Q_PROPERTY(bool psRunning READ psRunning NOTIFY appsChanged)
    Q_PROPERTY(bool aiRunning READ aiRunning NOTIFY appsChanged)
    Q_PROPERTY(bool cdrRunning READ cdrRunning NOTIFY appsChanged)

    Q_PROPERTY(bool onlineLoading READ onlineLoading NOTIFY onlineChanged)
    Q_PROPERTY(int onlineTotalCount READ onlineTotalCount NOTIFY onlineChanged)
    Q_PROPERTY(QString onlineQuery READ onlineQuery WRITE setOnlineQuery NOTIFY onlineChanged)
    Q_PROPERTY(QString onlineCategory READ onlineCategory WRITE setOnlineCategory NOTIFY onlineChanged)
    Q_PROPERTY(QVariantList onlineFiltered READ onlineFiltered NOTIFY onlineChanged)

    // Phase 5: Local HTTP API & Duplicate Font Detection / Cleanup
    Q_PROPERTY(bool apiEnabled READ apiEnabled WRITE setApiEnabled NOTIFY apiChanged)
    Q_PROPERTY(bool apiRunning READ apiRunning NOTIFY apiChanged)
    Q_PROPERTY(int apiPort READ apiPort NOTIFY apiChanged)
    Q_PROPERTY(int apiRequestedPort READ apiRequestedPort NOTIFY apiChanged)
    Q_PROPERTY(QString apiToken READ apiToken NOTIFY apiChanged)
    Q_PROPERTY(QString apiBaseUrl READ apiBaseUrl NOTIFY apiChanged)
    Q_PROPERTY(QString apiJsonPath READ apiJsonPath NOTIFY apiChanged)
    Q_PROPERTY(bool apiDangerous READ apiDangerous WRITE setApiDangerous NOTIFY apiChanged)

    Q_PROPERTY(bool duplicateScanning READ duplicateScanning NOTIFY duplicatesChanged)
    Q_PROPERTY(QVariantList duplicateGroups READ duplicateGroups NOTIFY duplicatesChanged)
    Q_PROPERTY(int duplicateGroupCount READ duplicateGroupCount NOTIFY duplicatesChanged)
    Q_PROPERTY(int duplicateExtraFiles READ duplicateExtraFiles NOTIFY duplicatesChanged)
    Q_PROPERTY(double duplicateReclaimableMb READ duplicateReclaimableMb NOTIFY duplicatesChanged)
    Q_PROPERTY(bool systemDedupeBusy READ systemDedupeBusy NOTIFY duplicatesChanged)
    Q_PROPERTY(QVariantMap systemDedupeReport READ systemDedupeReport NOTIFY duplicatesChanged)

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

    QStringList compareFamilies() const { return m_compare; }
    int compareCount() const { return static_cast<int>(m_compare.size()); }

    QString libraryDir() const { return m_libraryDir; }
    QString dataRoot() const { return m_dataRoot; }
    QStringList extraDirs() const { return m_extraDirs; }
    bool autoActivateImports() const { return m_autoActivateImports; }
    void setAutoActivateImports(bool on);
    bool watchEnabled() const { return m_watchEnabled; }
    void setWatchEnabled(bool on);
    bool onlineFontsEnabled() const { return m_onlineFontsEnabled; }
    void setOnlineFontsEnabled(bool on);
    bool affinityEnabled() const { return m_affinityEnabled; }
    void setAffinityEnabled(bool on);
    bool closeToTray() const { return m_closeToTray; }
    void setCloseToTray(bool on);
    QString importMode() const { return m_importMode; }
    void setImportMode(const QString &mode);

    bool checkingUpdate() const { return m_checkingUpdate; }
    bool updateAvailable() const { return m_updateAvailable; }
    QString latestVersion() const { return m_latestVersion; }
    QString updateUrl() const { return m_updateUrl; }
    QString updateNotes() const { return m_updateNotes; }

    bool psRunning() const { return m_psRunning; }
    bool aiRunning() const { return m_aiRunning; }
    bool cdrRunning() const { return m_cdrRunning; }

    bool onlineLoading() const { return m_onlineLoading; }
    int onlineTotalCount() const { return static_cast<int>(m_onlineAll.size()); }
    QString onlineQuery() const { return m_onlineQuery; }
    void setOnlineQuery(const QString &q);
    QString onlineCategory() const { return m_onlineCategory; }
    void setOnlineCategory(const QString &cat);
    QVariantList onlineFiltered() const { return m_onlineFiltered; }

    // Phase 5 getters/setters
    bool apiEnabled() const { return m_apiEnabled; }
    void setApiEnabled(bool enabled);
    bool apiRunning() const { return m_apiRunning; }
    int apiPort() const { return m_apiPort; }
    int apiRequestedPort() const { return m_apiRequestedPort; }
    QString apiToken() const { return m_apiToken; }
    QString apiBaseUrl() const { return m_apiBaseUrl; }
    QString apiJsonPath() const { return m_apiJsonPath; }
    bool apiDangerous() const { return m_apiDangerous; }
    void setApiDangerous(bool dangerous);

    bool duplicateScanning() const { return m_duplicateScanning; }
    QVariantList duplicateGroups() const { return m_duplicateGroups; }
    int duplicateGroupCount() const { return static_cast<int>(m_duplicateGroups.size()); }
    int duplicateExtraFiles() const { return m_duplicateExtraFiles; }
    double duplicateReclaimableMb() const { return m_duplicateReclaimableMb; }
    bool systemDedupeBusy() const { return m_systemDedupeBusy; }
    QVariantMap systemDedupeReport() const { return m_systemDedupeReport; }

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

    // Phase 3: Compare, Settings, Export/Pack, Design Apps, Online Fonts
    Q_INVOKABLE bool isInCompare(const QString &familyName) const;
    Q_INVOKABLE void toggleCompare(const QString &familyName);
    Q_INVOKABLE void addSelectedToCompare();
    Q_INVOKABLE void clearCompare();

    Q_INVOKABLE void addExtraDir(const QString &dir);
    Q_INVOKABLE void removeExtraDir(const QString &dir);
    Q_INVOKABLE void exportFamilyZip(const QString &familyName, const QString &destZip);
    Q_INVOKABLE void exportLibraryPack(const QString &destPath);
    Q_INVOKABLE void importLibraryPack(const QString &srcPath);
    Q_INVOKABLE void applyFaceToApp(const QString &faceId, const QString &targetApp);

    Q_INVOKABLE void fetchOnlineCatalogue(bool force = false);
    Q_INVOKABLE void installOnlineFamily(const QString &id);
    Q_INVOKABLE void checkForUpdate(bool force = true);

    // Phase 5: Local HTTP API & Duplicate Detection / Cleanup
    Q_INVOKABLE void refreshApiStatus();
    Q_INVOKABLE void setApiPort(int port);
    Q_INVOKABLE void resetApiToken();
    Q_INVOKABLE void scanDuplicates();
    Q_INVOKABLE void trashDuplicatePaths(const QStringList &paths);
    Q_INVOKABLE void runSystemDedupe(bool dryRun);
    Q_INVOKABLE void restoreSystemDeduped();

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
    void compareChanged();
    void settingsChanged();
    void appsChanged();
    void onlineChanged();
    void updateChanged();
    void apiChanged();
    void duplicatesChanged();
    void detailMutated(const QString &familyName);
    void toast(const QString &message, const QString &kind);
    void errorMessage(const QString &message);

private:
    void applyFilterNow();
    void refreshSidebarLists();
    void refreshSettings();
    void applyApiStatus(const ApiStatusDto &st);
    void rebuildOnlineFiltered();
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
    QStringList m_compare;

    QString m_libraryDir;
    QString m_dataRoot;
    QStringList m_extraDirs;
    bool m_autoActivateImports = false;
    bool m_watchEnabled = false;
    bool m_onlineFontsEnabled = false;
    bool m_affinityEnabled = false;
    bool m_closeToTray = false;
    QString m_importMode = QStringLiteral("copy");

    bool m_checkingUpdate = false;
    bool m_updateAvailable = false;
    QString m_latestVersion;
    QString m_updateUrl;
    QString m_updateNotes;

    bool m_psRunning = false;
    bool m_aiRunning = false;
    bool m_cdrRunning = false;

    bool m_onlineLoading = false;
    QString m_onlineQuery;
    QString m_onlineCategory;
    QVariantList m_onlineAll;
    QVariantList m_onlineFiltered;

    // Phase 5 state
    bool m_apiEnabled = false;
    bool m_apiRunning = false;
    int m_apiPort = 0;
    int m_apiRequestedPort = 0;
    QString m_apiToken;
    QString m_apiBaseUrl;
    QString m_apiJsonPath;
    bool m_apiDangerous = false;

    bool m_duplicateScanning = false;
    QVariantList m_duplicateGroups;
    int m_duplicateExtraFiles = 0;
    double m_duplicateReclaimableMb = 0.0;
    bool m_systemDedupeBusy = false;
    QVariantMap m_systemDedupeReport;
};

} // namespace zfm
