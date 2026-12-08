#include "FontFamilyModel.h"

namespace zfm {

namespace {
QString toQString(const rust::String &s) {
    return QString::fromUtf8(s.data(), static_cast<qsizetype>(s.size()));
}
} // namespace

FontFamilyModel::FontFamilyModel(const FontManagerCore *core, QObject *parent)
    : QAbstractListModel(parent), m_core(core) {}

int FontFamilyModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid() || !m_core) {
        return 0;
    }
    return m_cachedCount;
}

QVariant FontFamilyModel::data(const QModelIndex &index, int role) const {
    if (!m_core || !index.isValid()) {
        return {};
    }
    const int row = index.row();
    if (row < 0 || row >= m_cachedCount) {
        return {};
    }

    const FamilyRowDto item = get_family_row(*m_core, static_cast<uint32_t>(row));
    switch (role) {
    case NameRole:
        return toQString(item.name);
    case DisplayNameRole:
        return toQString(item.display_name);
    case ClassificationRole:
        return toQString(item.classification);
    case FormatRole:
        return toQString(item.format);
    case CopyrightClassRole:
        return toQString(item.copyright_class);
    case SourceRole:
        return toQString(item.source);
    case FaceCountRole:
        return static_cast<int>(item.face_count);
    case ActiveCountRole:
        return static_cast<int>(item.active_count);
    case AllActiveRole:
        return item.all_active;
    case AnyActiveRole:
        return item.any_active;
    case FavoriteRole:
        return item.favorite;
    case RatingRole:
        return static_cast<int>(item.rating);
    case IsVariableRole:
        return item.is_variable;
    case PrimaryFaceIdRole:
        return toQString(item.primary_face_id);
    case PrimaryPathRole:
        return toQString(item.primary_path);
    case PrimaryFaceIndexRole:
        return static_cast<int>(item.primary_face_index);
    case TagsRole: {
        QStringList tags;
        tags.reserve(static_cast<qsizetype>(item.tags.size()));
        for (const auto &t : item.tags) {
            tags.push_back(toQString(t));
        }
        return tags;
    }
    case SessionActiveRole:
        return item.session_active;
    case HasConflictRole:
        return item.has_conflict;
    case BrokenFacesRole:
        return static_cast<int>(item.broken_faces);
    case TotalSizeRole:
        return static_cast<qulonglong>(item.total_size);
    case GlyphCountRole:
        return static_cast<int>(item.glyph_count);
    case CopyrightExpiredRole:
        return item.copyright_expired;
    default:
        return {};
    }
}

QHash<int, QByteArray> FontFamilyModel::roleNames() const {
    return {
        {NameRole, "familyName"},
        {DisplayNameRole, "displayName"},
        {ClassificationRole, "classification"},
        {FormatRole, "format"},
        {CopyrightClassRole, "copyrightClass"},
        {SourceRole, "source"},
        {FaceCountRole, "faceCount"},
        {ActiveCountRole, "activeCount"},
        {AllActiveRole, "allActive"},
        {AnyActiveRole, "anyActive"},
        {FavoriteRole, "favorite"},
        {RatingRole, "rating"},
        {IsVariableRole, "isVariable"},
        {PrimaryFaceIdRole, "primaryFaceId"},
        {PrimaryPathRole, "primaryPath"},
        {PrimaryFaceIndexRole, "primaryFaceIndex"},
        {TagsRole, "tags"},
        {SessionActiveRole, "sessionActive"},
        {HasConflictRole, "hasConflict"},
        {BrokenFacesRole, "brokenFaces"},
        {TotalSizeRole, "totalSize"},
        {GlyphCountRole, "glyphCount"},
        {CopyrightExpiredRole, "copyrightExpired"},
    };
}

void FontFamilyModel::reload() {
    beginResetModel();
    m_cachedCount = m_core ? static_cast<int>(filtered_family_count(*m_core)) : 0;
    endResetModel();
    emit countChanged();
}

void FontFamilyModel::notifyFamilyMutated(const QString &familyName) {
    if (!m_core || m_cachedCount <= 0) {
        return;
    }
    for (int i = 0; i < m_cachedCount; ++i) {
        const FamilyRowDto row = get_family_row(*m_core, static_cast<uint32_t>(i));
        if (toQString(row.name) == familyName) {
            const QModelIndex idx = index(i, 0);
            emit dataChanged(idx, idx);
            return;
        }
    }
}

QStringList FontFamilyModel::allFilteredNames() const {
    QStringList out;
    if (!m_core || m_cachedCount <= 0) {
        return out;
    }
    out.reserve(m_cachedCount);
    for (int i = 0; i < m_cachedCount; ++i) {
        const FamilyRowDto row = get_family_row(*m_core, static_cast<uint32_t>(i));
        out.push_back(toQString(row.name));
    }
    return out;
}

QStringList FontFamilyModel::rangeNames(const QString &fromFamily, const QString &toFamily) const {
    QStringList all = allFilteredNames();
    const int a = all.indexOf(fromFamily);
    const int b = all.indexOf(toFamily);
    if (a < 0 || b < 0) {
        return toFamily.isEmpty() ? QStringList{} : QStringList{toFamily};
    }
    const int lo = qMin(a, b);
    const int hi = qMax(a, b);
    return all.mid(lo, hi - lo + 1);
}

} // namespace zfm
