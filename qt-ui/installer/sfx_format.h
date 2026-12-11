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
    if (outTrailer.payloadOffset + outTrailer.payloadSize + sizeof(SfxTrailer) != fileSizeOut) return false;
    return true;
}

class BlockStreamReader {
public:
    BlockStreamReader(HANDLE hFile, uint64_t payloadOffset, uint32_t blockCount)
        : m_file(hFile), m_blocksRemaining(blockCount) {
        LARGE_INTEGER pos{};
        pos.QuadPart = static_cast<LONGLONG>(payloadOffset + sizeof(PackHeader));
        ::SetFilePointerEx(m_file, pos, nullptr, FILE_BEGIN);
        ::CreateDecompressor(COMPRESS_ALGORITHM_LZMS, nullptr, &m_decompressor);
    }

    ~BlockStreamReader() {
        if (m_decompressor) ::CloseDecompressor(m_decompressor);
    }

    bool valid() const { return m_decompressor != nullptr; }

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
        if (m_blocksRemaining == 0 || !m_decompressor) return false;
        BlockHeader bh{};
        DWORD got = 0;
        if (!::ReadFile(m_file, &bh, sizeof(bh), &got, nullptr) || got != sizeof(bh)) return false;
        std::vector<uint8_t> comp(bh.compLen);
        size_t readTotal = 0;
        while (readTotal < bh.compLen) {
            DWORD chunk = 0;
            if (!::ReadFile(m_file, comp.data() + readTotal, bh.compLen - static_cast<DWORD>(readTotal), &chunk, nullptr) || chunk == 0) {
                return false;
            }
            readTotal += chunk;
        }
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
    uint32_t m_blocksRemaining = 0;
    std::vector<uint8_t> m_buf;
    size_t m_pos = 0;
};

} // namespace zfm_sfx
