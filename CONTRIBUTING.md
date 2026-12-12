# Contributing to FontManager-Qt

Thank you for your interest in contributing to **FontManager-Qt**! This guide covers the project structure, coding conventions, localization requirements, and verification checks for this Qt 6 Quick + Rust desktop edition.

Not a coder? Translations are one of the easiest and most valuable ways to help — see [docs/TRANSLATING.md](docs/TRANSLATING.md). Bug reports and feature ideas are always welcome in [Issues](../../issues).

> **Note:** FontManager-Qt is an independent Windows x64 derivative of `IIEOzo/FontManager` built with **Qt 6 Quick (QML) + Rust CXX FFI**. Please submit issues and pull requests for this edition here rather than to the upstream Tauri repository.

---

## Project Layout

- `crates/fontmanager-core/` — Pure Rust font management engine (scanning, parsing, activation, snapshots, deduplication, online fonts, auto-update, etc.).
- `crates/fontmanager-ffi/` — CXX FFI bridge, `swash` 4K glyph rasterizer, local loopback HTTP API server, 9-locale JSON bundles, and invariant/property tests.
- `qt-ui/cpp/` — Qt 6 C++ host (`FontBackend`, `FontFamilyModel`, `FontPreviewItem`, `IconImageProvider`, tray/hotkey manager, Win32 helpers).
- `qt-ui/qml/` — Qt 6 Quick (QML) UI views and components.
- `qt-ui/installer/` — Native Win32/GDI+ LZMS self-extracting installer/uninstaller.
- `mcp/` — Standalone zero-dependency Node.js MCP server (`mcp/index.mjs`).
- `scripts/` — Windows portable packaging and installer build scripts.
- `tests/` — MCP server unit tests (`tests/mcpTools.test.ts`).

---

## Coding & UI Conventions

### QML & Static Contracts
- **Keep QML reactive and clean**: Avoid `parent.parent.` chains, and ensure every `LucideIcon` name exists in `qt-ui/cpp/IconImageProvider.cpp`.
- **Reactive localization**: All user-facing QML strings must go through `Theme.t("key", "fallback", { ... })` (or `Theme.tp("baseKey", count, "fallback", { ... })` for CLDR pluralized counts), and C++ user-facing tray/toast strings must use `trKey` / `trFmt` with `QStringLiteral("qt.*")`. For JS array models (`Repeater.model`, `UiSeg.options`), read `var _r = Theme.localeRev;` inside the binding block so runtime language switching updates immediately.
- **No WebView2 / Chromium**: Keep the shell purely native Qt 6 Quick + Rust to preserve low memory footprint and instant startup.
- **Memory & background hygiene**: Avoid unbounded image/font caches or unnecessary polling timers when the window is hidden to the tray.

### Interface Text Must Be Translated
FontManager-Qt ships in 9 languages under `crates/fontmanager-ffi/locales/`:
`zh-CN`, `zh-TW`, `en`, `ja`, `de`, `es`, `fr`, `pt-BR`, `ru`.

Whenever you add, rename, or remove any user-visible string:
1. Update **all 9 JSON files** in `crates/fontmanager-ffi/locales/` using natural, regionally idiomatic phrasing (avoid literal machine translation).
2. Run `cargo test --workspace --lib` — the automated contract test `inv_15_qml_i18n_keys_exist_in_all_locales` verifies QML `Theme.t(...)` keys, `Theme.tp(...)` CLDR plural forms, C++ `QStringLiteral("qt.*")` keys, and exact `{placeholder}` parity across all 9 locales (while `inv_16_library_scope_isolates_curation_across_dir_switches` verifies per-library curation isolation).

---

## Verification Before Opening a Pull Request

Run the test suites (no Qt installation required for Rust + MCP tests):

```powershell
# Rust core, FFI, QML static contracts, and 9-locale i18n checks
cargo test --workspace --lib

# Standalone MCP server unit tests (Node.js 18+)
node --test tests/mcpTools.test.ts
```

If you modified `qt-ui/cpp/` or `qt-ui/qml/`, also build and smoke-test the Qt 6 Release binary from a Developer PowerShell for VS 2022:

```powershell
cmake -S qt-ui -B qt-ui/build -G Ninja `
  -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_PREFIX_PATH="C:/Qt/6.8.2/msvc2022_64"
cmake --build qt-ui/build
```

Also please:
- **Keep PRs focused and reviewable** — one bug fix or feature per pull request.
- **Do not commit build artifacts or local temp files** — check `git status` before pushing.
- **Review AI-generated code carefully** — test every path you submit on a real Windows machine.

---

## Reporting Bugs

Please open an issue with:
- Windows version, display scaling (e.g. 100% / 150% / 200%), and FontManager-Qt version;
- Expected vs. actual behavior and clear reproduction steps;
- Relevant logs from your app data directory (`<install_dir>\data\` or `%APPDATA%\FontManager\`, e.g. `activation.log` for font activation issues).

---

## License

FontManager-Qt is licensed under **GNU General Public License v3.0** (`GPL-3.0-only`, see [LICENSE](LICENSE)). By contributing, you agree that your contributions will be licensed under the same terms.
