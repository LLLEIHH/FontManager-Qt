# Changelog

All notable changes to **FontManager-Qt** are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [1.0.3] — 2026-12-11

### 修复与优化

- **关于页面布局居中对齐修复**：修复 [AboutView.qml](qt-ui/qml/AboutView.qml) 标题、特性 9 宫格卡片、技术栈标签与底部按钮未对齐的问题，窄屏下自动回退流式布局。
- **9 种语言切换实时生效与地道本地化**：
  - 打通 `FontBackend::localeStrings` → `Theme.localeMap` / `Theme.localeRev` 响应式多语言管线，启动首帧同步加载、运行期切换语言即时刷新全部 24 个 QML 界面文件无需重启；
  - 为 `zh-CN`、`zh-TW`、`en`、`ja`、`de`、`es`、`fr`、`pt-BR`、`ru` 9 套语言包补全全部界面与各语言母语字体预览示例句（`qt.sample.default`），采用地道地区软件与排版术语；
  - 新增自动化契约测试 `inv_15_qml_i18n_keys_exist_in_all_locales`，确保 QML 中每个静态 `Theme.t(...)` 键在全部 9 个语言包中完整且非空；
  - 顺手修复查重弹窗中打开文件所在目录的方法名调用错误（`openPathInExplorer`）。
- **文档与仓库清理**：
  - 清理旧版 Tauri / pnpm 遗留文件（`.npmrc`、`docs/多软件共用插件库.md`）；
  - 重写与精简 `CONTRIBUTING.md`、`docs/TRANSLATING.md`、`CHANGELOG.md`、`.gitignore`，并同步更新 `README.md`、`docs/PLUGINS.md`、`mcp/README.md` 与 `.github/workflows/release.yml` 以完全匹配 Qt 6 架构。

## [1.0.2] — 2026-12-11

### 新增功能

- **自动下载与安装更新（可选两种更新方式）**：
  - **下载安装包手动更新（默认，`manual`）**：发现新版本后提示并提供一键下载，自动完成多通道接力下载（直连 → `gh-proxy.com` → `ghfast.top` → GitHub Asset API）与官方 SHA-256 校验，展示实时下载进度条，完成后可直接点击「运行安装包」或「打开所在目录」。
  - **后台自动静默更新（`auto`）**：开启「自动检查更新」后在后台静默下载并校验安装包；就绪后可点击「立即静默更新并重启」，或在退出软件时自动完成静默覆盖安装（不打断当前工作、安装完成后自动清理临时包）。
  - **安全降级与提示**：便携版或系统受保护目录运行时自动识别并说明原因，安全降级为下载安装包手动更新；标题栏新增轻量更新状态胶囊，点击直达「更新与关于」页签。
- **安装器静默升级体验优化**：
  - 静默升级（`/S`）支持通过 `"/D=<当前目录>"` 精准覆盖当前安装目录，保留现有开机自启项与桌面快捷方式偏好，并增加文件写入短暂占用重试，提升覆盖安装稳定性。

## [1.0.1] — 2026-12-11

### 修复

- **设置弹窗全四角圆角修复**：左侧导航栏与顶层圆角边框对齐，修复左上与左下仍显示直角的问题。
- **模态弹窗滚轮穿透修复**：在顶层模态层与底层主界面之间加入全屏事件拦截层（含设置子弹窗），打开设置/对比/查重/速览/确认框等任意模态弹窗时，底层字体列表与 Ctrl+滚轮缩放不再跟随滚动。
- **默认主题跟随系统并实时响应**：外观主题默认改为跟随系统（`system`），启动首帧同步应用避免闪烁，并监听 Windows 深浅色切换信号实时更新界面与 DWM 标题栏。
- **稳定性与细节修复**：
  - 后台异步任务从裸 `std::thread::detach()` 改为受控 `QThreadPool` 并在退出析构前等待收尾，消除退出期 UAF 风险；
  - 「按字符筛选」改为后台异步预热，大字库输入筛选字符不再阻塞界面主线程；
  - 修复托盘「显示主窗口」在最小化状态下无法还原的问题；
  - 消除删重后 900ms 竞态、修正默认边框色回退与托盘共享图标释放问题，保持搜索框外部清空时同步。

### 性能优化

- **C++ `IconImageProvider`**：内置全部 66 个 Lucide 与标题栏矢量图标并采用线程安全 4 MB 字节上限缓存，替代 QML 动态 `data:image/svg+xml` 字符串拼接与无界图像缓存。
- **降低常态轮询开销**：2 秒统计定时器仅在数值变化时发信号，托盘隐藏时自动降频至 10 秒并跳过进程枚举，Rust `library_stats` 空集合零克隆。
- **更流畅的交互响应**：搜索框 120ms 防抖、预览文案 80ms 防抖、字号滑块 45ms 节流；卡片标签取色改为 O(1) `QHash` 零拷贝查询；列表模型缓存窗口淘汰与 Shift 连选 Rust 区间切片。

## [1.0.0] — 2026-12-11

**FontManager-Qt 1.0.0 首个正式版本**（基于 [IIEOzo/FontManager](https://github.com/706972745/FontManager) 衍生，桌面端完整重写为 Qt 6 Quick + Rust CXX FFI 原生架构）。

### 优化与改动

- **内存占用优化**：
  - Rust `PreviewCache` 位图缓存默认上限调整为 `24 MB`，原始字体文件字节缓存调整为 `16 MB`，并在空闲 `20 秒` 后自动释放原始字体文件缓存、保留已渲染位图缓存；清空缓存时同步释放底层容器内存。
  - `FontManagerCore` 与 `services::fonts` 通过 `Arc<Vec<FontFace>>` 共享全库字体元数据，消除扫描后内存双副本。
  - `FontPreviewItem` 上传 GPU 纹理后立即释放 CPU 侧 `QImage` 像素缓冲，托盘恢复或上下文重置时自动重新调度渲染。
- **文档与版本**：版本号正式定为 `1.0.0`，README 同步更新为实测常态内存区间（`110–140 MB`，托盘驻留 `< 40 MB`）。

---

> 原版 Tauri 版本的更早历史变更记录，请参阅上游仓库 [IIEOzo/FontManager](https://github.com/706972745/FontManager/blob/main/CHANGELOG.md)。
