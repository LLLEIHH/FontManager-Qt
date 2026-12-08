//! Local loopback-only HTTP API server for FontManager Qt 6.
//!
//! Protocol-compatible with `src-tauri/src/api.rs`:
//! - Binds strictly to `127.0.0.1` (random free port or user-configured 1024..=65535).
//! - Rejects non-loopback `Host` headers to prevent DNS rebinding attacks.
//! - Requires `Authorization: Bearer <token>` on every endpoint.
//! - Reads/writes `store.prefs` keys (`apiEnabled`, `apiPort`, `apiToken`, `apiDangerous`)
//!   and publishes `<data_root>/api.json` so existing MCP servers / Photoshop / AI / scripts
//!   discover `FontManagerQt` automatically.
//! - Disabled by default: consumes 0 threads and 0 sockets when off; cleans up `api.json`
//!   cleanly on disable or application exit.

use axum::{
    extract::{DefaultBodyLimit, Path as AxPath, Query, Request, State},
    http::{HeaderMap, StatusCode},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::{get, post, put},
    Json, Router,
};
use fontmanager_core::{
    adobe, installer, procs, scanner,
    services::{self, fonts, snapshot},
    store::{self, Store},
};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashSet;
use std::net::{Ipv4Addr, SocketAddr, TcpListener};
use std::path::PathBuf;
use std::sync::{
    atomic::{AtomicBool, AtomicU64, Ordering},
    Arc, Mutex,
};
use tokio::sync::oneshot;

pub const API_VERSION: &str = "1";

#[derive(Clone, Debug, Default)]
pub struct ApiStatus {
    pub enabled: bool,
    pub running: bool,
    pub port: u16,
    pub requested_port: u16,
    pub token: String,
    pub base_url: String,
    pub api_json_path: String,
    pub dangerous: bool,
}

#[derive(Debug, Clone, Default)]
struct ApiCfg {
    enabled: bool,
    port: u16,
    want_port: u16,
    token: String,
    dangerous: bool,
}

struct RunningServer {
    shutdown_tx: Option<oneshot::Sender<()>>,
    join_handle: Option<std::thread::JoinHandle<()>>,
}

impl RunningServer {
    fn stop(&mut self) {
        if let Some(tx) = self.shutdown_tx.take() {
            let _ = tx.send(());
        }
        if let Some(handle) = self.join_handle.take() {
            // Detach or brief join; graceful shutdown exits almost immediately.
            let _ = handle.join();
        }
    }
}

struct ApiState {
    store: Store,
    dirty_flag: Arc<AtomicBool>,
    cfg: Mutex<ApiCfg>,
}

pub struct LocalHttpApi {
    state: Arc<ApiState>,
    server: Mutex<Option<RunningServer>>,
}

impl Drop for LocalHttpApi {
    fn drop(&mut self) {
        self.stop_server();
    }
}

impl LocalHttpApi {
    pub fn new(store: Store, dirty_flag: Arc<AtomicBool>) -> Self {
        let api = Self {
            state: Arc::new(ApiState {
                store,
                dirty_flag,
                cfg: Mutex::new(ApiCfg::default()),
            }),
            server: Mutex::new(None),
        };
        api.apply_prefs();
        api
    }

    pub fn status(&self) -> ApiStatus {
        let cfg = self
            .state
            .cfg
            .lock()
            .map(|c| c.clone())
            .unwrap_or_default();
        let running = cfg.enabled && cfg.port != 0;
        let base_url = if running {
            format!("http://127.0.0.1:{}/api/v1", cfg.port)
        } else {
            String::new()
        };
        ApiStatus {
            enabled: cfg.enabled,
            running,
            port: cfg.port,
            requested_port: cfg.want_port,
            token: cfg.token,
            base_url,
            api_json_path: api_json_path().to_string_lossy().into_owned(),
            dangerous: cfg.dangerous,
        }
    }

    pub fn set_enabled(&self, enabled: bool) -> Result<ApiStatus, String> {
        {
            let mut st = self.state.store.0.lock().map_err(|e| e.to_string())?;
            ensure_prefs_object(&mut st.prefs);
            if let Some(map) = st.prefs.as_object_mut() {
                map.insert("apiEnabled".into(), json!(enabled));
            }
            store::save_prefs(&st)?;
        }
        self.apply_prefs();
        Ok(self.status())
    }

    pub fn set_port(&self, port: u16) -> Result<ApiStatus, String> {
        let norm = normalize_port(if port == 0 { None } else { Some(port as i64) });
        {
            let mut st = self.state.store.0.lock().map_err(|e| e.to_string())?;
            ensure_prefs_object(&mut st.prefs);
            if let Some(map) = st.prefs.as_object_mut() {
                map.insert("apiPort".into(), json!(norm));
            }
            store::save_prefs(&st)?;
        }
        self.apply_prefs();
        Ok(self.status())
    }

    pub fn set_dangerous(&self, dangerous: bool) -> Result<ApiStatus, String> {
        {
            let mut st = self.state.store.0.lock().map_err(|e| e.to_string())?;
            ensure_prefs_object(&mut st.prefs);
            if let Some(map) = st.prefs.as_object_mut() {
                map.insert("apiDangerous".into(), json!(dangerous));
            }
            store::save_prefs(&st)?;
        }
        self.apply_prefs();
        Ok(self.status())
    }

    pub fn reset_token(&self) -> Result<ApiStatus, String> {
        let fresh = random_hex();
        {
            let mut st = self.state.store.0.lock().map_err(|e| e.to_string())?;
            ensure_prefs_object(&mut st.prefs);
            if let Some(map) = st.prefs.as_object_mut() {
                map.insert("apiToken".into(), json!(fresh));
            }
            store::save_prefs(&st)?;
        }
        self.apply_prefs();
        Ok(self.status())
    }

    pub fn apply_prefs(&self) {
        cleanup_stale_api_json();
        let prefs = self
            .state
            .store
            .0
            .lock()
            .map(|s| s.prefs.clone())
            .unwrap_or(Value::Null);
        let enabled = prefs
            .get("apiEnabled")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let dangerous = prefs
            .get("apiDangerous")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let want_port = normalize_port(prefs.get("apiPort").and_then(|v| v.as_i64()));
        let mut token = prefs
            .get("apiToken")
            .and_then(|v| v.as_str())
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or("")
            .to_string();

        if token.is_empty() {
            token = random_hex();
            if let Ok(mut st) = self.state.store.0.lock() {
                ensure_prefs_object(&mut st.prefs);
                if let Some(map) = st.prefs.as_object_mut() {
                    map.insert("apiToken".into(), json!(token));
                }
                let _ = store::save_prefs(&st);
            }
        }

        let need_restart = {
            let mut cfg = self.state.cfg.lock().unwrap_or_else(|e| e.into_inner());
            let changed = cfg.enabled != enabled
                || cfg.want_port != want_port
                || cfg.token != token
                || (enabled && cfg.port == 0);
            cfg.enabled = enabled;
            cfg.dangerous = dangerous;
            cfg.want_port = want_port;
            cfg.token = token.clone();
            changed
        };

        if need_restart {
            self.stop_server();
            if enabled {
                if let Err(e) = self.start_server() {
                    fontmanager_core::diag::log(&format!("[qt-api] 启动失败：{e}"));
                    if let Ok(mut cfg) = self.state.cfg.lock() {
                        cfg.enabled = false;
                        cfg.port = 0;
                    }
                }
            }
        } else if enabled {
            sync_api_json_dangerous(dangerous);
        }
    }

    fn stop_server(&self) {
        if let Ok(mut srv) = self.server.lock() {
            if let Some(mut running) = srv.take() {
                running.stop();
            }
        }
        if let Ok(mut cfg) = self.state.cfg.lock() {
            cfg.port = 0;
        }
        let _ = std::fs::remove_file(api_json_path());
    }

    fn start_server(&self) -> Result<u16, String> {
        let (token, dangerous, want_port) = {
            let cfg = self.state.cfg.lock().map_err(|e| e.to_string())?;
            (cfg.token.clone(), cfg.dangerous, cfg.want_port)
        };

        let bind = |port: u16| TcpListener::bind(SocketAddr::from((Ipv4Addr::LOCALHOST, port)));
        let std_listener = if want_port > 0 {
            match bind(want_port) {
                Ok(l) => l,
                Err(_) => bind(0).map_err(|e| format!("绑定 127.0.0.1:0 失败：{e}"))?,
            }
        } else {
            bind(0).map_err(|e| format!("绑定 127.0.0.1:0 失败：{e}"))?
        };
        let port = std_listener
            .local_addr()
            .map_err(|e| e.to_string())?
            .port();
        std_listener
            .set_nonblocking(true)
            .map_err(|e| e.to_string())?;

        let (tx, rx) = oneshot::channel::<()>();
        let state = Arc::clone(&self.state);
        let join = std::thread::Builder::new()
            .name("zfm-http-api".into())
            .spawn(move || {
                let Ok(rt) = tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                else {
                    return;
                };
                rt.block_on(async move {
                    let Ok(listener) = tokio::net::TcpListener::from_std(std_listener) else {
                        return;
                    };
                    let app = build_router(state);
                    let _ = axum::serve(listener, app)
                        .with_graceful_shutdown(async {
                            let _ = rx.await;
                        })
                        .await;
                });
            })
            .map_err(|e| format!("启动 API 线程失败：{e}"))?;

        if let Ok(mut srv) = self.server.lock() {
            *srv = Some(RunningServer {
                shutdown_tx: Some(tx),
                join_handle: Some(join),
            });
        }
        if let Ok(mut cfg) = self.state.cfg.lock() {
            cfg.port = port;
            cfg.enabled = true;
        }
        write_api_json(port, &token, dangerous);
        fontmanager_core::diag::log(&format!("[qt-api] 已监听 http://127.0.0.1:{port}/api/v1"));
        Ok(port)
    }
}

fn ensure_prefs_object(prefs: &mut Value) {
    if !prefs.is_object() {
        *prefs = Value::Object(serde_json::Map::new());
    }
}

pub fn normalize_port(v: Option<i64>) -> u16 {
    match v {
        Some(n) if (1024..=65535).contains(&n) => n as u16,
        _ => 0,
    }
}

fn random_hex() -> String {
    use std::hash::{BuildHasher, Hash, Hasher};
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    let mut out = String::with_capacity(32);
    for _ in 0..2 {
        let mut h = std::collections::hash_map::RandomState::new().build_hasher();
        services::now_ms().hash(&mut h);
        std::process::id().hash(&mut h);
        COUNTER.fetch_add(1, Ordering::Relaxed).hash(&mut h);
        out.push_str(&format!("{:016x}", h.finish()));
    }
    out
}

fn api_json_path() -> PathBuf {
    store::data_root().join("api.json")
}

fn cleanup_stale_api_json() {
    let path = api_json_path();
    let Ok(text) = std::fs::read_to_string(&path) else {
        return;
    };
    let stale = match serde_json::from_str::<Value>(&text) {
        Ok(v) => v.get("pid").and_then(|p| p.as_u64()) != Some(std::process::id() as u64),
        Err(_) => true,
    };
    if stale {
        let _ = std::fs::remove_file(&path);
    }
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct ApiDoc<'a> {
    port: u16,
    token: &'a str,
    base: String,
    version: &'a str,
    dangerous: bool,
    started_at: u64,
    pid: u32,
}

fn write_api_json(port: u16, token: &str, dangerous: bool) {
    let doc = ApiDoc {
        port,
        token,
        base: format!("http://127.0.0.1:{port}/api/v1"),
        version: env!("CARGO_PKG_VERSION"),
        dangerous,
        started_at: services::now_ms(),
        pid: std::process::id(),
    };
    let _ = std::fs::create_dir_all(store::data_root());
    if let Ok(text) = serde_json::to_string_pretty(&doc) {
        let _ = std::fs::write(api_json_path(), text);
    }
}

fn sync_api_json_dangerous(dangerous: bool) {
    let path = api_json_path();
    let Ok(text) = std::fs::read_to_string(&path) else {
        return;
    };
    let Ok(mut doc) = serde_json::from_str::<Value>(&text) else {
        return;
    };
    if doc.get("dangerous").and_then(Value::as_bool) != Some(dangerous) {
        doc["dangerous"] = Value::Bool(dangerous);
        if let Ok(out) = serde_json::to_string_pretty(&doc) {
            let _ = std::fs::write(&path, out);
        }
    }
}

// ───────────────────────────── Router & Security Middleware ─────────────────────────────

fn build_router(state: Arc<ApiState>) -> Router {
    Router::new()
        .route("/api/v1/health", get(health))
        .route("/api/v1/routes", get(list_routes))
        .route("/api/v1/fonts", get(list_fonts))
        .route("/api/v1/fonts/families", get(list_families))
        .route("/api/v1/fonts/activate", post(activate_fonts))
        .route("/api/v1/fonts/deactivate", post(deactivate_fonts))
        .route("/api/v1/fonts/scan", post(scan_fonts))
        .route("/api/v1/fonts/apply", post(apply_font))
        .route("/api/v1/fonts/{family}", get(font_detail))
        .route("/api/v1/apps/active", get(active_apps))
        .route("/api/v1/library", get(library_info))
        .route("/api/v1/library/dedupe", post(library_dedupe))
        .route("/api/v1/library/restore-deduped", post(library_restore_deduped))
        .route("/api/v1/curation", get(get_curation))
        .route("/api/v1/curation/rating", put(set_rating))
        .route("/api/v1/curation/favorite", put(set_favorite))
        .route("/api/v1/curation/tags", put(set_tags))
        .route("/api/v1/curation/note", put(set_note))
        .route("/api/v1/tags", get(list_tags))
        .route("/api/v1/collections", get(list_collections))
        .route("/api/v1/collections/{name}/apply", post(apply_collection))
        .route("/api/v1/snapshots", get(list_snapshots).post(create_snapshot))
        .route("/api/v1/snapshots/{name}/apply", post(apply_snapshot))
        .route("/api/v1/trash", get(list_trash).delete(empty_trash))
        .route("/api/v1/trash/restore", post(restore_trash))
        .route("/api/v1/system/paths", get(system_paths))
        .layer(DefaultBodyLimit::max(8 * 1024 * 1024))
        .layer(middleware::from_fn_with_state(state.clone(), auth_middleware))
        .with_state(state)
}

fn is_loopback_host(host: &str) -> bool {
    let h = host.trim().to_ascii_lowercase();
    if h.is_empty() {
        return true;
    }
    if h == "localhost" || h == "127.0.0.1" || h == "[::1]" {
        return true;
    }
    if let Some(rest) = h.strip_prefix("127.0.0.1:") {
        return rest.parse::<u16>().is_ok();
    }
    if let Some(rest) = h.strip_prefix("localhost:") {
        return rest.parse::<u16>().is_ok();
    }
    if let Some(rest) = h.strip_prefix("[::1]:") {
        return rest.parse::<u16>().is_ok();
    }
    false
}

fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (&x, &y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}

fn extract_bearer(headers: &HeaderMap) -> Option<String> {
    let raw = headers.get(axum::http::header::AUTHORIZATION)?.to_str().ok()?;
    raw.strip_prefix("Bearer ")
        .or_else(|| raw.strip_prefix("bearer "))
        .map(|s| s.trim().to_string())
}

async fn auth_middleware(
    State(state): State<Arc<ApiState>>,
    req: Request,
    next: Next,
) -> Response {
    if let Some(host) = req
        .headers()
        .get(axum::http::header::HOST)
        .and_then(|v| v.to_str().ok())
    {
        if !is_loopback_host(host) {
            return (
                StatusCode::FORBIDDEN,
                Json(json!({ "ok": false, "error": "只允许回环地址 (127.0.0.1 / localhost) 访问" })),
            )
                .into_response();
        }
    }

    let expected = state
        .cfg
        .lock()
        .map(|c| c.token.clone())
        .unwrap_or_default();
    let provided = extract_bearer(req.headers()).unwrap_or_default();
    if expected.is_empty() || !constant_time_eq(provided.as_bytes(), expected.as_bytes()) {
        return (
            StatusCode::UNAUTHORIZED,
            Json(json!({ "ok": false, "error": "缺少或无效的 Bearer 令牌" })),
        )
            .into_response();
    }

    next.run(req).await
}

fn err_resp(status: StatusCode, msg: impl Into<String>) -> Response {
    (status, Json(json!({ "ok": false, "error": msg.into() }))).into_response()
}

fn mark_dirty(state: &ApiState) {
    state.dirty_flag.store(true, Ordering::Release);
}

// ───────────────────────────── Endpoints ─────────────────────────────

async fn health(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let dangerous = state.cfg.lock().map(|c| c.dangerous).unwrap_or(false);
    Json(json!({
        "ok": true,
        "version": env!("CARGO_PKG_VERSION"),
        "apiVersion": API_VERSION,
        "engine": "qt6-rust",
        "pid": std::process::id(),
        "dangerous": dangerous,
    }))
}

async fn list_routes() -> impl IntoResponse {
    Json(json!({
        "ok": true,
        "apiVersion": API_VERSION,
        "routes": [
            { "method": "GET", "path": "/api/v1/health", "summary": "探活与版本信息" },
            { "method": "GET", "path": "/api/v1/routes", "summary": "接口目录" },
            { "method": "GET", "path": "/api/v1/fonts", "summary": "查询全部字面" },
            { "method": "GET", "path": "/api/v1/fonts/families", "summary": "查询字族列表" },
            { "method": "GET", "path": "/api/v1/fonts/{family}", "summary": "查询单个字族详情" },
            { "method": "POST", "path": "/api/v1/fonts/activate", "summary": "激活字面或字族" },
            { "method": "POST", "path": "/api/v1/fonts/deactivate", "summary": "停用字面或字族" },
            { "method": "POST", "path": "/api/v1/fonts/scan", "summary": "触发重新扫描字库" },
            { "method": "POST", "path": "/api/v1/fonts/apply", "summary": "套用字体到 PS/AI/CDR" },
            { "method": "GET", "path": "/api/v1/apps/active", "summary": "检查正在运行的设计软件" },
            { "method": "GET", "path": "/api/v1/library", "summary": "字库路径与统计" },
            { "method": "POST", "path": "/api/v1/library/dedupe", "summary": "与系统字体去重归置" },
            { "method": "POST", "path": "/api/v1/library/restore-deduped", "summary": "还原已归置的重复字体" },
            { "method": "GET", "path": "/api/v1/curation", "summary": "收藏/评分/标签/备注总览" },
            { "method": "PUT", "path": "/api/v1/curation/rating", "summary": "设置字族评分 (0-5)" },
            { "method": "PUT", "path": "/api/v1/curation/favorite", "summary": "设置字族收藏" },
            { "method": "PUT", "path": "/api/v1/curation/tags", "summary": "设置字族标签" },
            { "method": "PUT", "path": "/api/v1/curation/note", "summary": "设置字族备注" },
            { "method": "GET", "path": "/api/v1/tags", "summary": "所有标签" },
            { "method": "GET", "path": "/api/v1/collections", "summary": "所有分组" },
            { "method": "POST", "path": "/api/v1/collections/{name}/apply", "summary": "切换或合并启用分组" },
            { "method": "GET", "path": "/api/v1/snapshots", "summary": "所有快照" },
            { "method": "POST", "path": "/api/v1/snapshots", "summary": "创建快照" },
            { "method": "POST", "path": "/api/v1/snapshots/{name}/apply", "summary": "应用快照" },
            { "method": "GET", "path": "/api/v1/trash", "summary": "回收站列表" },
            { "method": "POST", "path": "/api/v1/trash/restore", "summary": "还原回收站条目" },
            { "method": "DELETE", "path": "/api/v1/trash", "summary": "清空回收站 (需开启危险操作)" },
            { "method": "GET", "path": "/api/v1/system/paths", "summary": "系统与数据目录路径" },
        ]
    }))
}

#[derive(Deserialize)]
struct FontQuery {
    q: Option<String>,
    family: Option<String>,
    active: Option<bool>,
    limit: Option<usize>,
    offset: Option<usize>,
}

async fn list_fonts(Query(params): Query<FontQuery>) -> impl IntoResponse {
    let q = params.q.as_deref().unwrap_or("").trim().to_lowercase();
    let fam_filter = params.family.as_deref().unwrap_or("").trim();
    let all = fonts::snapshot_faces();
    let mut matched = Vec::new();
    for f in all {
        if let Some(act) = params.active {
            if f.active != act {
                continue;
            }
        }
        if !fam_filter.is_empty() && !f.family.eq_ignore_ascii_case(fam_filter) {
            continue;
        }
        if !q.is_empty() {
            let hit = f.family.to_lowercase().contains(&q)
                || f.style.to_lowercase().contains(&q)
                || f.postscript_name
                    .as_deref()
                    .unwrap_or("")
                    .to_lowercase()
                    .contains(&q);
            if !hit {
                continue;
            }
        }
        matched.push(f);
    }
    let total = matched.len();
    let offset = params.offset.unwrap_or(0).min(total);
    let limit = params.limit.unwrap_or(500).min(5000);
    let slice: Vec<_> = matched.into_iter().skip(offset).take(limit).collect();
    Json(json!({ "ok": true, "total": total, "items": slice }))
}

async fn list_families(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let all = fonts::snapshot_faces();
    let cur = services::curation::get(&state.store).ok();
    let fav_set: HashSet<String> = cur
        .as_ref()
        .map(|c| c.favorites.iter().cloned().collect())
        .unwrap_or_default();
    let mut by_fam: std::collections::BTreeMap<String, (usize, usize)> =
        std::collections::BTreeMap::new();
    for f in &all {
        let entry = by_fam.entry(f.family.clone()).or_insert((0, 0));
        entry.0 += 1;
        if f.active {
            entry.1 += 1;
        }
    }
    let items: Vec<Value> = by_fam
        .into_iter()
        .map(|(name, (total, active))| {
            let fav = fav_set.contains(&name);
            let rating = cur
                .as_ref()
                .and_then(|c| c.ratings.get(&name).copied())
                .unwrap_or(0);
            let tags = cur
                .as_ref()
                .and_then(|c| c.tags.get(&name).cloned())
                .unwrap_or_default();
            json!({
                "family": name,
                "faceCount": total,
                "activeCount": active,
                "active": active > 0,
                "favorite": fav,
                "rating": rating,
                "tags": tags,
            })
        })
        .collect();
    Json(json!({ "ok": true, "total": items.len(), "items": items }))
}

async fn font_detail(
    State(state): State<Arc<ApiState>>,
    AxPath(family): AxPath<String>,
) -> Response {
    let faces: Vec<_> = fonts::snapshot_faces()
        .into_iter()
        .filter(|f| f.family == family)
        .collect();
    if faces.is_empty() {
        return err_resp(StatusCode::NOT_FOUND, format!("找不到字族：{family}"));
    }
    let meta = services::curation::get(&state.store).ok().map(|c| {
        json!({
            "favorite": c.favorites.iter().any(|x| x == &family),
            "rating": c.ratings.get(&family).copied().unwrap_or(0),
            "tags": c.tags.get(&family).cloned().unwrap_or_default(),
            "note": c.notes.get(&family).cloned().unwrap_or_default(),
        })
    });
    Json(json!({
        "ok": true,
        "family": family,
        "faces": faces,
        "curation": meta.unwrap_or(json!({})),
    }))
    .into_response()
}

#[derive(Deserialize)]
struct ToggleReq {
    #[serde(default)]
    ids: Vec<String>,
    #[serde(default)]
    families: Vec<String>,
}

async fn activate_fonts(
    State(state): State<Arc<ApiState>>,
    Json(body): Json<ToggleReq>,
) -> Response {
    toggle_fonts_impl(state, body, true).await
}

async fn deactivate_fonts(
    State(state): State<Arc<ApiState>>,
    Json(body): Json<ToggleReq>,
) -> Response {
    toggle_fonts_impl(state, body, false).await
}

async fn toggle_fonts_impl(state: Arc<ApiState>, body: ToggleReq, active: bool) -> Response {
    let fam_set: HashSet<String> = body.families.into_iter().collect();
    let id_set: HashSet<String> = body.ids.into_iter().collect();
    let faces = fonts::snapshot_faces();
    let mut target_paths: Vec<String> = Vec::new();
    let mut seen_paths = HashSet::new();
    for f in &faces {
        if (id_set.contains(&f.id) || fam_set.contains(&f.family))
            && seen_paths.insert(f.path.clone())
        {
            target_paths.push(f.path.clone());
        }
    }
    if target_paths.is_empty() {
        return err_resp(StatusCode::BAD_REQUEST, "未匹配到任何字体文件");
    }

    let store = state.store.clone();
    let res = tokio::task::spawn_blocking(move || {
        fonts::set_paths_active(&store, &target_paths, active)
    })
    .await
    .map_err(|e| e.to_string())
    .and_then(|r| r);

    match res {
        Ok(rep) => {
            mark_dirty(&state);
            Json(json!({
                "ok": true,
                "changed": rep.faces,
                "skippedSystem": rep.skipped_system,
                "active": active
            }))
            .into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn scan_fonts(State(state): State<Arc<ApiState>>) -> Response {
    mark_dirty(&state);
    Json(json!({ "ok": true, "scheduled": true })).into_response()
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ApplyFontReq {
    app: String,
    #[serde(default)]
    postscript_name: String,
    #[serde(default)]
    family: String,
    #[serde(default)]
    style: String,
}

async fn apply_font(Json(body): Json<ApplyFontReq>) -> Response {
    let target = match adobe::Target::parse(&body.app) {
        Ok(t) => t,
        Err(e) => return err_resp(StatusCode::BAD_REQUEST, e),
    };
    let ps = body.postscript_name.clone();
    let fam = body.family.clone();
    let label = if body.style.trim().is_empty() {
        fam.clone()
    } else {
        format!("{} {}", fam, body.style)
    };
    let res = tokio::task::spawn_blocking(move || adobe::apply(target, &ps, &label, &fam, &[]))
        .await
        .map_err(|e| e.to_string())
        .and_then(|r| r);
    match res {
        Ok(outcome) => Json(json!({ "ok": true, "outcome": outcome })).into_response(),
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn active_apps() -> impl IntoResponse {
    #[cfg(target_os = "windows")]
    let (photoshop, illustrator, coreldraw) = tokio::task::spawn_blocking(procs::targets_running)
        .await
        .unwrap_or((false, false, false));
    #[cfg(not(target_os = "windows"))]
    let (photoshop, illustrator, coreldraw) = (false, false, false);
    Json(json!({
        "ok": true,
        "photoshop": photoshop,
        "illustrator": illustrator,
        "coreldraw": coreldraw,
    }))
}

async fn library_info(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let (lib_dir, extra_dirs) = state
        .store
        .0
        .lock()
        .map(|st| {
            (
                scanner::effective_managed_dir(st.active_library_dir())
                    .to_string_lossy()
                    .into_owned(),
                st.extra_dirs.clone(),
            )
        })
        .unwrap_or_default();
    Json(json!({
        "ok": true,
        "libraryDir": lib_dir,
        "dataRoot": store::data_root().to_string_lossy().into_owned(),
        "extraDirs": extra_dirs,
        "faceCount": fonts::face_count(),
    }))
}

#[derive(Deserialize, Default)]
#[serde(rename_all = "camelCase")]
struct DedupeReq {
    #[serde(default)]
    dry_run: bool,
}

async fn library_dedupe(
    State(state): State<Arc<ApiState>>,
    body: Option<Json<DedupeReq>>,
) -> Response {
    let dry_run = body.map(|b| b.dry_run).unwrap_or(true);
    let lib = state
        .store
        .0
        .lock()
        .map(|st| scanner::effective_managed_dir(st.active_library_dir()))
        .unwrap_or_else(|_| scanner::managed_font_dir());
    let report = tokio::task::spawn_blocking(move || scanner::dedupe_library(&lib, dry_run))
        .await
        .ok();
    match report {
        Some(rep) => {
            if !dry_run && rep.moved > 0 {
                mark_dirty(&state);
            }
            Json(json!({ "ok": true, "report": rep })).into_response()
        }
        None => err_resp(StatusCode::INTERNAL_SERVER_ERROR, "去重任务执行中断"),
    }
}

async fn library_restore_deduped(State(state): State<Arc<ApiState>>) -> Response {
    let lib = state
        .store
        .0
        .lock()
        .map(|st| scanner::effective_managed_dir(st.active_library_dir()))
        .unwrap_or_else(|_| scanner::managed_font_dir());
    let report = tokio::task::spawn_blocking(move || scanner::restore_deduped(&lib))
        .await
        .ok();
    match report {
        Some(rep) => {
            if rep.moved > 0 {
                mark_dirty(&state);
            }
            Json(json!({ "ok": true, "report": rep })).into_response()
        }
        None => err_resp(StatusCode::INTERNAL_SERVER_ERROR, "还原任务执行中断"),
    }
}

async fn get_curation(State(state): State<Arc<ApiState>>) -> Response {
    match services::curation::get(&state.store) {
        Ok(c) => Json(json!({
            "ok": true,
            "favorites": c.favorites,
            "ratings": c.ratings,
            "tags": c.tags,
            "collections": c.collections,
            "notes": c.notes,
        }))
        .into_response(),
        Err(e) => err_resp(StatusCode::INTERNAL_SERVER_ERROR, e),
    }
}

#[derive(Deserialize)]
struct RatingReq {
    family: String,
    stars: u8,
}

async fn set_rating(
    State(state): State<Arc<ApiState>>,
    Json(body): Json<RatingReq>,
) -> Response {
    match services::curation::set_rating(&state.store, &body.family, body.stars) {
        Ok(stars) => {
            mark_dirty(&state);
            Json(json!({ "ok": true, "family": body.family, "stars": stars })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

#[derive(Deserialize)]
struct FavReq {
    family: String,
    favorite: bool,
}

async fn set_favorite(
    State(state): State<Arc<ApiState>>,
    Json(body): Json<FavReq>,
) -> Response {
    match services::curation::set_favorite(&state.store, &body.family, body.favorite) {
        Ok(()) => {
            mark_dirty(&state);
            Json(json!({ "ok": true, "family": body.family, "favorite": body.favorite }))
                .into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

#[derive(Deserialize)]
struct TagsReq {
    family: String,
    tags: Vec<String>,
}

async fn set_tags(State(state): State<Arc<ApiState>>, Json(body): Json<TagsReq>) -> Response {
    match services::curation::set_tags(&state.store, &body.family, &body.tags) {
        Ok(()) => {
            mark_dirty(&state);
            Json(json!({ "ok": true, "family": body.family, "tags": body.tags })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

#[derive(Deserialize)]
struct NoteReq {
    family: String,
    note: String,
}

async fn set_note(State(state): State<Arc<ApiState>>, Json(body): Json<NoteReq>) -> Response {
    match services::curation::set_note(&state.store, &body.family, &body.note) {
        Ok(()) => {
            mark_dirty(&state);
            Json(json!({ "ok": true, "family": body.family, "note": body.note })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn list_tags(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let mut counts: std::collections::BTreeMap<String, usize> = std::collections::BTreeMap::new();
    if let Ok(st) = state.store.0.lock() {
        for list in st.tags.values() {
            for t in list {
                *counts.entry(t.clone()).or_insert(0) += 1;
            }
        }
    }
    let items: Vec<Value> = counts
        .into_iter()
        .map(|(name, count)| json!({ "name": name, "count": count }))
        .collect();
    Json(json!({ "ok": true, "items": items }))
}

async fn list_collections(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let items: Vec<Value> = state
        .store
        .0
        .lock()
        .map(|st| {
            st.collections
                .iter()
                .map(|(name, fams)| json!({ "name": name, "families": fams, "count": fams.len() }))
                .collect()
        })
        .unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}

#[derive(Deserialize, Default)]
struct ApplyModeReq {
    #[serde(default)]
    merge: bool,
}

async fn apply_collection(
    State(state): State<Arc<ApiState>>,
    AxPath(name): AxPath<String>,
    body: Option<Json<ApplyModeReq>>,
) -> Response {
    let mode = if body.map(|b| b.merge).unwrap_or(false) {
        snapshot::ApplyMode::Merge
    } else {
        snapshot::ApplyMode::Switch
    };
    let store = state.store.clone();
    let res = tokio::task::spawn_blocking(move || {
        snapshot::apply_collection(&store, &name, mode)
    })
    .await
    .map_err(|e| e.to_string())
    .and_then(|r| r);
    match res {
        Ok(rep) => {
            mark_dirty(&state);
            Json(json!({
                "ok": true,
                "name": rep.snapshot,
                "activated": rep.activated,
                "deactivated": rep.deactivated,
                "missing": rep.missing,
            }))
            .into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn list_snapshots(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let items: Vec<Value> = state
        .store
        .0
        .lock()
        .map(|st| {
            st.snapshots
                .iter()
                .map(|s| {
                    json!({
                        "name": s.name,
                        "createdAt": s.created_at,
                        "count": s.entries.len(),
                    })
                })
                .collect()
        })
        .unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}

#[derive(Deserialize)]
struct CreateSnapReq {
    name: String,
}

async fn create_snapshot(
    State(state): State<Arc<ApiState>>,
    Json(body): Json<CreateSnapReq>,
) -> Response {
    let store = state.store.clone();
    let name = body.name.clone();
    let res = tokio::task::spawn_blocking(move || snapshot::create(&store, &name, None))
        .await
        .map_err(|e| e.to_string())
        .and_then(|r| r);
    match res {
        Ok(list) => {
            mark_dirty(&state);
            let count = list
                .iter()
                .find(|s| s.name == body.name)
                .map(|s| s.entries.len())
                .unwrap_or(0);
            Json(json!({
                "ok": true,
                "name": body.name,
                "count": count,
            }))
            .into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn apply_snapshot(
    State(state): State<Arc<ApiState>>,
    AxPath(name): AxPath<String>,
    body: Option<Json<ApplyModeReq>>,
) -> Response {
    let mode = if body.map(|b| b.merge).unwrap_or(false) {
        snapshot::ApplyMode::Merge
    } else {
        snapshot::ApplyMode::Switch
    };
    let store = state.store.clone();
    let res = tokio::task::spawn_blocking(move || snapshot::apply_with(&store, &name, mode))
        .await
        .map_err(|e| e.to_string())
        .and_then(|r| r);
    match res {
        Ok(rep) => {
            mark_dirty(&state);
            Json(json!({
                "ok": true,
                "name": rep.snapshot,
                "activated": rep.activated,
                "deactivated": rep.deactivated,
                "missing": rep.missing,
            }))
            .into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn list_trash() -> impl IntoResponse {
    let items = tokio::task::spawn_blocking(installer::list_trash)
        .await
        .unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}

#[derive(Deserialize)]
struct RestoreTrashReq {
    id: String,
}

async fn restore_trash(
    State(state): State<Arc<ApiState>>,
    Json(body): Json<RestoreTrashReq>,
) -> Response {
    let id = body.id.clone();
    let res = tokio::task::spawn_blocking(move || installer::restore(&id))
        .await
        .map_err(|e| e.to_string())
        .and_then(|r| r);
    match res {
        Ok(_) => {
            mark_dirty(&state);
            Json(json!({ "ok": true })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn empty_trash(State(state): State<Arc<ApiState>>) -> Response {
    let dangerous = state.cfg.lock().map(|c| c.dangerous).unwrap_or(false);
    if !dangerous {
        return err_resp(
            StatusCode::FORBIDDEN,
            "清空回收站属于危险操作，请先在设置页开启「允许危险写操作」",
        );
    }
    let res = tokio::task::spawn_blocking(installer::empty_trash)
        .await
        .map_err(|e| e.to_string())
        .and_then(|r| r);
    match res {
        Ok(()) => {
            mark_dirty(&state);
            Json(json!({ "ok": true })).into_response()
        }
        Err(e) => err_resp(StatusCode::INTERNAL_SERVER_ERROR, e),
    }
}

async fn system_paths(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let lib = state
        .store
        .0
        .lock()
        .map(|st| scanner::effective_managed_dir(st.active_library_dir()))
        .unwrap_or_else(|_| scanner::managed_font_dir());
    Json(json!({
        "ok": true,
        "dataRoot": store::data_root().to_string_lossy().into_owned(),
        "libraryDir": lib.to_string_lossy().into_owned(),
        "apiJson": api_json_path().to_string_lossy().into_owned(),
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn loopback_host_validation_blocks_external_domains() {
        assert!(is_loopback_host("127.0.0.1"));
        assert!(is_loopback_host("127.0.0.1:48291"));
        assert!(is_loopback_host("localhost:8080"));
        assert!(is_loopback_host("[::1]:1234"));
        assert!(!is_loopback_host("evil.com"));
        assert!(!is_loopback_host("127.0.0.1.evil.com"));
        assert!(!is_loopback_host("192.168.1.5:8080"));
    }

    #[test]
    fn normalize_port_bounds() {
        assert_eq!(normalize_port(None), 0);
        assert_eq!(normalize_port(Some(0)), 0);
        assert_eq!(normalize_port(Some(80)), 0);
        assert_eq!(normalize_port(Some(1024)), 1024);
        assert_eq!(normalize_port(Some(49152)), 49152);
        assert_eq!(normalize_port(Some(70000)), 0);
    }

    #[test]
    fn random_hex_generates_distinct_32_char_tokens() {
        let a = random_hex();
        let b = random_hex();
        assert_eq!(a.len(), 32);
        assert_eq!(b.len(), 32);
        assert_ne!(a, b);
    }
}
