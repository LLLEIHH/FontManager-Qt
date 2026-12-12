# 本地 HTTP API 与外部集成规范

> **架构说明（FontManager-Qt）**
>
> **FontManager-Qt** 是基于 **Qt 6 Quick (QML) + Rust (`fontmanager-core` / `fontmanager-ffi`)** 的纯原生桌面版本（移除 WebView2 / Chromium），内置 `127.0.0.1` 回环本地 HTTP API（实现位于 [crates/fontmanager-ffi/src/http_api.rs](../crates/fontmanager-ffi/src/http_api.rs)），并随包附带零依赖 Node.js MCP Server（见 [mcp/README.md](../mcp/README.md)）。
>
> 本文档记录 FontManager-Qt **当前实际提供的本地 HTTP API、安全闸门、数据模型，以及与上游插件目录的兼容边界**。

---

## 1. 开启方式与服务发现（`api.json`）

1. 在主界面打开 **设置 → 插件与集成 → 开启本地 API**；
2. 端口默认自动分配空闲回环端口（也可在设置中指定 `1024–65535` 固定端口）；
3. 启动后主程序仅监听 `127.0.0.1`，并在数据根目录原子写入 `api.json`（可在设置中点击「定位 api.json」直接打开）：

```json
{
  "port": 51234,
  "token": "<32 位随机十六进制令牌>",
  "base": "http://127.0.0.1:51234/api/v1",
  "version": "1.0.4",
  "dangerous": false,
  "startedAt": 1765500000000,
  "pid": 12345
}
```

- 令牌通过 Windows `BCryptGenRandom` 生成，可在设置中一键重置（`api.json` 同步刷新）；
- 关闭本地 API 或程序退出时会自动清理 `api.json`（优雅停机带 2 秒超时上限，不阻塞界面退出）。

---

## 2. 鉴权与「重大操作」两道闸门

### 2.1 基础安全校验（所有请求）

每个请求进入路由前都会经过 `auth_middleware`：

1. **回环 `Host` 校验**：请求头必须携带 `Host`，且仅允许 `127.0.0.1[:port]`、`localhost[:port]`、`[::1][:port]`，防止 DNS Rebinding 攻击（不符返回 `403`）；
2. **Bearer 令牌校验**：请求头必须携带 `Authorization: Bearer <token>`，使用常量时间比对（缺失或错误返回 `401`）；
3. **请求体上限**：单次请求体最大 `8 MiB`（`DefaultBodyLimit`）。

### 2.2 高风险操作两道闸门（`require_dangerous`）

会修改系统字体激活状态、驱动外部设计软件、归置/删除文件或清空数据的端点，必须**同时满足两道闸门**（否则返回 `403`）：

1. **总开关**：在 **设置 → 插件与集成** 中开启 **「允许危险操作」**；
2. **客户端白名单**：在 **「允许谁做重大操作」**（`apiDangerousAllow`）中放行该客户端标识。

客户端标识通过请求头 `x-zfm-client` 传递（不传时默认为 `api`）：

| `x-zfm-client` 值 | 适用场景 | 如何在白名单放行 |
|---|---|---|
| `api`（默认） | 通用本地自动化脚本 | 勾选 `api` |
| `api:<实例名>`（如 `api:backup`） | 具名脚本独立授权 | 添加 `api:backup`（仅放行该脚本），或勾选 `api`（放行全部 `api` 与 `api:*`） |
| `mcp` | 通用 MCP 客户端 | 勾选 `mcp` |
| `mcp:<实例名>`（如 `mcp:claude`） | 多 MCP 客户端独立授权（通过 `ZFM_CLIENT_NAME` 设置） | 添加 `mcp:claude`（仅放行该客户端），或勾选 `mcp`（放行全部 `mcp` 与 `mcp:*`） |

> 匹配规则见 [http_api.rs::client_allowed](../crates/fontmanager-ffi/src/http_api.rs#L331-L339)：白名单支持**精确匹配**（如 `mcp:claude`）或**前缀类别匹配**（写入 `mcp` 即放行 `mcp` 及所有 `mcp:<name>`；直接写 `mcp` / `api`，无需加 `:*` 通配符）。

---

## 3. 完整端点清单（38 个路由）

所有路径均在 `/api/v1` 前缀下，JSON 字段统一为 `camelCase`。错误响应统一为：

```json
{ "ok": false, "error": "人类可读的错误说明" }
```

也可随时调用 `GET /api/v1/routes` 获取当前运行版本的完整路由目录。

### 3.1 健康检查与目录

| 方法 | 路径 | 危险操作 | 说明 |
|---|---|---|---|
| `GET` | `/api/v1/health` | — | 返回版本、`apiVersion`、`engine: "qt6-rust"`、`pid`、`port`、`faces`、`families`、`dangerous` |
| `GET` | `/api/v1/routes` | — | 返回全部注册路由与中文摘要 |
| `GET` | `/api/v1/system/paths` | — | 返回数据根、当前字体库、全部字库目录、插件目录、回收站等路径 |

### 3.2 字体查询、审计与启停

| 方法 | 路径 | 危险操作 | 说明 |
|---|---|---|---|
| `GET` | `/api/v1/fonts` | — | 分页查询字面，支持 `q`、`family`、`license`、`active`、`limit`（上限 2000）、`offset` |
| `GET` | `/api/v1/fonts/families` | — | 返回去重后的全部字族名列表 |
| `GET` | `/api/v1/fonts/audit` | — | 按字族分页输出紧凑的版权与分类审计摘要（供 AI 整理），支持 `q`、`license`、`untagged`、`source`、`tag`、`collection`、`limit`、`offset` |
| `GET` | `/api/v1/fonts/{family}` | — | 查询单个字族的全部字面、整理数据与版权信息 |
| `POST` | `/api/v1/fonts/activate` | ✅ | 启用字体：`{ "families": [...], "ids": [...] }` |
| `POST` | `/api/v1/fonts/deactivate` | ✅ | 停用字体（自动跳过系统字体）：`{ "families": [...], "ids": [...] }` |
| `POST` | `/api/v1/fonts/scan` | ✅ | 触发重新扫描字体库 |

### 3.3 设计软件联动（PS / AI / CDR）

| 方法 | 路径 | 危险操作 | 说明 |
|---|---|---|---|
| `GET` | `/api/v1/apps/active` | — | 返回当前检测到的设计软件运行状态：`{ ok, photoshop, illustrator, coreldraw }` |
| `POST` | `/api/v1/fonts/apply` | ✅ | 将指定字体套用到 Photoshop / Illustrator / CorelDRAW |

`POST /api/v1/fonts/apply` 请求体示例：

```json
{
  "app": "photoshop",
  "postscriptName": "SourceHanSansSC-Regular",
  "family": "思源黑体",
  "style": "Regular"
}
```

- `app` 可选值：`photoshop`、`illustrator`、`coreldraw`；
- 返回 `{ "ok": true, "outcome": "applied:1" }`，常见 `outcome` 包括 `applied:N`、`created`、`no-text-selected`、`font-not-found`、`no-document`、`not-running`、`app-no-response`、`launch-timeout`、`ps-error:...`；
- 调用超时建议设为 90 秒（内部可能调用 PowerShell / COM 驱动设计软件）。

### 3.4 字体库与系统字体去重

| 方法 | 路径 | 危险操作 | 说明 |
|---|---|---|---|
| `GET` | `/api/v1/library` | — | 返回当前字库路径、`dataRoot`、`extraDirs`、`faceCount` |
| `POST` | `/api/v1/library/dedupe` | 仅 `dryRun: false` 时 ✅ | 与系统已装字体去重归置；支持 `{ "dryRun": true }`（默认 `true`）预览 |
| `POST` | `/api/v1/library/restore-deduped` | ✅ | 还原已归置到 `_重复字体` 目录的字体 |

### 3.5 整理数据（版权、评分、收藏、标签、分组、备注与批量写入）

| 方法 | 路径 | 危险操作 | 说明 |
|---|---|---|---|
| `GET` | `/api/v1/curation` | — | 读取收藏、评分、标签、分组、备注、标签元数据与版权覆盖总览 |
| `PUT` | `/api/v1/curation/rating` | — | 设置字族评分：`{ "family": "...", "stars": 0..5 }`（0 为清除，1–5 自动收进收藏） |
| `PUT` | `/api/v1/curation/favorite` | — | 设置收藏状态：`{ "family": "...", "favorite": true }` |
| `PUT` | `/api/v1/curation/tags` | — | 设置字族标签：`{ "family": "...", "tags": ["无衬线", "标题"] }` |
| `PUT` | `/api/v1/curation/note` | — | 设置字族备注：`{ "family": "...", "note": "..." }` |
| `PUT` | `/api/v1/curation/copyright` | — | 标记字族版权与到期日：`{ "family": "...", "status": "...", "expiry": "YYYY-MM-DD" }` |
| `PUT` | `/api/v1/curation/collection` | — | 创建或更新字体分组：`{ "name": "...", "families": [...], "mode": "replace" \| "add" \| "remove" }` |
| `POST` | `/api/v1/curation/batch` | — | 单次最多 500 个字族原子批量写入版权、标签、分组、备注、评分、收藏与 `tagMeta`，支持 `dryRun: true` 预览 |

> **版权状态枚举**：`free_commercial`（可商用免费）、`free_personal`（仅个人免费）、`paid`（付费/需授权）、`timelimited`（限时授权，配合 `YYYY-MM-DD` 到期日）、`unknown`（未知）、`auto`（仅写入时可用，清除人工覆盖并恢复自动识别）。
>
> **标签语义色枚举（10 色）**：`gray`、`red`、`orange`、`amber`、`green`、`teal`、`blue`、`indigo`、`violet`、`pink`（空字符串表示清除颜色）。

### 3.6 标签、标签分组、字体分组、快照与回收站

| 方法 | 路径 | 危险操作 | 说明 |
|---|---|---|---|
| `GET` | `/api/v1/tags` | — | 查询全部标签及其颜色与所属标签分组 |
| `PUT` | `/api/v1/tags/{name}` | — | 修改标签颜色、所属分组或重命名：`{ "color", "group", "newName" }` |
| `DELETE` | `/api/v1/tags/{name}` | ✅ | 全局删除指定标签 |
| `GET` | `/api/v1/tag-groups` | — | 查询全部标签分组 |
| `POST` | `/api/v1/tag-groups` | — | 创建标签分组：`{ "name": "...", "color": "teal" }` |
| `DELETE` | `/api/v1/tag-groups/{name}` | ✅ | 删除标签分组（保留组内标签） |
| `GET` | `/api/v1/collections` | — | 查询全部字体分组 |
| `DELETE` | `/api/v1/collections/{name}` | ✅ | 删除指定字体分组 |
| `POST` | `/api/v1/collections/{name}/apply` | ✅ | 按分组启用字体：`{ "merge": false }`（切换）或 `{ "merge": true }`（合并） |
| `GET` | `/api/v1/snapshots` | — | 查询全部方案快照 |
| `POST` | `/api/v1/snapshots` | — | 创建或覆盖同名快照：`{ "name": "...", "families": [...] }`（`families` 省略或为空 = 全量快照） |
| `DELETE` | `/api/v1/snapshots/{name}` | ✅ | 删除快照 |
| `POST` | `/api/v1/snapshots/{name}/apply` | ✅ | 应用快照：`{ "merge": false }`（默认全量替换）或 `{ "merge": true }` |
| `GET` | `/api/v1/trash` | — | 查看回收站条目 |
| `POST` | `/api/v1/trash/restore` | ✅ | 还原指定回收站条目：`{ "id": "..." }` |
| `DELETE` | `/api/v1/trash` | ✅ | 清空回收站 |

---

## 4. 与上游 Tauri 版插件生态的兼容边界

FontManager-Qt 保留了本地 `plugins/` 目录扫描入口（**设置 → 插件与集成 → 插件**，可点击「打开插件目录」与「重新扫描」查看本机目录中的 `plugin.json` 清单），但为保持轻量原生架构，**不包含以下原版 Tauri 专属能力**：

- 不内置网页版「插件中心 / 工坊上传面板」；
- 不内置 Python / Node.js 运行时下载器；
- 不在本地 HTTP API 中暴露 `/api/v1/plugins/*`、`/api/v1/runtimes/*`、`/api/v1/online/*`、`/api/v1/update/*`、`/api/v1/export/*`、`/api/v1/import`、`/api/v1/settings`、`/api/v1/system/open` 等原版 Tauri 路由。

如果你需要在 FontManager-Qt 上编写外部脚本或接入 AI Agent：
- **AI 助手集成**：优先直接使用随包附带的零依赖 MCP Server（[mcp/README.md](../mcp/README.md)）；
- **自定义脚本 / 外部工具**：直接读取 `api.json` 调用本文档第 3 节的本地 HTTP API；
- **原版 Tauri 插件规范参考**：如需查阅上游 `plugin.json` stdio 协议或工坊上架规则，请访问上游仓库 [IIEOzo/FontManager — docs/PLUGINS.md](https://github.com/706972745/FontManager/blob/main/docs/PLUGINS.md)。
