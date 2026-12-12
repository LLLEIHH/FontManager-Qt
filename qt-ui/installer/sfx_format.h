#pragma once

#include <windows.h>
#include <compressapi.h>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <functional>
#include <string>
#include <vector>

namespace zfm_sfx {

constexpr char kPackMagic[8] = {'Z', 'F', 'M', 'P', 'A', 'K', '0', '2'};
constexpr char kTrailerMagic[8] = {'Z', 'F', 'M', 'S', 'F', 'X', '0', '1'};
constexpr uint32_t kBlockRawSize = 4u * 1024u * 1024u; // 4 MiB LZMS chunks

#pragma pack(push, 1)
struct SfxTrailer {
    uint64_t payloadOffset;
    uint64_t payloadSize;
    char magic[8];
};

struct PackHeader {
    char magic[8];
    uint32_t fileCount;
    uint64_t totalRawBytes;
    uint32_t blockCount;
};

struct BlockHeader {
    uint32_t rawLen;
    uint32_t compLen;
};
#pragma pack(pop)

inline bool readTrailer(HANDLE hFile, SfxTrailer &outTrailer, uint64_t &fileSizeOut) {
    LARGE_INTEGER li{};
    if (!::GetFileSizeEx(hFile, &li) || li.QuadPart < static_cast<LONGLONG>(sizeof(SfxTrailer))) {
        return false;
    }
    fileSizeOut = static_cast<uint64_t>(li.QuadPart);
    LARGE_INTEGER pos{};
    pos.QuadPart = li.QuadPart - static_cast<LONGLONG>(sizeof(SfxTrailer));
    if (!::SetFilePointerEx(hFile, pos, nullptr, FILE_BEGIN)) return false;
    DWORD got = 0;
    if (!::ReadFile(hFile, &outTrailer, sizeof(SfxTrailer), &got, nullptr) || got != sizeof(SfxTrailer)) {
        return false;
    }
    if (std::memcmp(outTrailer.magic, kTrailerMagic, 8) != 0) return false;
    const uint64_t avail = fileSizeOut - sizeof(SfxTrailer);
    if (outTrailer.payloadOffset > avail) return false;
    if (outTrailer.payloadSize != avail - outTrailer.payloadOffset) return false;
    if (outTrailer.payloadSize < sizeof(PackHeader)) return false;
    if (outTrailer.payloadOffset > static_cast<uint64_t>(INT64_MAX) - sizeof(PackHeader)) return false;
    return true;
}

class BlockStreamReader {
public:
    BlockStreamReader(HANDLE hFile, uint64_t payloadOffset, uint64_t payloadSize, uint32_t blockCount)
        : m_file(hFile),
          m_blocksRemaining(blockCount),
          m_payloadRemaining(payloadSize >= sizeof(PackHeader) ? payloadSize - sizeof(PackHeader) : 0) {
        if (payloadSize < sizeof(PackHeader) || payloadOffset > static_cast<uint64_t>(INT64_MAX) - sizeof(PackHeader)) {
            return;
        }
        LARGE_INTEGER pos{};
        pos.QuadPart = static_cast<LONGLONG>(payloadOffset + sizeof(PackHeader));
        if (!::SetFilePointerEx(m_file, pos, nullptr, FILE_BEGIN)) return;
        if (::CreateDecompressor(COMPRESS_ALGORITHM_LZMS, nullptr, &m_decompressor)) {
            m_valid = (m_decompressor != nullptr);
        }
    }

    BlockStreamReader(const BlockStreamReader &) = delete;
    BlockStreamReader &operator=(const BlockStreamReader &) = delete;

    ~BlockStreamReader() {
        if (m_decompressor) ::CloseDecompressor(m_decompressor);
    }

    bool valid() const { return m_valid && m_decompressor != nullptr; }

    bool readExact(void *dst, size_t len) {
        auto *out = static_cast<uint8_t *>(dst);
        size_t need = len;
        while (need > 0) {
            if (m_pos >= m_buf.size()) {
                if (!loadNextBlock()) return false;
            }
            const size_t avail = m_buf.size() - m_pos;
            const size_t take = avail < need ? avail : need;
            std::memcpy(out, m_buf.data() + m_pos, take);
            m_pos += take;
            out += take;
            need -= take;
        }
        return true;
    }

private:
    bool loadNextBlock() {
        if (!m_valid || m_blocksRemaining == 0 || !m_decompressor) return false;
        if (m_payloadRemaining < sizeof(BlockHeader)) return false;
        BlockHeader bh{};
        DWORD got = 0;
        if (!::ReadFile(m_file, &bh, sizeof(bh), &got, nullptr) || got != sizeof(bh)) return false;
        m_payloadRemaining -= sizeof(bh);
        constexpr uint32_t kMaxCompBlock = kBlockRawSize * 2u;
        if (bh.rawLen == 0 || bh.rawLen > kBlockRawSize) return false;
        if (bh.compLen == 0 || bh.compLen > kMaxCompBlock || bh.compLen > m_payloadRemaining) return false;
        std::vector<uint8_t> comp(bh.compLen);
        size_t readTotal = 0;
        while (readTotal < bh.compLen) {
            DWORD chunk = 0;
            if (!::ReadFile(m_file, comp.data() + readTotal, bh.compLen - static_cast<DWORD>(readTotal), &chunk, nullptr) || chunk == 0) {
                return false;
            }
            readTotal += chunk;
        }
        m_payloadRemaining -= bh.compLen;
        m_buf.resize(bh.rawLen);
        SIZE_T outLen = 0;
        if (!::Decompress(m_decompressor, comp.data(), comp.size(), m_buf.data(), m_buf.size(), &outLen) || outLen != bh.rawLen) {
            return false;
        }
        m_pos = 0;
        --m_blocksRemaining;
        return true;
    }

    HANDLE m_file = INVALID_HANDLE_VALUE;
    DECOMPRESSOR_HANDLE m_decompressor = nullptr;
    bool m_valid = false;
    uint32_t m_blocksRemaining = 0;
    uint64_t m_payloadRemaining = 0;
    std::vector<uint8_t> m_buf;
    size_t m_pos = 0;
};

} // namespace zfm_sfx
