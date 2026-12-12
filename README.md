<a name="简体中文"></a>

**简体中文** | [English](#english)

---

<div align="center">

<img src="qt-ui/resources/app-icon.png" alt="FontManager-Qt icon" width="104" />

# FontManager-Qt

**基于 Qt 6 Quick + Rust 原生引擎的 Windows 高性能本地字体管理器**

无 WebView2 / Chromium 内存开销 · 1:1 物理像素 4K 锐利预览 · 本地离线优先 · 支持设计软件联动、本地 API 与 MCP

<br>

[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue?style=flat-square)](LICENSE)
[![Version](https://img.shields.io/badge/Version-1.0.4-gray?style=flat-square)](../../releases)
[![Platform](https://img.shields.io/badge/Platform-Windows%20x64-gray?style=flat-square)](#-从源码构建)
[![Built with Qt 6 + Rust](https://img.shields.io/badge/Built%20with-Qt%206%20Quick%20%2B%20Rust-41CD52?style=flat-square)](qt-ui/README.md)

<br>

**[⬇ 下载最新版本](../../releases/latest)** ·
**[🐛 反馈问题](../../issues)** ·
**[🛠 构建说明](qt-ui/README.md)** ·
**[🔌 本地 API 规范](docs/PLUGINS.md)** ·
**[🤖 MCP 服务](mcp/README.md)** ·
**[📝 更新日志](CHANGELOG.md)** ·
**[🤝 参与贡献](CONTRIBUTING.md)**

</div>

---

> **开源致谢与修改声明（GNU GPL v3.0）**
>
> 本项目是基于 **[IIEOzo/FontManager](https://github.com/706972745/FontManager)**（`Copyright © 2026 IIEOzo`）衍生创建的独立版本（`Copyright © 2026 LLLEIHH`，始于 2026 年），保留并演进其 Rust 字体管理核心，将桌面端完整重写为 **Qt 6 Quick (QML) + Rust CXX FFI** 原生架构，并附带独立 Win32/GDI+ 安装程序。
>
> - 本项目完整遵循原作者的 **GNU General Public License v3.0** 协议开源发布，按“现状”提供且不附带任何担保（NO WARRANTY），详见 [LICENSE](LICENSE)。
> - 如在使用本 Qt6 版本时遇到 Bug 或有功能建议，请直接在本仓库 [Issues](../../issues) 提交，**请勿向原版 Tauri 仓库反馈本衍生版的问题**。

---

## ✨ 核心特性

- **原生低占用架构**：纯 Qt 6 Quick (QML) + Rust (`fontmanager-core` / `fontmanager-ffi`)，完全移除 WebView2 / Chromium / `QtWebEngine`，常态私有内存约 `110–140 MB`（视字库规模与屏幕 DPI 而定，空闲自动回收原始字体文件缓存），最小化到托盘自动释放预览缓存与图形资源（`< 40 MB`）。
- **真 4K / 多屏 HiDPI 锐利渲染**：开启 `PassThrough` 分数缩放与每显示器 Per-Monitor DPI 感知；由纯 Rust `swash` 光栅化引擎按物理像素 1:1 渲染字形预览，并带严格字节上限的 LRU 缓存。
- **按需启停与临时会话启用**：支持按字族或单字重即时启用/停用，支持关闭软件自动卸载的会话级启用，不污染系统字体目录。
- **一键套用设计软件**：自动检测并一键将当前字体套用到 Photoshop、Illustrator、CorelDRAW 等设计软件。
- **完整整理工作流**：
  - 最多 3 个独立字体库一键切换，带自定义库文件夹图标，且各字库的标签/分组/评分/备注/快照独立隔离（`library_scope`）；
  - 10 色语义标签、标签分组、收藏/评分、版权状态（含限时授权 `timelimited` 与到期提醒）；
  - 可导入导出的 `.S-FontManager` 快照、`.P-FontManager` 整包与 `.D-FontManager` 整理数据；
  - 最多 6 个字族同屏对比，支持可变字体轴与 OpenType 特性预览；
  - SHA-256 查重与系统字体去重清理。
- **全局快捷面板与系统托盘**：支持 `Alt+\`` 全局唤起 QuickBar、自定义无边框标题栏、单实例唤醒与命令行转发、资源管理器重启后托盘自动恢复。
- **9 种语言实时切换与智能更新**：内置简体中文、繁體中文、English、日本語、Deutsch、Español、Français、Português (BR)、Русский 9 套地道本地化语言包（覆盖全部 QML 界面、CLDR 复数规则、托盘菜单与 C++ Toast 提示，设置内即时生效无需重启）；支持可选「下载安装包手动更新 / 后台自动静默更新」与官方 SHA-256 校验。
- **在线字库、本地 API 与 AI MCP 生态**：内置 Google Fonts / Fontsource 在线浏览与下载；提供 `127.0.0.1` 回环本地 HTTP API（Bearer 令牌 + 两道危险操作授权闸门，支持按 `ZFM_CLIENT_NAME` 区分客户端）；随包附带零依赖独立 MCP Server（[mcp/index.mjs](mcp/index.mjs)，提供 18 个 Qt 6 核心工具，支持 AI 版权审计 `inspect_fonts` 与 500 字族原子批量整理 `batch_curate`）。

## 📁 仓库结构

```text
FontManager-Qt/
├── crates/
│   ├── fontmanager-core/   # 纯 Rust 核心引擎（扫描、解析、启停、快照、查重、在线字库、更新检查等）
│   └── fontmanager-ffi/    # CXX FFI 桥接层、4K 光栅化器、本地 HTTP API 服务与不变式/属性测试
├── qt-ui/
│   ├── cpp/                # Qt 6 C++ 宿主（FontBackend、FontFamilyModel、托盘/热键、Win32 窗口辅助）
│   ├── qml/                # Qt 6 Quick (QML) 界面组件
│   ├── installer/          # 原生 Win32/GDI+ + LZMS 自解压安装/卸载程序
│   └── resources/          # 应用图标与 Windows 资源文件
├── mcp/                    # 零依赖 Node.js MCP Server（对接本地 HTTP API）
├── scripts/                # 精简绿色版打包脚本（含 MSVC 运行库）与安装包构建脚本
├── docs/                   # 本地 HTTP API / 外部集成规范与多语言翻译指南
└── tests/                  # MCP 工具集单元测试
```

## 🛠 从源码构建

### 环境要求（Windows x64 MSVC）

- Rust 工具链（`x86_64-pc-windows-msvc`）
- Visual Studio 2022 Build Tools（MSVC v143 + Windows 10/11 SDK）
- CMake 3.22+ 与 Ninja
- **Qt 6.7+ (`msvc2022_64`)**（推荐 Qt 6.8.2，可通过 Qt Online Installer 或 `aqtinstall` 安装）：
  ```powershell
  pip install aqtinstall
  aqt install-qt windows desktop 6.8.2 win64_msvc2022_64 -O C:\Qt
  ```

### 编译运行

在 **Developer PowerShell for VS 2022**（或已加载 MSVC `vcvars64` 的终端）中执行：

```powershell
cmake -S qt-ui -B qt-ui/build -G Ninja `
  -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_PREFIX_PATH="C:/Qt/6.8.2/msvc2022_64"

cmake --build qt-ui/build
.\qt-ui\build\FontManagerQt.exe
```

### 打包精简绿色版与安装程序

```powershell
# 1. 生成仅包含必要 Qt 与 MSVC 运行库 DLL 的精简便携目录（dist/FontManagerQt-win-x64/）
.\scripts\package-qt-release.ps1

# 2. 构建自定义 Win32/GDI+ LZMS 自解压安装包（dist/FontManager-1.0.4-Setup-x64.exe）
#    主程序与安装包版本信息统一由 qt-ui/CMakeLists.txt 单源注入
.\scripts\build-qt-installer.ps1
```

### 运行测试（无需安装 Qt）

```powershell
# Rust 核心引擎与 FFI 单元测试 + 属性测试
cargo test --workspace --lib

# MCP Server 单元测试（Node.js 18+）
node --test tests/mcpTools.test.ts
```

## 📜 开源协议与致谢

- 原项目：**[IIEOzo/FontManager](https://github.com/706972745/FontManager)** — Copyright © 2026 [IIEOzo](https://github.com/706972745)
- 本衍生版本：**FontManager-Qt** — Copyright © 2026 [LLLEIHH](https://github.com/LLLEIHH)
- 许可证：**GNU General Public License v3.0**（[LICENSE](LICENSE)）。Qt 6 开源版采用 LGPLv3 / GPLv3 双许可，与本项目 GPL-3.0 协议完全兼容。

---

<a name="english"></a>

[简体中文](#简体中文) | **English**

---

# FontManager-Qt

**A fast, native Qt 6 Quick + Rust local font manager for Windows.**

Zero WebView2 / Chromium overhead · Crisp 1:1 physical-pixel 4K previews · Offline-first · Design-app integration, local HTTP API & MCP server.

> **Attribution & License Notice (GNU GPL v3.0)**
>
> **FontManager-Qt** is an independent derivative work based on **[IIEOzo/FontManager](https://github.com/706972745/FontManager)** (`Copyright © 2026 IIEOzo`), modified and rewritten with a native **Qt 6 Quick (QML) + Rust CXX FFI** desktop shell (`Copyright © 2026 LLLEIHH`, 2026).
>
> - Licensed under the **GNU General Public License v3.0** (see [LICENSE](LICENSE)). Distributed in the hope that it will be useful, WITHOUT ANY WARRANTY.
> - Please open issues and pull requests for this Qt 6 edition in **this repository** (`LLLEIHH/FontManager-Qt`), not the upstream Tauri repository.

## Highlights

- **Native Low-Memory Shell**: Qt 6 Quick + Rust core (`fontmanager-core` / `fontmanager-ffi`), zero WebView2 or `QtWebEngine` (~`110–140 MB` active private working set depending on library size & display DPI with automatic idle font-file cache eviction, `< 40 MB` when minimized to tray with automatic cache/GPU resource release).
- **True 4K & Multi-Monitor HiDPI**: `PassThrough` fractional scaling, per-monitor DPI awareness, and a pure Rust `swash` 1:1 physical-pixel glyph rasterizer backed by a strictly byte-bounded LRU cache.
- **Full Font Workflow**: Instant family/face activation, session-only activation, one-click apply to Photoshop / Illustrator / CorelDRAW, up to 3 isolated multi-libraries (`library_scope`), 10-color tags, collections, `.S-FontManager` snapshots, side-by-side comparison (up to 6 families with variable axes & OpenType features), SHA-256 deduplication, global `Alt+\`` QuickBar with single-instance wake & tray recovery, and Google Fonts / Fontsource browsing.
- **9-Language Live Switching & Auto-Updates**: Built-in culturally idiomatic localization across 9 locales (`zh-CN`, `zh-TW`, `en`, `ja`, `de`, `es`, `fr`, `pt-BR`, `ru`) covering QML UI, CLDR pluralization, tray menus, and C++ toasts with instant runtime switching; supports SHA-256 verified updates in either manual installer or silent background auto-update mode.
- **Local API & Bundled AI-Ready MCP**: Loopback `127.0.0.1` HTTP API protected by Bearer token + two-gate dangerous-operation authorization (`apiDangerousAllow`, per-client `ZFM_CLIENT_NAME`), paired with a bundled zero-dependency MCP server ([mcp/index.mjs](mcp/index.mjs), 18 Qt 6 tools including `inspect_fonts` copyright audit & atomic `batch_curate`). See [docs/PLUGINS.md](docs/PLUGINS.md) and [mcp/README.md](mcp/README.md).
- **Custom Native Installer**: Win32/GDI+ self-extracting installer with Windows LZMS compression ([qt-ui/installer/](qt-ui/installer/)).

## Building from Source (Windows x64 MSVC)

See [qt-ui/README.md](qt-ui/README.md) for full details. Quick commands from Developer PowerShell for VS 2022:

```powershell
cmake -S qt-ui -B qt-ui/build -G Ninja `
  -DCMAKE_BUILD_TYPE=Release `
  -DCMAKE_PREFIX_PATH="C:/Qt/6.8.2/msvc2022_64"
cmake --build qt-ui/build

# Run unit tests (Rust + MCP, no Qt required)
cargo test --workspace --lib
node --test tests/mcpTools.test.ts

# Package portable release & custom Win32 setup EXE
.\scripts\package-qt-release.ps1
.\scripts\build-qt-installer.ps1
```

## License & Credits

- Upstream project: **[IIEOzo/FontManager](https://github.com/706972745/FontManager)** — Copyright © 2026 [IIEOzo](https://github.com/706972745)
- Qt 6 + Rust FFI edition: **FontManager-Qt** — Copyright © 2026 [LLLEIHH](https://github.com/LLLEIHH)
- License: **GNU General Public License v3.0** ([LICENSE](LICENSE)). Qt 6 open-source modules are used under LGPLv3 / GPLv3, compatible with GPL-3.0.
