# FontManager MCP Server

将 FontManager 的本地 HTTP API 包装为标准 MCP 工具，让 AI Agent（Claude Desktop / Cursor / WorkBuddy / 任何兼容 MCP 的客户端）在对话中直接完成**字库查询、版权审计、批量打标分类、字体启停、方案快照管理与评分收藏**。

零外部依赖，仅需本机安装 **Node.js 18+**。

> **FontManager-Qt 版本说明（MCP Server v1.7.0）**
> - **随包内置**：FontManager-Qt 安装包与绿色便携版均自带 `<安装目录>\mcp\index.mjs`，无需单独克隆仓库或 `npm install`。
> - **工具覆盖**：共提供 **23 个 MCP 工具**，其中 **18 个核心与 AI 整理工具**已完整对接 [crates/fontmanager-ffi/src/http_api.rs](../crates/fontmanager-ffi/src/http_api.rs)；其余 **5 个上游 Tauri 插件管理类工具**（`list_plugins`、`set_plugin_enabled`、`uninstall_plugin`、`install_plugin`、`list_runtimes`）保留用于兼容原版 Tauri 服务端，在连接 FontManager-Qt 遇到 HTTP 404 时会自动返回清晰的 Qt 6 专属提示。

---

## 前置条件

1. **确认脚本路径**：使用 `<FontManager-Qt 安装目录>\mcp\index.mjs`（或本仓库源码中的 `mcp/index.mjs`），本机需安装 Node.js 18+；
2. **启动 FontManager-Qt**；
3. 打开 **设置 → 插件与集成 → 开启本地 API**（端口自动分配即可）；
4. 如需让 Agent 执行启用/停用字体、应用/删除快照等**高风险操作**，需在同页面同时：
   - 开启 **「允许危险操作」**；
   - 在 **「允许谁做重大操作」** 中勾选 `mcp`（或添加 `mcp:<实例名>`）。
5. MCP Server 会自动发现 `api.json` 获取当前端口与令牌，**无需手动填写端口或 Token**（重置令牌后下次调用自动生效）。

---

## 接入配置

在任意 MCP 客户端配置中加入以下条目（替换为实际绝对路径）：

```json
{
  "mcpServers": {
    "fontmanager": {
      "command": "node",
      "args": ["C:\\Program Files\\FontManager-Qt\\mcp\\index.mjs"]
    }
  }
}
```

### 同时接入多个 MCP 客户端（按实例独立授权）

可在不同客户端配置中设置环境变量 `ZFM_CLIENT_NAME`，MCP 发出的请求头会自动变为 `x-zfm-client: mcp:<名称>`：

```json
{
  "mcpServers": {
    "fontmanager": {
      "command": "node",
      "args": ["C:\\Program Files\\FontManager-Qt\\mcp\\index.mjs"],
      "env": {
        "ZFM_CLIENT_NAME": "claude"
      }
    }
  }
}
```

随后可在 **设置 → 插件与集成 → 允许谁做重大操作** 中分别放行 `mcp:claude`、`mcp:cursor`，或直接勾选 `mcp` 放行全部 MCP 客户端。

---

## `api.json` 服务发现顺序

MCP Server 按确定性从高到低依次查找，命中第一个字段齐全且 `pid` 仍在运行的 `api.json`：

1. 环境变量 `ZFM_API_JSON`（显式文件路径，最高优先级）；
2. 环境变量 `ZFM_DATA_DIR` 下的 `api.json`；
3. Windows 注册表卸载项 `InstallLocation`（直接查询 HKCU / HKLM / `Wow6432Node`）下的 `data\api.json`；
4. `%LOCALAPPDATA%\FontManager\data\api.json`、`%LOCALAPPDATA%\Programs\FontManager\data\api.json`；
5. `%ProgramFiles%\FontManager\data\api.json`、`%ProgramFiles(x86)%\FontManager\data\api.json`；
6. `%APPDATA%\FontManager\api.json`（兼容旧版路径）；
7. `%USERPROFILE%` 及 `Desktop` / `Documents` / `Downloads` 下的 `FontManager\data\api.json`；
8. 逐盘扫描（`C:`..`Z:`）常见便携版落点。

排障特性：
- 自动跳过已退出进程的残留 `api.json`，并在 `stderr` 打印实际命中的 `api.json` 路径；
- 连接失败时错误信息会明确包含目标 URL、`api.json` 实际路径与底层错误码；
- 内置 HTTP 请求超时保护（常规请求 30 秒；`apply_snapshot` / `batch_curate` 等长耗时操作 180 秒）。

---

## 工具清单（共 23 个）

### 一、FontManager-Qt 完整可用工具（18 个）

#### 1. 查询、状态与版权统计（5 个）

| 工具 | 作用 |
|---|---|
| `api_health` | 探活：返回主程序版本、端口、字面/字族总数与危险操作开关状态 |
| `list_fonts` | 分页查字面：`query` / `family` / `license` / `limit`（默认 50，上限 200）/ `offset` / `full`。默认瘦身投影，`full: true` 返回原始字段 |
| `list_families` | 查去重字族名：`query`（大小写无关子串过滤）/ `limit`（默认 200）/ `offset` / `full` |
| `fonts_by_license` | 按版权分类拉全量字族统计，支持 `free`（聚合别名）/ `free_commercial` / `free_personal` / `paid` / `timelimited` / `unknown`，并返回 `breakdown` 与 `coverage`（全库覆盖率与未分类缺口） |
| `list_curation` | 只读查看整理总览：默认返回 5 项计数（`ratings` / `favorites` / `tags` / `collections` / `notes`）+ `ratings` + `favorites`；传 `full: true` 才返回大体积的 `tags` / `collections` / `notes` 明细 |

#### 2. AI 版权审计与批量整理（6 个）

| 工具 | 作用 |
|---|---|
| `inspect_fonts` | **AI 审计主力工具**：按字族分页输出紧凑视图（字族名、来源、字重、格式、可变字体、厂商、生效/自动/人工版权、到期日、截断版权文本、文字系统、标签、分组、评分、收藏、备注），支持按 `query` / `license` / `untagged` / `source` / `tag` / `collection` 筛选 |
| `batch_curate` | **AI 批量写回主力工具**：单次原子写入最多 **500 个字族**的版权状态、到期日、标签、分组、备注、评分与收藏，并可同步设置 10 色 `tagMeta` 与标签分组；支持 `dryRun: true` 先校验预览，默认 `tagsMode: "merge"`、`collectionsMode: "add"` 不误覆盖已有整理 |
| `set_copyright` | 为单个字族设置版权状态（`free_commercial` / `free_personal` / `paid` / `timelimited` / `unknown` / `auto`）及可选到期日（`YYYY-MM-DD`） |
| `set_tags` | 为单个字族添加、覆盖或移除标签（支持 `mode: "merge" \| "replace" \| "remove"`，默认 `merge`） |
| `manage_collection` | 管理字体分组：`action` 支持 `list` / `add` / `remove` / `replace` / `delete` |
| `set_note` | 设置或清空单个字族的备注（适合记录版权核验依据、开源协议链接或排版建议） |

#### 3. 启停、评分与方案快照（7 个）

| 工具 | 作用 |
|---|---|
| `activate_fonts` | 启用指定字族（带预检：`changed` 反映真实改动的字面数；全部已启用时不发写请求并返回 `alreadyActive`；系统字体在 `skippedFamilies` 中点名） |
| `deactivate_fonts` | 停用指定字族（系统字体不可停用，会在 `skippedFamilies` 中点名；全部已停用时不发写请求并返回 `alreadyInactive`） |
| `list_snapshots` | 查看快照列表：默认仅返回 `name` / `createdAt` / `entries`（条目数），`full: true` 返回完整条目明细 |
| `take_snapshot` | 创建方案快照：不传 `families` 为全量快照（收录当前已启用全部字体）；传 `families` 为局部快照（收录这些字族的全部字面）。覆盖同名快照时会返回 `overwritten: true` 及旧快照信息 |
| `apply_snapshot` | ⚠ **破坏性操作**：应用快照并将快照外已启用的库内字体全部停用（系统字体不动）。建议应用前先 `take_snapshot` 留底；快照不存在时会列出当前已有快照名 |
| `delete_snapshot` | 删除指定快照；快照不存在时会列出当前已有快照名 |
| `rate_font` | 为字族打 `1–5` 星（自动加入收藏）或传 `0` 清除评分，写入后自动回读 `GET /curation` 校验并返回 `verified` |

---

### 二、上游 Tauri 插件兼容工具（5 个，Qt 6 版不可用）

以下工具仅在连接上游 Tauri 版服务端时可用；连接 FontManager-Qt 时调用会收到明确的 404 引导提示：

- `list_plugins`、`set_plugin_enabled`、`uninstall_plugin`、`install_plugin`、`list_runtimes`

---

## 核心约定与参数规则

### 1. 版权分类枚举（`license` / `status`）

FontManager-Qt 完整支持 **5 个版权真值分类** + 聚合别名：

| 取值 | 含义 | 支持的工具 |
|---|---|---|
| `free` | **聚合别名**（`= free_commercial + free_personal`），返回 `breakdown` | `list_fonts`、`fonts_by_license`、`inspect_fonts` |
| `free_commercial` | 可免费商用 | 全部版权查询与写入工具 |
| `free_personal` | 仅限个人免费 | 全部版权查询与写入工具 |
| `paid` | 收费 / 需商业授权 | 全部版权查询与写入工具 |
| `timelimited` | 限时授权（可配合 `YYYY-MM-DD` 到期日） | 全部版权查询与写入工具 |
| `unknown` | 未判定 / 未知 | 全部版权查询与写入工具 |
| `auto` | 清除人工覆盖，恢复自动识别 | `set_copyright`、`batch_curate` |
| `all` | 不过滤版权状态 | `inspect_fonts` |

### 2. 上下文瘦身与分页约定

- **默认瘦身**：`list_fonts`、`list_families`、`list_snapshots`、`list_curation` 默认仅返回紧凑字段并附带 `slim: true` 与 `note` 说明；确需原始完整字段时显式传 `full: true`；
- **严格分页上限**：`list_fonts`、`list_families`、`inspect_fonts` 单页 `limit` 上限为 `200`（超限直接报错，避免撑爆 Agent 上下文），通过 `offset` 与 `hasMore` / `nextOffset` 翻页；
- **宽容参数解析**：`full` / `enabled` 接受常见布尔与字符串表达（`"true"` / `"false"` / `1` / `0` 等），`limit` / `offset` 接受整数字符串（如 `"50"`），非整数或小数会显式报错。

### 3. 破坏性操作注意事项

- **`apply_snapshot` 是全量替换**：快照之外的已启用库内字体会被停用；大批量启停可能耗时数十秒至数分钟，如遇客户端超时切勿立刻重试，先用 `list_fonts` 检查当前激活状态；
- **`take_snapshot` 带 `families` 时会收录该字族全部字面**（含当前未启用字面），应用时会一并启用；
- **`rate_font { stars: 0 }` 只清除评分，不自动取消收藏**。

---

## 典型 AI 工作流示例

- **AI 版权排查与自动标色**：让 Agent 先用 `inspect_fonts { license: "unknown", limit: 40 }` 分页读取待确认字族的内嵌版权文本与厂商，再用 `batch_curate { dryRun: true, items: [...] }` 预览确认，最后 `dryRun: false` 一次性原子写入版权、备注、标签和标签颜色；
- **项目方案一键切换**：先 `take_snapshot` 备份当前启用状态，再按项目分组或快照批量启停字体；
- **以图搜字 / 缺字补齐**：结合支持识图的 Agent，通过 `list_families` / `list_fonts` 检索字库并调用 `activate_fonts` 立即启用。

---

## 单元测试

MCP Server 附带独立单元测试套件（位于 [tests/mcpTools.test.ts](../tests/mcpTools.test.ts)），无需安装 Qt 或启动主程序即可运行：

```powershell
node --test tests/mcpTools.test.ts
```
