#include "FontFamilyModel.h"
#include <cstdlib>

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

const FamilyRowDto *FontFamilyModel::cachedRow(int row) const {
    const uint64_t liveGen = index_generation(*m_core);
    if (liveGen != m_cachedGen) {
        m_rowCache.clear();
        m_cachedGen = liveGen;
    }
    auto it = m_rowCache.find(row);
    if (it != m_rowCache.end()) {
        return &it->second;
    }
    // Bound cache size cleanly by evicting far-away rows instead of clearing the visible window.
    if (m_rowCache.size() > 512) {
        for (auto it = m_rowCache.begin(); it != m_rowCache.end(); ) {
            if (std::abs(it->first - row) > 192) it = m_rowCache.erase(it);
            else ++it;
        }
        if (m_rowCache.size() > 512) {
            m_rowCache.clear();
        }
    }
    const int liveCount = qMin(m_cachedCount, static_cast<int>(filtered_family_count(*m_core)));
    const int chunkStart = (row / 32) * 32;
    const int chunkCount = qMin(32, liveCount - chunkStart);
    if (chunkCount <= 0) {
        return nullptr;
    }
    auto batch = get_family_rows_range(
        *m_core, static_cast<uint32_t>(chunkStart), static_cast<uint32_t>(chunkCount));
    const uint64_t afterGen = index_generation(*m_core);
    if (afterGen != liveGen) {
        m_rowCache.clear();
        m_cachedGen = afterGen;
        return nullptr;
    }
    for (size_t i = 0; i < batch.size(); ++i) {
        m_rowCache.insert_or_assign(chunkStart + static_cast<int>(i), std::move(batch[i]));
    }
    auto found = m_rowCache.find(row);
    return found != m_rowCache.end() ? &found->second : nullptr;
}

QVariant FontFamilyModel::data(const QModelIndex &index, int role) const {
    if (!m_core || !index.isValid()) {
        return {};
    }
    const int row = index.row();
    if (row < 0 || row >= m_cachedCount) {
        return {};
    }

    const FamilyRowDto *ptr = cachedRow(row);
    if (!ptr) {
        return {};
    }
    const FamilyRowDto &item = *ptr;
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
    case PresetCountRole:
        return static_cast<int>(item.preset_count);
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
        {PresetCountRole, "presetCount"},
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
    m_rowCache.clear();
    if (m_core) {
        m_cachedGen = index_generation(*m_core);
        m_cachedCount = static_cast<int>(filtered_family_count(*m_core));
    } else {
        m_cachedGen = 0;
        m_cachedCount = 0;
    }
    endResetModel();
    emit countChanged();
}

void FontFamilyModel::refreshInPlace() {
    if (!m_core || m_cachedCount <= 0) {
        return;
    }
    const int liveCount = static_cast<int>(filtered_family_count(*m_core));
    if (liveCount != m_cachedCount) {
        reload();
        return;
    }
    m_rowCache.clear();
    m_cachedGen = index_generation(*m_core);
    emit dataChanged(index(0, 0), index(m_cachedCount - 1, 0));
}

void FontFamilyModel::notifyFamilyMutated(const QString &familyName) {
    if (!m_core || m_cachedCount <= 0) {
        return;
    }
    const std::string utf8 = familyName.toStdString();
    const int row = find_filtered_family_row(*m_core, rust::Str(utf8.data(), utf8.size()));
    if (row >= 0 && row < m_cachedCount) {
        m_rowCache.erase(row);
        const QModelIndex idx = index(row, 0);
        emit dataChanged(idx, idx);
    }
}

QStringList FontFamilyModel::allFilteredNames() const {
    QStringList out;
    if (!m_core || m_cachedCount <= 0) {
        return out;
    }
    const auto names = filtered_family_names(*m_core);
    out.reserve(static_cast<qsizetype>(names.size()));
    for (const auto &n : names) {
        out.push_back(toQString(n));
    }
    return out;
}

QStringList FontFamilyModel::rangeNames(const QString &fromFamily, const QString &toFamily) const {
    QStringList out;
    if (!m_core || m_cachedCount <= 0) {
        return out;
    }
    const std::string fromUtf8 = fromFamily.toStdString();
    const std::string toUtf8 = toFamily.toStdString();
    const auto names = filtered_family_range(
        *m_core,
        rust::Str(fromUtf8.data(), fromUtf8.size()),
        rust::Str(toUtf8.data(), toUtf8.size()));
    out.reserve(static_cast<qsizetype>(names.size()));
    for (const auto &n : names) {
        out.push_back(toQString(n));
    }
    return out;
}

} // namespace zfm
