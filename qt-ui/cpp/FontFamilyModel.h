#pragma once

#include <QAbstractListModel>
#include <QStringList>
#include <unordered_map>

#include "fontmanager-ffi/src/lib.rs.h"

namespace zfm {

/**
 * Zero-copy virtualized QAbstractListModel over Rust's filtered family index.
 *
 * QML GridView/ListView only materializes delegates for visible rows, querying
 * `data()` on demand directly from Rust memory without duplicating thousands
 * of family JSON objects in the UI layer.
 */
class FontFamilyModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        DisplayNameRole,
        ClassificationRole,
        FormatRole,
        CopyrightClassRole,
        SourceRole,
        FaceCountRole,
        PresetCountRole,
        ActiveCountRole,
        AllActiveRole,
        AnyActiveRole,
        FavoriteRole,
        RatingRole,
        IsVariableRole,
        PrimaryFaceIdRole,
        PrimaryPathRole,
        PrimaryFaceIndexRole,
        TagsRole,
        SessionActiveRole,
        HasConflictRole,
        BrokenFacesRole,
        TotalSizeRole,
        GlyphCountRole,
        CopyrightExpiredRole,
    };

    explicit FontFamilyModel(const FontManagerCore *core, QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    void reload();
    void refreshInPlace();
    void notifyFamilyMutated(const QString &familyName);
    Q_INVOKABLE QStringList allFilteredNames() const;
    Q_INVOKABLE QStringList rangeNames(const QString &fromFamily, const QString &toFamily) const;

signals:
    void countChanged();

private:
    const FamilyRowDto *cachedRow(int row) const;

    const FontManagerCore *m_core;
    int m_cachedCount = 0;
    mutable uint64_t m_cachedGen = 0;
    mutable std::unordered_map<int, FamilyRowDto> m_rowCache;
};

} // namespace zfm
