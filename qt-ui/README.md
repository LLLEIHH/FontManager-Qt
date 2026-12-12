# FontManager Qt 6 Quick Shell (`qt-ui`)

Native Qt 6 Quick (QML) + Rust (`fontmanager-core` / `fontmanager-ffi`) desktop shell for **FontManager-Qt**.

## Key Architectural Goals

1. **Low Memory (~110–140 MB active depending on DPI & library size, < 40 MB in tray)**:
   - Zero Chromium / WebView2 / `QtWebEngine` baseline overhead.
   - Single-source-of-truth font index in Rust shared via `Arc<Vec<FontFace>>` and exposed through `QAbstractListModel` (`FontFamilyModel`) without full-library JSON copies.
   - Rust `swash` 4K DPR-aware glyph rasterizer (`FontPreviewItem`) backed by a strictly byte-bounded LRU cache (default 24 MB bitmaps + 16 MB idle-evicting raw font bytes, freeing CPU `QImage` buffers immediately after GPU texture upload and dropping preview textures when hidden to tray).
   - Automatic `QQuickWindow::releaseResources()` + preview cache purge when minimized to tray, with clean re-rendering on window restore.
2. **True 4K & Multi-Monitor HiDPI**:
   - `Qt::HighDpiScaleFactorRoundingPolicy::PassThrough` for crisp fractional Windows scaling (125% / 150% / 175% / 200%).
   - Per-Monitor DPI via `GetDpiForWindow(hwnd)` (fixing legacy `GetDeviceCaps` primary-screen DPI mismatch).
   - Independent UI density scaling (`Auto`, `80%` .. `200%`), physical-pixel hairline alignment (`Theme.hairline(dpr)`), native DirectWrite small-text rendering, Windows 11 hardware DWM Mica/Acrylic backdrop, and responsive multi-column 4K layout.
3. **Native Windows Integration & Runtime i18n**:
   - Single-instance wake & CLI forwarding (`WM_COPYDATA`), Windows Explorer restart tray auto-recovery (`TaskbarCreated`), global hotkey conflict rollback (`TrayAndHotkeyManager`), and lock-free crash logging.
   - Single-source version stamping via `qt-ui/CMakeLists.txt` → `qt-ui/resources/app.rc.in` and `qt-ui/installer/installer.rc`.
   - Zero-restart 9-locale runtime localization with CLDR pluralization (`Theme.t` / `Theme.tp`) plus localized tray menus and C++ backend toasts (`trKey` / `trFmt`).

## Prerequisites (Windows x64 MSVC)

- Rust toolchain (`rustc` + `cargo`, `x86_64-pc-windows-msvc`)
- Visual Studio 2022 Build Tools (MSVC v143 + Windows 10/11 SDK)
- CMake 3.22+ and Ninja
- **Qt 6.7+ (`msvc2022_64`)** — install via [Qt Online Installer](https://www.qt.io/download-qt-installer-oss) or `aqtinstall`:
  ```powershell
  pip install aqtinstall
  aqt install-qt windows desktop 6.8.2 win64_msvc2022_64 -O C:\Qt
  ```

## Build & Run

```powershell
# Run from Developer PowerShell for VS 2022 (or with MSVC vcvars64 active):
cmake -S qt-ui -B qt-ui/build -G Ninja `
  -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_PREFIX_PATH="C:/Qt/6.8.2/msvc2022_64"

cmake --build qt-ui/build
.\qt-ui\build\FontManagerQt.exe
```

## Testing the Rust Core & FFI Without Qt Installed

The entire Rust backend (`fontmanager-core`) and 4K rasterizer / FFI engine (`fontmanager-ffi`) compile and run unit tests independently of Qt:

```powershell
cargo test --workspace --lib
```
