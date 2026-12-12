#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include <windows.h>
#include <windowsx.h>
#include <dwmapi.h>
#include <gdiplus.h>
#include <objbase.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <tlhelp32.h>

#include "sfx_format.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace fs = std::filesystem;

namespace {

#ifndef ZFM_VERSION_STR
#define ZFM_VERSION_STR "1.0.4"
#endif
#define ZFM_WIDEN2(x) L##x
#define ZFM_WIDEN(x) ZFM_WIDEN2(x)

constexpr wchar_t kAppName[] = L"FontManager";
constexpr wchar_t kVersion[] = ZFM_WIDEN(ZFM_VERSION_STR);
constexpr wchar_t kPublisher[] = L"LLLEIHH (based on IIEOzo)";
constexpr wchar_t kExeName[] = L"FontManagerQt.exe";
constexpr wchar_t kUninstallRegKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\FontManager";
constexpr wchar_t kRunRegKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValueName[] = L"FontManagerQt";
constexpr wchar_t kWindowClass[] = L"FontManagerCustomSetupWindow";

constexpr UINT WM_APP_PROGRESS = WM_APP + 10;
constexpr UINT WM_APP_DONE = WM_APP + 11;

constexpr int kWinDipW = 700;
constexpr int kWinDipH = 452;

enum class Mode { Install, Uninstall };
enum class Page { Config, Working, Done, Error };

enum class HitId {
    None,
    MinBtn,
    CloseBtn,
    BrowseBtn,
    KillBtn,
    ChkDesktop,
    ChkStartMenu,
    ChkAutostart,
    ChkLaunch,
    ChkPurgeData,
    PrimaryBtn,
    SecondaryBtn,
};

struct Palette {
    bool dark = false;
    Gdiplus::Color railBg;
    Gdiplus::Color panelBg;
    Gdiplus::Color divider;
    Gdiplus::Color cardBg;
    Gdiplus::Color cardBorder;
    Gdiplus::Color inputBg;
    Gdiplus::Color inputBorder;
    Gdiplus::Color textPrimary;
    Gdiplus::Color textSecondary;
    Gdiplus::Color textTertiary;
    Gdiplus::Color primaryBg;
    Gdiplus::Color primaryHover;
    Gdiplus::Color primaryText;
    Gdiplus::Color secondaryBg;
    Gdiplus::Color secondaryHover;
    Gdiplus::Color secondaryBorder;
    Gdiplus::Color accentGreen;
    Gdiplus::Color greenBg;
    Gdiplus::Color amberFg;
    Gdiplus::Color amberBg;
    Gdiplus::Color dangerRed;
    Gdiplus::Color trackBg;
    Gdiplus::Color hoverFill;
};

Palette makePalette(bool dark) {
    Palette p;
    p.dark = dark;
    if (dark) {
        p.railBg          = Gdiplus::Color(255, 18, 18, 21);
        p.panelBg         = Gdiplus::Color(255, 22, 22, 26);
        p.divider         = Gdiplus::Color(255, 40, 40, 48);
        p.cardBg          = Gdiplus::Color(255, 29, 29, 35);
        p.cardBorder      = Gdiplus::Color(255, 48, 48, 58);
        p.inputBg         = Gdiplus::Color(255, 28, 28, 34);
        p.inputBorder     = Gdiplus::Color(255, 54, 54, 66);
        p.textPrimary     = Gdiplus::Color(255, 236, 236, 242);
        p.textSecondary   = Gdiplus::Color(255, 162, 162, 174);
        p.textTertiary    = Gdiplus::Color(255, 112, 112, 126);
        p.primaryBg       = Gdiplus::Color(255, 236, 236, 242);
        p.primaryHover    = Gdiplus::Color(255, 255, 255, 255);
        p.primaryText     = Gdiplus::Color(255, 15, 15, 18);
        p.secondaryBg     = Gdiplus::Color(255, 34, 34, 42);
        p.secondaryHover  = Gdiplus::Color(255, 46, 46, 56);
        p.secondaryBorder = Gdiplus::Color(255, 58, 58, 70);
        p.accentGreen     = Gdiplus::Color(255, 74, 222, 128);
        p.greenBg         = Gdiplus::Color(255, 22, 50, 35);
        p.amberFg         = Gdiplus::Color(255, 251, 191, 36);
        p.amberBg         = Gdiplus::Color(255, 52, 40, 18);
        p.dangerRed       = Gdiplus::Color(255, 232, 17, 35);
        p.trackBg         = Gdiplus::Color(255, 42, 42, 52);
        p.hoverFill       = Gdiplus::Color(255, 38, 38, 46);
    } else {
        p.railBg          = Gdiplus::Color(255, 245, 246, 249);
        p.panelBg         = Gdiplus::Color(255, 255, 255, 255);
        p.divider         = Gdiplus::Color(255, 228, 230, 236);
        p.cardBg          = Gdiplus::Color(255, 248, 249, 251);
        p.cardBorder      = Gdiplus::Color(255, 224, 226, 232);
        p.inputBg         = Gdiplus::Color(255, 247, 248, 250);
        p.inputBorder     = Gdiplus::Color(255, 214, 217, 225);
        p.textPrimary     = Gdiplus::Color(255, 24, 24, 29);
        p.textSecondary   = Gdiplus::Color(255, 86, 88, 98);
        p.textTertiary    = Gdiplus::Color(255, 138, 141, 152);
        p.primaryBg       = Gdiplus::Color(255, 24, 24, 29);
        p.primaryHover    = Gdiplus::Color(255, 48, 48, 56);
        p.primaryText     = Gdiplus::Color(255, 255, 255, 255);
        p.secondaryBg     = Gdiplus::Color(255, 244, 245, 248);
        p.secondaryHover  = Gdiplus::Color(255, 232, 234, 240);
        p.secondaryBorder = Gdiplus::Color(255, 214, 217, 225);
        p.accentGreen     = Gdiplus::Color(255, 21, 128, 61);
        p.greenBg         = Gdiplus::Color(255, 232, 247, 237);
        p.amberFg         = Gdiplus::Color(255, 180, 83, 9);
        p.amberBg         = Gdiplus::Color(255, 254, 243, 199);
        p.dangerRed       = Gdiplus::Color(255, 232, 17, 35);
        p.trackBg         = Gdiplus::Color(255, 228, 230, 236);
        p.hoverFill       = Gdiplus::Color(255, 238, 240, 245);
    }
    return p;
}

bool isSystemDark() {
    HKEY hKey = nullptr;
    if (::RegOpenKeyExW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize", 0, KEY_READ, &hKey) == ERROR_SUCCESS) {
        DWORD val = 1, sz = sizeof(val);
        LONG rc = ::RegQueryValueExW(hKey, L"AppsUseLightTheme", nullptr, nullptr, reinterpret_cast<LPBYTE>(&val), &sz);
        ::RegCloseKey(hKey);
        if (rc == ERROR_SUCCESS) return val == 0;
    }
    return false;
}

bool fromUtf8Strict(const std::string &s, std::wstring &out) {
    out.clear();
    if (s.empty() || s.find('\0') != std::string::npos) return false;
    int n = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s.data(), static_cast<int>(s.size()), nullptr, 0);
    if (n <= 0) return false;
    out.resize(static_cast<size_t>(n));
    int written = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s.data(), static_cast<int>(s.size()), out.data(), n);
    return written == n;
}

bool safeExists(const fs::path &p) {
    std::error_code ec;
    return fs::exists(p, ec);
}

std::wstring normPathKey(const fs::path &p) {
    std::wstring s = p.lexically_normal().wstring();
    std::replace(s.begin(), s.end(), L'/', L'\\');
    while (s.size() > 3 && s.back() == L'\\') s.pop_back();
    std::transform(s.begin(), s.end(), s.begin(), ::towlower);
    return s;
}

bool resolveSafeExtractPath(const fs::path &destDir, const std::string &relUtf8, std::wstring &relWOut, fs::path &outFile) {
    if (!fromUtf8Strict(relUtf8, relWOut)) return false;
    if (relWOut.find(L':') != std::wstring::npos) return false;
    const fs::path rel(relWOut);
    if (rel.empty() || rel.is_absolute() || rel.has_root_name() || rel.has_root_directory()) return false;
    for (const auto &part : rel) {
        const std::wstring seg = part.wstring();
        if (seg.empty() || seg == L"." || seg == L"..") return false;
    }
    const fs::path baseNorm = destDir.lexically_normal();
    const fs::path candidate = (baseNorm / rel).lexically_normal();
    const std::wstring baseKey = normPathKey(baseNorm);
    const std::wstring candKey = normPathKey(candidate);
    if (baseKey.empty() || candKey.size() <= baseKey.size()) return false;
    if (candKey.compare(0, baseKey.size(), baseKey) != 0) return false;
    const wchar_t sep = candKey[baseKey.size()];
    if (sep != L'\\' && baseKey.back() != L'\\') return false;
    outFile = candidate;
    return true;
}

std::wstring currentExePath() {
    wchar_t buf[MAX_PATH * 4]{};
    DWORD n = ::GetModuleFileNameW(nullptr, buf, static_cast<DWORD>(std::size(buf)));
    return std::wstring(buf, n);
}

std::wstring readRegString(HKEY root, const wchar_t *subKey, const wchar_t *valName) {
    HKEY hKey = nullptr;
    if (::RegOpenKeyExW(root, subKey, 0, KEY_READ, &hKey) != ERROR_SUCCESS) return {};
    DWORD type = 0, cb = 0;
    std::wstring out;
    if (::RegQueryValueExW(hKey, valName, nullptr, &type, nullptr, &cb) == ERROR_SUCCESS && (type == REG_SZ || type == REG_EXPAND_SZ) && cb > 0) {
        out.resize(cb / sizeof(wchar_t));
        if (::RegQueryValueExW(hKey, valName, nullptr, &type, reinterpret_cast<LPBYTE>(out.data()), &cb) == ERROR_SUCCESS) {
            while (!out.empty() && out.back() == L'\0') out.pop_back();
        } else {
            out.clear();
        }
    }
    ::RegCloseKey(hKey);
    return out;
}

std::wstring defaultInstallDir(bool &isUpgradeOut) {
    std::wstring existing = readRegString(HKEY_CURRENT_USER, kUninstallRegKey, L"InstallLocation");
    if (!existing.empty() && safeExists(fs::path(existing) / kExeName)) {
        isUpgradeOut = true;
        return existing;
    }
    isUpgradeOut = false;
    PWSTR localApp = nullptr;
    if (SUCCEEDED(::SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &localApp)) && localApp) {
        std::wstring base(localApp);
        ::CoTaskMemFree(localApp);
        return (fs::path(base) / kAppName).wstring();
    }
    return L"C:\\FontManager";
}

std::vector<DWORD> findRunningAppPids(const fs::path &targetDir) {
    std::vector<DWORD> pids;
    const std::wstring dirKey = targetDir.empty() ? std::wstring() : normPathKey(targetDir);
    HANDLE snap = ::CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE) return pids;
    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    if (::Process32FirstW(snap, &pe)) {
        do {
            if (_wcsicmp(pe.szExeFile, kExeName) != 0) continue;
            if (!dirKey.empty()) {
                if (HANDLE h = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pe.th32ProcessID)) {
                    wchar_t imgBuf[MAX_PATH * 4]{};
                    DWORD sz = static_cast<DWORD>(std::size(imgBuf));
                    const bool gotPath = (::QueryFullProcessImageNameW(h, 0, imgBuf, &sz) != FALSE);
                    ::CloseHandle(h);
                    if (gotPath) {
                        const std::wstring procDirKey = normPathKey(fs::path(imgBuf).parent_path());
                        if (procDirKey != dirKey) continue;
                    }
                }
            }
            pids.push_back(pe.th32ProcessID);
        } while (::Process32NextW(snap, &pe));
    }
    ::CloseHandle(snap);
    return pids;
}

bool isAppRunning(const fs::path &targetDir = {}) {
    return !findRunningAppPids(targetDir).empty();
}

bool closeRunningApp(const fs::path &targetDir = {}) {
    std::vector<DWORD> pids = findRunningAppPids(targetDir);
    if (pids.empty()) return true;

    // 1. Ask matching top-level windows to close gracefully so state/preferences flush cleanly.
    struct EnumCtx { const std::vector<DWORD> *pids; };
    EnumCtx ctx{&pids};
    ::EnumWindows([](HWND hw, LPARAM lp) -> BOOL {
        auto *c = reinterpret_cast<EnumCtx *>(lp);
        DWORD wpid = 0;
        ::GetWindowThreadProcessId(hw, &wpid);
        if (std::find(c->pids->begin(), c->pids->end(), wpid) != c->pids->end()) {
            ::PostMessageW(hw, WM_CLOSE, 0, 0);
        }
        return TRUE;
    }, reinterpret_cast<LPARAM>(&ctx));

    // Wait up to 5 seconds for graceful shutdown.
    const ULONGLONG deadline = ::GetTickCount64() + 5000;
    while (::GetTickCount64() < deadline) {
        if (findRunningAppPids(targetDir).empty()) return true;
        ::Sleep(120);
    }

    // 2. Fallback: force-terminate remaining processes in targetDir.
    pids = findRunningAppPids(targetDir);
    for (DWORD pid : pids) {
        if (HANDLE h = ::OpenProcess(PROCESS_TERMINATE | SYNCHRONIZE, FALSE, pid)) {
            ::TerminateProcess(h, 0);
            ::WaitForSingleObject(h, 2500);
            ::CloseHandle(h);
        }
    }
    ::Sleep(250);
    return findRunningAppPids(targetDir).empty();
}

std::wstring pickFolder(HWND owner, const std::wstring &initial) {
    std::wstring result;
    IFileOpenDialog *dlg = nullptr;
    if (SUCCEEDED(::CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&dlg))) && dlg) {
        DWORD opts = 0;
        if (SUCCEEDED(dlg->GetOptions(&opts))) dlg->SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM);
        dlg->SetTitle(L"选择 FontManager 安装目录");
        if (!initial.empty()) {
            fs::path p(initial);
            if (!safeExists(p)) p = p.parent_path();
            IShellItem *psi = nullptr;
            if (SUCCEEDED(::SHCreateItemFromParsingName(p.c_str(), nullptr, IID_PPV_ARGS(&psi))) && psi) {
                dlg->SetFolder(psi);
                psi->Release();
            }
        }
        if (SUCCEEDED(dlg->Show(owner))) {
            IShellItem *item = nullptr;
            if (SUCCEEDED(dlg->GetResult(&item)) && item) {
                PWSTR path = nullptr;
                if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
                    result = path;
                    ::CoTaskMemFree(path);
                }
                item->Release();
            }
        }
        dlg->Release();
    }
    if (!result.empty()) {
        fs::path p(result);
        std::wstring leaf = p.filename().wstring();
        std::wstring lo = leaf;
        std::transform(lo.begin(), lo.end(), lo.begin(), ::towlower);
        if (lo != L"fontmanager" && !safeExists(p / kExeName)) {
            p /= kAppName;
        }
        return p.wstring();
    }
    return {};
}

std::wstring formatFreeSpace(const std::wstring &dirPath) {
    fs::path p(dirPath);
    fs::path root = p.root_path();
    if (root.empty()) root = L"C:\\";
    ULARGE_INTEGER avail{};
    if (::GetDiskFreeSpaceExW(root.c_str(), &avail, nullptr, nullptr)) {
        const double gb = static_cast<double>(avail.QuadPart) / (1024.0 * 1024.0 * 1024.0);
        wchar_t buf[64]{};
        std::swprintf(buf, std::size(buf), L"%.1f GB", gb);
        return buf;
    }
    return L"未知";
}

bool createShortcut(const fs::path &lnkPath, const fs::path &target, const wchar_t *args, const wchar_t *desc, const fs::path &workDir, const fs::path &iconPath) {
    std::error_code ec;
    fs::create_directories(lnkPath.parent_path(), ec);
    IShellLinkW *sl = nullptr;
    if (FAILED(::CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&sl))) || !sl) return false;
    sl->SetPath(target.c_str());
    if (args && *args) sl->SetArguments(args);
    if (desc && *desc) sl->SetDescription(desc);
    if (!workDir.empty()) sl->SetWorkingDirectory(workDir.c_str());
    if (!iconPath.empty()) sl->SetIconLocation(iconPath.c_str(), 0);
    IPersistFile *pf = nullptr;
    bool ok = false;
    if (SUCCEEDED(sl->QueryInterface(IID_PPV_ARGS(&pf))) && pf) {
        ok = SUCCEEDED(pf->Save(lnkPath.c_str(), TRUE));
        pf->Release();
    }
    sl->Release();
    return ok;
}

fs::path knownFolder(REFKNOWNFOLDERID id) {
    PWSTR p = nullptr;
    if (SUCCEEDED(::SHGetKnownFolderPath(id, 0, nullptr, &p)) && p) {
        fs::path out(p);
        ::CoTaskMemFree(p);
        return out;
    }
    return {};
}

bool isUnsafeUninstallDir(const fs::path &dir) {
    if (dir.empty()) return true;
    const std::wstring key = normPathKey(dir);
    if (key.size() <= 3) return true; // drive root like "c:\"
    if (normPathKey(dir.root_path()) == key) return true;
    static const KNOWNFOLDERID kProtected[] = {
        FOLDERID_Desktop, FOLDERID_Downloads, FOLDERID_Documents, FOLDERID_Profile,
        FOLDERID_Windows, FOLDERID_System, FOLDERID_ProgramFiles, FOLDERID_ProgramFilesX86,
        FOLDERID_LocalAppData, FOLDERID_RoamingAppData, FOLDERID_ProgramData,
    };
    for (const auto &fid : kProtected) {
        const fs::path kf = knownFolder(fid);
        if (!kf.empty() && normPathKey(kf) == key) return true;
    }
    if (!safeExists(dir / kExeName) && !safeExists(dir / L"Uninstall.exe")) return true;
    return false;
}

void writeRegSz(HKEY hKey, const wchar_t *name, const std::wstring &val) {
    ::RegSetValueExW(hKey, name, 0, REG_SZ, reinterpret_cast<const BYTE *>(val.c_str()), static_cast<DWORD>((val.size() + 1) * sizeof(wchar_t)));
}

void writeRegDword(HKEY hKey, const wchar_t *name, DWORD val) {
    ::RegSetValueExW(hKey, name, 0, REG_DWORD, reinterpret_cast<const BYTE *>(&val), sizeof(val));
}

void registerUninstallEntry(const fs::path &installDir, uint64_t installedBytes) {
    HKEY hKey = nullptr;
    if (::RegCreateKeyExW(HKEY_CURRENT_USER, kUninstallRegKey, 0, nullptr, REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr, &hKey, nullptr) != ERROR_SUCCESS) return;
    const fs::path exePath = installDir / kExeName;
    const fs::path uninstPath = installDir / L"Uninstall.exe";
    writeRegSz(hKey, L"DisplayName", kAppName);
    writeRegSz(hKey, L"DisplayVersion", kVersion);
    writeRegSz(hKey, L"Publisher", kPublisher);
    writeRegSz(hKey, L"InstallLocation", installDir.wstring());
    writeRegSz(hKey, L"DisplayIcon", exePath.wstring() + L",0");
    writeRegSz(hKey, L"UninstallString", L"\"" + uninstPath.wstring() + L"\" --uninstall");
    writeRegSz(hKey, L"QuietUninstallString", L"\"" + uninstPath.wstring() + L"\" --uninstall /S");
    writeRegDword(hKey, L"EstimatedSize", static_cast<DWORD>(std::max<uint64_t>(1, installedBytes / 1024)));
    writeRegDword(hKey, L"NoModify", 1);
    writeRegDword(hKey, L"NoRepair", 1);
    ::RegCloseKey(hKey);
}

void setAutostartReg(const fs::path &exePath, bool enabled) {
    HKEY hKey = nullptr;
    if (::RegCreateKeyExW(HKEY_CURRENT_USER, kRunRegKey, 0, nullptr, REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr, &hKey, nullptr) != ERROR_SUCCESS) return;
    if (enabled) {
        writeRegSz(hKey, kRunValueName, L"\"" + exePath.wstring() + L"\"");
    } else {
        ::RegDeleteValueW(hKey, kRunValueName);
    }
    ::RegCloseKey(hKey);
}

std::unique_ptr<Gdiplus::Image> loadPngResource(UINT resId) {
    HRSRC hRes = ::FindResourceW(nullptr, MAKEINTRESOURCEW(resId), RT_RCDATA);
    if (!hRes) return nullptr;
    DWORD sz = ::SizeofResource(nullptr, hRes);
    HGLOBAL hMem = ::LoadResource(nullptr, hRes);
    if (!hMem || sz == 0) return nullptr;
    void *ptr = ::LockResource(hMem);
    if (!ptr) return nullptr;
    HGLOBAL hCopy = ::GlobalAlloc(GMEM_MOVEABLE, sz);
    if (!hCopy) return nullptr;
    if (void *dst = ::GlobalLock(hCopy)) {
        std::memcpy(dst, ptr, sz);
        ::GlobalUnlock(hCopy);
    }
    IStream *stream = nullptr;
    if (FAILED(::CreateStreamOnHGlobal(hCopy, TRUE, &stream)) || !stream) {
        ::GlobalFree(hCopy);
        return nullptr;
    }
    auto img = std::make_unique<Gdiplus::Image>(stream);
    stream->Release();
    if (img->GetLastStatus() != Gdiplus::Ok) return nullptr;
    return img;
}

void addRoundedRectPath(Gdiplus::GraphicsPath &path, const Gdiplus::RectF &r, float radius) {
    const float d = std::min({radius * 2.0f, r.Width, r.Height});
    if (d <= 0.1f) { path.AddRectangle(r); return; }
    path.AddArc(r.X, r.Y, d, d, 180.0f, 90.0f);
    path.AddArc(r.X + r.Width - d, r.Y, d, d, 270.0f, 90.0f);
    path.AddArc(r.X + r.Width - d, r.Y + r.Height - d, d, d, 0.0f, 90.0f);
    path.AddArc(r.X, r.Y + r.Height - d, d, d, 90.0f, 90.0f);
    path.CloseFigure();
}

void fillRoundRect(Gdiplus::Graphics &g, const Gdiplus::RectF &r, float radius, const Gdiplus::Color &fill) {
    Gdiplus::GraphicsPath path;
    addRoundedRectPath(path, r, radius);
    Gdiplus::SolidBrush br(fill);
    g.FillPath(&br, &path);
}

void strokeRoundRect(Gdiplus::Graphics &g, const Gdiplus::RectF &r, float radius, const Gdiplus::Color &stroke, float width = 1.0f) {
    Gdiplus::GraphicsPath path;
    addRoundedRectPath(path, r, radius);
    Gdiplus::Pen pen(stroke, width);
    g.DrawPath(&pen, &path);
}

struct HitBox {
    HitId id;
    Gdiplus::RectF rect;
};

struct InstallerApp {
    HWND hwnd = nullptr;
    UINT dpi = 96;
    Mode mode = Mode::Install;
    Page page = Page::Config;
    Palette pal;
    std::unique_ptr<Gdiplus::Image> appIcon;

    std::wstring installDir;
    bool isUpgrade = false;
    bool runningWarning = false;
    bool chkDesktop = true;
    bool chkStartMenu = true;
    bool chkAutostart = false;
    bool chkLaunch = true;
    bool chkPurgeData = false;
    bool selfDeleteScheduled = false;
    uint64_t payloadRawBytes = 85ull * 1024ull * 1024ull;

    std::mutex progressMu;
    float progress = 0.0f;
    int stageIndex = 0; // 0, 1, 2
    std::wstring statusText;
    std::wstring currentFileText;
    std::wstring errorText;
    std::thread worker;
    std::atomic<bool> working{false};

    HitId hovered = HitId::None;
    HitId pressed = HitId::None;
    bool trackingMouse = false;
    std::vector<HitBox> hits;

    float S(float dip) const { return dip * (static_cast<float>(dpi) / 96.0f); }

    void probePayloadSize() {
        HANDLE h = ::CreateFileW(currentExePath().c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (h == INVALID_HANDLE_VALUE) return;
        zfm_sfx::SfxTrailer tr{};
        uint64_t fsz = 0;
        if (zfm_sfx::readTrailer(h, tr, fsz)) {
            LARGE_INTEGER pos{};
            pos.QuadPart = static_cast<LONGLONG>(tr.payloadOffset);
            ::SetFilePointerEx(h, pos, nullptr, FILE_BEGIN);
            zfm_sfx::PackHeader ph{};
            DWORD got = 0;
            if (::ReadFile(h, &ph, sizeof(ph), &got, nullptr) && got == sizeof(ph) && std::memcmp(ph.magic, zfm_sfx::kPackMagic, 8) == 0) {
                payloadRawBytes = ph.totalRawBytes;
            }
        }
        ::CloseHandle(h);
    }

    void postProgress(float pct, int stage, const std::wstring &status, const std::wstring &file) {
        {
            std::lock_guard<std::mutex> lk(progressMu);
            progress = std::clamp(pct, 0.0f, 1.0f);
            stageIndex = stage;
            statusText = status;
            currentFileText = file;
        }
        if (hwnd) ::PostMessageW(hwnd, WM_APP_PROGRESS, 0, 0);
    }

    void postDone(bool ok, const std::wstring &err = {}) {
        {
            std::lock_guard<std::mutex> lk(progressMu);
            errorText = err;
            if (ok) { progress = 1.0f; stageIndex = 3; }
        }
        working.store(false);
        if (hwnd) ::PostMessageW(hwnd, WM_APP_DONE, ok ? 1 : 0, 0);
    }

    void startInstall() {
        if (working.load()) return;
        if (isAppRunning(fs::path(installDir))) {
            runningWarning = true;
            ::InvalidateRect(hwnd, nullptr, FALSE);
            return;
        }
        runningWarning = false;
        page = Page::Working;
        hits.clear(); hovered = HitId::None; pressed = HitId::None;
        working.store(true);
        postProgress(0.02f, 0, L"正在校验目标目录…", L"");
        if (worker.joinable()) worker.join();

        const fs::path destDir(installDir);
        const bool mkDesktop = chkDesktop;
        const bool mkStartMenu = chkStartMenu;
        const bool mkAutostart = chkAutostart;
        const std::wstring selfPath = currentExePath();

        worker = std::thread([this, destDir, mkDesktop, mkStartMenu, mkAutostart, selfPath]() {
            ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
            std::wstring res;
            try {
                res = runInstallWork(destDir, mkDesktop, mkStartMenu, mkAutostart, selfPath);
            } catch (const std::exception &) {
                res = L"安装过程中发生未预期异常（可能安装包损坏或系统内存不足）。";
            } catch (...) {
                res = L"安装过程中发生未知异常。";
            }
            ::CoUninitialize();
            postDone(res.empty(), res);
        });
    }

    std::wstring runInstallWork(const fs::path &destDir, bool mkDesktop, bool mkStartMenu, bool mkAutostart, const std::wstring &selfPath) {
        std::error_code ec;
        fs::create_directories(destDir, ec);
        if (ec) return L"无法创建安装目录：" + destDir.wstring() + L"（请检查磁盘权限或更换目录）";

        // Write probe
        {
            const fs::path probe = destDir / L".zfm-install-probe";
            std::ofstream pf(probe, std::ios::binary | std::ios::trunc);
            if (!pf) return L"目标目录不可写，请选择有写入权限的目录（如用户目录或非系统盘）。";
            pf << "ok";
            pf.close();
            fs::remove(probe, ec);
        }

        HANDLE hSelf = ::CreateFileW(selfPath.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (hSelf == INVALID_HANDLE_VALUE) return L"无法读取安装包自身文件。";

        zfm_sfx::SfxTrailer tr{};
        uint64_t fsz = 0;
        if (!zfm_sfx::readTrailer(hSelf, tr, fsz)) {
            ::CloseHandle(hSelf);
            return L"安装包数据校验失败（未找到内嵌数据包）。";
        }
        LARGE_INTEGER pos{};
        pos.QuadPart = static_cast<LONGLONG>(tr.payloadOffset);
        ::SetFilePointerEx(hSelf, pos, nullptr, FILE_BEGIN);
        zfm_sfx::PackHeader ph{};
        DWORD got = 0;
        if (!::ReadFile(hSelf, &ph, sizeof(ph), &got, nullptr) || got != sizeof(ph) || std::memcmp(ph.magic, zfm_sfx::kPackMagic, 8) != 0) {
            ::CloseHandle(hSelf);
            return L"安装包头部格式损坏。";
        }

        zfm_sfx::BlockStreamReader reader(hSelf, tr.payloadOffset, tr.payloadSize, ph.blockCount);
        if (!reader.valid()) {
            ::CloseHandle(hSelf);
            return L"系统解压组件 (LZMS) 初始化失败。";
        }

        postProgress(0.05f, 1, L"正在解压主程序、Qt 6 运行时与 MCP 服务…", L"");
        uint64_t writtenBytes = 0;
        const uint64_t totalBytes = std::max<uint64_t>(1, ph.totalRawBytes);
        std::vector<uint8_t> buf(64 * 1024);

        for (uint32_t i = 0; i < ph.fileCount; ++i) {
            uint32_t pathLen = 0;
            if (!reader.readExact(&pathLen, sizeof(pathLen)) || pathLen == 0 || pathLen > 4096) {
                ::CloseHandle(hSelf);
                return L"安装包流解析失败（路径长度异常）。";
            }
            std::string relUtf8(pathLen, '\0');
            if (!reader.readExact(relUtf8.data(), pathLen)) {
                ::CloseHandle(hSelf);
                return L"安装包流解析失败（读取文件名失败）。";
            }
            uint64_t fileSize = 0;
            if (!reader.readExact(&fileSize, sizeof(fileSize))) {
                ::CloseHandle(hSelf);
                return L"安装包流解析失败（读取文件大小失败）。";
            }
            std::wstring relW;
            fs::path outFile;
            if (!resolveSafeExtractPath(destDir, relUtf8, relW, outFile)) {
                ::CloseHandle(hSelf);
                return L"安全拦截：安装包内包含非法路径。";
            }
            fs::create_directories(outFile.parent_path(), ec);

            std::ofstream fout;
            for (int attempt = 0; attempt < 12; ++attempt) {
                fout.open(outFile, std::ios::binary | std::ios::trunc);
                if (fout) break;
                ::Sleep(150);
            }
            if (!fout) {
                ::CloseHandle(hSelf);
                return L"写入文件失败（可能被占用）：" + relW;
            }
            uint64_t left = fileSize;
            uint64_t lastUiTick = ::GetTickCount64();
            while (left > 0) {
                const size_t want = static_cast<size_t>(left < buf.size() ? left : buf.size());
                if (!reader.readExact(buf.data(), want)) {
                    ::CloseHandle(hSelf);
                    return L"解压文件数据失败：" + relW;
                }
                fout.write(reinterpret_cast<const char *>(buf.data()), static_cast<std::streamsize>(want));
                if (!fout) {
                    ::CloseHandle(hSelf);
                    return L"磁盘写入失败（可能空间不足）：" + relW;
                }
                left -= want;
                writtenBytes += want;
                const uint64_t now = ::GetTickCount64();
                if (now - lastUiTick >= 35 || left == 0) {
                    lastUiTick = now;
                    const float pct = 0.05f + 0.85f * (static_cast<float>(writtenBytes) / static_cast<float>(totalBytes));
                    postProgress(pct, 1, L"正在解压主程序、Qt 6 运行时与 MCP 服务…", relW);
                }
            }
        }

        // Write standalone Uninstall.exe (stub bytes only: 0..tr.payloadOffset)
        postProgress(0.92f, 2, L"正在生成卸载程序与数据目录…", L"Uninstall.exe");
        {
            LARGE_INTEGER zero{};
            if (!::SetFilePointerEx(hSelf, zero, nullptr, FILE_BEGIN)) {
                ::CloseHandle(hSelf);
                return L"生成卸载程序失败（无法定位安装包头部）。";
            }
            const fs::path uninstOutPath = destDir / L"Uninstall.exe";
            std::ofstream uout;
            for (int attempt = 0; attempt < 12; ++attempt) {
                uout.open(uninstOutPath, std::ios::binary | std::ios::trunc);
                if (uout) break;
                ::Sleep(150);
            }
            if (!uout) {
                ::CloseHandle(hSelf);
                return L"写入 Uninstall.exe 失败（文件可能被占用或无权限）。";
            }
            uint64_t left = tr.payloadOffset;
            while (left > 0) {
                const DWORD want = static_cast<DWORD>(left < buf.size() ? left : buf.size());
                DWORD rd = 0;
                if (!::ReadFile(hSelf, buf.data(), want, &rd, nullptr) || rd == 0) {
                    uout.close();
                    ::CloseHandle(hSelf);
                    return L"读取安装包主体失败，Uninstall.exe 写入不完整。";
                }
                uout.write(reinterpret_cast<const char *>(buf.data()), rd);
                if (!uout) {
                    uout.close();
                    ::CloseHandle(hSelf);
                    return L"写入 Uninstall.exe 失败（可能磁盘空间不足）。";
                }
                left -= rd;
            }
            uout.flush();
            if (!uout) {
                ::CloseHandle(hSelf);
                return L"保存 Uninstall.exe 失败。";
            }
        }
        ::CloseHandle(hSelf);

        // Ensure data dir + marker (overwrite marker cleanly without duplicating lines on upgrade)
        const fs::path dataDir = destDir / L"data";
        fs::create_directories(dataDir, ec);
        {
            std::ofstream marker(dataDir / L".zfm-data-root", std::ios::trunc);
            if (marker) {
                marker << "v=1\nversion=" ZFM_VERSION_STR "\n";
            }
        }

        postProgress(0.96f, 2, L"正在创建快捷方式与卸载注册表项…", L"");
        const fs::path exePath = destDir / kExeName;
        const fs::path uninstPath = destDir / L"Uninstall.exe";
        if (mkDesktop) {
            const fs::path desk = knownFolder(FOLDERID_Desktop);
            if (!desk.empty()) {
                createShortcut(desk / L"FontManager.lnk", exePath, L"", L"FontManager 本地字体管理器", destDir, exePath);
            }
        }
        if (mkStartMenu) {
            const fs::path progs = knownFolder(FOLDERID_Programs);
            if (!progs.empty()) {
                const fs::path smDir = progs / kAppName;
                createShortcut(smDir / L"FontManager.lnk", exePath, L"", L"FontManager 本地字体管理器", destDir, exePath);
                createShortcut(smDir / L"卸载 FontManager.lnk", uninstPath, L"--uninstall", L"卸载 FontManager", destDir, uninstPath);
            }
        }
        setAutostartReg(exePath, mkAutostart);
        registerUninstallEntry(destDir, ph.totalRawBytes);
        postProgress(1.0f, 3, L"安装完成", L"");
        return {};
    }

    void startUninstall() {
        if (working.load()) return;
        if (isAppRunning(fs::path(installDir))) {
            runningWarning = true;
            ::InvalidateRect(hwnd, nullptr, FALSE);
            return;
        }
        runningWarning = false;
        page = Page::Working;
        hits.clear(); hovered = HitId::None; pressed = HitId::None;
        working.store(true);
        postProgress(0.1f, 0, L"正在清理快捷方式与注册表项…", L"");
        if (worker.joinable()) worker.join();

        const fs::path dir(installDir);
        const bool purge = chkPurgeData;
        worker = std::thread([this, dir, purge]() {
            ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
            std::wstring res;
            try {
                res = runUninstallWork(dir, purge);
            } catch (const std::exception &) {
                res = L"卸载过程中发生未预期异常。";
            } catch (...) {
                res = L"卸载过程中发生未知异常。";
            }
            ::CoUninitialize();
            postDone(res.empty(), res);
        });
    }

    std::wstring runUninstallWork(const fs::path &dir, bool purge) {
        if (isUnsafeUninstallDir(dir)) {
            return L"安全拦截：未检测到有效的 FontManager 安装目录，已中止卸载以避免误删其他文件。";
        }
        std::error_code ec;
        // 1. Remove core app files first so a locked FontManagerQt.exe aborts before deleting Uninstall registry entry.
        postProgress(0.25f, 1, L"正在移除程序文件与运行时…", kExeName);
        const fs::path exePath = dir / kExeName;
        if (safeExists(exePath)) {
            bool removed = false;
            for (int attempt = 0; attempt < 8; ++attempt) {
                ec.clear();
                if (fs::remove(exePath, ec) || !safeExists(exePath)) { removed = true; break; }
                ::Sleep(150);
            }
            if (!removed) {
                return L"无法删除 FontManagerQt.exe（程序可能仍在运行或被其他进程占用），已保留卸载入口，请关闭程序后重试。";
            }
        }

        const std::vector<std::wstring> subDirs = {
            L"qml", L"platforms", L"imageformats", L"iconengines",
            L"tls", L"generic", L"networkinformation", L"mcp", L"translations", L"styles"
        };
        for (const auto &sd : subDirs) {
            fs::remove_all(dir / sd, ec);
        }
        if (fs::is_directory(dir, ec)) {
            for (const auto &entry : fs::directory_iterator(dir, ec)) {
                std::error_code fec;
                if (!entry.is_regular_file(fec) || fec) continue;
                std::wstring fn = entry.path().filename().wstring();
                std::wstring lo = fn;
                std::transform(lo.begin(), lo.end(), lo.begin(), ::towlower);
                if (lo == L"fontmanagerqt.exe" || lo == L"qt.conf" || lo == L"license" || lo == L"license.txt" || lo.ends_with(L".dll") || lo.ends_with(L".ico")) {
                    fs::remove(entry.path(), ec);
                }
            }
        }

        // 2. Shortcuts & Registry (removed only after core binaries are gone)
        postProgress(0.65f, 1, L"正在清理快捷方式与注册表项…", L"");
        const fs::path desk = knownFolder(FOLDERID_Desktop);
        if (!desk.empty()) fs::remove(desk / L"FontManager.lnk", ec);
        const fs::path progs = knownFolder(FOLDERID_Programs);
        if (!progs.empty()) fs::remove_all(progs / kAppName, ec);
        setAutostartReg(exePath, false);
        ::RegDeleteKeyW(HKEY_CURRENT_USER, kUninstallRegKey);

        if (purge) {
            postProgress(0.85f, 2, L"正在清理个人数据与默认字体库…", L"data / 字体库");
            fs::remove_all(dir / L"data", ec);
            fs::remove_all(dir / L"字体库", ec);
            fs::remove_all(dir / L"plugins", ec);
        } else {
            fs::remove(dir / L"data", ec); // only removes if empty
            fs::remove(dir / L"字体库", ec);
        }
        postProgress(1.0f, 3, L"卸载完成", L"");
        return {};
    }

    static std::wstring escapeCmdPercent(const std::wstring &s) {
        std::wstring out;
        out.reserve(s.size() + 8);
        for (wchar_t ch : s) {
            out.push_back(ch);
            if (ch == L'%') out.push_back(L'%');
        }
        return out;
    }

    void scheduleSelfDelete() {
        if (selfDeleteScheduled) return;
        const fs::path self(currentExePath());
        std::wstring selfName = self.filename().wstring();
        std::transform(selfName.begin(), selfName.end(), selfName.begin(), ::towlower);
        const fs::path dir = self.parent_path();
        if (selfName != L"uninstall.exe" || normPathKey(dir) != normPathKey(fs::path(installDir))) {
            return; // Only self-delete installed Uninstall.exe, never a downloaded Setup.exe
        }
        selfDeleteScheduled = true;
        std::wstring cmd = L"/c ping 127.0.0.1 -n 2 >nul & del /f /q \"" + escapeCmdPercent(self.wstring())
            + L"\" & rmdir \"" + escapeCmdPercent(dir.wstring()) + L"\" 2>nul";
        ::ShellExecuteW(nullptr, L"open", L"cmd.exe", cmd.c_str(), nullptr, SW_HIDE);
    }

    void drawCheckbox(Gdiplus::Graphics &g, HitId id, float x, float y, float w, const std::wstring &label, bool checked) {
        const float boxSz = S(16.0f);
        const float rowH = S(26.0f);
        const Gdiplus::RectF hitR(x, y, w, rowH);
        hits.push_back({id, hitR});

        const bool isHot = (hovered == id);
        const Gdiplus::RectF boxR(x, y + (rowH - boxSz) * 0.5f, boxSz, boxSz);
        if (checked) {
            fillRoundRect(g, boxR, S(4.0f), isHot ? pal.primaryHover : pal.primaryBg);
            Gdiplus::Pen ckPen(pal.primaryText, S(1.8f));
            ckPen.SetStartCap(Gdiplus::LineCapRound);
            ckPen.SetEndCap(Gdiplus::LineCapRound);
            ckPen.SetLineJoin(Gdiplus::LineJoinRound);
            Gdiplus::PointF pts[3] = {
                {boxR.X + boxSz * 0.24f, boxR.Y + boxSz * 0.52f},
                {boxR.X + boxSz * 0.43f, boxR.Y + boxSz * 0.72f},
                {boxR.X + boxSz * 0.78f, boxR.Y + boxSz * 0.30f},
            };
            g.DrawLines(&ckPen, pts, 3);
        } else {
            fillRoundRect(g, boxR, S(4.0f), isHot ? pal.hoverFill : pal.inputBg);
            strokeRoundRect(g, boxR, S(4.0f), isHot ? pal.textSecondary : pal.inputBorder, S(1.0f));
        }

        Gdiplus::Font font(L"Microsoft YaHei UI", S(12.0f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
        Gdiplus::SolidBrush br(isHot ? pal.textPrimary : pal.textSecondary);
        Gdiplus::StringFormat sf;
        sf.SetLineAlignment(Gdiplus::StringAlignmentCenter);
        sf.SetTrimming(Gdiplus::StringTrimmingEllipsisCharacter);
        sf.SetFormatFlags(Gdiplus::StringFormatFlagsNoWrap);
        g.DrawString(label.c_str(), -1, &font, Gdiplus::RectF(x + boxSz + S(9.0f), y, w - boxSz - S(9.0f), rowH), &sf, &br);
    }

    void drawButton(Gdiplus::Graphics &g, HitId id, const Gdiplus::RectF &r, const std::wstring &text, bool primary, bool danger = false) {
        hits.push_back({id, r});
        const bool isHot = (hovered == id);
        const bool isPress = (pressed == id);

        Gdiplus::Color bg = primary
            ? (danger ? (isHot ? Gdiplus::Color(255, 200, 18, 34) : pal.dangerRed) : (isHot ? pal.primaryHover : pal.primaryBg))
            : (isPress ? pal.divider : (isHot ? pal.secondaryHover : pal.secondaryBg));
        Gdiplus::Color fg = primary ? (danger ? Gdiplus::Color(255, 255, 255, 255) : pal.primaryText) : pal.textPrimary;

        fillRoundRect(g, r, S(7.0f), bg);
        if (!primary) strokeRoundRect(g, r, S(7.0f), pal.secondaryBorder, S(1.0f));

        Gdiplus::Font font(L"Microsoft YaHei UI", S(12.5f), primary ? Gdiplus::FontStyleBold : Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
        Gdiplus::SolidBrush br(fg);
        Gdiplus::StringFormat sf;
        sf.SetAlignment(Gdiplus::StringAlignmentCenter);
        sf.SetLineAlignment(Gdiplus::StringAlignmentCenter);
        g.DrawString(text.c_str(), -1, &font, r, &sf, &br);
    }

    void paint(HDC hdc, int width, int height) {
        hits.clear();
        if (width <= 0 || height <= 0) return;

        HDC memDC = ::CreateCompatibleDC(hdc);
        HBITMAP bmp = ::CreateCompatibleBitmap(hdc, width, height);
        HGDIOBJ oldBmp = ::SelectObject(memDC, bmp);

        {
            Gdiplus::Graphics g(memDC);
            g.SetSmoothingMode(Gdiplus::SmoothingModeHighQuality);
            g.SetInterpolationMode(Gdiplus::InterpolationModeHighQualityBicubic);
            g.SetTextRenderingHint(Gdiplus::TextRenderingHintClearTypeGridFit);
            g.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHighQuality);

            const float W = static_cast<float>(width);
            const float H = static_cast<float>(height);
            const float railW = S(236.0f);

            // Background split
            Gdiplus::SolidBrush railBr(pal.railBg);
            Gdiplus::SolidBrush panelBr(pal.panelBg);
            g.FillRectangle(&railBr, 0.0f, 0.0f, railW, H);
            g.FillRectangle(&panelBr, railW, 0.0f, W - railW, H);

            // Vertical divider
            Gdiplus::Pen divPen(pal.divider, 1.0f);
            g.DrawLine(&divPen, railW, 0.0f, railW, H);

            // ── Left Brand Rail ──
            {
                // Top subtle pill
                const Gdiplus::RectF badgeR(S(24.0f), S(24.0f), S(104.0f), S(20.0f));
                fillRoundRect(g, badgeR, S(10.0f), pal.cardBg);
                strokeRoundRect(g, badgeR, S(10.0f), pal.cardBorder, 1.0f);
                Gdiplus::Font pillF(L"Microsoft YaHei UI", S(9.5f), Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
                Gdiplus::SolidBrush pillBr(pal.textTertiary);
                Gdiplus::StringFormat csf;
                csf.SetAlignment(Gdiplus::StringAlignmentCenter);
                csf.SetLineAlignment(Gdiplus::StringAlignmentCenter);
                g.DrawString(L"WIN64 · NATIVE", -1, &pillF, badgeR, &csf, &pillBr);

                // App icon with subtle pedestal shadow
                const float icoSz = S(76.0f);
                const float icoX = S(24.0f);
                const float icoY = S(68.0f);
                fillRoundRect(g, Gdiplus::RectF(icoX + S(2.0f), icoY + S(5.0f), icoSz, icoSz), S(16.0f),
                              pal.dark ? Gdiplus::Color(90, 0, 0, 0) : Gdiplus::Color(28, 15, 23, 42));
                if (appIcon) {
                    g.DrawImage(appIcon.get(), Gdiplus::RectF(icoX, icoY, icoSz, icoSz));
                } else {
                    fillRoundRect(g, Gdiplus::RectF(icoX, icoY, icoSz, icoSz), S(16.0f), pal.primaryBg);
                }

                // Brand title + version
                Gdiplus::Font titleF(L"Microsoft YaHei UI", S(22.0f), Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
                Gdiplus::SolidBrush titleBr(pal.textPrimary);
                g.DrawString(kAppName, -1, &titleF, Gdiplus::PointF(S(24.0f), S(160.0f)), &titleBr);

                const Gdiplus::RectF verR(S(24.0f), S(193.0f), S(54.0f), S(20.0f));
                fillRoundRect(g, verR, S(5.0f), pal.greenBg);
                Gdiplus::Font verF(L"Microsoft YaHei UI", S(10.5f), Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
                Gdiplus::SolidBrush verBr(pal.accentGreen);
                g.DrawString(L"v" ZFM_WIDEN(ZFM_VERSION_STR), -1, &verF, verR, &csf, &verBr);

                Gdiplus::Font tagF(L"Microsoft YaHei UI", S(11.5f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
                Gdiplus::SolidBrush tagBr(pal.textSecondary);
                g.DrawString(L"Qt 6 + Rust 原生本地字体管理器", -1, &tagF, Gdiplus::RectF(S(24.0f), S(222.0f), railW - S(42.0f), S(38.0f)), nullptr, &tagBr);

                // Feature highlights
                const wchar_t *feats[3] = {
                    L"1:1 物理像素光栅化预览",
                    L"一键套用 PS · AI · CorelDRAW",
                    L"内置 MCP · AI 标版权与分类",
                };
                Gdiplus::Font featF(L"Microsoft YaHei UI", S(11.0f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
                Gdiplus::SolidBrush dotBr(pal.accentGreen);
                Gdiplus::StringFormat lsf;
                lsf.SetLineAlignment(Gdiplus::StringAlignmentCenter);
                float fy = H - S(114.0f);
                for (int i = 0; i < 3; ++i) {
                    g.FillEllipse(&dotBr, S(24.0f), fy + S(7.0f), S(5.0f), S(5.0f));
                    g.DrawString(feats[i], -1, &featF, Gdiplus::RectF(S(36.0f), fy, railW - S(46.0f), S(20.0f)), &lsf, &tagBr);
                    fy += S(26.0f);
                }

                Gdiplus::Font copyF(L"Microsoft YaHei UI", S(10.0f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
                Gdiplus::SolidBrush copyBr(pal.textTertiary);
                g.DrawString(L"LLLEIHH · Based on IIEOzo · GPL-3.0", -1, &copyF, Gdiplus::PointF(S(24.0f), H - S(28.0f)), &copyBr);
            }

            // ── Top-Right Window Controls ──
            {
                const float btnW = S(40.0f), btnH = S(32.0f);
                const Gdiplus::RectF closeR(W - btnW, 0.0f, btnW, btnH);
                const Gdiplus::RectF minR(W - btnW * 2.0f, 0.0f, btnW, btnH);
                hits.push_back({HitId::CloseBtn, closeR});
                hits.push_back({HitId::MinBtn, minR});

                if (hovered == HitId::MinBtn) {
                    Gdiplus::SolidBrush hb(pal.hoverFill);
                    g.FillRectangle(&hb, minR);
                }
                if (hovered == HitId::CloseBtn) {
                    Gdiplus::SolidBrush cb(pal.dangerRed);
                    g.FillRectangle(&cb, closeR);
                }
                Gdiplus::Pen minPen(hovered == HitId::MinBtn ? pal.textPrimary : pal.textSecondary, S(1.3f));
                const float mx = minR.X + btnW * 0.5f, my = minR.Y + btnH * 0.5f;
                g.DrawLine(&minPen, mx - S(5.0f), my, mx + S(5.0f), my);

                Gdiplus::Pen xPen(hovered == HitId::CloseBtn ? Gdiplus::Color(255, 255, 255, 255) : pal.textSecondary, S(1.3f));
                const float cx = closeR.X + btnW * 0.5f, cy = closeR.Y + btnH * 0.5f, d = S(4.5f);
                g.DrawLine(&xPen, cx - d, cy - d, cx + d, cy + d);
                g.DrawLine(&xPen, cx + d, cy - d, cx - d, cy + d);
            }

            // ── Right Content Stage ──
            const float px = railW + S(32.0f);
            const float pw = W - railW - S(64.0f);
            Gdiplus::Font h1F(L"Microsoft YaHei UI", S(20.0f), Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
            Gdiplus::Font subF(L"Microsoft YaHei UI", S(12.0f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
            Gdiplus::Font lblF(L"Microsoft YaHei UI", S(11.5f), Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
            Gdiplus::Font bodyF(L"Microsoft YaHei UI", S(11.5f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
            Gdiplus::Font smallF(L"Microsoft YaHei UI", S(10.5f), Gdiplus::FontStyleRegular, Gdiplus::UnitPixel);
            Gdiplus::SolidBrush pBr(pal.textPrimary);
            Gdiplus::SolidBrush sBr(pal.textSecondary);
            Gdiplus::SolidBrush tBr(pal.textTertiary);

            Gdiplus::StringFormat lsf;
            lsf.SetLineAlignment(Gdiplus::StringAlignmentCenter);
            lsf.SetTrimming(Gdiplus::StringTrimmingEllipsisPath);
            lsf.SetFormatFlags(Gdiplus::StringFormatFlagsNoWrap);

            if (page == Page::Config && mode == Mode::Install) {
                g.DrawString(isUpgrade ? L"升级安装 FontManager" : L"安装 FontManager", -1, &h1F, Gdiplus::PointF(px, S(44.0f)), &pBr);
                if (isUpgrade) {
                    const Gdiplus::RectF upR(px, S(78.0f), S(212.0f), S(22.0f));
                    fillRoundRect(g, upR, S(5.0f), pal.greenBg);
                    Gdiplus::SolidBrush gBr(pal.accentGreen);
                    Gdiplus::StringFormat csf; csf.SetAlignment(Gdiplus::StringAlignmentCenter); csf.SetLineAlignment(Gdiplus::StringAlignmentCenter);
                    g.DrawString(L"检测到已有安装 · 将保留字体库与数据", -1, &smallF, upR, &csf, &gBr);
                } else {
                    g.DrawString(L"单文件原生安装，零 WebView2 依赖，随时可干净卸载。", -1, &subF, Gdiplus::PointF(px, S(78.0f)), &sBr);
                }

                // Install path box
                const float pathY = S(122.0f);
                g.DrawString(L"安装位置", -1, &lblF, Gdiplus::PointF(px, pathY), &pBr);
                const float browseW = S(78.0f);
                const float boxH = S(34.0f);
                const Gdiplus::RectF pathR(px, pathY + S(24.0f), pw - browseW - S(8.0f), boxH);
                fillRoundRect(g, pathR, S(7.0f), pal.inputBg);
                strokeRoundRect(g, pathR, S(7.0f), pal.inputBorder, 1.0f);
                g.DrawString(installDir.c_str(), -1, &bodyF,
                             Gdiplus::RectF(pathR.X + S(10.0f), pathR.Y, pathR.Width - S(18.0f), pathR.Height), &lsf, &pBr);

                drawButton(g, HitId::BrowseBtn, Gdiplus::RectF(pathR.X + pathR.Width + S(8.0f), pathR.Y, browseW, boxH), L"更改…", false);

                wchar_t spaceBuf[128]{};
                const double needMb = std::max(1.0, static_cast<double>(payloadRawBytes) / (1024.0 * 1024.0));
                std::swprintf(spaceBuf, std::size(spaceBuf), L"所需空间约 %.0f MB · 目标磁盘可用 %ls", needMb, formatFreeSpace(installDir).c_str());
                g.DrawString(spaceBuf, -1, &smallF, Gdiplus::PointF(px, pathY + S(65.0f)), &tBr);

                // Options
                const float optY = S(214.0f);
                g.DrawString(L"安装选项", -1, &lblF, Gdiplus::PointF(px, optY), &pBr);
                drawCheckbox(g, HitId::ChkDesktop, px, optY + S(24.0f), pw, L"创建桌面快捷方式", chkDesktop);
                drawCheckbox(g, HitId::ChkStartMenu, px, optY + S(52.0f), pw, L"创建开始菜单快捷方式", chkStartMenu);
                drawCheckbox(g, HitId::ChkAutostart, px, optY + S(80.0f), pw, L"开机自动启动 FontManager", chkAutostart);

                // Running warning banner
                if (runningWarning) {
                    const Gdiplus::RectF warnR(px, S(330.0f), pw, S(38.0f));
                    fillRoundRect(g, warnR, S(7.0f), pal.amberBg);
                    strokeRoundRect(g, warnR, S(7.0f), pal.amberFg, 1.0f);
                    Gdiplus::SolidBrush aBr(pal.amberFg);
                    g.DrawString(L"FontManager 正在运行，需先关闭才能覆盖文件", -1, &smallF,
                                 Gdiplus::RectF(warnR.X + S(10.0f), warnR.Y, warnR.Width - S(110.0f), warnR.Height), &lsf, &aBr);
                    drawButton(g, HitId::KillBtn, Gdiplus::RectF(warnR.X + warnR.Width - S(98.0f), warnR.Y + S(6.0f), S(90.0f), S(26.0f)), L"关闭并继续", true);
                }

                // Bottom action bar
                const float btnY = H - S(62.0f);
                const float btnH = S(38.0f);
                drawButton(g, HitId::SecondaryBtn, Gdiplus::RectF(px, btnY, S(92.0f), btnH), L"取消", false);
                drawButton(g, HitId::PrimaryBtn, Gdiplus::RectF(px + pw - S(148.0f), btnY, S(148.0f), btnH),
                           isUpgrade ? L"立即升级" : L"立即安装", true);
            } else if (page == Page::Config && mode == Mode::Uninstall) {
                g.DrawString(L"卸载 FontManager", -1, &h1F, Gdiplus::PointF(px, S(44.0f)), &pBr);
                g.DrawString(L"将移除主程序、Qt 6 运行时、快捷方式与卸载注册表项。", -1, &subF, Gdiplus::PointF(px, S(78.0f)), &sBr);

                const Gdiplus::RectF infoR(px, S(122.0f), pw, S(68.0f));
                fillRoundRect(g, infoR, S(8.0f), pal.cardBg);
                strokeRoundRect(g, infoR, S(8.0f), pal.cardBorder, 1.0f);
                g.DrawString(L"卸载目录", -1, &lblF, Gdiplus::PointF(infoR.X + S(14.0f), infoR.Y + S(12.0f)), &pBr);
                g.DrawString(installDir.c_str(), -1, &bodyF,
                             Gdiplus::RectF(infoR.X + S(14.0f), infoR.Y + S(34.0f), infoR.Width - S(28.0f), S(24.0f)), &lsf, &sBr);

                drawCheckbox(g, HitId::ChkPurgeData, px, S(214.0f), pw, L"同时删除个人配置与默认字体库（data / 字体库）", chkPurgeData);
                g.DrawString(L"未勾选时，你的字体库、标签、分组与快照数据将安全保留。", -1, &smallF, Gdiplus::PointF(px + S(25.0f), S(246.0f)), &tBr);

                if (runningWarning) {
                    const Gdiplus::RectF warnR(px, S(310.0f), pw, S(38.0f));
                    fillRoundRect(g, warnR, S(7.0f), pal.amberBg);
                    strokeRoundRect(g, warnR, S(7.0f), pal.amberFg, 1.0f);
                    Gdiplus::SolidBrush aBr(pal.amberFg);
                    g.DrawString(L"FontManager 正在运行，请先关闭后继续卸载", -1, &smallF,
                                 Gdiplus::RectF(warnR.X + S(10.0f), warnR.Y, warnR.Width - S(110.0f), warnR.Height), &lsf, &aBr);
                    drawButton(g, HitId::KillBtn, Gdiplus::RectF(warnR.X + warnR.Width - S(98.0f), warnR.Y + S(6.0f), S(90.0f), S(26.0f)), L"关闭并继续", true);
                }

                const float btnY = H - S(62.0f);
                const float btnH = S(38.0f);
                drawButton(g, HitId::SecondaryBtn, Gdiplus::RectF(px, btnY, S(92.0f), btnH), L"取消", false);
                drawButton(g, HitId::PrimaryBtn, Gdiplus::RectF(px + pw - S(148.0f), btnY, S(148.0f), btnH), L"确认卸载", true, true);
            } else if (page == Page::Working) {
                float pct = 0.0f;
                int stg = 0;
                std::wstring st, curF;
                {
                    std::lock_guard<std::mutex> lk(progressMu);
                    pct = progress; stg = stageIndex; st = statusText; curF = currentFileText;
                }
                g.DrawString(mode == Mode::Install ? L"正在安装 FontManager…" : L"正在卸载 FontManager…", -1, &h1F, Gdiplus::PointF(px, S(54.0f)), &pBr);
                g.DrawString(st.c_str(), -1, &subF, Gdiplus::PointF(px, S(90.0f)), &sBr);

                // Percentage readout
                wchar_t pctTxt[16]{};
                std::swprintf(pctTxt, std::size(pctTxt), L"%d%%", static_cast<int>(std::round(pct * 100.0f)));
                Gdiplus::Font pctF(L"Microsoft YaHei UI", S(28.0f), Gdiplus::FontStyleBold, Gdiplus::UnitPixel);
                g.DrawString(pctTxt, -1, &pctF, Gdiplus::PointF(px, S(136.0f)), &pBr);

                // Sleek rounded progress bar
                const Gdiplus::RectF trackR(px, S(182.0f), pw, S(9.0f));
                fillRoundRect(g, trackR, S(4.5f), pal.trackBg);
                const float fillW = std::max(S(9.0f), pw * pct);
                fillRoundRect(g, Gdiplus::RectF(trackR.X, trackR.Y, std::min(pw, fillW), trackR.Height), S(4.5f), pal.accentGreen);

                if (!curF.empty()) {
                    g.DrawString(curF.c_str(), -1, &smallF, Gdiplus::RectF(px, S(200.0f), pw, S(20.0f)), &lsf, &tBr);
                }

                // Stage checklist card
                const Gdiplus::RectF cardR(px, S(242.0f), pw, S(116.0f));
                fillRoundRect(g, cardR, S(8.0f), pal.cardBg);
                strokeRoundRect(g, cardR, S(8.0f), pal.cardBorder, 1.0f);
                const wchar_t *stepsInstall[3] = {
                    L"校验安装路径与运行状态",
                    L"解压主程序、Qt 6 运行时与 MCP 服务",
                    L"创建快捷方式、数据目录与卸载信息",
                };
                const wchar_t *stepsUninst[3] = {
                    L"移除快捷方式与系统注册项",
                    L"清理主程序与 Qt 6 运行时文件",
                    L"收尾目录与自清理",
                };
                const wchar_t **steps = (mode == Mode::Install) ? stepsInstall : stepsUninst;
                Gdiplus::SolidBrush gBr(pal.accentGreen);
                for (int i = 0; i < 3; ++i) {
                    const float sy = cardR.Y + S(16.0f) + i * S(30.0f);
                    const bool done = stg > i;
                    const bool active = stg == i;
                    if (done) {
                        g.FillEllipse(&gBr, cardR.X + S(16.0f), sy + S(4.0f), S(14.0f), S(14.0f));
                        Gdiplus::Pen cp(pal.dark ? Gdiplus::Color(255, 12, 12, 14) : Gdiplus::Color(255, 255, 255, 255), S(1.6f));
                        Gdiplus::PointF pts[3] = {
                            {cardR.X + S(19.5f), sy + S(11.0f)},
                            {cardR.X + S(22.0f), sy + S(13.8f)},
                            {cardR.X + S(26.5f), sy + S(8.2f)},
                        };
                        g.DrawLines(&cp, pts, 3);
                    } else if (active) {
                        g.FillEllipse(&pBr, cardR.X + S(19.0f), sy + S(7.0f), S(8.0f), S(8.0f));
                    } else {
                        Gdiplus::Pen ep(pal.divider, S(1.4f));
                        g.DrawEllipse(&ep, cardR.X + S(18.0f), sy + S(6.0f), S(10.0f), S(10.0f));
                    }
                    g.DrawString(steps[i], -1, &bodyF,
                                 Gdiplus::RectF(cardR.X + S(40.0f), sy, cardR.Width - S(52.0f), S(22.0f)), &lsf,
                                 done ? &pBr : (active ? &pBr : &tBr));
                }
            } else if (page == Page::Done) {
                // Big crisp green check emblem
                const float emSz = S(52.0f);
                const Gdiplus::RectF emR(px, S(54.0f), emSz, emSz);
                Gdiplus::SolidBrush gBgBr(pal.greenBg);
                g.FillEllipse(&gBgBr, emR);
                Gdiplus::Pen gRing(pal.accentGreen, S(1.8f));
                g.DrawEllipse(&gRing, emR);
                Gdiplus::Pen ckPen(pal.accentGreen, S(3.0f));
                ckPen.SetStartCap(Gdiplus::LineCapRound);
                ckPen.SetEndCap(Gdiplus::LineCapRound);
                ckPen.SetLineJoin(Gdiplus::LineJoinRound);
                Gdiplus::PointF pts[3] = {
                    {emR.X + emSz * 0.28f, emR.Y + emSz * 0.52f},
                    {emR.X + emSz * 0.44f, emR.Y + emSz * 0.68f},
                    {emR.X + emSz * 0.74f, emR.Y + emSz * 0.34f},
                };
                g.DrawLines(&ckPen, pts, 3);

                g.DrawString(mode == Mode::Install ? L"FontManager 安装完成" : L"FontManager 已卸载", -1, &h1F, Gdiplus::PointF(px, S(124.0f)), &pBr);

                if (mode == Mode::Install) {
                    const Gdiplus::RectF cardR(px, S(168.0f), pw, S(94.0f));
                    fillRoundRect(g, cardR, S(8.0f), pal.cardBg);
                    strokeRoundRect(g, cardR, S(8.0f), pal.cardBorder, 1.0f);
                    g.DrawString(L"安装目录", -1, &lblF, Gdiplus::PointF(cardR.X + S(14.0f), cardR.Y + S(12.0f)), &pBr);
                    g.DrawString(installDir.c_str(), -1, &bodyF,
                                 Gdiplus::RectF(cardR.X + S(14.0f), cardR.Y + S(33.0f), cardR.Width - S(28.0f), S(20.0f)), &lsf, &sBr);
                    g.DrawString(L"提示：打开「设置 → 本地 API」即可一键复制 MCP 配置接入 AI。", -1, &smallF,
                                 Gdiplus::PointF(cardR.X + S(14.0f), cardR.Y + S(62.0f)), &tBr);

                    drawCheckbox(g, HitId::ChkLaunch, px, S(282.0f), pw, L"立即启动 FontManager", chkLaunch);
                } else {
                    g.DrawString(chkPurgeData ? L"程序文件与个人数据已全部清理完成。" : L"程序已移除，你的个人字体库与数据目录仍保留在原位置。",
                                 -1, &subF, Gdiplus::RectF(px, S(168.0f), pw, S(50.0f)), nullptr, &sBr);
                }

                const float btnY = H - S(62.0f);
                const float btnH = S(38.0f);
                drawButton(g, HitId::PrimaryBtn, Gdiplus::RectF(px + pw - S(152.0f), btnY, S(152.0f), btnH),
                           (mode == Mode::Install && chkLaunch) ? L"完成并启动" : L"完成", true);
            } else if (page == Page::Error) {
                std::wstring err;
                { std::lock_guard<std::mutex> lk(progressMu); err = errorText; }
                g.DrawString(mode == Mode::Install ? L"安装未能完成" : L"卸载出现异常", -1, &h1F, Gdiplus::PointF(px, S(54.0f)), &pBr);
                const Gdiplus::RectF errR(px, S(104.0f), pw, S(130.0f));
                fillRoundRect(g, errR, S(8.0f), pal.amberBg);
                strokeRoundRect(g, errR, S(8.0f), pal.amberFg, 1.0f);
                Gdiplus::SolidBrush aBr(pal.amberFg);
                g.DrawString(err.c_str(), -1, &bodyF,
                             Gdiplus::RectF(errR.X + S(14.0f), errR.Y + S(14.0f), errR.Width - S(28.0f), errR.Height - S(28.0f)), nullptr, &aBr);

                const float btnY = H - S(62.0f);
                const float btnH = S(38.0f);
                drawButton(g, HitId::SecondaryBtn, Gdiplus::RectF(px, btnY, S(104.0f), btnH), L"返回修改", false);
                drawButton(g, HitId::PrimaryBtn, Gdiplus::RectF(px + pw - S(112.0f), btnY, S(112.0f), btnH), L"关闭", true);
            }

            // Outer 1px crisp border
            Gdiplus::Pen outerPen(pal.divider, 1.0f);
            g.DrawRectangle(&outerPen, 0.5f, 0.5f, W - 1.0f, H - 1.0f);
        }

        ::BitBlt(hdc, 0, 0, width, height, memDC, 0, 0, SRCCOPY);
        ::SelectObject(memDC, oldBmp);
        ::DeleteObject(bmp);
        ::DeleteDC(memDC);
    }

    HitId hitTest(int x, int y) const {
        const float fx = static_cast<float>(x), fy = static_cast<float>(y);
        for (auto it = hits.rbegin(); it != hits.rend(); ++it) {
            if (it->rect.Contains(fx, fy)) return it->id;
        }
        return HitId::None;
    }

    void handleClick(HitId id) {
        if (working.load() && id != HitId::MinBtn) return;
        switch (id) {
        case HitId::MinBtn:
            ::ShowWindow(hwnd, SW_MINIMIZE);
            break;
        case HitId::CloseBtn:
            if (!working.load()) ::DestroyWindow(hwnd);
            break;
        case HitId::BrowseBtn: {
            if (page != Page::Config || mode != Mode::Install) break;
            std::wstring picked = pickFolder(hwnd, installDir);
            if (!picked.empty()) {
                installDir = picked;
                isUpgrade = safeExists(fs::path(installDir) / kExeName);
                runningWarning = isAppRunning(fs::path(installDir));
                ::InvalidateRect(hwnd, nullptr, FALSE);
            }
            break;
        }
        case HitId::KillBtn:
            if (page != Page::Config) break;
            closeRunningApp(fs::path(installDir));
            runningWarning = isAppRunning(fs::path(installDir));
            ::InvalidateRect(hwnd, nullptr, FALSE);
            if (!runningWarning) {
                if (mode == Mode::Install) startInstall();
                else startUninstall();
            }
            break;
        case HitId::ChkDesktop:
            if (page == Page::Config) { chkDesktop = !chkDesktop; ::InvalidateRect(hwnd, nullptr, FALSE); }
            break;
        case HitId::ChkStartMenu:
            if (page == Page::Config) { chkStartMenu = !chkStartMenu; ::InvalidateRect(hwnd, nullptr, FALSE); }
            break;
        case HitId::ChkAutostart:
            if (page == Page::Config) { chkAutostart = !chkAutostart; ::InvalidateRect(hwnd, nullptr, FALSE); }
            break;
        case HitId::ChkLaunch:
            if (page == Page::Done) { chkLaunch = !chkLaunch; ::InvalidateRect(hwnd, nullptr, FALSE); }
            break;
        case HitId::ChkPurgeData:
            if (page == Page::Config) { chkPurgeData = !chkPurgeData; ::InvalidateRect(hwnd, nullptr, FALSE); }
            break;
        case HitId::SecondaryBtn:
            if (page == Page::Error) {
                page = Page::Config;
                hits.clear(); hovered = HitId::None; pressed = HitId::None;
                ::InvalidateRect(hwnd, nullptr, FALSE);
            } else if (!working.load()) {
                ::DestroyWindow(hwnd);
            }
            break;
        case HitId::PrimaryBtn:
            if (page == Page::Config) {
                if (mode == Mode::Install) startInstall();
                else startUninstall();
            } else if (page == Page::Done) {
                if (mode == Mode::Install && chkLaunch) {
                    const fs::path exe = fs::path(installDir) / kExeName;
                    ::ShellExecuteW(nullptr, L"open", exe.c_str(), nullptr, installDir.c_str(), SW_SHOWNORMAL);
                } else if (mode == Mode::Uninstall) {
                    scheduleSelfDelete();
                }
                ::DestroyWindow(hwnd);
            } else if (page == Page::Error) {
                ::DestroyWindow(hwnd);
            }
            break;
        default:
            break;
        }
    }
};

void applyWin11Frame(HWND hwnd, bool dark) {
    const BOOL d = dark ? TRUE : FALSE;
    const DWORD round = 2; // DWMWCP_ROUND
    const MARGINS m{0, 0, 0, 1};
    ::DwmSetWindowAttribute(hwnd, 20, &d, sizeof(d));
    ::DwmSetWindowAttribute(hwnd, 33, &round, sizeof(round));
    ::DwmExtendFrameIntoClientArea(hwnd, &m);
}

LRESULT CALLBACK wndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    auto *app = reinterpret_cast<InstallerApp *>(::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (msg == WM_NCCREATE) {
        auto *cs = reinterpret_cast<CREATESTRUCTW *>(lp);
        app = static_cast<InstallerApp *>(cs->lpCreateParams);
        app->hwnd = hwnd;
        ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(app));
        return TRUE;
    }
    if (!app) return ::DefWindowProcW(hwnd, msg, wp, lp);

    switch (msg) {
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        HDC hdc = ::BeginPaint(hwnd, &ps);
        RECT rc{};
        ::GetClientRect(hwnd, &rc);
        app->paint(hdc, rc.right - rc.left, rc.bottom - rc.top);
        ::EndPaint(hwnd, &ps);
        return 0;
    }
    case WM_ERASEBKGND:
        return 1;
    case WM_NCHITTEST: {
        POINT pt{GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
        ::ScreenToClient(hwnd, &pt);
        if (app->hitTest(pt.x, pt.y) == HitId::None) return HTCAPTION;
        return HTCLIENT;
    }
    case WM_SETCURSOR: {
        if (LOWORD(lp) == HTCLIENT) {
            POINT pt{};
            ::GetCursorPos(&pt);
            ::ScreenToClient(hwnd, &pt);
            HitId h = app->hitTest(pt.x, pt.y);
            const bool hand = (h != HitId::None && h != HitId::CloseBtn && h != HitId::MinBtn);
            ::SetCursor(::LoadCursorW(nullptr, hand ? IDC_HAND : IDC_ARROW));
            return TRUE;
        }
        break;
    }
    case WM_MOUSEMOVE: {
        if (!app->trackingMouse) {
            TRACKMOUSEEVENT tme{sizeof(tme), TME_LEAVE, hwnd, 0};
            ::TrackMouseEvent(&tme);
            app->trackingMouse = true;
        }
        HitId next = app->hitTest(GET_X_LPARAM(lp), GET_Y_LPARAM(lp));
        if (next != app->hovered) {
            app->hovered = next;
            ::InvalidateRect(hwnd, nullptr, FALSE);
        }
        return 0;
    }
    case WM_MOUSELEAVE:
        app->trackingMouse = false;
        if (app->hovered != HitId::None) {
            app->hovered = HitId::None;
            ::InvalidateRect(hwnd, nullptr, FALSE);
        }
        return 0;
    case WM_LBUTTONDOWN: {
        HitId h = app->hitTest(GET_X_LPARAM(lp), GET_Y_LPARAM(lp));
        if (h != HitId::None) {
            app->pressed = h;
            ::SetCapture(hwnd);
            ::InvalidateRect(hwnd, nullptr, FALSE);
        }
        return 0;
    }
    case WM_LBUTTONUP: {
        if (app->pressed != HitId::None) {
            const HitId was = app->pressed;
            app->pressed = HitId::None;
            ::ReleaseCapture();
            const HitId h = app->hitTest(GET_X_LPARAM(lp), GET_Y_LPARAM(lp));
            ::InvalidateRect(hwnd, nullptr, FALSE);
            if (h == was) app->handleClick(h);
        }
        return 0;
    }
    case WM_CAPTURECHANGED:
        if (app->pressed != HitId::None) {
            app->pressed = HitId::None;
            ::InvalidateRect(hwnd, nullptr, FALSE);
        }
        return 0;
    case WM_DPICHANGED: {
        const UINT nextDpi = HIWORD(wp);
        if (nextDpi > 0) app->dpi = nextDpi;
        auto *suggested = reinterpret_cast<RECT *>(lp);
        ::SetWindowPos(hwnd, nullptr, suggested->left, suggested->top,
                       suggested->right - suggested->left, suggested->bottom - suggested->top,
                       SWP_NOZORDER | SWP_NOACTIVATE);
        ::InvalidateRect(hwnd, nullptr, FALSE);
        return 0;
    }
    case WM_APP_PROGRESS:
        ::InvalidateRect(hwnd, nullptr, FALSE);
        return 0;
    case WM_APP_DONE:
        app->page = (wp == 1) ? Page::Done : Page::Error;
        app->hits.clear(); app->hovered = HitId::None; app->pressed = HitId::None;
        ::InvalidateRect(hwnd, nullptr, FALSE);
        return 0;
    case WM_CLOSE:
        if (app->working.load()) return 0;
        ::DestroyWindow(hwnd);
        return 0;
    case WM_DESTROY:
        if (app->worker.joinable()) app->worker.join();
        if (app->mode == Mode::Uninstall && app->page == Page::Done) app->scheduleSelfDelete();
        ::PostQuitMessage(0);
        return 0;
    default:
        break;
    }
    return ::DefWindowProcW(hwnd, msg, wp, lp);
}

} // namespace

int WINAPI wWinMain(HINSTANCE hInst, HINSTANCE, PWSTR, int) {
    ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

    // Parse command line (/S, --uninstall, /D=... supporting both quoted & NSIS-style unquoted paths with spaces)
    const std::wstring rawCmd(::GetCommandLineW());
    int argc = 0;
    LPWSTR *argv = ::CommandLineToArgvW(rawCmd.c_str(), &argc);
    bool silent = false;
    bool uninstallArg = false;
    std::wstring customDir;
    for (int i = 1; i < argc; ++i) {
        std::wstring a(argv[i]);
        std::wstring lo = a;
        std::transform(lo.begin(), lo.end(), lo.begin(), ::towlower);
        if (lo == L"/s" || lo == L"--silent") silent = true;
        else if (lo == L"--uninstall" || lo == L"/uninstall") uninstallArg = true;
        else if (lo.rfind(L"/d=", 0) == 0) {
            customDir = a.substr(3);
            while (!customDir.empty() && (customDir.front() == L'"' || customDir.front() == L'\'')) customDir.erase(customDir.begin());
            while (!customDir.empty() && (customDir.back() == L'"' || customDir.back() == L'\'')) customDir.pop_back();
        }
    }
    if (argv) ::LocalFree(argv);
    // Support NSIS-style trailing unquoted `/D=C:\Path With Spaces`
    {
        std::wstring rawLo = rawCmd;
        std::transform(rawLo.begin(), rawLo.end(), rawLo.begin(), ::towlower);
        size_t pos = rawLo.find(L" /d=");
        if (pos == std::wstring::npos) pos = rawLo.find(L"\t/d=");
        if (pos != std::wstring::npos) {
            std::wstring tail = rawCmd.substr(pos + 4);
            while (!tail.empty() && (tail.back() == L' ' || tail.back() == L'\t')) tail.pop_back();
            if (!tail.empty() && tail.front() != L'"' && tail.front() != L'\'' && tail.find(L' ') != std::wstring::npos) {
                customDir = tail;
            }
        }
    }

    const fs::path selfPath(currentExePath());
    std::wstring selfName = selfPath.filename().wstring();
    std::transform(selfName.begin(), selfName.end(), selfName.begin(), ::towlower);

    InstallerApp app;
    app.mode = (uninstallArg || selfName == L"uninstall.exe") ? Mode::Uninstall : Mode::Install;
    if (app.mode == Mode::Uninstall) {
        const fs::path selfDir = selfPath.parent_path();
        if (selfName == L"uninstall.exe" && !isUnsafeUninstallDir(selfDir)) {
            app.installDir = selfDir.wstring();
        } else {
            const std::wstring regDir = readRegString(HKEY_CURRENT_USER, kUninstallRegKey, L"InstallLocation");
            if (!regDir.empty() && !isUnsafeUninstallDir(fs::path(regDir))) {
                app.installDir = regDir;
            } else if (!isUnsafeUninstallDir(selfDir)) {
                app.installDir = selfDir.wstring();
            } else {
                app.installDir.clear();
            }
        }
    } else {
        app.probePayloadSize();
        if (!customDir.empty()) {
            app.installDir = customDir;
            app.isUpgrade = safeExists(fs::path(customDir) / kExeName);
        } else {
            app.installDir = defaultInstallDir(app.isUpgrade);
        }
    }

    if (app.mode == Mode::Install && app.isUpgrade) {
        app.chkAutostart = !readRegString(HKEY_CURRENT_USER, kRunRegKey, kRunValueName).empty();
        const fs::path desk = knownFolder(FOLDERID_Desktop);
        if (!desk.empty()) app.chkDesktop = safeExists(desk / L"FontManager.lnk");
    }

    if (silent) {
        const fs::path targetDir(app.installDir);
        if (isAppRunning(targetDir) && !closeRunningApp(targetDir)) {
            ::CoUninitialize();
            return 1;
        }
        std::wstring err = (app.mode == Mode::Install)
            ? app.runInstallWork(targetDir, app.chkDesktop, true, app.chkAutostart, selfPath.wstring())
            : app.runUninstallWork(targetDir, false);
        if (app.mode == Mode::Uninstall && err.empty()) app.scheduleSelfDelete();
        ::CoUninitialize();
        return err.empty() ? 0 : 1;
    }

    Gdiplus::GdiplusStartupInput gdipIn;
    ULONG_PTR gdipToken = 0;
    Gdiplus::GdiplusStartup(&gdipToken, &gdipIn, nullptr);

    app.pal = makePalette(isSystemDark());
    app.appIcon = loadPngResource(201);
    app.runningWarning = isAppRunning(fs::path(app.installDir));

    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.lpfnWndProc = wndProc;
    wc.hInstance = hInst;
    wc.hIcon = static_cast<HICON>(::LoadImageW(hInst, MAKEINTRESOURCEW(101), IMAGE_ICON, 0, 0, LR_DEFAULTSIZE | LR_SHARED));
    wc.hIconSm = static_cast<HICON>(::LoadImageW(hInst, MAKEINTRESOURCEW(101), IMAGE_ICON, 16, 16, LR_SHARED));
    wc.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kWindowClass;
    ::RegisterClassExW(&wc);

    // Compute initial DPI on primary/cursor monitor
    POINT curPt{};
    ::GetCursorPos(&curPt);
    HMONITOR hMon = ::MonitorFromPoint(curPt, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    ::GetMonitorInfoW(hMon, &mi);
    HDC screenDC = ::GetDC(nullptr);
    app.dpi = screenDC ? static_cast<UINT>(::GetDeviceCaps(screenDC, LOGPIXELSX)) : 96;
    if (screenDC) ::ReleaseDC(nullptr, screenDC);
    if (app.dpi == 0) app.dpi = 96;

    const int winW = static_cast<int>(std::round(app.S(static_cast<float>(kWinDipW))));
    const int winH = static_cast<int>(std::round(app.S(static_cast<float>(kWinDipH))));
    const int wx = mi.rcWork.left + (mi.rcWork.right - mi.rcWork.left - winW) / 2;
    const int wy = mi.rcWork.top + (mi.rcWork.bottom - mi.rcWork.top - winH) / 2;

    HWND hwnd = ::CreateWindowExW(
        WS_EX_APPWINDOW,
        kWindowClass,
        app.mode == Mode::Install ? L"FontManager 安装程序" : L"FontManager 卸载程序",
        WS_POPUP | WS_MINIMIZEBOX | WS_SYSMENU,
        wx, wy, winW, winH,
        nullptr, nullptr, hInst, &app);

    if (hwnd) {
        using GetDpiFn = UINT(WINAPI *)(HWND);
        if (auto fn = reinterpret_cast<GetDpiFn>(::GetProcAddress(::GetModuleHandleW(L"user32.dll"), "GetDpiForWindow"))) {
            if (UINT realDpi = fn(hwnd); realDpi > 0 && realDpi != app.dpi) {
                app.dpi = realDpi;
                const int rw = static_cast<int>(std::round(app.S(static_cast<float>(kWinDipW))));
                const int rh = static_cast<int>(std::round(app.S(static_cast<float>(kWinDipH))));
                const int rx = mi.rcWork.left + (mi.rcWork.right - mi.rcWork.left - rw) / 2;
                const int ry = mi.rcWork.top + (mi.rcWork.bottom - mi.rcWork.top - rh) / 2;
                ::SetWindowPos(hwnd, nullptr, rx, ry, rw, rh, SWP_NOZORDER | SWP_NOACTIVATE);
            }
        }
        applyWin11Frame(hwnd, app.pal.dark);
        ::ShowWindow(hwnd, SW_SHOW);
        ::UpdateWindow(hwnd);

        MSG msg{};
        while (::GetMessageW(&msg, nullptr, 0, 0) > 0) {
            ::TranslateMessage(&msg);
            ::DispatchMessageW(&msg);
        }
    }

    app.appIcon.reset();
    Gdiplus::GdiplusShutdown(gdipToken);
    ::CoUninitialize();
    return 0;
}
