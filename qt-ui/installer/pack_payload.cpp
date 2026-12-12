#include "sfx_format.h"

#include <algorithm>
#include <cstdio>
#include <filesystem>
#include <iostream>
#include <set>
#include <string>
#include <vector>

namespace fs = std::filesystem;

namespace {

std::string toUtf8(const std::wstring &w) {
    if (w.empty()) return {};
    int n = ::WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), nullptr, 0, nullptr, nullptr);
    std::string s(static_cast<size_t>(n), '\0');
    ::WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), s.data(), n, nullptr, nullptr);
    return s;
}

bool shouldSkipTopDir(const std::wstring &name) {
    std::wstring lo = name;
    std::transform(lo.begin(), lo.end(), lo.begin(), ::towlower);
    return lo == L"data" || lo == L"字体库" || lo == L"plugins";
}

bool shouldSkipFile(const fs::path &p) {
    std::wstring ext = p.extension().wstring();
    std::transform(ext.begin(), ext.end(), ext.begin(), ::towlower);
    if (ext == L".pdb" || ext == L".log" || ext == L".lib" || ext == L".exp") return true;
    std::wstring fn = p.filename().wstring();
    std::transform(fn.begin(), fn.end(), fn.begin(), ::towlower);
    return fn == L"uninstall.exe";
}

void appendBytes(std::vector<uint8_t> &buf, const void *src, size_t len) {
    const auto *p = static_cast<const uint8_t *>(src);
    buf.insert(buf.end(), p, p + len);
}

bool flushBlock(COMPRESSOR_HANDLE comp, std::vector<uint8_t> &raw, std::ofstream &out, uint32_t &blockCount, uint64_t &compTotal) {
    if (raw.empty()) return true;
    SIZE_T compCap = 0;
    ::Compress(comp, raw.data(), raw.size(), nullptr, 0, &compCap);
    if (compCap == 0) compCap = raw.size() + 65536;
    std::vector<uint8_t> compBuf(compCap);
    SIZE_T compLen = 0;
    if (!::Compress(comp, raw.data(), raw.size(), compBuf.data(), compBuf.size(), &compLen)) {
        std::cerr << "Compress() failed, GetLastError=" << ::GetLastError() << "\n";
        return false;
    }
    zfm_sfx::BlockHeader bh{static_cast<uint32_t>(raw.size()), static_cast<uint32_t>(compLen)};
    out.write(reinterpret_cast<const char *>(&bh), sizeof(bh));
    out.write(reinterpret_cast<const char *>(compBuf.data()), static_cast<std::streamsize>(compLen));
    ++blockCount;
    compTotal += sizeof(bh) + compLen;
    raw.clear();
    return static_cast<bool>(out);
}

} // namespace

int wmain(int argc, wchar_t *argv[]) {
    if (argc < 4) {
        std::wcerr << L"Usage: pack_payload.exe <stub.exe> <source_dir> <output_setup.exe>\n";
        return 1;
    }
    const fs::path stubPath = argv[1];
    const fs::path srcDir = argv[2];
    const fs::path outPath = argv[3];

    if (!fs::is_regular_file(stubPath)) { std::wcerr << L"Missing stub: " << stubPath.wstring() << L"\n"; return 1; }
    if (!fs::is_directory(srcDir)) { std::wcerr << L"Missing srcDir: " << srcDir.wstring() << L"\n"; return 1; }

    struct Entry { fs::path absPath; std::string relUtf8; uint64_t size; };
    std::vector<Entry> files;
    uint64_t totalRawFiles = 0;

    for (auto it = fs::recursive_directory_iterator(srcDir); it != fs::recursive_directory_iterator(); ++it) {
        const fs::path rel = fs::relative(it->path(), srcDir);
        const std::wstring top = rel.begin()->wstring();
        if (it->is_directory()) {
            if (shouldSkipTopDir(top)) it.disable_recursion_pending();
            continue;
        }
        if (!it->is_regular_file() || shouldSkipFile(it->path())) continue;
        std::wstring relW = rel.wstring();
        std::replace(relW.begin(), relW.end(), L'\\', L'/');
        const uint64_t sz = it->file_size();
        files.push_back({it->path(), toUtf8(relW), sz});
        totalRawFiles += sz;
    }
    std::sort(files.begin(), files.end(), [](const Entry &a, const Entry &b) { return a.relUtf8 < b.relUtf8; });

    if (!outPath.parent_path().empty()) {
        fs::create_directories(outPath.parent_path());
    }
    std::ofstream out(outPath, std::ios::binary | std::ios::trunc);
    if (!out) { std::wcerr << L"Cannot create output: " << outPath.wstring() << L"\n"; return 1; }

    // 1. Copy stub executable bytes
    {
        std::ifstream stub(stubPath, std::ios::binary);
        out << stub.rdbuf();
        if (!out) return 1;
    }
    const uint64_t payloadOffset = static_cast<uint64_t>(out.tellp());

    // 2. Reserve PackHeader (updated after compressing all blocks)
    zfm_sfx::PackHeader ph{};
    std::memcpy(ph.magic, zfm_sfx::kPackMagic, 8);
    ph.fileCount = static_cast<uint32_t>(files.size());
    ph.totalRawBytes = totalRawFiles;
    ph.blockCount = 0;
    out.write(reinterpret_cast<const char *>(&ph), sizeof(ph));

    COMPRESSOR_HANDLE comp = nullptr;
    if (!::CreateCompressor(COMPRESS_ALGORITHM_LZMS, nullptr, &comp)) {
        std::cerr << "CreateCompressor(LZMS) failed: " << ::GetLastError() << "\n";
        return 1;
    }

    std::vector<uint8_t> rawBuf;
    rawBuf.reserve(zfm_sfx::kBlockRawSize + 65536);
    uint32_t blockCount = 0;
    uint64_t compBytes = sizeof(ph);

    auto pushStream = [&](const void *data, size_t len) -> bool {
        const auto *p = static_cast<const uint8_t *>(data);
        size_t rem = len;
        while (rem > 0) {
            const size_t space = zfm_sfx::kBlockRawSize - rawBuf.size();
            const size_t take = rem < space ? rem : space;
            appendBytes(rawBuf, p, take);
            p += take;
            rem -= take;
            if (rawBuf.size() >= zfm_sfx::kBlockRawSize) {
                if (!flushBlock(comp, rawBuf, out, blockCount, compBytes)) return false;
            }
        }
        return true;
    };

    std::vector<uint8_t> ioChunk(256 * 1024);
    for (const auto &e : files) {
        const uint32_t pathLen = static_cast<uint32_t>(e.relUtf8.size());
        if (!pushStream(&pathLen, sizeof(pathLen))) return 1;
        if (!pushStream(e.relUtf8.data(), e.relUtf8.size())) return 1;
        if (!pushStream(&e.size, sizeof(e.size))) return 1;

        std::ifstream fin(e.absPath, std::ios::binary);
        if (!fin) { std::wcerr << L"Read failed: " << e.absPath.wstring() << L"\n"; return 1; }
        uint64_t left = e.size;
        while (left > 0) {
            const size_t want = static_cast<size_t>(left < ioChunk.size() ? left : ioChunk.size());
            fin.read(reinterpret_cast<char *>(ioChunk.data()), static_cast<std::streamsize>(want));
            const size_t got = static_cast<size_t>(fin.gcount());
            if (got != want) { std::wcerr << L"Short read: " << e.absPath.wstring() << L"\n"; return 1; }
            if (!pushStream(ioChunk.data(), got)) return 1;
            left -= got;
        }
    }
    if (!flushBlock(comp, rawBuf, out, blockCount, compBytes)) return 1;
    ::CloseCompressor(comp);

    // 3. Patch PackHeader.blockCount
    ph.blockCount = blockCount;
    out.seekp(static_cast<std::streamoff>(payloadOffset), std::ios::beg);
    out.write(reinterpret_cast<const char *>(&ph), sizeof(ph));
    if (!out) { std::wcerr << L"Failed writing PackHeader\n"; return 1; }

    // 4. Write SFX trailer at EOF
    out.seekp(0, std::ios::end);
    zfm_sfx::SfxTrailer tr{};
    tr.payloadOffset = payloadOffset;
    tr.payloadSize = compBytes;
    std::memcpy(tr.magic, zfm_sfx::kTrailerMagic, 8);
    out.write(reinterpret_cast<const char *>(&tr), sizeof(tr));
    out.flush();
    if (!out) { std::wcerr << L"Failed writing SFX trailer\n"; return 1; }
    out.close();

    const double rawMb = static_cast<double>(totalRawFiles) / (1024.0 * 1024.0);
    const double finalMb = static_cast<double>(payloadOffset + compBytes + sizeof(tr)) / (1024.0 * 1024.0);
    std::printf("Packed %u files (%.2f MB raw -> %.2f MB single-exe LZMS, %u blocks)\n",
                ph.fileCount, rawMb, finalMb, blockCount);
    return 0;
}
