# Changelog

All notable changes to **FontManager-Qt** are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [1.0.6] — 2026-12-17

### 新增功能

- **设计文档字体检测与按字重一键替换（首期 Photoshop，无需安装插件）**：
  - 通过原生 ExtendScript + ActionManager 通道扫描 Photoshop 当前活动文档的全部文字图层与混排字符段（`textKey` / `textStyleRange`），精准识别缺失字体与字重、统计命中图层数与段落数、提示智能对象数量，并支持展开查看图层摘要与一键定位选中 PS 图层；
  - **本地字库双向打通**：缺失字体若本地字库已收录但未启用，支持单条或一键批量启用原字；选定未启用的替换目标字时自动先在系统激活并等待 PS 识别后再写回；
  - **混排精确替换与安全撤销**：单样式层走 `setd TxtS`（完整兼容可变字体内置预设字重），混排文字层仅改写匹配字体的 `textStyleRange` 并完整保留其他字符样式及原有字号/颜色/行距/字距；整批替换包在 `doc.suspendHistory` 中，PS 内按一次 `Ctrl+Z` 即可完整撤回，支持配置隐藏图层与锁定图层临时解锁还原；
  - **高效选字与智能提效**：行内替换选字弹窗内置「左侧分组/标签/收藏/已启用筛选栏 + 右侧实时搜索与真字形预览（直接预览 PSD 原图层文案）」，支持静态字重与 VF 预设字重智能高亮、同族多字重一键自动配对、常用替换规则本地持久化记忆，以及「全部已用字体」视图联动版权徽章排查商用风险；
  - 入口已接入标题栏（PS 运行时带绿点指示）、左侧栏底部工具栏、命令面板与快捷键 `Ctrl+Shift+P`，同步开放本地 HTTP API（`GET /api/v1/apps/photoshop/fonts`、`POST /api/v1/apps/photoshop/fonts/replace`）并补齐 9 语种翻译。

## [1.0.5] — 2026-12-15

### 新增功能

- **VF 可变字体内置预设字重读取与交互**：
  - 核心解析器直接读取 OpenType `fvar` 命名实例（含预设名、轴坐标及可选 `postScriptName`，支持多语言名称优先级与损坏表安全兜底），字体缓存自动升级至 `v13` 补齐全部 VF 预设；
  - 详情面板新增「预设字重」快捷切换组，支持与可变轴滑块双向联动、实时渲染字号瀑布流与字符集网格，并优先使用命中预设的 PostScript 名复制及一键套用到 PS / AI / CDR；
  - 字体卡片与紧凑列表支持展开查看单文件 VF 字体的全部内置预设字重（附轴坐标角标与 0ms 缓存预热无闪烁悬停预览）；多字族对比弹窗、本地 HTTP API 与 Markdown 清单导出同步支持预设字重，并补齐 9 语种本地化。
- **应用字体后自动切换至目标软件**：设置 → 通用新增开关，开启后将字体成功应用到 Photoshop / Illustrator / CorelDRAW 时自动将窗口焦点切换到对应软件。

### 修复

- **设计软件联动与卡片体验**：Photoshop 套用 VF 预设字重改为原生 ActionManager `setd TxtS` 以绕过 DOM 同款 VF 字重切换被忽略的缺陷；应用字重时不再重置列表模型，展开的样式列表保持展开状态。
- **安装器**：修复按钮点击释放捕获前丢失 `HitId` 的问题。

## [1.0.4] — 2026-12-12

### 安全与稳定性修复

- **核心引擎与解析安全加固**：
  - 修复 Adobe / CorelDRAW 脚本引号转义与 Unicode 行分隔符（`\u2028`/`\u2029`）注入风险；修复更新器 PowerShell 字符串构造与安装前 `SHA-256` 二次校验；
  - 为 ZIP、字库整包、字体文件探测与 WOFF1 解压增加严格大小上限，防范压缩炸弹与 OOM；修复在线字库 UTF-8 弯引号切片 panic 与 `preview_font` CMAP 越界回退；
  - 多字库切换（`library_scope`）在全部增删改路径下严格隔离并落盘/恢复各自整理数据，新增不变式测试 `inv_16`；关键 JSON/缓存写入改为进程安全原子替换，日志轮转加互斥保护。
- **本地 HTTP API 与 MCP Server v1.7.0 加固**：
  - 本地 HTTP API 使用 Windows `BCryptGenRandom` 签发令牌、原子写入 `api.json`、严格校验回环 `Host` 头与 `apiDangerousAllow` 两道危险操作闸门、支持 2 秒有界优雅停机并实现 `Drop` 自动清理；
  - MCP Server 升级至 `v1.7.0`，补全 AI 审计与批量整理工具支持、动态 `x-zfm-client`、请求超时保护、`timelimited` 版权分类支持与 FontManager-Qt 404 引导提示。
- **桌面端、托盘与安装器修复**：
  - 修复命令面板索引映射、详情面板跨字族草稿串扰、多线程 `FontPreviewItem` GUI 线程调度与隐藏到托盘时的预览纹理自动释放；
  - 完善无边框最大化 `WM_NCCALCSIZE`/`WM_NCHITTEST` 与多屏边界钳制；新增单实例 `WM_COPYDATA` 唤醒/参数转发、`TaskbarCreated` 托盘自动恢复、热键冲突回滚与无锁崩溃日志；
  - 自解压安装器补充 64 位溢出/块数上限校验、严格 UTF-8 路径穿越防护与卸载目录安全守卫；便携版打包脚本自动随包附带 MSVC 运行库（`vcruntime140.dll`/`msvcp140.dll`），主程序与安装器版本号统一由 `CMakeLists.txt` 单源注入。

### 国际化、界面与文档

- **9 语言全覆盖与 CLDR 复数支持**：补全托盘菜单、语义色、导入模式与全部 44 条 C++ Toast 提示的 9 语言地道本地化；新增 `Theme.tp(...)` CLDR 复数引擎，`inv_15` 契约测试升级为同步校验 QML `Theme.t`/`Theme.tp`、C++ `qt.*` 键及 `{placeholder}` 一致性。
- **响应式排版与性能微调**：优化多选栏、快照栏、对比/查重/设置/在线/关于弹窗的流式换行，修复设置项搜索跳转定位、字重浮层底边防裁切与未展开侧栏惰性渲染。
- **架构文档全面同步**：重写 [docs/PLUGINS.md](docs/PLUGINS.md) 与 [mcp/README.md](mcp/README.md) 以准确匹配当前 Qt 6 38 个本地 API 路由与 18 个核心/AI 整理 MCP 工具，并同步更新 [README.md](README.md)、[qt-ui/README.md](qt-ui/README.md)、[docs/TRANSLATING.md](docs/TRANSLATING.md) 与 [CONTRIBUTING.md](CONTRIBUTING.md)。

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
