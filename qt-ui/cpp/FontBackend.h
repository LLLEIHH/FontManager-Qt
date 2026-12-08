#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>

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
    Q_PROPERTY(int totalFamilies READ totalFamilies NOTIFY statsChanged)
    Q_PROPERTY(int filteredFamilies READ filteredFamilies NOTIFY statsChanged)
    Q_PROPERTY(int totalFaces READ totalFaces NOTIFY statsChanged)
    Q_PROPERTY(int activeFamilies READ activeFamilies NOTIFY statsChanged)
    Q_PROPERTY(int favoriteFamilies READ favoriteFamilies NOTIFY statsChanged)
    Q_PROPERTY(double cacheMegabytes READ cacheMegabytes NOTIFY statsChanged)
    Q_PROPERTY(double cacheLimitMegabytes READ cacheLimitMegabytes NOTIFY statsChanged)
    Q_PROPERTY(double rssMegabytes READ rssMegabytes NOTIFY statsChanged)
    Q_PROPERTY(double uiScalePref READ uiScalePref WRITE setUiScalePref NOTIFY uiScalePrefChanged)
    Q_PROPERTY(QString themePref READ themePref WRITE setThemePref NOTIFY themePrefChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY filterChanged)
    Q_PROPERTY(QString navMode READ navMode WRITE setNavMode NOTIFY filterChanged)
    Q_PROPERTY(QString classificationFilter READ classificationFilter WRITE setClassificationFilter NOTIFY filterChanged)
    Q_PROPERTY(QString sortBy READ sortBy WRITE setSortBy NOTIFY filterChanged)
    Q_PROPERTY(QVariantList tagList READ tagList NOTIFY sidebarChanged)
    Q_PROPERTY(QVariantList collectionList READ collectionList NOTIFY sidebarChanged)
    Q_PROPERTY(FontFamilyModel *familyModel READ familyModel CONSTANT)

public:
    explicit FontBackend(QObject *parent = nullptr);
    ~FontBackend() override = default;

    const FontManagerCore *corePtr() const { return m_core.operator->(); }

    QString version() const;
    bool scanning() const { return m_scanning; }
    int totalFamilies() const { return m_totalFamilies; }
    int filteredFamilies() const { return m_filteredFamilies; }
    int totalFaces() const { return m_totalFaces; }
    int activeFamilies() const { return m_activeFamilies; }
    int favoriteFamilies() const { return m_favoriteFamilies; }
    double cacheMegabytes() const { return m_cacheMb; }
    double cacheLimitMegabytes() const { return m_cacheLimitMb; }
    double rssMegabytes() const { return m_rssMb; }

    double uiScalePref() const { return m_uiScalePref; }
    void setUiScalePref(double scale);

    QString themePref() const { return m_themePref; }
    void setThemePref(const QString &theme);

    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &q);

    QString navMode() const { return m_navMode; }
    void setNavMode(const QString &mode);

    QString classificationFilter() const { return m_classification; }
    void setClassificationFilter(const QString &cls);

    QString sortBy() const { return m_sortBy; }
    void setSortBy(const QString &sort);

    QVariantList tagList() const { return m_tags; }
    QVariantList collectionList() const { return m_collections; }
    FontFamilyModel *familyModel() { return &m_familyModel; }

    Q_INVOKABLE void startScan();
    Q_INVOKABLE void toggleFamilyActive(const QString &familyName, bool active);
    Q_INVOKABLE void toggleFavorite(const QString &familyName, bool favorite);
    Q_INVOKABLE QVariantList familyFaces(const QString &familyName) const;
    Q_INVOKABLE QVariantList faceCharset(const QString &faceId, int maxCount = 512) const;
    Q_INVOKABLE void clearPreviewCache();
    Q_INVOKABLE void setPreviewCacheLimitMb(int mb);
    Q_INVOKABLE void refreshStats();

signals:
    void scanningChanged();
    void statsChanged();
    void uiScalePrefChanged();
    void themePrefChanged();
    void filterChanged();
    void sidebarChanged();
    void errorMessage(const QString &message);

private:
    void applyFilterNow();
    void refreshSidebarLists();

    rust::Box<FontManagerCore> m_core;
    FontFamilyModel m_familyModel;
    QTimer m_statsTimer;

    bool m_scanning = false;
    int m_totalFamilies = 0;
    int m_filteredFamilies = 0;
    int m_totalFaces = 0;
    int m_activeFamilies = 0;
    int m_favoriteFamilies = 0;
    double m_cacheMb = 0.0;
    double m_cacheLimitMb = 48.0;
    double m_rssMb = 0.0;

    double m_uiScalePref = 0.0; // 0.0 = Auto
    QString m_themePref = QStringLiteral("dark");
    QString m_searchQuery;
    QString m_navMode = QStringLiteral("all");
    QString m_classification;
    QString m_sortBy = QStringLiteral("name");
    QVariantList m_tags;
    QVariantList m_collections;
};

} // namespace zfm
